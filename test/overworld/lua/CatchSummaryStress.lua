-- The catch flow into the post-battle level-up summary, played adversarially.
--
-- Every case starts a real wild battle from an EWRAM script (setwildbattle + dowildbattle, or the
-- shipped double entry), throws a ball with the R last-ball shortcut (a Master Ball, or 22 other
-- ball types whose animations allocate sprites differently), earns catch EXP, and
-- answers the Pokedex page, the nickname prompt, the naming screen, the full-party "send to party
-- or box" prompt and the party screen with real input. Setup only builds the party, the PC, the
-- bag and option bits. Each case then checks the summary (which slots print, how many rows, the
-- boxed Pokemon's own row), the caught Pokemon's sprite (gBattlerSpriteIds points at the
-- Pokedex page's sprite after 5fac7e7f4d, so it must be live, in use and still the caught mon's
-- picture when RunLevelUpSummary lowers its priority), the screen after the summary, evolutions,
-- control on the field, and the party and PC by decoding every slot (checksum, species, a
-- census of personality values: nothing duplicated, nothing lost).
--
-- Cases: party below six and full; one, two and six members levelled (shared EXP); Pokedex new
-- and owned; nickname yes and no (A/B and cursor); swap the lead, a middle slot, the last slot,
-- a levelled and a non-levelled member, and No; a PC with one free slot; the lead switched out
-- first so battle order differs from party order at the swap; an evolution after the summary
-- and a boxed evolver; a move-learn prompt during the catch EXP; wild doubles; Instant text and
-- several window frames; seeded mashes through every transition (outcomes free).
--
-- PW_CATCH_ONLY=<text> runs the cases whose tag contains <text>. PW_CATCH_SEED=<n> reseeds the
-- mash cases. PW_CATCH_TRACE=<n> logs the driver state every n frames.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(require("symbols"), "CatchSummaryStress")

local ONLY = os.getenv("PW_CATCH_ONLY")
local TRACE = os.getenv("PW_CATCH_TRACE")
local SEED = tonumber(os.getenv("PW_CATCH_SEED") or "") or 7331

local PARTY_SIZE, BOX_SLOTS = 6, 14 * 30
local MAX_SPECIES_BITS = 0x7FF
local ST_INIT, ST_DRAW, ST_WAIT_DRAW, ST_WAIT_PRESS, ST_CLOSE, ST_DONE = 0, 1, 2, 3, 4, 5
local B_OUTCOME_CAUGHT = 7
local MASTER_BALL = 4
local B_WIN_LEVEL_UP_SUMMARY = 26
local SPECIES = { MAGIKARP = 129, PIDGEY = 16, RATTATA = 19, CATERPIE = 10, WEEDLE = 13, ZIGZAGOON = 263,
                  WURMPLE = 265, SENTRET = 161, HOOTHOOT = 163, POOCHYENA = 261, GYARADOS = 130,
                  SPEAROW = 21, NIDORAN_F = 29, PIDGEOTTO = 17, METAPOD = 11, SILCOON = 266, CASCOON = 268 }
local MOVE = { SPLASH = 150, TACKLE = 33, FLAMETHROWER = 53, PROTECT = 182, CELEBRATE = 606 }

local function state() return F.r8(S.sLevelUpSummaryState) end
local function vblank() return F.r32(S.gMain + 0x20) end
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end

-- ---- Pokemon decoding (same layout DoubleBattleStress.lua decodes) ------------------------------
local function monAt(a)
  local fl = F.r8(a + 19)
  local m = { present = (fl & 2) ~= 0, egg = (fl & 4) ~= 0, bad = (fl & 1) ~= 0, pid = F.r32(a) }
  if not m.present then return m end
  local key = F.r32(a) ~ F.r32(a + 4)
  local w, sum = {}, 0
  for i = 0, 11 do
    w[i] = F.r32(a + 32 + i * 4) ~ key
    sum = (sum + (w[i] & 0xFFFF) + (w[i] >> 16)) & 0xFFFF
  end
  m.species = w[F.r8(S.sSubstructOffsets + (m.pid % 24)) * 3] & MAX_SPECIES_BITS
  m.checksumOk = sum == F.r16(a + 28)
  return m
end
local function partyAddr(s) return S.gParties + s * S.Pokemon.size end
local function partyCount() return F.r8(S.gPartiesCount) end
local function boxAddr(s) return F.r32(S.gPokemonStoragePtr) + 4 + s * S.BoxPokemon.size end
local function level(s) return F.r8(partyAddr(s) + S.Pokemon.level) end

local function partySane()
  local n, bad = partyCount(), {}
  if n < 1 or n > PARTY_SIZE then bad[#bad + 1] = "count=" .. n end
  local occupied = 0
  for s = 0, PARTY_SIZE - 1 do
    local m = monAt(partyAddr(s))
    if m.present then
      occupied = occupied + 1
      if s >= n then bad[#bad + 1] = "slot" .. s .. " above count" end
      if m.bad then bad[#bad + 1] = "slot" .. s .. " bad egg" end
      if not m.checksumOk then bad[#bad + 1] = "slot" .. s .. " checksum" end
      if m.species < 1 or m.species >= MAX_SPECIES_BITS then bad[#bad + 1] = "slot" .. s .. " species=" .. m.species end
      local hp, mx, lv = F.r16(partyAddr(s) + S.Pokemon.hp), F.r16(partyAddr(s) + S.Pokemon.maxHP), level(s)
      if mx == 0 or hp > mx then bad[#bad + 1] = string.format("slot%d hp=%d/%d", s, hp, mx) end
      if lv < 1 or lv > 100 then bad[#bad + 1] = "slot" .. s .. " level=" .. lv end
    elseif s < n then
      bad[#bad + 1] = "slot" .. s .. " empty below count"
    end
  end
  if occupied ~= n then bad[#bad + 1] = string.format("occupied=%d count=%d", occupied, n) end
  return #bad == 0, (#bad == 0 and ("n=" .. n) or table.concat(bad, "; "))
end

-- Every personality value in the party and the boxes. A box slot must also decode cleanly.
local function census()
  local c = { total = 0, dups = 0, pids = {}, badBox = 0, where = {} }
  local function add(a, where)
    local m = monAt(a)
    if m.present then
      c.total = c.total + 1
      if c.pids[m.pid] then c.dups = c.dups + 1 end
      c.pids[m.pid] = m.species
      c.where[m.pid] = where
      if not m.checksumOk or m.bad then c.badBox = c.badBox + 1 end
    end
  end
  for s = 0, PARTY_SIZE - 1 do add(partyAddr(s), "party" .. s) end
  for s = 0, BOX_SLOTS - 1 do add(boxAddr(s), "box" .. s) end
  return c
end

-- ---- field scripts from EWRAM ------------------------------------------------------------------
local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
end

-- createmon for the player into the first free party slot, or the PC when the party is full.
local function giveMon(species, lv, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, lv)
  if moves then
    le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
    for k = 1, 4 do le16(b, moves[k] or 0) end
  else
    le32(b, 0)
  end
  b[#b + 1] = 0x02
  runScript(b); F.idle(20)
end

local function addItem(id, qty)
  local b = { 0x44 }; le16(b, id); le16(b, qty); b[#b + 1] = 0x02
  runScript(b); F.idle(10)
end

local function clearParty()
  for off = 0, PARTY_SIZE * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
end

local function setFlag(id, on)
  local a = F.sb1() + S.SaveBlock1.flags + (id // 8)
  local bit = 1 << (id % 8)
  F.w8(a, on and (F.r8(a) | bit) or (F.r8(a) & ~bit & 0xFF))
end

local function options() return F.sb2() + S.SaveBlock2.optionsU16 end
local function setTextSpeed(v) F.w16(options(), (F.r16(options()) & ~7) | v) end
local function setFrame(v) F.w16(options(), (F.r16(options()) & ~(31 << 3)) | (v << 3)) end

-- Empty every PC slot, or fill every slot but `free` with copies of party slot 0's box data.
local function clearBoxes()
  for s = 0, BOX_SLOTS - 1 do
    local a = boxAddr(s)
    for off = 0, S.BoxPokemon.size - 4, 4 do F.w32(a + off, 0) end
  end
end
local function fillBoxes(free)
  -- Whole copies (the encryption key depends on the personality), so every box slot repeats
  -- party slot 0's personality. The census compares duplicate counts before and after.
  local src = partyAddr(0)
  for s = 0, BOX_SLOTS - 1 - (free or 0) do
    local a = boxAddr(s)
    for off = 0, S.BoxPokemon.size - 4, 4 do F.w32(a + off, F.r32(src + off)) end
  end
end

-- ---- battle-script command under execution -----------------------------------------------------
local cmdOpcode = {}
local function findOpcodes()
  for op = 0, 255 do
    local fn = F.r32(S.gBattleScriptingCommandsTable + op * 4) & ~1
    if fn == (S.Cmd_trygivecaughtmonnick & ~1) then cmdOpcode.nick = op end
    if fn == (S.Cmd_givecaughtmon & ~1) then cmdOpcode.give = op end
    if fn == (S.Cmd_displaydexinfo & ~1) then cmdOpcode.dex = op end
  end
end
local function curCmd()
  local instr = F.r32(S.gBattlescriptCurrInstr)
  if instr < 0x08000000 or instr >= 0x0A000000 then return nil end
  local op = F.r8(instr)
  if op == cmdOpcode.nick then return "nick" end
  if op == cmdOpcode.give then return "give" end
  if op == cmdOpcode.dex then return "dex" end
  return nil
end
local function multiuse() return F.r8(S.gBattleCommunication) end
local function cursorPos() return F.r8(S.gBattleCommunication + 1) end

-- ---- the summary window ------------------------------------------------------------------------
-- Rows are 13 pixels; a row "prints" when its band holds any glyph pixel (index 2 or 3, the dark
-- and light grey of the overworld textbox palette; the fill is 1).
local function summaryRows()
  local w = S.gWindows + B_WIN_LEVEL_UP_SUMMARY * S.Window.stride
  local tiles = F.r32(w + S.Window.tileData)
  local width, height = F.r8(w + S.Window.width), F.r8(w + S.Window.height)
  if tiles < 0x02000000 or tiles >= 0x02040000 then return -1, {}, -1 end
  local bands, odd = {}, 0
  for y = 0, height * 8 - 1 do
    local ink = 0
    for t = 0, width - 1 do
      local v = F.r32(tiles + ((y // 8) * width + t) * 32 + (y % 8) * 4)
      for n = 0, 7 do
        local idx = (v >> (n * 4)) & 0xF
        if idx ~= 1 then ink = ink + 1 end
        if idx ~= 1 and idx ~= 2 and idx ~= 3 then odd = odd + 1 end
      end
    end
    local r = y // 13
    bands[r] = (bands[r] or 0) + ink
  end
  local n = 0
  for r = 0, 5 do if (bands[r] or 0) > 0 then n = n + 1 end end
  return n, bands, odd
end

-- One 13-pixel row of the window's buffer, as a string, to compare a boxed Pokemon's row with the
-- same Pokemon's row in a case where it stayed in the party.
local function rowPixels(r)
  local w = S.gWindows + B_WIN_LEVEL_UP_SUMMARY * S.Window.stride
  local tiles = F.r32(w + S.Window.tileData)
  local width = F.r8(w + S.Window.width)
  local row = {}
  for y = r * 13, r * 13 + 12 do
    for t = 0, width - 1 do
      row[#row + 1] = string.format("%08X", F.r32(tiles + ((y // 8) * width + t) * 32 + (y % 8) * 4))
    end
  end
  return table.concat(row)
end

-- ---- the caught Pokemon's sprite ---------------------------------------------------------------
-- struct Sprite: oam at 0 (attr2 at +4: priority bits 10-11), template pointer +0x14,
-- callback +0x1C, x +0x20, y +0x22, flags at S.Sprite.inUse (bit0 inUse, bit2 invisible).
local function spriteInfo(id)
  local a = S.gSprites + id * S.Sprite.stride
  local fl = F.r8(a + S.Sprite.inUse)
  return { id = id, inUse = (fl & 1) ~= 0, invisible = (fl & 4) ~= 0,
           prio = (F.r16(a + 4) >> 10) & 3, tmpl = F.r32(a + 0x14), cb = F.r32(a + 0x1C),
           x = F.rs16(a + 0x20), y = F.rs16(a + 0x22), tile = F.r16(a + 4) & 0x3FF,
           pal = (F.r16(a + 4) >> 12) & 15 }
end
local function catchingBattler()
  -- GetCatchingBattler: opponent left (1) when alive, else opponent right (3).
  local bm = S.gBattleMons + 1 * S.BattlePokemon.size
  if F.r16(bm + S.BattlePokemon.hp) > 0 and ((F.r8(S.gAbsentBattlerFlags) >> 1) & 1) == 0 then return 1 end
  return 3
end
-- Visible sprites sitting where the registration sprite slides to (the screen centre).
local function centreSprites()
  local out = {}
  for i = 0, S.Sprite.count - 1 do
    local s = spriteInfo(i)
    if s.inUse and not s.invisible and math.abs(s.x - 120) <= 2 and math.abs(s.y - 80) <= 2 then out[#out + 1] = s end
  end
  return out
end

-- ---- input -------------------------------------------------------------------------------------
local function tap(key, after) F.press(key, 2); F.idle(after or 6) end

-- Drive one catch. `o`:
--   tag, nick (true/false), swap (nil = answer No at the swap prompt, or a party slot to box),
--   swapCursor (navigate the Yes/No cursor instead of A/B), mash (seed: random keys at every
--   transition, outcomes free), evo (expect an evolution after the summary).
local function driveCatch(o)
  local rng = o.mash
  local function rnd(n) rng = (rng * 1103515245 + 12345) & 0x7FFFFFFF; return rng % n end
  local mashKeys = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right", "A", "A", "B" }
  local r = { threw = false, named = false, party = false, swapPrompt = false, nickPrompt = false,
              summary = false, evo = false, crash = false, frozen = false, field = false,
              dex = false, sawStates = {} }
  local lastVb, stall, pending = vblank(), 0, nil
  for i = 1, 40000 do
    if i % 30 == 0 then
      if F.reportCrash(o.tag) then r.crash = true; break end
      local vb = vblank()
      if vb == lastVb then stall = stall + 1 else stall = 0 end
      lastVb = vb
      if stall > 6 then r.frozen = true; break end
    end
    local st = state()
    r.sawStates[st] = true
    if inBattle() and F.outcome() ~= 0 then r.outcome = F.outcome() end
    if st == ST_WAIT_PRESS and not r.summary then
      r.summary = true
      F.idle(70)
      if o.onSummary then o.onSummary(r) end
    end
    if F.ow() then r.field = true; break end
    if TRACE and i % (tonumber(TRACE) or 300) == 0 then
      F.L(string.format("  t%d cb2=%08X ctrl0=%08X acur=%d cmd=%s mu=%d st=%d threw=%s", i, F.cb2(),
        F.r32(S.gBattlerControllerFuncs), F.r8(S.gActionSelectionCursor), tostring(curCmd()), multiuse(), st, tostring(r.threw)))
      if i % ((tonumber(TRACE) or 300) * 10) == 0 or (tonumber(TRACE) or 300) < 100 then F.shot(o.tag .. "_t" .. i) end
    end
    if o.switchTo and inBattle() and i % 5 == 0 then
      local bm0 = S.gBattleMons
      if F.r16(bm0 + S.BattlePokemon.hp) > 0 then F.w16(bm0 + S.BattlePokemon.hp, F.r16(bm0 + S.BattlePokemon.maxHP)) end
    end
    if o.double and inBattle() and F.battlers() == 4 and i % 10 == 0 then
      local function bm(b) return S.gBattleMons + b * S.BattlePokemon.size end
      local h0 = F.r16(bm(0) + S.BattlePokemon.hp)
      if h0 > 0 then F.w16(bm(0) + S.BattlePokemon.hp, F.r16(bm(0) + S.BattlePokemon.maxHP)) end
      if F.r16(bm(1) + S.BattlePokemon.hp) > 1 then F.w16(bm(1) + S.BattlePokemon.hp, 1) end
    end
    if F.cb2() == (S.CB2_EvolutionSceneUpdate & ~1) then r.evo = true end
    if i % 8 == 0 then
      local key
      local cmd = curCmd()
      if cmd == "dex" then r.dex = true end
      if cmd ~= nil then r.caughtCmd = true end
      if rng and r.threw then
        key = mashKeys[rnd(#mashKeys) + 1]
        if F.cb2() == (S.CB2_NamingScreen & ~1) then r.named = true end
        if F.cb2() == (S.CB2_UpdatePartyMenu & ~1) then r.party = true end
      elseif inBattle() and (not r.threw or (o.ball and not rng and not r.caughtCmd)) then
        local action = false
        local cb = F.r32(S.gBattlerControllerFuncs) & ~1
        for _, fn in ipairs(S.ActionInputFunctions) do if cb == (fn & ~1) then action = true end end
        local leftUp = F.r16(S.gBattleMons + S.BattlePokemon.size + S.BattlePokemon.hp) > 0
        if o.double and leftUp then
          -- Knock the left wild Pokemon out first: FIGHT, move slot 0, target the left.
          if action then key = (F.r8(S.gActionSelectionCursor) == 0) and "A" or "Up"
          elseif cb == (S.HandleInputChooseMove & ~1) then key = "A"
          elseif cb == (S.HandleInputChooseTarget & ~1) then
            key = (F.r8(S.gMultiUsePlayerCursor) == 1) and "A" or "Left"
          else key = "A" end
        elseif o.switchTo and not r.switched then
          -- Switch the lead out first, so battle order differs from party order at the swap.
          if action then
            local cur = F.r8(S.gActionSelectionCursor)
            if cur == 2 then key = "A" elseif (cur & 2) == 0 then key = "Down" else key = "Left" end
          elseif F.cb2() == (S.CB2_UpdatePartyMenu & ~1) then
            F.idle(30)
            for _ = 1, 16 do
              if F.rs8(S.gPartyMenu + 9) == o.switchTo then break end
              tap("Down", 14)
            end
            tap("A", 40); tap("A", 60)
            r.switched = true
            key = nil
          else key = "A" end
        elseif action and F.r8(S.gLastUsedBallMenuPresent) ~= 0 then key = "R"; r.threw = true; r.throws = (r.throws or 0) + 1
        elseif action then key = nil
        else key = "A" end
      elseif o.switchTo and not r.switched and F.cb2() == (S.CB2_UpdatePartyMenu & ~1) then
        F.idle(30)
        for _ = 1, 16 do
          if F.rs8(S.gPartyMenu + 9) == o.switchTo then break end
          tap("Down", 14)
        end
        tap("A", 40); tap("A", 60)
        r.switched = true
        key = nil
      elseif F.cb2() == (S.CB2_NamingScreen & ~1) then
        r.named = true
        -- Type two letters, then Start (cursor to OK) and A.
        o._nameStep = (o._nameStep or 0) + 1
        key = ({ "A", "A", "Start", "A" })[((o._nameStep - 1) % 4) + 1]
      elseif F.cb2() == (S.CB2_UpdatePartyMenu & ~1) then
        r.party = true
        F.idle(30)
        local want = o.swap or 0
        for _ = 1, 16 do
          if F.rs8(S.gPartyMenu + 9) == want then break end
          tap("Down", 14)
        end
        r.partySlot = F.rs8(S.gPartyMenu + 9)
        tap("A", 50); tap("A", 40)
        key = nil
      elseif cmd == "nick" and multiuse() == 1 then
        if not r.nickPrompt and o.shotPrompts then F.idle(20); F.shot(o.tag .. "_nickprompt") end
        r.nickPrompt = true
        local want = o.nick and 0 or 1
        if o.swapCursor then
          if cursorPos() ~= want then key = (want == 0) and "Up" or "Down" else key = "A" end
        else
          key = o.nick and "A" or "B"
        end
      elseif cmd == "give" and multiuse() == 2 then
        if not r.swapPrompt and o.shotPrompts then F.idle(20); F.shot(o.tag .. "_swapprompt") end
        r.swapPrompt = true
        local want = o.swap and 0 or 1
        if o.swapCursor or o.swap then
          if cursorPos() ~= want then key = (want == 0) and "Up" or "Down" else key = "A" end
        else
          key = "B"
        end
      elseif st == ST_WAIT_PRESS then
        key = o.dismissKey or "A"
      elseif st ~= ST_INIT and st ~= ST_DONE then
        key = nil
      elseif not inBattle() and F.cb2() ~= (S.CB2_EvolutionSceneUpdate & ~1) then
        -- The move summary opened by "learn the move? YES": B backs out without forgetting.
        r.otherScreen = true
        key = "B"
      else
        key = "A"
      end
      pending = key
    end
    if pending and i % 8 < 2 then joypad.set({ [pending] = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return r
end

local function waitBattle(tag)
  for i = 1, 1500 do
    F.idle(1)
    if inBattle() and F.battlers() >= 2 then F.idle(4); return true end
    if i % 60 == 0 and F.reportCrash(tag) then return false end
  end
  return false
end

local function startWild(species, lv)
  runScript({ 0xB6, species & 255, species >> 8, lv, 0, 0, 0, 0, 0, 0, 0, 0xB7, 0x02 })
end

local function returnToField(tag)
  for i = 1, 150 do
    F.idle(20)
    if F.ensureFree() then return true end
    if i % 4 == 0 then F.press("A", 2) end
  end
  F.shot(tag .. "_stuck")
  return false
end

-- ---- one case ----------------------------------------------------------------------------------
local CUR = ""
local function catchCase(o)
  if ONLY and not o.tag:find(ONLY, 1, true) then return end
  F.L("== " .. o.tag)
  CUR = o.tag
  clearParty()
  for _, m in ipairs(o.party) do giveMon(m[1], m[2], m[3]) end
  clearBoxes()
  if o.boxesFull then fillBoxes(o.boxFree or 0) end
  local ball = o.ball or MASTER_BALL
  addItem(ball, ball == MASTER_BALL and 1 or 40)
  F.w16(S.gLastThrownBall, ball)
  F.w16(S.gBallToDisplay, ball)
  local fb = F.sb1() + S.SaveBlock1.flags + 0x948 // 8
  F.w8(fb, F.r8(fb) | 3)
  local opt = F.sb2() + S.SaveBlock2.ratesU16
  F.w16(opt, F.r16(opt) & ~(1 << 5)) -- nickname prompt on
  setFlag(0x21, o.shared or false)
  setTextSpeed(o.text or 2)
  setFrame(o.frame or 0)

  local before = census()
  local partyPids = {}
  for s = 0, partyCount() - 1 do partyPids[s] = monAt(partyAddr(s)).pid end
  local startLv = {}
  for s = 0, partyCount() - 1 do startLv[s] = level(s) end
  F.L(string.format("  party n=%d levels %s, census %d", partyCount(), table.concat(startLv, ",", 0), before.total))

  if o.double then
    local b = { 0xB6 }; le16(b, o.wild[1]); b[#b + 1] = o.wild[2]; le16(b, 0)
    le16(b, o.double[1]); b[#b + 1] = o.double[2]; le16(b, 0)
    b[#b + 1] = 0x23; le32(b, S.BattleSetup_StartDoubleWildBattle | 1); b[#b + 1] = 0x02
    runScript(b)
  else
    startWild(o.wild[1], o.wild[2])
  end
  if not F.check(o.tag .. ": wild battle started", waitBattle(o.tag)) then return end
  -- The ball targets the left wild Pokemon while it stands, else the right (GetCatchingBattler).
  local wildPid = F.r32(S.gParties + PARTY_SIZE * S.Pokemon.size + (o.double and S.Pokemon.size or 0))
  F.L(string.format("  wild: species=%d level=%d flags=%08X map=%d.%d", monAt(S.gParties + PARTY_SIZE * S.Pokemon.size).species or -1,
    F.r8(S.gParties + PARTY_SIZE * S.Pokemon.size + S.Pokemon.level), F.battleFlags(), F.grp(), F.mapn()))

  local seen = {}
  o.onSummary = function(r)
    local rows, bands, odd = summaryRows()
    seen.rows, seen.odd = rows, odd
    seen.startLevels = {}
    for s = 0, PARTY_SIZE - 1 do seen.startLevels[s] = F.r8(S.gLevelUpStartLevels + s) end
    local cb = catchingBattler()
    local sid = F.r8(S.gBattlerSpriteIds + cb)
    seen.sprite = spriteInfo(sid)
    seen.centre = centreSprites()
    seen.leveled = F.r8(S.gLeveledUpInBattle)
    for r2 = 0, 5 do seen["row" .. r2] = rowPixels(r2) end
    F.L(string.format("  summary rows=%d odd=%d start=%s leveled=0x%02X catcher=%d sprite=%d inUse=%s inv=%s prio=%d xy=%d,%d tmpl=%08X centre=%d",
      rows, odd, table.concat(seen.startLevels, ",", 0), seen.leveled, cb, sid, tostring(seen.sprite.inUse),
      tostring(seen.sprite.invisible), seen.sprite.prio, seen.sprite.x, seen.sprite.y, seen.sprite.tmpl, #seen.centre))
    F.shot(o.tag .. "_summary")
  end
  local r = driveCatch(o)
  F.L(string.format("  drive: outcome=%s threw=%s dex=%s nickPrompt=%s named=%s swapPrompt=%s party=%s(slot %s) summary=%s evo=%s field=%s crash=%s frozen=%s",
    tostring(r.outcome), tostring(r.threw), tostring(r.dex), tostring(r.nickPrompt), tostring(r.named), tostring(r.swapPrompt),
    tostring(r.party) .. (r.switched and " switched" or ""), tostring(r.partySlot), tostring(r.summary) .. (r.otherScreen and " +moveSummary" or ""), tostring(r.evo), tostring(r.field),
    tostring(r.crash), tostring(r.frozen)))
  F.check(o.tag .. ": no crash or freeze", not r.crash and not r.frozen)
  if seen.sprite then
    local sp = seen.sprite
    -- RunLevelUpSummary writes this slot's priority. It must be free or still a Pokemon picture.
    F.check(o.tag .. ": the caught battler's sprite slot is free or still a Pokemon picture",
      not sp.inUse or sp.tmpl == S.gMultiuseSpriteTemplate,
      string.format("id=%d inUse=%s tmpl=%08X cb=%08X prio=%d xy=%d,%d", sp.id, tostring(sp.inUse), sp.tmpl, sp.cb, sp.prio, sp.x, sp.y))
  end
  F.check(o.tag .. ": back on the field", r.field and returnToField(o.tag))
  if o.check then o.check(r, seen, before, partyPids, startLv, wildPid) end
  local ok, detail = partySane()
  F.check(o.tag .. ": party decodes cleanly", ok, detail)
  local after = census()
  -- A mash may run, win or lose instead of catching; then nothing may be added.
  local caught = r.outcome == B_OUTCOME_CAUGHT
  if not o.mash then F.check(o.tag .. ": the battle ended in a catch", caught, "outcome=" .. tostring(r.outcome)) end
  F.check(o.tag .. (caught and ": one Pokemon more, none duplicated or lost" or ": no catch, party and PC unchanged"),
    after.total == before.total + (caught and 1 or 0) and after.dups == before.dups and after.badBox == 0
      and (after.pids[wildPid] ~= nil) == caught,
    string.format("before=%d after=%d dups=%d/%d bad=%d caught=%s", before.total, after.total, before.dups,
      after.dups, after.badBox, tostring(after.where[wildPid])))
  for s, pid in pairs(partyPids) do
    if after.pids[pid] == nil then F.check(o.tag .. ": party slot " .. s .. " still exists", false) end
  end
  return r, seen, after, wildPid, partyPids
end

F.run(function()
  if not F.boot(100) then F.check("boot to overworld", false); F.finish(); return end
  findOpcodes()
  F.check("catch commands found in the command table", cmdOpcode.nick and cmdOpcode.give and cmdOpcode.dex,
    string.format("nick=%s give=%s dex=%s", tostring(cmdOpcode.nick), tostring(cmdOpcode.give), tostring(cmdOpcode.dex)))

  local FULL20 = { { SPECIES.MAGIKARP, 1 }, { SPECIES.CATERPIE, 20 }, { SPECIES.WEEDLE, 20 },
                  { SPECIES.WURMPLE, 20 }, { SPECIES.ZIGZAGOON, 20 }, { SPECIES.POOCHYENA, 20 } }
  local FULL_LOW = { { SPECIES.MAGIKARP, 1 }, { SPECIES.CATERPIE, 2 }, { SPECIES.WEEDLE, 3 }, { SPECIES.WURMPLE, 4 },
                     { SPECIES.ZIGZAGOON, 5 }, { SPECIES.POOCHYENA, 6 } }
  local function rowsMatch(tag, seen, ref, rows)
    for _, r in ipairs(rows) do
      F.check(string.format("%s: summary row %d matches the same Pokemon left in the party", tag, r),
        ref and seen["row" .. r] == ref["row" .. r])
    end
  end
  local function expectRows(n)
    return function(r, seen)
      F.check(CUR .. ": summary shows " .. n .. " rows", r.summary and seen.rows == n and seen.odd == 0,
        string.format("summary=%s rows=%s odd=%s", tostring(r.summary), tostring(seen.rows), tostring(seen.odd)))
    end
  end
  local function spriteOk(tag, seen, wantCentre)
    if wantCentre then
      local sp = seen.sprite
      F.check(tag .. ": caught Pokemon's sprite is live at the centre and under the panel",
        sp and sp.inUse and not sp.invisible and sp.x == 120 and sp.y == 80 and sp.prio >= 1
          and sp.tmpl == S.gMultiuseSpriteTemplate and #seen.centre == 1,
        sp and string.format("id=%d inUse=%s inv=%s xy=%d,%d prio=%d tmpl=%08X centre=%d", sp.id, tostring(sp.inUse),
          tostring(sp.invisible), sp.x, sp.y, sp.prio, sp.tmpl, #seen.centre) or "no summary")
    end
  end

  -- 1. Party of one, new species, no nickname: the dex page sprite stays on the battle screen.
  catchCase({ tag = "solo_newdex_nonick", party = { { SPECIES.MAGIKARP, 1 } }, wild = { SPECIES.PIDGEY, 10 },
    nick = false, check = function(r, seen) expectRows(1)(r, seen); spriteOk("solo_newdex_nonick", seen, true) end })
  -- 2. Same species again (owned), nickname yes: naming screen then the rebuilt screen.
  catchCase({ tag = "solo_owned_nick", party = { { SPECIES.MAGIKARP, 1 } }, wild = { SPECIES.PIDGEY, 10 },
    nick = true, text = 3, frame = 7, check = function(r, seen) expectRows(1)(r, seen); spriteOk("solo_owned_nick", seen, true) end })
  -- 3. New species with nickname, cursor-driven answers.
  catchCase({ shotPrompts = true, tag = "solo_newdex_nick", party = { { SPECIES.MAGIKARP, 1 } }, wild = { SPECIES.RATTATA, 10 },
    nick = true, swapCursor = true, frame = 19,
    check = function(r, seen) expectRows(1)(r, seen); spriteOk("solo_newdex_nick", seen, true) end })
  -- 4. Full party, shared EXP, swap No: the control rows for the swaps below.
  local ref
  local _, refSeen = catchCase({ tag = "full_shared_swap_no", shared = true, wild = { SPECIES.SENTRET, 12 },
    nick = false, party = FULL_LOW, check = expectRows(6) })
  ref = refSeen
  -- 5. Same, swap the last slot (levelled): its row keeps its own name and levels.
  catchCase({ tag = "full_shared_swap_last", shared = true, wild = { SPECIES.SENTRET, 12 }, nick = false, swap = 5,
    party = FULL_LOW, check = function(r, seen)
      expectRows(6)(r, seen); rowsMatch("full_shared_swap_last", seen, ref, { 0, 1, 2, 3, 4, 5 })
      F.check("boxed Poochyena is in the PC, Sentret in slot 5", monAt(partyAddr(5)).species == SPECIES.SENTRET)
    end })
  -- 6. Same, swap the lead, nickname yes (two rebuilt screens).
  catchCase({ shotPrompts = true, tag = "full_shared_swap_lead", shared = true, wild = { SPECIES.SENTRET, 12 }, nick = true, swap = 0,
    party = FULL_LOW, text = 3, check = function(r, seen)
      expectRows(6)(r, seen); rowsMatch("full_shared_swap_lead", seen, ref, { 0, 1, 2, 3, 4, 5 })
    end })
  -- 7. Same, swap a middle member.
  catchCase({ tag = "full_shared_swap_mid", shared = true, wild = { SPECIES.SENTRET, 12 }, nick = false, swap = 2,
    party = FULL_LOW, frame = 12, check = function(r, seen)
      expectRows(6)(r, seen); rowsMatch("full_shared_swap_mid", seen, ref, { 0, 1, 2, 3, 4, 5 })
    end })
  -- 8. Full party, only the lead earns EXP, swap a non-levelled member: one row, no caught row.
  catchCase({ shotPrompts = true, tag = "full_swap_nonlevelled", wild = { SPECIES.PIDGEY, 12 }, nick = true, swap = 3,
    party = FULL20, check = expectRows(1) })
  -- 9. Full party, swap the non-levelled last slot.
  catchCase({ tag = "full_swap_lastslot", wild = { SPECIES.PIDGEY, 12 }, nick = false, swap = 5,
    party = FULL20, check = expectRows(1) })
  -- 10. Full party, swap No: the catch goes to the PC.
  catchCase({ tag = "full_swap_no", wild = { SPECIES.PIDGEY, 12 }, nick = false, party = FULL20, check = expectRows(1) })
  -- 11. Full party and a PC with one free slot: swap Yes fills the PC's last slot.
  catchCase({ tag = "pc_one_free_swap", wild = { SPECIES.PIDGEY, 12 }, nick = false, swap = 4, party = FULL20,
    boxesFull = true, boxFree = 1, check = expectRows(1) })
  -- 12. Same, swap No: the catch takes the last PC slot.
  catchCase({ tag = "pc_one_free_noswap", wild = { SPECIES.PIDGEY, 12 }, nick = true, party = FULL20,
    boxesFull = true, boxFree = 1, check = expectRows(1) })
  -- 13. Evolution pending: Magikarp 19 -> 20 evolves after the summary; swap a non-levelled member.
  local EVO = { { SPECIES.MAGIKARP, 19 }, { SPECIES.CATERPIE, 20 }, { SPECIES.WEEDLE, 20 },
                { SPECIES.WURMPLE, 20 }, { SPECIES.ZIGZAGOON, 20 }, { SPECIES.POOCHYENA, 20 } }
  catchCase({ tag = "evo_after_swap", wild = { SPECIES.PIDGEY, 60 }, nick = true, swap = 4, party = EVO,
    check = function(r, seen)
      expectRows(1)(r, seen)
      F.check("evo_after_swap: Magikarp evolved after the summary", r.evo and monAt(partyAddr(0)).species == SPECIES.GYARADOS,
        "evo=" .. tostring(r.evo) .. " species=" .. tostring(monAt(partyAddr(0)).species))
    end })
  -- 14. Box the Magikarp that was about to evolve: the level-60 Pidgey in its slot must not evolve.
  catchCase({ tag = "evo_mon_boxed", wild = { SPECIES.PIDGEY, 60 }, nick = false, swap = 0, party = EVO,
    check = function(r, seen)
      expectRows(1)(r, seen)
      F.check("evo_mon_boxed: no evolution, Pidgey stays Pidgey", not r.evo and monAt(partyAddr(0)).species == SPECIES.PIDGEY,
        "evo=" .. tostring(r.evo) .. " species=" .. tostring(monAt(partyAddr(0)).species))
    end })
  -- 15. Evolution with a party below six and a nickname.
  catchCase({ tag = "evo_solo_nick", wild = { SPECIES.SPEAROW, 60 }, nick = true, party = { { SPECIES.MAGIKARP, 19 } },
    check = function(r, seen)
      expectRows(1)(r, seen)
      F.check("evo_solo_nick: evolved", r.evo and monAt(partyAddr(0)).species == SPECIES.GYARADOS)
    end })
  -- 16. A four-move Magikarp is offered Tackle during the catch EXP: YES opens the move summary,
  -- B backs out, then the stop-learning box; the summary follows.
  catchCase({ tag = "learn_prompt", wild = { SPECIES.PIDGEY, 50 }, nick = true,
    party = { { SPECIES.MAGIKARP, 14, { MOVE.SPLASH, MOVE.CELEBRATE, MOVE.PROTECT, MOVE.FLAMETHROWER } },
              { SPECIES.CATERPIE, 20 } }, check = expectRows(1) })
  -- 17. Wild double: knock out the left, catch the right; new species, nickname.
  catchCase({ tag = "double_catch_right", wild = { SPECIES.HOOTHOOT, 8 }, double = { SPECIES.NIDORAN_F, 8 }, nick = true,
    party = { { SPECIES.ZIGZAGOON, 5, { MOVE.FLAMETHROWER } } }, check = expectRows(1) })
  -- 18. Wild double with a full party, swap the lead.
  catchCase({ shotPrompts = true, tag = "double_full_swap", wild = { SPECIES.HOOTHOOT, 8 }, double = { SPECIES.SPEAROW, 8 }, nick = false,
    swap = 0, party = { { SPECIES.ZIGZAGOON, 5, { MOVE.FLAMETHROWER } }, { SPECIES.CATERPIE, 20 }, { SPECIES.WEEDLE, 20 },
              { SPECIES.WURMPLE, 20 }, { SPECIES.SENTRET, 20 }, { SPECIES.POOCHYENA, 20 } }, check = expectRows(1) })
  -- 19. Switch Magikarp out for Wurmple, catch: both participated. Swap No is the control.
  local SW = { { SPECIES.MAGIKARP, 1 }, { SPECIES.CATERPIE, 20 }, { SPECIES.WEEDLE, 20 },
               { SPECIES.WURMPLE, 2 }, { SPECIES.ZIGZAGOON, 20 }, { SPECIES.POOCHYENA, 20 } }
  local _, swRef = catchCase({ tag = "switched_swap_no", wild = { SPECIES.PIDGEY, 4 }, nick = false, switchTo = 3,
    party = SW, check = expectRows(2) })
  -- 20. Same, box the Wurmple now first in battle order (party menu slot 0, party slot 3).
  catchCase({ tag = "switched_box_active", wild = { SPECIES.PIDGEY, 4 }, nick = false, switchTo = 3, swap = 0,
    party = SW, check = function(r, seen)
      expectRows(2)(r, seen); rowsMatch("switched_box_active", seen, swRef, { 0, 1 })
      local sp = {}
      for k = 0, 5 do sp[#sp + 1] = monAt(partyAddr(k)).species end
      F.check("switched_box_active: Wurmple boxed, Pidgey in party slot 3, Magikarp still lead",
        sp[1] == SPECIES.MAGIKARP and sp[4] == SPECIES.PIDGEY, table.concat(sp, ","))
    end })
  -- 21. Same, box Magikarp, now in battle-order slot 3.
  catchCase({ tag = "switched_box_benched", wild = { SPECIES.PIDGEY, 4 }, nick = true, switchTo = 3, swap = 3,
    party = SW, check = function(r, seen)
      expectRows(2)(r, seen); rowsMatch("switched_box_benched", seen, swRef, { 0, 1 })
      local sp = {}
      for k = 0, 5 do sp[#sp + 1] = monAt(partyAddr(k)).species end
      F.check("switched_box_benched: Magikarp boxed, Pidgey in party slot 0, Wurmple in slot 3",
        sp[1] == SPECIES.PIDGEY and sp[4] == SPECIES.WURMPLE, table.concat(sp, ","))
    end })
  -- 22+. Other balls (their open and capture animations allocate sprites differently) on owned
  -- species, no Pokedex page and no rebuilt screen: the caught battler's sprite slot is stale here.
  local balls = { 1, 2, 3, 5, 6, 7, 8, 10, 11, 12, 13, 14, 15, 17, 18, 19, 20, 21, 22, 24, 26, 27 }
  for k, b in ipairs(balls) do
    catchCase({ tag = "ball" .. b, ball = b, wild = { SPECIES.PIDGEY, 2 }, nick = (k % 3 == 0), double = (k % 4 == 3) and { SPECIES.PIDGEY, 2 } or nil,
      party = (k % 2 == 0) and FULL20 or { { SPECIES.ZIGZAGOON, 1, { MOVE.FLAMETHROWER } } }, swap = (k % 6 == 1) and 2 or nil,
      check = function(r, seen) F.check(CUR .. ": summary shown", r.summary) end })
  end
  -- Seeded mashes through every transition, full party and shared EXP, outcomes free.
  for k = 1, 6 do
    catchCase({ tag = "mash" .. k, shared = (k % 2 == 0), 
      wild = { ({ SPECIES.PIDGEY, SPECIES.SPEAROW, SPECIES.RATTATA })[k % 3 + 1], 14 }, nick = true, mash = SEED + k * 977,
      text = k % 4, frame = (k * 5) % 20, party = (k <= 3) and FULL_LOW or { { SPECIES.MAGIKARP, 1 }, { SPECIES.CATERPIE, 2 } } })
  end
  F.L("frames used: " .. tostring(emu.framecount()))
  F.finish()
end)

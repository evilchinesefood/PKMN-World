-- The Mewtwo encounter on Cerulean Cave B1F, played through each way it can end: caught with a
-- Master Ball into the party, caught with a full party (Mewtwo goes to a box), knocked out, run
-- from, with the party and every box full (no ball can be thrown, the battle is won instead), and
-- lost. Each case checks the outcome, that no Pokemon is lost, doubled or corrupted, the balls
-- spent, that FLAG_SYS_CTRL_OBJ_DELETE is cleared, FLAG_HIDE_MEWTWO and FLAG_FOUGHT_MEWTWO, that the
-- player can walk, and that after leaving the floor and coming back Mewtwo is back only when it
-- was never fought (run or lost), as in FireRed's CeruleanCave_B1F script.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "MewtwoEncounterOutcomes")

local TRACE = tonumber(os.getenv("PW_MT_TRACE") or "")
local SEED = tonumber(os.getenv("PW_MT_SEED") or "") or 1150
local PARTY_SIZE, BOX_SLOTS = 6, 14 * 30
local MAX_SPECIES_BITS = 0x7FF
local POCKET_BALLS = 1
local FLAG_JOHTO_BASE = 0x6000
local FLAG_VICTORY_CATCH = 0x4006
local ST_WAIT_PRESS = 3
local HUB = 100
local G, B1, F1 = 35, 74, 72
local REGION_KANTO = 1
local FLAG_KANTO_BASE = 0xA40
local FLAG_HIDE_MEWTWO = 0xA40 + 0x81
local FLAG_FOUGHT_MEWTWO = 0xA40 + 0x2BC
local FLAG_SYS_CTRL_OBJ_DELETE = 0x948 + 0x61
local ITEM_MASTER_BALL = 4
local SP = { MEWTWO = 150, TYRANITAR = 248, MAGIKARP = 129 }
local MV = { CRUNCH = 242, SPLASH = 150 }
local OUT = { WON = 1, LOST = 2, DREW = 3, RAN = 4, CAUGHT = 7 }
local rng = SEED
local function rnd(n) rng = (rng * 1103515245 + 12345) & 0x7FFFFFFF; return (rng >> 8) % n end

-- ---- Pokemon decoding (same layout CatchSummaryStress.lua decodes) -----------------------------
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
local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function scriptStatus() return F.r8(S.sGlobalScriptContextStatus) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
end
local function giveMon(species, lv, moves, heldItem)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, lv)
  if moves then
    -- createmon reads a flag word, then one halfword per flagged field: bit 0 the held item, bits 17 to 20 the moves.
    le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20) | (heldItem and 1 or 0))
    if heldItem then le16(b, heldItem) end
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
local function clearBoxes()
  for s = 0, BOX_SLOTS - 1 do
    local a = boxAddr(s)
    for off = 0, S.BoxPokemon.size - 4, 4 do F.w32(a + off, 0) end
  end
end
local function fillBoxes(free)
  local src = partyAddr(0)
  for s = 0, BOX_SLOTS - 1 - (free or 0) do
    local a = boxAddr(s)
    for off = 0, S.BoxPokemon.size - 4, 4 do F.w32(a + off, F.r32(src + off)) end
  end
end
local function flagAddr(id)
  if id >= 0x6000 then return F.sb3() + S.SaveBlock3.johtoFlags + ((id - FLAG_JOHTO_BASE) // 8) end
  if id >= 0x4000 then return S.sSpecialFlags + ((id - 0x4000) // 8) end
  return F.sb1() + S.SaveBlock1.flags + (id // 8)
end
local function flagGet(id) return (F.r8(flagAddr(id)) & (1 << (id % 8))) ~= 0 end
local function flagSet(id, on)
  local a, m = flagAddr(id), 1 << (id % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function varSet(id, v) F.w16(F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2, v) end
local function encKey() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function ballSlots()
  return F.r32(S.gBagPockets + POCKET_BALLS * S.BagPocket.stride), F.pocketCap(POCKET_BALLS)
end
local function clearBalls()
  local ptr, cap = ballSlots()
  for slot = 0, cap - 1 do F.w16(ptr + slot * 4, 0); F.w16(ptr + slot * 4 + 2, encKey()) end
end
local function ballCount()
  local ptr, cap = ballSlots()
  local n = 0
  for slot = 0, cap - 1 do
    if F.r16(ptr + slot * 4) ~= 0 then n = n + (F.r16(ptr + slot * 4 + 2) ~ encKey()) end
  end
  return n
end
local function options() return F.sb2() + S.SaveBlock2.optionsU16 end
local function setTextSpeed(v) F.w16(options(), (F.r16(options()) & ~7) | v) end
local function setNicknames(on)
  local r = F.sb2() + S.SaveBlock2.ratesU16
  F.w16(r, on and (F.r16(r) & ~(1 << 5)) or (F.r16(r) | (1 << 5)))
end
local function surfing() return (F.r8(S.gPlayerAvatar) & PLAYER_AVATAR_FLAG_SURFING) ~= 0 end
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and scriptStatus() ~= 0
end
local function waitControl(frames)
  for _ = 1, frames or 1200 do
    if hasControl() then F.idle(8); if hasControl() then return true end end
    F.idle(1)
  end
  return false
end
local function decode(addr, max)
  local t = {}
  for i = 0, (max or 300) - 1 do
    local b = F.r8(addr + i)
    if b == 255 then break end
    if b >= 161 and b <= 170 then t[#t + 1] = string.char(48 + b - 161)
    elseif b >= 187 and b <= 212 then t[#t + 1] = string.char(65 + b - 187)
    elseif b >= 213 and b <= 238 then t[#t + 1] = string.char(97 + b - 213)
    elseif b == 0 or b == 254 or b == 250 or b == 251 then t[#t + 1] = " "
    elseif b == 0xAB then t[#t + 1] = "!" elseif b == 0xAC then t[#t + 1] = "?"
    elseif b == 0x1B then t[#t + 1] = "e" end
  end
  return table.concat(t)
end
local function battleText() return decode(S.gDisplayedStringBattle, 400) end
local function ctl(b) return F.r32(S.gBattlerControllerFuncs + 4 * (b or 0)) & ~1 end
local function actionReady()
  local fn = ctl(0)
  for _, p in ipairs(S.ActionInputFunctions) do if fn == (p & ~1) then return true end end
  return false
end
local function moveMenu() return ctl(0) == (S.HandleInputChooseMove & ~1) end
local function yesNoUp() return ctl(0) == (S.PlayerHandleYesNoInput & ~1) end
local function inBag() local c = F.cb2(); return c == (S.CB2_Bag & ~1) or c == (S.CB2_BagMenuRun & ~1) end
local function foe() return S.gBattleMons + S.BattlePokemon.size end
local function foeHp() return F.r16(foe() + S.BattlePokemon.hp) end
local function foeStatus() return F.r32(foe() + S.BattlePokemon.status1) end
local function leadHp() return F.r16(S.gBattleMons + S.BattlePokemon.hp) end
local function vblank() return F.r32(S.gMain + 0x20) end

local cmdOpcode = {}
local function findOpcodes()
  for op = 0, 255 do
    local fn = F.r32(S.gBattleScriptingCommandsTable + op * 4) & ~1
    if fn == (S.Cmd_trygivecaughtmonnick & ~1) then cmdOpcode.nick = op end
    if fn == (S.Cmd_givecaughtmon & ~1) then cmdOpcode.give = op end
  end
end
local function curCmd()
  local instr = F.r32(S.gBattlescriptCurrInstr)
  if instr < 0x08000000 or instr >= 0x0A000000 then return nil end
  local op = F.r8(instr)
  if op == cmdOpcode.nick then return "nick" end
  if op == cmdOpcode.give then return "give" end
  return nil
end

-- One key toward an action-menu entry (0 Fight, 1 Bag, 2 Pokemon, 3 Run), then A on it.
local function actionKey(want)
  local cur = F.r8(S.gActionSelectionCursor)
  if cur == want then return "A" end
  if ((cur ~ want) & 1) ~= 0 then return (want & 1) ~= 0 and "Right" or "Left" end
  return (want & 2) ~= 0 and "Down" or "Up"
end
local function moveKey(want)
  local cur = F.r8(S.gMoveSelectionCursor)
  if cur == want then return "A" end
  if ((cur ~ want) & 1) ~= 0 then return (want & 1) ~= 0 and "Right" or "Left" end
  return (want & 2) ~= 0 and "Down" or "Up"
end

-- Drive from the Lapras's first message to the field. `o`:
--   move(r)        -> move slot to use this turn, or "run", or "bag"
--   offer          -> "yes" | "no" (cursor) | "b" | "mash"
--   bag            -> list of keys pressed in the Ball pocket (default A, A), then B until it closes
--   nick, swap     -> answers to the nickname and send-to-box prompts (swap = party slot or nil)
--   pageKey        -> key that pages battle text (default B)
--   mash           -> seed: random keys everywhere after the offer first shows
local MASH = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right", "A", "B", "A" }
local function drive(o)
  local r = { texts = {}, offerSeen = false, offers = 0, bagVisits = 0, nickPrompt = false, swapPrompt = false,
              named = false, evo = false, crash = false, frozen = false, field = false, turns = 0,
              selfLost = 0, foeDealt = 0 }
  local lastLead
  local lastVb, stall, pending, lastText = vblank(), 0, nil, ""
  local bagKeys, partyKey, wasBag, wasAction = nil, nil, false, false
  local mashing, bagNext = false, 0
  for i = 1, o.maxFrames or 40000 do
    if i % 30 == 0 then
      if F.reportCrash(o.tag) then r.crash = true; break end
      local vb = vblank()
      if vb == lastVb then stall = stall + 1 else stall = 0 end
      lastVb = vb
      if stall > 6 then r.frozen = true; break end
    end
    local battle = inBattle()
    if battle then
      r.sawBattle = true
      -- HP the lead loses once the Lapras is down is what its own move or item cost it; before that it is
      -- the Lapras's doing (an Ice Shard goes first).
      local hp, fmax = leadHp(), F.r16(foe() + S.BattlePokemon.maxHP)
      if fmax > 0 and fmax < 1000 then r.foeMax = fmax end
      if lastLead and hp < lastLead and F.outcome() == 0 then      -- the battle's memory is cleared once it is over
        if foeHp() == 0 then r.selfLost = r.selfLost + (lastLead - hp) else r.foeDealt = r.foeDealt + (lastLead - hp) end
      end
      if F.battlers() >= 2 then lastLead = hp end
      if F.outcome() ~= 0 then r.outcome = F.outcome() end
      local t = battleText()
      if t ~= lastText then
        lastText = t
        r.texts[#r.texts + 1] = t
        if t:find("is beaten", 1, true) then r.offerSeen = true end
      end
      r.flagInBattle = r.flagInBattle or flagGet(FLAG_VICTORY_CATCH)
    end
    if r.sawBattle and hasControl() then r.field = true; break end
    if F.cb2() == (S.CB2_EvolutionSceneUpdate & ~1) then r.evo = true end
    if F.cb2() == (S.CB2_NamingScreen & ~1) then r.named = true end
    local bag = inBag()
    if bag and not wasBag then
      r.bagVisits = r.bagVisits + 1
      bagKeys = {}
      for _, k in ipairs(o.bag or { "A", "A" }) do bagKeys[#bagKeys + 1] = k end
      r.bagPocketAtOpen = F.r8(S.gBagPosition + 5)
      bagNext = i + 90
      if o.onBag then F.idle(50); o.onBag(r) end
    end
    wasBag = bag
    if TRACE and i % TRACE == 0 then
      F.L(string.format("  t%d cb2=%08X ctl=%08X act=%d mv=%d ar=%s mm=%s key=%s cmd=%s hp=%d/%d text=%s", i, F.cb2(), ctl(0),
        F.r8(S.gActionSelectionCursor), F.r8(S.gMoveSelectionCursor), tostring(actionReady()), tostring(moveMenu()), tostring(pending), tostring(curCmd()),
        leadHp(), foeHp(), lastText:sub(1, 60)))
    end
    if i % 10 == 0 then
      local key
      local cmd = battle and curCmd() or nil
      if mashing then
        key = MASH[rnd(#MASH) + 1]
      elseif not r.sawBattle then
        key = "A"                                   -- the Lapras's own messages
      elseif bag then
        r.bagPocket = F.r8(S.gBagPosition + 5)
        if i >= bagNext then
          if #bagKeys == 0 and o.shotBag and not r.bagShot then r.bagShot = true; F.shot(o.tag .. "_bag") end
          key = table.remove(bagKeys, 1) or "B"; bagNext = i + 40
        end
      elseif F.cb2() == (S.CB2_NamingScreen & ~1) then
        o._name = (o._name or 0) + 1
        key = ({ "A", "A", "Start", "A" })[((o._name - 1) % 4) + 1]
      elseif F.cb2() == (S.CB2_UpdatePartyMenu & ~1) then
        if r.swapPrompt and o.swap then
          F.idle(30)
          for _ = 1, 16 do
            if F.rs8(S.gPartyMenu + 9) == o.swap then break end
            F.press("Down", 2); F.idle(14)
          end
          F.press("A", 2); F.idle(50); F.press("A", 2); F.idle(40)
          key = nil
        else
          partyKey = partyKey or F.forcedSwitchKeys()
          key = partyKey()
        end
      elseif not battle then
        key = o.screenKey or "A"                     -- evolution scene, Pokedex page
      elseif lastText:find("is beaten", 1, true) then  -- the offer's Yes/No (yesnobox, cursor in gBattleCommunication[1])
        if not r.offerShot then r.offerShot = true; F.idle(100); F.shot(o.tag .. "_offer"); r.offers = r.offers + 1 end
        if o.onOffer then o.onOffer(r) end
        if o.offer == "mash" then mashing = true; key = MASH[rnd(#MASH) + 1]
        elseif o.offer == "yes" then key = "A"
        elseif o.offer == "b" then key = "B"
        else key = (F.r8(S.gBattleCommunication + 1) == 1) and "A" or "Down" end
      elseif yesNoUp() then
        key = "A"                                    -- "Use next Pokemon?"
      elseif actionReady() then
        if not wasAction then r.turns = r.turns + 1; r.want = o.move(r) end
        local want = r.want
        if want == "run" then key = actionKey(3)
        elseif want == "bag" then key = actionKey(1)
        else key = actionKey(0) end
      elseif moveMenu() then
        key = type(r.want) == "number" and moveKey(r.want) or "B"
      elseif cmd == "nick" and F.r8(S.gBattleCommunication) == 1 then
        if not r.nickPrompt then F.idle(20); F.shot(o.tag .. "_nick") end
        r.nickPrompt = true
        key = o.nick and "A" or "B"
      elseif cmd == "give" and F.r8(S.gBattleCommunication) == 2 then
        if not r.swapPrompt then F.idle(20); F.shot(o.tag .. "_swap") end
        r.swapPrompt = true
        local want = o.swap and 0 or 1
        key = (F.r8(S.gBattleCommunication + 1) ~= want) and ((want == 0) and "Up" or "Down") or "A"
      elseif F.r8(S.sLevelUpSummaryState) == ST_WAIT_PRESS then
        key = "A"
      else
        key = o.pageKey or "B"
      end
      wasAction = battle and actionReady()
      pending = key
    end
    if pending and i % 10 < 2 then joypad.set({ [pending] = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return r
end

-- ---- Mewtwo flow ---------------------------------------------------------------------------------
local function setKanto()
  F.w32(S.gCurrentRegion, REGION_KANTO)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_KANTO)
  for i = 0, 7 do flagSet(FLAG_KANTO_BASE + 0x0B + i, true) end
end
local function where()
  local x, y = F.pos()
  return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y)
end
local function at(g, m, x, y)
  local px, py = F.pos()
  return F.grp() == g and F.mapn() == m and px == x and py == y
end
local function fieldReady()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and scriptStatus() == 2
end
local function warpXY(g, m, x, y)
  local b = { 0x39, g, m, 0xFF }; le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for i = 1, 900 do
    F.idle(2)
    if at(g, m, x, y) and fieldReady() then F.idle(60); return true end
  end
  return false
end
local function mewtwoShown()
  for _, o in ipairs(F.objdump()) do
    if o.x == 7 and o.y == 12 then return true end
  end
  return false
end
local function census()
  local c = { total = 0, dups = 0, pids = {}, bad = 0, mewtwo = 0, party = 0, box = 0 }
  local function add(a, inParty)
    local m = monAt(a)
    if m.present then
      c.total = c.total + 1
      if c.pids[m.pid] then c.dups = c.dups + 1 end
      c.pids[m.pid] = true
      if m.species == SP.MEWTWO then
        c.mewtwo = c.mewtwo + 1
        if inParty then c.party = c.party + 1 else c.box = c.box + 1 end
      end
      if not m.checksumOk or m.bad then c.bad = c.bad + 1 end
    end
  end
  for s = 0, PARTY_SIZE - 1 do add(partyAddr(s), true) end
  for s = 0, BOX_SLOTS - 1 do add(boxAddr(s), false) end
  return c
end

local function toMewtwo(tag)
  flagSet(FLAG_FOUGHT_MEWTWO, false)
  if not warpXY(G, F1, 2, 7) then F.L("  " .. tag .. ": 1F landing differs") end
  local ok = warpXY(G, B1, 7, 13)
  F.face("Up")
  return ok
end

-- o: tag, party = { {species, level, moves} }, balls, boxesFull, move(r), want, expect fields
local function visit(o)
  F.L("== " .. o.tag)
  clearParty()
  for _, m in ipairs(o.party) do giveMon(m[1], m[2], m[3]) end
  clearBoxes()
  if o.boxesFull then fillBoxes(0) end
  clearBalls()
  for _, b in ipairs(o.balls or {}) do addItem(b[1], b[2]) end
  F.w8(S.gBagPosition + 5, POCKET_BALLS)
  setNicknames(true)
  setTextSpeed(2)
  if not F.check(o.tag .. ": in front of Mewtwo", toMewtwo(o.tag), where()) then return end
  F.check(o.tag .. ": Mewtwo stands there", mewtwoShown() and not flagGet(FLAG_HIDE_MEWTWO))
  local before, balls0 = census(), ballCount()
  F.press("A", 2)
  local r = drive(o)
  F.L(string.format("  drive: outcome=%s turns=%d bag=%d nick=%s swap=%s field=%s crash=%s frozen=%s",
    tostring(r.outcome), r.turns, r.bagVisits, tostring(r.nickPrompt), tostring(r.swapPrompt), tostring(r.field),
    tostring(r.crash), tostring(r.frozen)))
  F.L("  texts: " .. table.concat(r.texts, " | "))
  F.check(o.tag .. ": no crash or freeze", not r.crash and not r.frozen)
  if not F.check(o.tag .. ": control returns on the field", r.field and waitControl(900)) then
    F.shot(o.tag .. "_stuck"); return r
  end
  -- The flew-away message and the object removal run after the battle hands back the field.
  for _ = 1, 60 do
    if fieldReady() then break end
    F.press("A", 2); F.idle(20)
  end
  F.idle(60)
  F.shot(o.tag .. "_after")
  F.check(o.tag .. ": outcome " .. o.want, r.outcome == OUT[o.want], "outcome=" .. tostring(r.outcome))
  local ok, detail = partySane()
  F.check(o.tag .. ": party decodes cleanly", ok, detail)
  local after = census()
  local caught = r.outcome == OUT.CAUGHT
  F.check(o.tag .. ": Mewtwo count +" .. (caught and 1 or 0) .. ", nothing duplicated or bad",
    after.mewtwo == before.mewtwo + (caught and 1 or 0) and after.dups == before.dups and after.bad == 0
      and after.total == before.total + (caught and 1 or 0),
    string.format("total %d->%d mewtwo %d->%d (party %d box %d) dups=%d bad=%d", before.total, after.total,
      before.mewtwo, after.mewtwo, after.party, after.box, after.dups, after.bad))
  if o.wantWhere == "box" then F.check(o.tag .. ": Mewtwo went to a box", after.box == 1 and after.party == 0) end
  if o.wantWhere == "party" then F.check(o.tag .. ": Mewtwo joined the party", after.party == 1) end
  F.check(o.tag .. ": balls spent " .. (o.spend or 0), balls0 - ballCount() == (o.spend or 0),
    string.format("%d -> %d", balls0, ballCount()))
  F.check(o.tag .. ": object delete flag cleared", not flagGet(FLAG_SYS_CTRL_OBJ_DELETE))
  if o.want == "LOST" then
    F.L("  after the loss: " .. where())
    F.check(o.tag .. ": not fought after a loss", not flagGet(FLAG_FOUGHT_MEWTWO))
  else
    local gone = o.want ~= "RAN_STAYS"
    F.check(o.tag .. ": Mewtwo has left", not mewtwoShown() and flagGet(FLAG_HIDE_MEWTWO),
      string.format("shown=%s hide=%s", tostring(mewtwoShown()), tostring(flagGet(FLAG_HIDE_MEWTWO))))
    F.check(o.tag .. ": fought flag " .. (o.fought and "set" or "clear"), flagGet(FLAG_FOUGHT_MEWTWO) == o.fought)
    local moved = F.step("Down") and F.step("Up")
    F.check(o.tag .. ": the player can walk", moved, where())
  end
  -- Leave the floor and come back: Mewtwo returns only if it was never fought (run or lost).
  local fought = o.fought == true
  warpXY(G, F1, 2, 7)
  F.check(o.tag .. ": back on B1F", warpXY(G, B1, 7, 13), where())
  F.check(o.tag .. ": Mewtwo " .. (fought and "stays gone" or "is back"), mewtwoShown() == not fought,
    string.format("shown=%s fought=%s", tostring(mewtwoShown()), tostring(fought)))
  if o.check then o.check(r, after) end
  return r
end

local DARK = { SP.TYRANITAR, 100, { MV.CRUNCH } }
local KARP = { SP.MAGIKARP, 5, { MV.SPLASH } }
F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  setKanto()
  findOpcodes()
  varSet(0x4021, 0)
  visit({ tag = "catch", party = { DARK }, balls = { { ITEM_MASTER_BALL, 1 } }, move = function() return "bag" end,
    want = "CAUGHT", wantWhere = "party", spend = 1, fought = true })
  visit({ tag = "ko", party = { DARK }, move = function() return 0 end, want = "WON", fought = true })
  visit({ tag = "run", party = { DARK }, move = function() return "run" end, want = "RAN", fought = false })
  visit({ tag = "fullparty", party = { DARK, KARP, KARP, KARP, KARP, KARP }, balls = { { ITEM_MASTER_BALL, 1 } },
    move = function() return "bag" end, want = "CAUGHT", wantWhere = "box", spend = 1, fought = true })
  visit({ tag = "allfull", party = { DARK, KARP, KARP, KARP, KARP, KARP }, boxesFull = true, shotBag = true,
    balls = { { ITEM_MASTER_BALL, 1 } }, move = function(r) return r.turns == 1 and "bag" or 0 end,
    want = "WON", spend = 0, fought = true })
  visit({ tag = "lost", party = { KARP }, move = function() return 0 end, want = "LOST" })
  F.L("  frames " .. emu.framecount())
  F.finish()
end)

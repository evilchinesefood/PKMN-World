-- Kurt's seven BALLS thrown for real (PRs #991, #996, #1004).
--
-- Setup builds the party, the Ball pocket, the badges and the CATCH RATE option, and starts each wild
-- battle from an EWRAM script (setwildbattle + dowildbattle). The wild Pokemon's moves are replaced
-- with Splash so a long row of throws is safe. Every throw is real input: BAG on the action menu,
-- Left or Right to the Ball pocket, the Ball, USE. The suite never writes the odds or the RNG.
--
-- Each throw is read back from the animation the battle engine asked for (ballThrowCaseId: 0 to 3
-- shakes and a break-out, or a catch), so a case yields the number of shake checks passed and
-- failed. The suite works the expected capture odds out on its own from the species facts written
-- in its table (catch rate, weight class, the Ball's own multiplier, whether a type matches), then
-- the shake odds as the engine rounds them, and compares:
--   * odds of 201 or more pass every shake check but one in 65,536: every throw must catch;
--   * otherwise the share of shake checks passed must sit within 3.5 standard deviations of the
--     expected share, and the case must not catch on every throw.
-- The table is chosen so a missing affinity, an affinity given to the wrong type, an affinity
-- stacked on the Ball's own effect, a lost own effect and the old Heavy Ball wrap each land far
-- outside those bounds.
--
-- Cases: each Ball against a matching and a non-matching type; second-type matches; a target with
-- neither type; catch rate 3 and 255; level 1 and level 100; the Heavy Ball on light, heavy and
-- very heavy targets with and without an affinity; own effect plus affinity (Moon Stone users, fast
-- Electric types, a higher-level lead); every CATCH RATE option; critical captures with a full
-- Pokedex and the Catching Charm. After every catch the new Pokemon's stored Ball must be the one
-- thrown (a Friend Ball catch also starts at 150 friendship), the Ball count must drop by one per
-- throw, and the party and PC must decode cleanly. At the end the suite saves from the Start
-- menu, soft resets, continues, and reads every stored Ball again; a summary screenshot is taken
-- before and after.
--
-- The whole table is about 850,000 frames, so it is played in five parts that each fit the runner's
-- default frame budget and each end with the save and Continue. This file plays sections 1 and 4
-- (a matching type; the Heavy Ball by weight). KurtBallThrowsPlain.lua (2 and 7: no matching type;
-- critical captures), KurtBallThrowsOwn.lua (3: own effect with an affinity), KurtBallThrowsFloor.lua
-- (5: catch rate 3) and KurtBallThrowsOption.lua (6: the CATCH RATE option) set PW_KB_PART and load
-- this file. PW_KB_FULL=1 plays every section in one run and needs --env PW_MAX_FRAMES=1500000.
--
-- PW_KB_ONLY=<text> runs the cases whose tag contains <text>, whatever the part. PW_KB_SCALE=<n>
-- multiplies the number of throws. PW_KB_TRACE=<n> logs the driver state every n frames.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "KurtBallThrows")

local ONLY = os.getenv("PW_KB_ONLY")
local SCALE = tonumber(os.getenv("PW_KB_SCALE") or "") or 1
local FULL = os.getenv("PW_KB_FULL") == "1"
local PART = rawget(_G, "PW_KB_PART") or "affinity"
local TRACE = tonumber(os.getenv("PW_KB_TRACE") or "")

local PARTY_SIZE, BOX_SLOTS = 6, 14 * 30
local MAX_SPECIES_BITS = 0x7FF
local POCKET_BALLS = 1
local ITEM = { POKE = 1, GREAT = 2, ULTRA = 3, MASTER = 4, LEVEL = 15, LURE = 16, MOON = 17, FRIEND = 18,
               LOVE = 19, FAST = 20, HEAVY = 21 }
local BALL_NAME = { [1] = "Poke", [15] = "Level", [16] = "Lure", [17] = "Moon", [18] = "Friend", [19] = "Love",
                    [20] = "Fast", [21] = "Heavy" }
local MOVE_SPLASH = 150
local OUT = { WON = 1, LOST = 2, DREW = 3, RAN = 4, CAUGHT = 7 }
local CASE_SUCCESS = 4
-- gBallEscapeStringIds by shakes, and the catch line.
local RESULT_TEXT = { [0] = "broke free", [1] = "appeared to be caught", [2] = "Almost had it", [3] = "so close", [4] = "Gotcha" }
local USM_ICO_SAVE, USM_ICO_POKEMON, SAVE_SENTINEL = 7, 1, 0xFFFF
local BP = S.BattlePokemon
local BP_TYPES, BP_LEVEL = 34, 44          -- struct BattlePokemon: types[3] after ability, level after hp
local TYPE_NAMES = { [0] = "none", "Normal", "Fighting", "Flying", "Poison", "Ground", "Rock", "Bug", "Ghost", "Steel",
                     "Mystery", "Fire", "Water", "Grass", "Electric", "Psychic", "Ice", "Dragon", "Dark", "Fairy" }

-- ---- Pokemon decoding --------------------------------------------------------------------------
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
  local sub0 = F.r8(S.sSubstructOffsets + (m.pid % 24)) * 3
  m.species = w[sub0] & MAX_SPECIES_BITS
  m.friendship = (w[sub0 + 2] >> 8) & 0xFF      -- PokemonSubstruct0: ppBonuses, friendship, pokeball:6
  m.ball = (w[sub0 + 2] >> 16) & 0x3F
  m.checksumOk = sum == F.r16(a + 28)
  return m
end
local function partyAddr(s) return S.gParties + s * S.Pokemon.size end
local function partyCount() return F.r8(S.gPartiesCount) end
local function boxAddr(s) return F.r32(S.gPokemonStoragePtr) + 4 + s * S.BoxPokemon.size end

local function census()
  local c = { total = 0, dups = 0, bad = 0, mons = {} }
  local function add(a, where)
    local m = monAt(a)
    if m.present then
      c.total = c.total + 1
      if c.mons[m.pid] then c.dups = c.dups + 1 end
      m.where = where
      c.mons[m.pid] = m
      if not m.checksumOk or m.bad then c.bad = c.bad + 1 end
    end
  end
  for s = 0, PARTY_SIZE - 1 do add(partyAddr(s), "party" .. s) end
  for s = 0, BOX_SLOTS - 1 do add(boxAddr(s), "box" .. s) end
  return c
end

-- ---- setup helpers -----------------------------------------------------------------------------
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
local function clearBoxes()
  for s = 0, BOX_SLOTS - 1 do
    local a = boxAddr(s)
    for off = 0, S.BoxPokemon.size - 4, 4 do F.w32(a + off, 0) end
  end
end
local function flagAddr(id)
  if id >= 0x6000 then return F.sb3() + S.SaveBlock3.johtoFlags + ((id - 0x6000) // 8) end
  return F.sb1() + S.SaveBlock1.flags + (id // 8)
end
local function flagSet(id, on)
  local a, m = flagAddr(id), 1 << (id % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function encKey() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function ballSlots()
  return F.r32(S.gBagPockets + POCKET_BALLS * S.BagPocket.stride), F.pocketCap(POCKET_BALLS)
end
local function clearBalls()
  local ptr, cap = ballSlots()
  for slot = 0, cap - 1 do F.w16(ptr + slot * 4, 0); F.w16(ptr + slot * 4 + 2, encKey()) end
end
local function ballCount(id)
  local ptr, cap = ballSlots()
  local n = 0
  for slot = 0, cap - 1 do
    if F.r16(ptr + slot * 4) == id then n = n + (F.r16(ptr + slot * 4 + 2) ~ encKey()) end
  end
  return n
end
local function options() return F.sb2() + S.SaveBlock2.optionsU16 end
local function rates() return F.sb2() + S.SaveBlock2.ratesU16 end
local function setTextSpeed(v) F.w16(options(), (F.r16(options()) & ~7) | v) end
local function setNicknames(on) F.w16(rates(), on and (F.r16(rates()) & ~(1 << 5)) or (F.r16(rates()) | (1 << 5))) end
-- optionsCatchMultiplier: 0 = 1x, 1 = 1.5x, 2 = 2x, 3 = 0.5x (bits 2-3 of the rates word)
local function setCatchOption(v) F.w16(rates(), (F.r16(rates()) & ~(3 << 2)) | (v << 2)) end

-- ---- battle reading ----------------------------------------------------------------------------
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function hasControl() return F.ow() and F.r8(S.sLockFieldControls) == 0 and scriptStatus() ~= 0 end
local function waitControl(frames)
  for _ = 1, frames or 1200 do
    if hasControl() then F.idle(8); if hasControl() then return true end end
    F.idle(1)
  end
  return false
end
local CHARS = { [0x00] = " ", [0x1B] = "e", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xAE] = "-", [0xB0] = "...",
                [0xB1] = '"', [0xB2] = '"', [0xB3] = "'", [0xB4] = "'", [0xB8] = ",", [0xBA] = "/", [0xF0] = ":",
                [0xFE] = " ", [0xFA] = " ", [0xFB] = " " }
local function decode(addr, max)
  local t = {}
  for i = 0, (max or 300) - 1 do
    local b = F.r8(addr + i)
    if b == 255 then break end
    if b >= 161 and b <= 170 then t[#t + 1] = string.char(48 + b - 161)
    elseif b >= 187 and b <= 212 then t[#t + 1] = string.char(65 + b - 187)
    elseif b >= 213 and b <= 238 then t[#t + 1] = string.char(97 + b - 213)
    elseif CHARS[b] then t[#t + 1] = CHARS[b] end
  end
  return (table.concat(t):gsub("%s+", " "))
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
local function foe() return S.gBattleMons + BP.size end
local function vblank() return F.r32(S.gMain + 0x20) end
-- struct BattleAnimationInfo: byte 8 holds ballThrowCaseId:6, isCriticalCapture:1, criticalCaptureSuccess:1
local function animByte()
  local data = F.r32(S.gBattleSpritesDataPtr)
  if data < 0x02000000 or data >= 0x02040000 then return nil end
  local anim = F.r32(data + 8)
  if anim < 0x02000000 or anim >= 0x02040000 then return nil end
  return anim + 8
end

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
local function actionKey(want)
  local cur = F.r8(S.gActionSelectionCursor)
  if cur == want then return "A" end
  if ((cur ~ want) & 1) ~= 0 then return (want & 1) ~= 0 and "Right" or "Left" end
  return (want & 2) ~= 0 and "Down" or "Up"
end

-- ---- the expected odds, worked out here ----------------------------------------------------------
local function isqrt(n)
  if n <= 0 then return 0 end
  local x = math.floor(math.sqrt(n))
  while x * x > n do x = x - 1 end
  while (x + 1) * (x + 1) <= n do x = x + 1 end
  return x
end
-- t: { rate, flat, mult, affinity, option } plus the live hp, maxHP and level.
local function expectedOdds(t, hp, maxHP, lv)
  local hpFactor = maxHP * 3 - hp * 2
  local rate = t.rate + (t.flat or 0)
  if rate < 1 then rate = 1 end
  local odds = hpFactor * rate // (maxHP * 3)
  odds = odds * (t.mult or 100) // 100
  if t.affinity then
    local aff = (hpFactor * t.rate // (maxHP * 3)) * 400 // 100
    if aff > odds then odds = aff end
  end
  if lv <= 13 then odds = odds * (36 - lv * 2) // 10 end   -- the low-level bonus; all eight badges are held
  local option = t.option or 0
  if option == 3 then odds = odds // 2
  elseif option == 1 then odds = odds * 15 // 10
  elseif option == 2 then odds = odds * 2 end
  if odds == 0 then odds = 1 end
  return odds
end
local function shakeChance(odds)
  if odds > 254 then return 1 end
  local s = 1048560 // isqrt(isqrt(16711680 // odds))
  if s > 65536 then s = 65536 end
  return s / 65536
end

-- ---- one battle --------------------------------------------------------------------------------
-- Throws `o.ball` until `o.throws` throws are spent or the Pokemon is caught, then runs.
-- Returns the record: throws = { { case, crit, odds, text } }, outcome, texts.
local function battle(o)
  local r = { throws = {}, texts = {}, crash = false, frozen = false, field = false, turns = 0, bagVisits = 0 }
  local b = { 0xB6 }; le16(b, o.species); b[#b + 1] = o.level; le16(b, 0); le16(b, 0); b[#b + 1] = 0; le16(b, 0)
  b[#b + 1] = 0xB7; b[#b + 1] = 0x02
  runScript(b)
  local lastVb, stall, pending, lastText = vblank(), 0, nil, ""
  local wasBag, wasAction, bagNext, bagStage, armed, want = false, false, 0, 0, false, nil
  local cur = nil                                         -- the throw waiting for its animation case
  for i = 1, o.maxFrames or 200000 do
    if i % 30 == 0 then
      if F.reportCrash(o.tag) then r.crash = true; break end
      local vb = vblank()
      if vb == lastVb then stall = stall + 1 else stall = 0 end
      lastVb = vb
      if stall > 6 then r.frozen = true; break end
    end
    local inB = inBattle()
    if inB then
      r.sawBattle = true
      if F.outcome() ~= 0 then r.outcome = F.outcome() end
      local t = battleText()
      if t ~= lastText then
        lastText = t; r.texts[#r.texts + 1] = t
        if cur then cur.texts[#cur.texts + 1] = t end
        -- The line after the throw names the result. The animation's own case is read at the same
        -- moment: the two must agree, except that a failed critical throw prints the three-shake line.
        local said
        for k, needle in pairs(RESULT_TEXT) do if t:find(needle, 1, true) then said = k end end
        if cur and cur.case == nil and said then
          local a = animByte()
          local v = a and F.r8(a) or 0xFF
          cur.said, cur.case, cur.critAtThrow = said, v & 0x3F, (v & 0x40) ~= 0
        end
      end
    end
    if r.sawBattle and hasControl() then r.field = true; break end
    local bag = inBag()
    if bag and not wasBag then r.bagVisits = r.bagVisits + 1; bagNext = i + 90; bagStage = 0 end
    wasBag = bag
    if TRACE and i % TRACE == 0 then
      F.L(string.format("  t%d cb2=%08X ctl=%08X act=%d ar=%s bag=%s cmd=%s want=%s text=%s", i, F.cb2(), ctl(0),
        F.r8(S.gActionSelectionCursor), tostring(actionReady()), tostring(bag), tostring(curCmd()), tostring(want), lastText:sub(1, 60)))
    end
    if i % 10 == 0 then
      local key
      local cmd = inB and curCmd() or nil
      if not r.sawBattle then
        key = nil
      elseif bag then
        if i >= bagNext then
          local pocket = F.r8(S.gBagPosition + 5)
          if bagStage >= 2 then key = "B"
          elseif pocket ~= POCKET_BALLS then key = "Right"
          else key = "A"; bagStage = bagStage + 1 end
          bagNext = i + 40
        end
      elseif F.cb2() == (S.CB2_UpdatePartyMenu & ~1) then
        key = "B"
      elseif not inB then
        key = "A"                                         -- the Pokedex page
      elseif yesNoUp() then
        key = "A"
      elseif actionReady() then
        if not wasAction then
          r.turns = r.turns + 1
          if r.turns == 1 then                            -- a harmless wild Pokemon for the whole row
            for k = 0, 3 do F.w16(foe() + BP.moves + k * 2, MOVE_SPLASH); F.w8(foe() + BP.pp + k, 40) end
            r.types = { F.r8(foe() + BP_TYPES), F.r8(foe() + BP_TYPES + 1), F.r8(foe() + BP_TYPES + 2) }
            r.foeLevel, r.foeMaxHP = F.r8(foe() + BP_LEVEL), F.r16(foe() + BP.maxHP)
            r.leadLevel = F.r8(S.gBattleMons + BP_LEVEL)
            if o.onFirstTurn then o.onFirstTurn(r) end
          end
          if cur and cur.case == nil then cur.case = -1 end   -- the throw never reached the animation
          cur = nil
          if #r.throws < o.throws and ballCount(o.ball) > 0 then
            want = "bag"
            local hp, maxHP, lv = F.r16(foe() + BP.hp), F.r16(foe() + BP.maxHP), F.r8(foe() + BP_LEVEL)
            cur = { odds = o.model and expectedOdds(o.model, hp, maxHP, lv) or nil, hp = hp, maxHP = maxHP, texts = {},
                    status = F.r32(foe() + BP.status1), ballsBefore = ballCount(o.ball) }
            r.throws[#r.throws + 1] = cur
          else
            want = "run"
          end
        end
        key = actionKey(want == "bag" and 1 or 3)
      elseif moveMenu() then
        key = "B"
      elseif cmd == "nick" and F.r8(S.gBattleCommunication) == 1 then
        r.nickPrompt = true
        key = "B"
      elseif cmd == "give" and F.r8(S.gBattleCommunication) == 2 then
        r.swapPrompt = true
        key = (F.r8(S.gBattleCommunication + 1) ~= 1) and "Down" or "A"   -- No: to the box
      elseif F.r8(S.sLevelUpSummaryState) == 3 then
        key = "A"
      else
        key = "B"
      end
      wasAction = inB and actionReady()
      pending = key
    end
    if pending and i % 10 < 2 then joypad.set({ [pending] = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  if cur and cur.case == nil then cur.case = -1 end
  return r
end

-- ---- one case ----------------------------------------------------------------------------------
local stored = {}                                          -- pid -> the Ball it was caught in
local LEAD = { 150, 100 }                                  -- a Lv. 100 Mewtwo: genderless, never out-levelled

local function dexReset()
  -- Debug menu, Flags & Vars, Pokedex Flags Reset: no species owned, so no critical captures and no
  -- "already caught" critical animation.
  F.dbg(); F.sel(7); F.sel(3); F.bOut(4); F.idle(20)
end
local function dexAll()
  F.dbg(); F.sel(7); F.sel(2); F.bOut(4); F.idle(20)
end

-- The numbered sections of the case table each part plays (see the header).
local SECTIONS = { affinity = { [1] = true, [4] = true }, plain = { [2] = true, [7] = true }, own = { [3] = true },
                   floor = { [5] = true }, option = { [6] = true } }
local WANT = assert(SECTIONS[PART], "unknown PW_KB_PART " .. tostring(PART))
local section = 0

local function case(o)
  if ONLY and not o.tag:find(ONLY, 1, true) then return nil end
  F.L("== " .. o.tag)
  local lead = o.lead or LEAD
  -- Keep earlier catches: only the lead changes. Slot 0 is rebuilt, the rest of the party is moved
  -- to the PC by the game itself when it is full.
  if monAt(partyAddr(0)).species ~= lead[1] or F.r8(partyAddr(0) + S.Pokemon.level) ~= lead[2] then
    local keep = {}
    for s = 1, PARTY_SIZE - 1 do
      local a = partyAddr(s)
      if monAt(a).present then
        local bytes = {}
        for off = 0, S.Pokemon.size - 4, 4 do bytes[#bytes + 1] = F.r32(a + off) end
        keep[#keep + 1] = bytes
      end
    end
    clearParty()
    giveMon(lead[1], lead[2], { 150 })
    for k, bytes in ipairs(keep) do
      local a = partyAddr(k)
      for n, v in ipairs(bytes) do F.w32(a + (n - 1) * 4, v) end
    end
    F.w8(S.gPartiesCount, 1 + #keep)
  end
  if not o.keepDex then dexReset() end
  clearBalls()
  local n = math.max(1, math.floor(o.throws * SCALE + 0.5))
  addItem(o.ball, n + 2)
  setCatchOption(o.model and o.model.option or 0)
  local before = census()
  local have = ballCount(o.ball)

  local agg = { pass = 0, fail = 0, caught = 0, throws = 0, crits = 0, bad = {}, hist = { [0] = 0, 0, 0, 0, 0 } }
  local odds, firstRec
  local guard = 0
  while agg.throws < n and guard < n + 4 do
    guard = guard + 1
    local r = battle({ tag = o.tag, species = o.species, level = o.level, ball = o.ball, throws = n - agg.throws,
                       model = o.model, onFirstTurn = o.onFirstTurn })
    firstRec = firstRec or r
    if r.crash or r.frozen or not r.field then
      F.check(o.tag .. ": no crash or freeze, back on the field", false,
        string.format("crash=%s frozen=%s field=%s last=%s", tostring(r.crash), tostring(r.frozen), tostring(r.field), tostring(r.texts[#r.texts])))
      F.shot(o.tag .. "_stuck")
      return nil
    end
    waitControl(600)
    for _, t in ipairs(r.throws) do
      agg.throws = agg.throws + 1
      odds = odds or t.odds
      if t.odds ~= odds then agg.bad[#agg.bad + 1] = string.format("odds moved %s -> %s", tostring(odds), tostring(t.odds)) end
      if t.case == nil or t.case < 0 or t.case > CASE_SUCCESS then
        agg.bad[#agg.bad + 1] = "throw " .. agg.throws .. " case=" .. tostring(t.case)
      elseif t.said ~= ((t.critAtThrow and t.case == 0) and 3 or t.case) then
        agg.bad[#agg.bad + 1] = string.format("throw %d shook %d times but the line was number %s", agg.throws, t.case, tostring(t.said))
      else
        agg.hist[t.case] = agg.hist[t.case] + 1
        if t.critAtThrow and t.case ~= CASE_SUCCESS then
          agg.crits = agg.crits + 1                       -- one check only: it failed
          agg.critFail = (agg.critFail or 0) + 1
          if t.case ~= 0 then agg.bad[#agg.bad + 1] = "critical throw shook " .. t.case .. " times" end
        elseif t.case == CASE_SUCCESS then
          agg.caught = agg.caught + 1
          agg.pass = agg.pass + (o.critical and 0 or 4)
        else
          agg.pass = agg.pass + t.case
          agg.fail = agg.fail + 1
        end
      end
    end
    if r.outcome == OUT.CAUGHT then agg.lastCaught = true end
    if o.afterBattle then o.afterBattle(r) end
  end
  agg.odds = odds
  agg.first = firstRec

  local types = firstRec and firstRec.types or { 0, 0, 0 }
  F.L(string.format("  %s: wild Lv.%d %s/%s lead Lv.%d  odds=%s  throws=%d caught=%d hist=%d/%d/%d/%d crit-fails=%d checks %d passed %d failed",
    o.tag, firstRec.foeLevel or -1, TYPE_NAMES[types[1]] or types[1], TYPE_NAMES[types[2]] or types[2], firstRec.leadLevel or -1,
    tostring(odds), agg.throws, agg.caught, agg.hist[0], agg.hist[1], agg.hist[2], agg.hist[3], agg.critFail or 0, agg.pass, agg.fail))
  F.check(o.tag .. ": every throw reached its animation", #agg.bad == 0 and agg.throws == n, table.concat(agg.bad, "; "))
  F.check(o.tag .. ": one " .. BALL_NAME[o.ball] .. " Ball left the Bag per throw", have - ballCount(o.ball) == agg.throws,
    string.format("had=%d now=%d throws=%d", have, ballCount(o.ball), agg.throws))

  -- Party and PC: every catch is one more Pokemon in the Ball that was thrown.
  local after = census()
  local newBalls, newOk, friendOk = {}, true, true
  for pid, m in pairs(after.mons) do
    if not before.mons[pid] then
      newBalls[#newBalls + 1] = string.format("%s ball=%d friendship=%d", m.where, m.ball, m.friendship)
      if m.ball ~= o.ball or m.species ~= o.species then newOk = false end
      if o.ball == ITEM.FRIEND and m.friendship ~= 150 then friendOk = false end
      stored[pid] = { ball = m.ball, species = m.species }
    end
  end
  F.check(o.tag .. ": " .. agg.caught .. " caught, each stored in a " .. BALL_NAME[o.ball] .. " Ball, nothing lost",
    after.total == before.total + agg.caught and after.dups == 0 and after.bad == 0 and newOk and #newBalls == agg.caught,
    string.format("before=%d after=%d dups=%d bad=%d new: %s", before.total, after.total, after.dups, after.bad, table.concat(newBalls, ", ")))
  if o.ball == ITEM.FRIEND and agg.caught > 0 then
    F.check(o.tag .. ": a Friend Ball catch starts at 150 friendship", friendOk, table.concat(newBalls, ", "))
  end

  if o.model and odds then
    F.check(o.tag .. ": the odds are the ones the table expects", o.expectOdds == nil or odds == o.expectOdds,
      string.format("model=%d table=%s", odds, tostring(o.expectOdds)))
    local p = shakeChance(odds)
    if o.critical then
      -- Critical captures change the number of checks per throw, so only the structure is asserted.
    elseif odds >= 201 then
      F.check(o.tag .. ": odds " .. odds .. " catch on every throw", agg.caught == agg.throws and agg.fail == 0,
        string.format("caught %d of %d", agg.caught, agg.throws))
    else
      local checks = agg.pass + agg.fail
      local share = checks > 0 and agg.pass / checks or 0
      local sd = math.sqrt(p * (1 - p) / math.max(1, checks))
      F.check(o.tag .. string.format(": shake checks passed at the expected rate (odds %d, %.3f)", odds, p),
        math.abs(share - p) <= 3.5 * sd + 0.5 / math.max(1, checks),
        string.format("observed %.3f over %d checks, expected %.3f, sd %.3f", share, checks, p, sd))
      if n >= 8 then
        F.check(o.tag .. ": not a certain catch", agg.caught < agg.throws, string.format("caught %d of %d", agg.caught, agg.throws))
      end
    end
  end
  agg.after = after
  return agg
end

-- ---- save, reset, Continue ---------------------------------------------------------------------
local function driveSave()
  F.w16(S.gSaveAttemptStatus, SAVE_SENTINEL)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SAVE_SENTINEL then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == 1 and "done" or "failed"
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout"
end
local function softReset()
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
end
-- Start, POKeMON, the slot, SUMMARY: a screenshot of the info page, where the Ball is drawn.
local function summaryShot(slot, name)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_POKEMON) then F.press("B", 2); F.idle(30); return false end
  F.press("A", 2); F.idle(120)
  for _ = 1, slot do F.press("Down", 2); F.idle(14) end
  F.press("A", 2); F.idle(50)
  F.shot(name .. "_actions")
  F.press("A", 2); F.idle(160)
  F.shot(name)
  for _ = 1, 8 do
    if hasControl() then break end
    F.press("B", 2); F.idle(50)
  end
  return waitControl(600)
end
local function storedIntact(tag)
  local c = census()
  local wrong, n = {}, 0
  for pid, want in pairs(stored) do
    n = n + 1
    local m = c.mons[pid]
    if not m then wrong[#wrong + 1] = string.format("%08X missing", pid)
    elseif m.ball ~= want.ball or m.species ~= want.species or not m.checksumOk then
      wrong[#wrong + 1] = string.format("%08X at %s ball=%d want=%d", pid, m.where, m.ball, want.ball)
    end
  end
  F.check(tag .. ": all " .. n .. " caught Pokemon keep their Ball", #wrong == 0 and n > 0 and c.dups == 0 and c.bad == 0,
    table.concat(wrong, "; "))
  return c
end

-- Species facts the expected odds are built from (catch rate; weight in hectograms where the Heavy
-- Ball is thrown; types are in the case comments and checked against the battle's own).
local SP = { RATTATA = 19, PIDGEY = 16, ZUBAT = 41, SPHEAL = 363, MAGIKARP = 129, POOCHYENA = 261, WEEDLE = 13,
             CATERPIE = 10, HOPPIP = 187, GEODUDE = 74, DIGLETT = 50, NUMEL = 322, DRATINI = 147, SHUPPET = 353,
             ABRA = 63, SNUBBULL = 209, MAREEP = 179, MACHOP = 66, ARON = 304, NIDORINA = 30, JOLTEON = 135,
             ONIX = 95, SNORLAX = 143, GROUDON = 383, LATIAS = 380, TAUROS = 128, ODDISH = 43 }

F.run(function()
  if not F.boot(100) then F.check("boot to overworld", false); F.finish(); return end
  findOpcodes()
  F.check("catch commands found in the command table", cmdOpcode.nick and cmdOpcode.give)
  local fb = F.sb1() + S.SaveBlock1.flags + 0x948 // 8
  F.w8(fb, F.r8(fb) | 3)                                   -- Pokemon and Pokedex menus
  for i = 0, 7 do flagSet(0x94F + i, true); flagSet(0xA4B + i, true); flagSet(0x63F8 + i, true) end   -- all 24 badges
  setTextSpeed(2); setNicknames(true)
  clearParty(); giveMon(LEAD[1], LEAD[2], { 150 })
  clearBoxes(); clearBalls()

  local function T(tag, ball, species, level, model, throws, expectOdds, extra)
    local o = { tag = tag, ball = ball, species = species, level = level, model = model, throws = throws, expectOdds = expectOdds }
    for k, v in pairs(extra or {}) do o[k] = v end
    if not (FULL or ONLY or WANT[section]) then return nil end
    local f0 = emu.framecount()
    local r = case(o)
    if r then F.L(string.format("  %s: %d frames", tag, emu.framecount() - f0)) end
    return r
  end

  section = 1
  -- 1. A matching type: 4x the plain odds. Catch rate 255 at full HP is 85, so 340 and a certain catch.
  --    The Level Ball has its own effect on anything below the lead's level, so its targets are Lv. 100.
  T("level_normal", ITEM.LEVEL, SP.RATTATA, 100, { rate = 255, affinity = true }, 3, 340)
  T("level_ice_first_type", ITEM.LEVEL, SP.SPHEAL, 100, { rate = 255, affinity = true }, 3, 340)
  T("level_flying_second_type", ITEM.LEVEL, SP.HOPPIP, 100, { rate = 255, affinity = true }, 3, 340)
  T("lure_water", ITEM.LURE, SP.MAGIKARP, 20, { rate = 255, affinity = true }, 3, 340)
  T("lure_water_second_type", ITEM.LURE, SP.SPHEAL, 20, { rate = 255, affinity = true }, 3, 340)
  T("lure_dragon_lv1", ITEM.LURE, SP.DRATINI, 1, { rate = 45, affinity = true }, 3, 204)
  T("moon_dark", ITEM.MOON, SP.POOCHYENA, 20, { rate = 255, affinity = true }, 3, 340)
  T("moon_ghost", ITEM.MOON, SP.SHUPPET, 20, { rate = 225, affinity = true }, 3, 300)
  T("moon_poison_second_type", ITEM.MOON, SP.WEEDLE, 20, { rate = 255, affinity = true }, 3, 340)
  T("friend_bug", ITEM.FRIEND, SP.CATERPIE, 20, { rate = 255, affinity = true }, 3, 340)
  T("friend_grass", ITEM.FRIEND, SP.ODDISH, 20, { rate = 255, affinity = true }, 3, 340)
  T("love_fairy", ITEM.LOVE, SP.SNUBBULL, 20, { rate = 190, affinity = true }, 3, 252)
  T("love_psychic", ITEM.LOVE, SP.ABRA, 20, { rate = 200, affinity = true }, 3, 264)
  T("heavy_rock_light", ITEM.HEAVY, SP.GEODUDE, 20, { rate = 255, flat = -20, affinity = true }, 3, 340)
  T("heavy_ground_light", ITEM.HEAVY, SP.DIGLETT, 20, { rate = 255, flat = -20, affinity = true }, 3, 340)
  T("heavy_steel_light", ITEM.HEAVY, SP.ARON, 20, { rate = 180, flat = -20, affinity = true }, 3, 240)
  T("fast_electric", ITEM.FAST, SP.MAREEP, 20, { rate = 235, affinity = true }, 3, 312)
  T("fast_fighting", ITEM.FAST, SP.MACHOP, 20, { rate = 180, affinity = true }, 3, 240)
  T("fast_fire", ITEM.FAST, SP.NUMEL, 20, { rate = 255, affinity = true }, 3, 340)

  section = 2
  -- 2. No matching type: the Ball's own result only (85, or 78 for the Heavy Ball's light penalty).
  T("level_rock", ITEM.LEVEL, SP.GEODUDE, 100, { rate = 255 }, 12, 85)
  T("lure_normal", ITEM.LURE, SP.RATTATA, 20, { rate = 255 }, 12, 85)
  T("moon_bug", ITEM.MOON, SP.CATERPIE, 20, { rate = 255 }, 12, 85)
  T("friend_water", ITEM.FRIEND, SP.MAGIKARP, 20, { rate = 255 }, 12, 85)
  T("friend_poison_flying", ITEM.FRIEND, SP.ZUBAT, 20, { rate = 255 }, 12, 85)
  T("love_dark", ITEM.LOVE, SP.POOCHYENA, 20, { rate = 255 }, 12, 85)
  T("heavy_normal_light", ITEM.HEAVY, SP.RATTATA, 20, { rate = 255, flat = -20 }, 12, 78)
  T("fast_normal", ITEM.FAST, SP.RATTATA, 20, { rate = 255 }, 12, 85)

  section = 3
  -- 3. The Ball's own effect and an affinity together: the better one, never both.
  --    Nidorina (Poison, Moon Stone): 4x either way, 160. Stacked it would be 640 and certain.
  T("moon_own_and_affinity", ITEM.MOON, SP.NIDORINA, 20, { rate = 120, mult = 400, affinity = true }, 16, 160)
  --    Jolteon (Electric, base Speed 130): 60 either way. Stacked it would be 240 and certain.
  T("fast_own_and_affinity", ITEM.FAST, SP.JOLTEON, 20, { rate = 45, mult = 400, affinity = true }, 24, 60)
  --    Level Ball's own effect with no affinity: a Lv. 100 lead against Lv. 60 (2x), Lv. 40 (4x), Lv. 20 (8x).
  T("level_own_2x", ITEM.LEVEL, SP.GEODUDE, 60, { rate = 255, mult = 200 }, 12, 170)
  T("level_own_4x", ITEM.LEVEL, SP.GEODUDE, 40, { rate = 255, mult = 400 }, 3, 340)
  T("level_own_8x", ITEM.LEVEL, SP.GEODUDE, 20, { rate = 255, mult = 800 }, 3, 680)
  --    Tauros (Normal, catch rate 45) at Lv. 60 with a Lv. 100 lead: 2x own is 30, the affinity is 60.
  T("level_own_below_affinity", ITEM.LEVEL, SP.TAUROS, 60, { rate = 45, mult = 200, affinity = true }, 24, 60)

  section = 4
  -- 4. The Heavy Ball by weight. Onix (210 kg, +20): 21 own, 60 by affinity. Snorlax (460 kg, +30, Normal):
  --    18. Groudon (950 kg, +30, catch rate 3): 11 own beats the affinity's 4.
  T("heavy_onix", ITEM.HEAVY, SP.ONIX, 20, { rate = 45, flat = 20, affinity = true }, 24, 60)
  T("heavy_snorlax", ITEM.HEAVY, SP.SNORLAX, 20, { rate = 25, flat = 30 }, 24, 18)
  T("heavy_groudon_lv100", ITEM.HEAVY, SP.GROUDON, 100, { rate = 3, flat = 30, affinity = true }, 30, 11)

  section = 5
  -- 5. Catch rate 3, light, no affinity: the old wrap made this a certain catch. Level 100 and level 1.
  T("heavy_latias_lv100", ITEM.HEAVY, SP.LATIAS, 100, { rate = 3, flat = -20 }, 24, 1)
  T("heavy_latias_lv1", ITEM.HEAVY, SP.LATIAS, 1, { rate = 3, flat = -20 }, 24, 1)
  T("love_latias_lv1", ITEM.LOVE, SP.LATIAS, 1, { rate = 3, affinity = true }, 40, 13)
  T("lure_latias_lv100", ITEM.LURE, SP.LATIAS, 100, { rate = 3, affinity = true }, 40, 4)
  T("lure_rattata_lv100", ITEM.LURE, SP.RATTATA, 100, { rate = 255 }, 12, 85)

  section = 6
  -- 6. Every CATCH RATE option, on an affinity throw, a plain throw and the floor.
  for _, opt in ipairs({ { 3, "half", 170, 42, 1 }, { 1, "x1_5", 510, 127, 1 }, { 2, "x2", 680, 170, 1 } }) do
    T("option_" .. opt[2] .. "_affinity", ITEM.LEVEL, SP.RATTATA, 100, { rate = 255, affinity = true, option = opt[1] },
      opt[3] >= 201 and 3 or 16, opt[3])
    T("option_" .. opt[2] .. "_plain", ITEM.LURE, SP.RATTATA, 20, { rate = 255, option = opt[1] }, 12, opt[4])
    T("option_" .. opt[2] .. "_floor", ITEM.HEAVY, SP.LATIAS, 50, { rate = 3, flat = -20, option = opt[1] }, 16, opt[5])
  end
  setCatchOption(0)

  section = 7
  -- 7. Critical captures: a full Pokedex. A critical throw makes one shake check, so a failed one
  --    never shakes. The owned species also catches with the critical animation.
  if (ONLY and ("critical"):find(ONLY, 1, true)) or (not ONLY and (FULL or WANT[7])) then dexAll() end
  local crit = T("critical_full_dex", ITEM.LURE, SP.RATTATA, 20, { rate = 255 }, 40, 85, { keepDex = true, critical = true })
  if crit then
    F.L(string.format("  critical: %d failed critical throws, %d catches in %d throws", crit.critFail or 0, crit.caught, crit.throws))
    F.check("critical: no Ball was lost or doubled across critical and plain throws", crit.throws == math.floor(40 * SCALE + 0.5))
  end

  -- 8. Summary, save, soft reset, Continue.
  local c = storedIntact("before the save")
  local slot
  for s = 1, PARTY_SIZE - 1 do
    local m = monAt(partyAddr(s))
    if m.present and stored[m.pid] then slot = s; break end
  end
  if slot then
    F.check("summary of a Pokemon caught in one of Kurt's Balls opens and closes", summaryShot(slot, "summary_before"))
  end
  F.check("saved from the Start menu", driveSave() == "done")
  softReset()
  if not F.check("Continue", F.boot(100, true)) then F.finish(); return end
  waitControl(600); F.idle(60)
  storedIntact("after Continue")
  if slot then
    F.check("summary after Continue opens and closes", summaryShot(slot, "summary_after"))
  end

  F.finish()
end)

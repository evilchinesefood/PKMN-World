-- The lines a catch prints with NICKNAMES off (PR #995), and the throws that cannot catch.
--
-- Setup builds the party, the Ball pocket, the region and each region's PC owner flag, and starts
-- the battles from an EWRAM script. The throw is real input through the BAG; the Safari battle is a
-- real grass encounter and its throws are the Safari menu's BALL. Every battle's lines are read from
-- the battle text buffer as they print, and the Pokemon is then looked for in the party and the PC.
--
-- With NICKNAMES off a catch used to skip the reset of the delivery state: a new species printed a
-- transfer line that named the BALL while the Pokemon joined the party, and a full party never got
-- the "Add to your party?" choice.
--
-- PW_CL_ONLY=<text> runs the cases whose tag contains <text>. PW_CL_TRACE=<n> logs the driver.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "CaptureLines")

local ONLY = os.getenv("PW_CL_ONLY")
local SCALE = tonumber(os.getenv("PW_CL_SCALE") or "") or 1
local TRACE = tonumber(os.getenv("PW_CL_TRACE") or "")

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
local RESULT_TEXT = { [0] = "broke free", [1] = "appeared to be caught", [2] = "Almost had it", [3] = "so close", [4] = "Gotcha", [5] = "blocked your", [6] = "dodged your" }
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
local SCRIPT_BUF = S.gStringVar4 + 880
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
  if o.script then runScript(o.script) elseif not o.started then runScript(b) end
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
        if o.onText then o.onText(t, i) end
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
            want = o.finish or "run"
          end
        end
        key = actionKey(want == "bag" and 1 or want == "fight" and 0 or 3)
      elseif moveMenu() then
        key = want == "fight" and "A" or "B"
      elseif cmd == "nick" and F.r8(S.gBattleCommunication) == 1 then
        r.nickPrompt = true
        key = "B"
      elseif cmd == "give" and F.r8(S.gBattleCommunication) == 2 then
        r.swapPrompt = true
        key = (F.r8(S.gBattleCommunication + 1) ~= 1) and "Down" or "A"   -- No: to the box
      elseif F.r8(S.sLevelUpSummaryState) == 3 then
        key = "A"
      else
        key = o.safari and "A" or "B"
      end
      wasAction = inB and actionReady()
      pending = key
    end
    if o.shotAt and o.shotAt[1] == i then F.shot(o.shotAt[2]); o.shotAt = nil end
    if pending and i % 10 < 2 then joypad.set({ [pending] = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  if cur and cur.case == nil then cur.case = -1 end
  return r
end

-- ---- the cases ---------------------------------------------------------------------------------
local REGION = { KANTO = 1, JOHTO = 2, HOENN = 3 }
local FLAG_SYS_PC_LANETTE, FLAG_GOT_SS_TICKET, FLAG_SYS_PC_BILL = 0x993, 0xC74, 0x60E8
local FLAG_SYS_SAFARI_MODE, B_SAFARI = 0x974, 1 << 7
local GRP_SAFARI, MAP_SAFARI = 26, 3                       -- MAP_SAFARI_ZONE_SOUTH
local MB_TALL_GRASS, MB_LONG_GRASS, MB_SHORT_GRASS = 2, 3, 7
local SP = { RATTATA = 19, PIDGEY = 16, ZUBAT = 41, GEODUDE = 74, MAGIKARP = 129, ODDISH = 43, CATERPIE = 10,
             WEEDLE = 13, POOCHYENA = 261, ABRA = 63 }
local NAME = { [19] = "Rattata", [16] = "Pidgey", [41] = "Zubat", [74] = "Geodude", [129] = "Magikarp", [43] = "Oddish",
               [10] = "Caterpie", [13] = "Weedle", [261] = "Poochyena", [63] = "Abra" }
local TRAINER_SAWYER_1 = 1
local MOVE_PSYCHIC = 94

local function warp(group, num)
  local b = { 0x39, group, num, 0 }; le16(b, 0xFFFF); le16(b, 0xFFFF); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 900 do
    F.idle(1)
    if F.ow() and F.grp() == group and F.mapn() == num and scriptStatus() ~= 0 then break end
  end
  F.idle(60)
  return F.grp() == group and F.mapn() == num
end
-- The PC owner follows the map's region, so each region's cases run in one of its towns:
-- Pallet Town, New Bark Town, Littleroot Town.
local TOWN = { [1] = { 37, 0 }, [2] = { 75, 0 }, [3] = { 0, 9 } }
local curTown
local function setRegion(r)
  if curTown == r then return end
  local ok = warp(TOWN[r][1], TOWN[r][2])
  waitControl(600)
  F.check("warped to region " .. r, ok, string.format("%d/%d", F.grp(), F.mapn()))
  curTown = r
end
local function dexReset() F.dbg(); F.sel(7); F.sel(3); F.bOut(4); F.idle(20) end
local function fillParty(n)
  clearParty(); giveMon(150, 100, { MOVE_PSYCHIC })
  for _ = 2, n do giveMon(SP.MAGIKARP, 5) end
end
local function boxName(box)
  local a = F.r32(S.gPokemonStoragePtr) + 4 + BOX_SLOTS * S.BoxPokemon.size + box * 9
  return decode(a, 9)
end
local function said(r, needle)
  for _, t in ipairs(r.texts) do if t:lower():find(needle:lower(), 1, true) then return t end end
  return nil
end
local function saidExact(r, needle)
  for _, t in ipairs(r.texts) do if t:find(needle, 1, true) then return t end end
  return nil
end
local function dump(tag, r)
  for k, t in ipairs(r.texts) do F.L(string.format("    %s text %d: %s", tag, k, t)) end
end
local function newMons(before, after)
  local out = {}
  for pid, m in pairs(after.mons) do if not before.mons[pid] then out[#out + 1] = m end end
  return out
end

-- One catch with a Master Ball. o: tag, species, party (size before), nick, expect = "party" or
-- "box", owner = the owner's name in the transfer line, shot.
local function catch(o)
  if ONLY and not o.tag:find(ONLY, 1, true) then return end
  F.L("== " .. o.tag)
  fillParty(o.party)
  if not o.owned then dexReset() end
  clearBalls(); addItem(ITEM.MASTER, 2)
  setNicknames(o.nick == true)
  local before = census()
  local name = NAME[o.species]
  local opt = { tag = o.tag, species = o.species, level = 5, ball = ITEM.MASTER, throws = 1 }
  opt.onText = function(t, i)
    if (t:find("transferred", 1, true) or t:find("Add ", 1, true) or t:find("nickname", 1, true)) and not opt.shotDone then
      opt.shotDone = true; opt.shotAt = { i + 45, o.tag }
    end
  end
  local r = battle(opt)
  dump(o.tag, r)
  if not F.check(o.tag .. ": no crash or freeze, back on the field", not r.crash and not r.frozen and r.field,
       string.format("crash=%s frozen=%s field=%s", tostring(r.crash), tostring(r.frozen), tostring(r.field))) then
    F.shot(o.tag .. "_stuck"); return
  end
  waitControl(600)
  local after = census()
  local new = newMons(before, after)
  F.check(o.tag .. ": the catch line names the Pokemon", saidExact(r, "Gotcha! " .. name .. " was caught!") ~= nil)
  F.check(o.tag .. ": one more Pokemon, nothing lost or doubled",
    #new == 1 and after.total == before.total + 1 and after.dups == before.dups and after.bad == 0 and new[1].species == o.species,
    string.format("before=%d after=%d new=%d where=%s", before.total, after.total, #new, new[1] and new[1].where or "-"))
  if o.owned then
    F.check(o.tag .. ": no Pokedex line for a species already owned", said(r, "added to the Pok") == nil)
  else
    F.check(o.tag .. ": the Pokedex line names the Pokemon", saidExact(r, name .. "'s data has been added to the Pok") ~= nil)
  end
  if o.nick then
    F.check(o.tag .. ": NICKNAMES on asks for a nickname", r.nickPrompt == true and saidExact(r, "Would you like to give " .. name .. " a nickname?") ~= nil)
  else
    F.check(o.tag .. ": NICKNAMES off never asks for a nickname", not r.nickPrompt and said(r, "nickname") == nil)
  end
  if o.expect == "party" then
    F.check(o.tag .. ": it joins the party", new[1] ~= nil and new[1].where == "party" .. o.party, new[1] and new[1].where or "-")
    F.check(o.tag .. ": no transfer line and no party choice",
      said(r, "transferred") == nil and said(r, "sent to") == nil and said(r, " PC") == nil and not r.swapPrompt,
      tostring(said(r, "transferred") or said(r, " PC")))
  else
    F.check(o.tag .. ": a full party gets the choice, by name", r.swapPrompt == true and saidExact(r, "Add " .. name .. " to your party?") ~= nil)
    local box = new[1] and tonumber(new[1].where:match("^box(%d+)$"))
    F.check(o.tag .. ": declined, it is in the PC", box ~= nil, new[1] and new[1].where or "-")
    local bn = box and boxName(box // 30) or "?"
    local line = said(r, "transferred")
    if o.fullBox then
      -- BOX "<full>" on <OWNER> PC was full. <name> was transferred to BOX "<next>."
      F.check(o.tag .. ": the full-box line names the owner, the Pokemon and both boxes",
        line ~= nil and line:find('BOX "' .. boxName(0) .. '" on ' .. o.owner .. " PC was full.", 1, true) ~= nil
          and line:find(name .. ' was transferred to BOX "' .. bn .. '."', 1, true) ~= nil and box // 30 == 1,
        string.format("line=%s box=%s name=%s", tostring(line), tostring(box), bn))
    else
      F.check(o.tag .. ": the transfer line names the Pokemon, " .. o.owner .. " PC and its box",
        line ~= nil and line:find(name .. " was transferred to " .. o.owner .. " PC.", 1, true) ~= nil
          and line:find('It was placed in BOX "' .. bn .. '."', 1, true) ~= nil,
        string.format("line=%s box=%s name=%s", tostring(line), tostring(box), bn))
    end
    for _, other in ipairs({ "SOMEONE'S", "LANETTE'S", "BILL'S" }) do
      if other ~= o.owner then
        F.check(o.tag .. ": no line names " .. other .. " PC", saidExact(r, other) == nil)
      end
    end
  end
  return r
end

-- ---- Safari grass ------------------------------------------------------------------------------
local function tileBehavior(x, y)
  local w = F.r32(S.gBackupMapLayout + S.BackupMapLayout.width)
  local map = F.r32(S.gBackupMapLayout + S.BackupMapLayout.map)
  if map < 0x02000000 then return 0 end
  local id = F.r16(map + ((x + 7) + (y + 7) * w) * 2) & S.Metatiles.idMask
  local layout = F.r32(S.gMapHeader + S.MapHeader.mapLayout)
  local isFrlg = F.r8(layout + S.MapLayout.isFrlg) ~= 0
  local isJohto = F.r8(layout + S.MapLayout.isJohto) ~= 0
  local nPrimary = (isFrlg or isJohto) and S.Metatiles.inPrimaryFrlg or S.Metatiles.inPrimary
  local ts, localId
  if id < nPrimary then ts, localId = F.r32(layout + S.MapLayout.primaryTileset), id
  else ts, localId = F.r32(layout + S.MapLayout.secondaryTileset), id - nPrimary end
  if ts < 0x08000000 then return 0 end
  local attrs = F.r32(ts + S.Tileset.metatileAttributes)
  if (F.r8(ts + S.Tileset.flags1) & S.Tileset.hasFrlgAttributesBit) ~= 0 then
    return F.r32(attrs + localId * 4) & S.Metatiles.behaviorMaskFrlg
  end
  return F.r16(attrs + localId * 2) & S.Metatiles.behaviorMask
end
local function isGrass(x, y)
  local b = tileBehavior(x, y)
  return b == MB_TALL_GRASS or b == MB_LONG_GRASS or b == MB_SHORT_GRASS
end
-- Walks to a tile round whatever stands in the way: the step that closes the distance first, then
-- a sidestep, never straight back. The warp sets the player down between the exit attendant, the
-- hut wall and the notice board, so a straight line to the grass is shut from the first step.
local function walkRound(tx, ty)
  local back = { Up = "Down", Down = "Up", Left = "Right", Right = "Left" }
  local last
  for _ = 1, 120 do
    local x, y = F.pos()
    if (x == tx and y == ty) or not F.ow() then return true end
    local h = x < tx and "Right" or "Left"
    local v = y < ty and "Down" or "Up"
    local order
    if x == tx then order = { v, "Left", "Right", back[v] }
    elseif y == ty then order = { h, "Down", "Up", back[h] }
    elseif math.abs(tx - x) >= math.abs(ty - y) then order = { h, v, back[v], back[h] }
    else order = { v, h, back[h], back[v] } end
    local moved
    for _, dir in ipairs(order) do
      if dir ~= (last and back[last]) and F.step(dir) then moved = dir; break end
      if not F.ow() then return true end
    end
    if not moved and last and F.step(back[last]) then moved = back[last] end
    if not moved then return false end
    last = moved
  end
  return false
end
-- Walks the grass until a Safari battle starts. Returns true once the battle screen is up. The
-- battle type flags keep the last battle's Safari bit after it ends, so the walk watches the field
-- callback and reads the flags only once a battle is on screen.
local function safariEncounter()
  local px, py = F.pos()
  local gx, gy
  for r = 0, 14 do
    for dx = -r, r do for dy = -r, r do
      if not gx and (math.abs(dx) == r or math.abs(dy) == r) and px + dx >= 0 and py + dy >= 0 and isGrass(px + dx, py + dy) then
        gx, gy = px + dx, py + dy
      end
    end end
  end
  if not gx then return false end
  if not (px == gx and py == gy) and not walkRound(gx, gy) then
    local x, y = F.pos()
    F.L(string.format("  safari: no way to the grass at (%d,%d) from (%d,%d)", gx, gy, x, y)); F.shot("to_safari_grass_stuck")
  end
  local dirs, di = { "Up", "Right", "Down", "Left" }, 1
  local delta = { Up = { 0, -1 }, Down = { 0, 1 }, Left = { -1, 0 }, Right = { 1, 0 } }
  for _ = 1, 600 do
    if not F.ow() then break end
    local x, y = F.pos()
    local moved = false
    for k = 0, 3 do
      local dir = dirs[(di + k - 1) % 4 + 1]
      if isGrass(x + delta[dir][1], y + delta[dir][2]) then
        if F.step(dir) then moved = true; di = (di + k - 1) % 4 + 1; break end
      end
      if not F.ow() then moved = true; break end
    end
    if not moved then di = di % 4 + 1; F.step(dirs[di]) end
    if math.random(6) == 1 then di = di % 4 + 1 end
  end
  for _ = 1, 600 do
    if inBattle() then return (F.battleFlags() & B_SAFARI) ~= 0 end
    F.idle(2)
  end
  return false
end

F.run(function()
  if not F.boot(100) then F.check("boot to overworld", false); F.finish(); return end
  findOpcodes()
  F.check("catch commands found in the command table", cmdOpcode.nick and cmdOpcode.give)
  local fb = F.sb1() + S.SaveBlock1.flags + 0x948 // 8
  F.w8(fb, F.r8(fb) | 3)
  for i = 0, 7 do flagSet(0x94F + i, true); flagSet(0xA4B + i, true); flagSet(0x63F8 + i, true) end
  setTextSpeed(2)
  F.w16(options(), F.r16(options()) | (1 << 9))            -- battle style Set: no switch prompt
  clearBoxes(); clearBalls()

  -- 1. Room in the party.
  setRegion(REGION.HOENN); flagSet(FLAG_SYS_PC_LANETTE, false)
  catch({ tag = "room_new_species", species = SP.RATTATA, party = 1, expect = "party" })
  catch({ tag = "room_owned_species", species = SP.RATTATA, party = 2, expect = "party", owned = true })
  catch({ tag = "room_five_in_party", species = SP.ZUBAT, party = 5, expect = "party" })

  -- 2. A full party, declined: every region, before and after its PC owner is known.
  local owners = {
    { "hoenn_before_lanette", REGION.HOENN, FLAG_SYS_PC_LANETTE, false, "SOMEONE'S", SP.PIDGEY },
    { "hoenn_lanette", REGION.HOENN, FLAG_SYS_PC_LANETTE, true, "LANETTE'S", SP.GEODUDE },
    { "kanto_before_bill", REGION.KANTO, FLAG_GOT_SS_TICKET, false, "SOMEONE'S", SP.ODDISH },
    { "kanto_bill", REGION.KANTO, FLAG_GOT_SS_TICKET, true, "BILL'S", SP.CATERPIE },
    { "johto_before_bill", REGION.JOHTO, FLAG_SYS_PC_BILL, false, "SOMEONE'S", SP.WEEDLE },
    { "johto_bill", REGION.JOHTO, FLAG_SYS_PC_BILL, true, "BILL'S", SP.POOCHYENA },
  }
  for _, w in ipairs(owners) do
    flagSet(FLAG_SYS_PC_LANETTE, false); flagSet(FLAG_GOT_SS_TICKET, false); flagSet(FLAG_SYS_PC_BILL, false)
    setRegion(w[2]); flagSet(w[3], w[4])
    catch({ tag = "full_" .. w[1], species = w[6], party = 6, expect = "box", owner = w[5] })
  end
  -- The other regions' flags must not leak: Kanto with only Hoenn's and Johto's flags set.
  flagSet(FLAG_SYS_PC_LANETTE, true); flagSet(FLAG_GOT_SS_TICKET, false); flagSet(FLAG_SYS_PC_BILL, true)
  setRegion(REGION.KANTO)
  catch({ tag = "full_kanto_other_regions_known", species = SP.ABRA, party = 6, expect = "box", owner = "SOMEONE'S" })
  -- An owned species with a full party.
  flagSet(FLAG_GOT_SS_TICKET, true)
  catch({ tag = "full_kanto_owned", species = SP.ABRA, party = 6, expect = "box", owner = "BILL'S", owned = true })

  -- 3. The current box is full: thirty copies of one Pokemon fill box 1.
  if not ONLY or ("full_box"):find(ONLY, 1, true) then
    clearBoxes()
    fillParty(6)
    local src = partyAddr(1)
    for s = 0, 29 do
      for off = 0, S.BoxPokemon.size - 4, 4 do F.w32(boxAddr(s) + off, F.r32(src + off)) end
    end
    F.w8(F.r32(S.gPokemonStoragePtr), 0)
    local r
    do
      -- catch() counts by personality, so the thirty copies count once before and once after.
      r = catch({ tag = "full_box_kanto_bill", species = SP.PIDGEY, party = 6, expect = "box", owner = "BILL'S", fullBox = true })
    end
    clearBoxes()
  end

  -- 4. NICKNAMES on, for contrast: the same driver sees the question.
  setRegion(REGION.HOENN)
  catch({ tag = "control_nicknames_on", species = SP.GEODUDE, party = 1, expect = "party", nick = true })
  setNicknames(false)

  -- 5. A trainer's Pokemon and the Pokemon Tower ghost: one of Kurt's Balls is thrown and nothing is caught.
  local function refused(tag, ball, script, needle, wantCase, finish)
    if ONLY and not tag:find(ONLY, 1, true) then return end
    F.L("== " .. tag)
    fillParty(1); clearBalls(); addItem(ball, 3)
    local before = census()
    local r = battle({ tag = tag, species = 0, level = 0, ball = ball, throws = 1, script = script, finish = finish,
                       onText = function() end })
    dump(tag, r)
    if not F.check(tag .. ": no crash or freeze, back on the field", not r.crash and not r.frozen and r.field) then
      F.shot(tag .. "_stuck"); return
    end
    waitControl(900)
    local t = r.throws[1]
    F.check(tag .. ": the Ball was thrown and refused", t ~= nil and t.case == wantCase and saidExact(r, needle) ~= nil,
      string.format("case=%s said=%s", t and tostring(t.case) or "-", tostring(saidExact(r, needle))))
    local after = census()
    F.check(tag .. ": nothing was caught", after.total == before.total and after.dups == 0 and after.bad == 0 and r.outcome ~= OUT.CAUGHT,
      string.format("before=%d after=%d outcome=%s", before.total, after.total, tostring(r.outcome)))
    F.L(string.format("  %s: %d of 3 Balls left", tag, ballCount(ball)))
    F.check(tag .. ": at most the one Ball is gone", ballCount(ball) >= 2 and ballCount(ball) <= 3, "left=" .. ballCount(ball))
  end
  do
    -- trainerbattle_no_intro_no_reveal TRAINER_SAWYER_1 with an empty defeat text kept after the script.
    local b = { 0x5C, (15 << 4) | (1 << 2), 0 }; le16(b, TRAINER_SAWYER_1)
    le32(b, 0); le32(b, SCRIPT_BUF + 60); le32(b, 0)
    b[#b + 1] = 0; le16(b, 0); le32(b, 0); le32(b, 0); le32(b, 0)
    le32(b, 0); le32(b, 0); b[#b + 1] = 0
    b[#b + 1] = 0x02
    while #b < 60 do b[#b + 1] = 0x02 end
    b[#b + 1] = 0xFF
    refused("trainer_blocks_level_ball", ITEM.LEVEL, b, "The Trainer blocked your Pok", 5, "fight")
  end
  do
    -- PokemonTower_6F: setwildbattle SPECIES_MAROWAK, 30; special StartMarowakBattle; waitstate
    local b = { 0xB6 }; le16(b, 105); b[#b + 1] = 30; le16(b, 0); le16(b, 0); b[#b + 1] = 0; le16(b, 0)
    b[#b + 1] = 0x23; le32(b, S.StartMarowakBattle | 1); b[#b + 1] = 0x27; b[#b + 1] = 0x02
    refused("ghost_dodges_moon_ball", ITEM.MOON, b, "It dodged your thrown Pok", 6, "run")
  end

  -- 6. The Safari Zone: a real grass encounter, Safari Balls only, a full party.
  if not ONLY or ("safari"):find(ONLY, 1, true) then
    F.L("== safari_full_party")
    flagSet(FLAG_SYS_PC_LANETTE, true)
    fillParty(6); dexReset(); clearBalls(); addItem(ITEM.LURE, 5)
    local warped = warp(GRP_SAFARI, MAP_SAFARI)
    F.check("safari: on Safari Zone South", warped, string.format("%d/%d", F.grp(), F.mapn()))
    flagSet(FLAG_SYS_SAFARI_MODE, true)
    local caught, tries = nil, 0
    while not caught and tries < 8 do
      tries = tries + 1
      F.w8(S.gNumSafariBalls, 30); F.w16(S.gSafariZoneStepCounter, 500)
      local before = census()
      if not safariEncounter() then
        local x, y = F.pos()
        F.shot("safari_no_encounter")
        F.check("safari: a grass encounter starts a Safari battle", false, string.format("try %d at %d/%d (%d,%d) field=%s script=%d flags=%08X",
          tries, F.grp(), F.mapn(), x, y, tostring(F.ow()), scriptStatus(), F.battleFlags()))
        break
      end
      local opt = { tag = "safari", species = 0, level = 0, ball = ITEM.LURE, throws = 0, started = true, safari = true, finish = "fight" }
      opt.onText = function(t, i)
        if t:find("transferred", 1, true) and not opt.shotDone then opt.shotDone = true; opt.shotAt = { i + 45, "safari_transfer" } end
      end
      local r = battle(opt)
      if r.crash or r.frozen or not r.field then
        F.check("safari: no crash or freeze, back on the field", false); F.shot("safari_stuck"); break
      end
      waitControl(900)
      local after = census()
      local new = newMons(before, after)
      F.L(string.format("  safari try %d: outcome=%s balls left=%d new=%d", tries, tostring(r.outcome), F.r8(S.gNumSafariBalls), #new))
      if #new == 1 then
        caught = true
        dump("safari", r)
        F.check("safari: Kurt's Balls stayed in the Bag", ballCount(ITEM.LURE) == 5, "lure=" .. ballCount(ITEM.LURE))
        F.check("safari: the catch is in a Safari Ball", new[1].ball == 23, "ball=" .. new[1].ball)
        F.check("safari: the catch line prints and no nickname is asked", said(r, "Gotcha! ") ~= nil and said(r, "nickname") == nil and not r.nickPrompt)
        local box = tonumber(new[1].where:match("^box(%d+)$"))
        local line = said(r, "transferred")
        F.check("safari: a full party sends it to LANETTE'S PC by name",
          box ~= nil and line ~= nil and line:find(" was transferred to LANETTE'S PC.", 1, true) ~= nil
            and line:find('It was placed in BOX "' .. boxName(box // 30) .. '."', 1, true) ~= nil
            and line:find("Ball was transferred", 1, true) == nil and line:find("BALL was transferred", 1, true) == nil,
          string.format("line=%s where=%s", tostring(line), new[1].where))
      end
    end
    F.check("safari: a Pokemon was caught within 8 encounters", caught == true)
    flagSet(FLAG_SYS_SAFARI_MODE, false)
  end

  F.finish()
end)

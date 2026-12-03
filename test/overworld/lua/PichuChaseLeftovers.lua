-- The spiky-eared Pichu chase in Viridian Forest: leaving in the middle of it, battle options, and
-- saves from before the chase had its own var (PRs #986, #998). PichuChaseStress.lua plays the
-- chase itself; this suite plays what happens around it.
--
-- The chase first shipped on var 0x408B, which Mt. Moon B2F's Miguel scene also uses, and moved
-- to VAR_VIRIDIAN_FOREST_PICHU_CHASE later. Both maps' ON_TRANSITION scripts split a shared value
-- back into the two vars.
--
-- FRESH GAME (no save passed). Setup gives the party, items and the caught-Celebi flag and warps
-- beside the Pichu; the behaviour under test is real input.
--   1. Leaving mid-chase. After the first hint and after the second: an Escape Rope from the Bag
--      on the spot the Pichu just left, then Dig, Teleport, Fly and the registered Hub Pass used
--      right beside the Pichu at its new spot. At the flowers: an Escape Rope after running from
--      the battle, Teleport used as a move in the battle, Teleport from the party menu after a
--      knock-out, and Dig after the catch. After every exit the chase var is unchanged, the party
--      and PC are intact, and on coming back the Pichu stands on the right spot and on no other
--      (object, saved template and FLAG_TEMP_1 agree).
--   2. Options. The hints and the battle under Instant text; the battle under Set and Shift.
--   3. The var split, with the shared var and Miguel's defeat flag WRITTEN BY THE SUITE to each
--      value a save from the shared-var window can hold (old-save emulation, not real play):
--      chase 1/2/3 with Miguel unbeaten, Miguel beaten alone, and chase 2/3 on top of a beaten
--      Miguel. Each state is entered Viridian Forest first and Mt. Moon B2F first. Both vars, the
--      Pichu's spot and Miguel's forced battle are checked, and a second entry changes nothing.
--
-- REAL OLD SAVE (a save passed to the runner; the suite knows one by its caught-Celebi flag).
-- The same split checks run on the values the save really holds, forest first, then after a soft
-- reset Mt. Moon first, then the next chase step is played. A save made inside the forest is
-- first checked where Continue puts it. PichuFixtureMaker.lua (kept beside the old trees) made
-- the saves with real input on the pre-chase ROM and on the shared-var ROM.
--
-- A save made inside the forest with the Pichu in sight, or on Mt. Moon B2F, plays one thing
-- before any map transition and then ends: talking to the Pichu, or walking up to Miguel. The
-- Pichu must act its real progress and Miguel his real state. PW_PL_TALK_FIRST=0 skips that and
-- runs the split checks on such a save instead.
-- PW_PL_TRACE=<n> logs the battle driver every n frames.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "PichuChaseLeftovers")

local TRACE = tonumber(os.getenv("PW_PL_TRACE") or "")
local TALK_FIRST = os.getenv("PW_PL_TALK_FIRST") ~= "0"

local PARTY_SIZE, BOX_SLOTS = 6, 14 * 30
local MAX_SPECIES_BITS = 0x7FF
local GRP_FOREST, MAP_FOREST = 35, 0                         -- MAP_VIRIDIAN_FOREST
local GRP_B2F, MAP_B2F = 35, 3                               -- MAP_MT_MOON_B2F
local HUB = { 100, 0, 16, 4 }
local ROUTE2 = { g = 37, m = 20 }
local NORTH_GATE = { g = 49, m = 3 }
local FOREST = { g = GRP_FOREST, m = MAP_FOREST }
local LOCALID_PICHU = 13
local SPOTS = { { 20, 59 }, { 27, 24 }, { 40, 5 } }          -- south sand, middle sand, northern flowers
local FLAG_CAUGHT_CELEBI, FLAG_TEMP_1 = 0x608E, 0x1
local VAR_CHASE = 0xA065                                     -- VAR_VIRIDIAN_FOREST_PICHU_CHASE
local VAR_MIGUEL = 0x408B                                    -- VAR_MAP_SCENE_MT_MOON_B2F
local REGION_VARS_START = 0xA000
local MIGUEL_BIT = 1175 - 1096                               -- TRAINER_SUPER_NERD_MIGUEL - KANTO_TRAINER_ID_OFFSET
local TEMPLATES, TEMPLATE_STRIDE = 3988, 24                  -- SaveBlock1.objectEventTemplates
local USM_ICO_PARTY, USM_ICO_BAG = 1, 2
local FLAG_JOHTO_BASE = 0x6000
local REGION_KANTO = 1
local VAR_REPEL_STEP_COUNT = 0x4021
local POCKET_ITEMS, POCKET_BALLS = 0, 1
local ITEM_MASTER_BALL, ITEM_ESCAPE_ROPE, ITEM_HUB_RETURN = 4, 120, 893
local SP = { PICHU = 1023 }
local MV = { SWIFT = 129, FLY = 19, DIG = 91, TELEPORT = 100 }
local ROW = { FLY = 1, DIG = 2, TELEPORT = 3 }               -- party action rows of the lead's field moves
local OUT = { WON = 1, LOST = 2, DREW = 3, RAN = 4, TELEPORTED = 5, CAUGHT = 7 }
local MAPSECTYPE_CITY_CANFLY = 2
local HEAL_LOCATION_VIRIDIAN_CITY = 24
local VIRIDIAN = { g = 37, m = 1 }
local OPT_TEXT_INSTANT, OPT_BATTLE_STYLE_SET = 3, 1 << 9
local ST_WAIT_PRESS = 3

-- ---- Pokemon decoding ---------------------------------------------------------------------------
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

local function partySane()
  local n, bad = partyCount(), {}
  if n < 1 or n > PARTY_SIZE then bad[#bad + 1] = "count=" .. n end
  for s = 0, PARTY_SIZE - 1 do
    local m = monAt(partyAddr(s))
    if m.present then
      if s >= n then bad[#bad + 1] = "slot" .. s .. " above count" end
      if m.bad or not m.checksumOk then bad[#bad + 1] = "slot" .. s .. " corrupt" end
      local hp, mx = F.r16(partyAddr(s) + S.Pokemon.hp), F.r16(partyAddr(s) + S.Pokemon.maxHP)
      if mx == 0 or hp > mx then bad[#bad + 1] = string.format("slot%d hp=%d/%d", s, hp, mx) end
    elseif s < n then
      bad[#bad + 1] = "slot" .. s .. " empty below count"
    end
  end
  return #bad == 0, (#bad == 0 and ("n=" .. n) or table.concat(bad, "; "))
end

local function census()
  local c = { total = 0, dups = 0, pids = {}, bad = 0, target = 0 }
  local function add(a, where)
    local m = monAt(a)
    if m.present then
      c.total = c.total + 1
      if c.pids[m.pid] then c.dups = c.dups + 1 end
      c.pids[m.pid] = m.species
      if m.species == SP.PICHU then c.target = c.target + 1; c.targetWhere = where end
      if not m.checksumOk or m.bad then c.bad = c.bad + 1 end
    end
  end
  for s = 0, PARTY_SIZE - 1 do add(partyAddr(s), "party" .. s) end
  for s = 0, BOX_SLOTS - 1 do add(boxAddr(s), "box" .. s) end
  return c
end

-- ---- setup helpers ------------------------------------------------------------------------------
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
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b); F.idle(20)
end
local function addItem(id, qty)
  local b = { 0x44 }; le16(b, id); le16(b, qty); b[#b + 1] = 0x02
  runScript(b); F.idle(10)
end
local function setVar(id, v)
  local b = { 0x16 }; le16(b, id); le16(b, v); b[#b + 1] = 0x02
  runScript(b); F.idle(8)
end
local function flagAddr(id)
  if id >= 0x6000 then return F.sb3() + S.SaveBlock3.johtoFlags + ((id - FLAG_JOHTO_BASE) // 8) end
  return F.sb1() + S.SaveBlock1.flags + (id // 8)
end
local function flagGet(id) return (F.r8(flagAddr(id)) & (1 << (id % 8))) ~= 0 end
local function flagSet(id, on)
  local a, m = flagAddr(id), 1 << (id % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function varSet(id, v) F.w16(F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2, v) end
local function encKey() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function ropeFirst(qty)
  local ptr = F.r32(S.gBagPockets + POCKET_ITEMS * S.BagPocket.stride)
  for s = 0, F.pocketCap(POCKET_ITEMS) - 1 do F.w16(ptr + s * 4, 0); F.w16(ptr + s * 4 + 2, encKey()) end
  F.w16(ptr, ITEM_ESCAPE_ROPE); F.w16(ptr + 2, qty ~ encKey())
end
local function options() return F.r16(F.sb2() + S.SaveBlock2.optionsU16) end
local function setTextSpeed(v) F.w16(F.sb2() + S.SaveBlock2.optionsU16, (options() & ~7) | v) end
local function setBattleStyleSet(on)
  F.w16(F.sb2() + S.SaveBlock2.optionsU16, on and (options() | OPT_BATTLE_STYLE_SET) or (options() & ~OPT_BATTLE_STYLE_SET))
end

-- ---- the two vars and Miguel's flag --------------------------------------------------------------
local function chaseVar() return F.r16(F.sb3() + S.SaveBlock3.regionVars + (VAR_CHASE - REGION_VARS_START) * 2) end
local function miguelVar() return F.r16(F.sb1() + S.SaveBlock1.vars + (VAR_MIGUEL - 0x4000) * 2) end
local function miguelFlagAddr() return F.sb3() + S.SaveBlock3.kantoTrainerFlags + MIGUEL_BIT // 8 end
local function miguelBeaten() return (F.r8(miguelFlagAddr()) & (1 << (MIGUEL_BIT % 8))) ~= 0 end
local function setMiguelBeaten(on)
  local a, m = miguelFlagAddr(), 1 << (MIGUEL_BIT % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function state() return string.format("chase=%d miguelVar=%d miguelBeaten=%s", chaseVar(), miguelVar(), tostring(miguelBeaten())) end

-- ---- field --------------------------------------------------------------------------------------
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
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function inForest() return F.grp() == GRP_FOREST and F.mapn() == MAP_FOREST end
local function mapIs(t) return F.grp() == t.g and F.mapn() == t.m end
local function warp(group, num, x, y, tag)
  local b = { 0x39, group, num, 0xFF }; le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 900 do
    F.idle(1)
    local px, py = F.pos()
    if F.ow() and F.grp() == group and F.mapn() == num and px == x and py == y and scriptStatus() ~= 0 then break end
  end
  F.idle(60)
  F.w32(S.gCurrentRegion, REGION_KANTO)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_KANTO)
  local px, py = F.pos()
  local ok = F.grp() == group and F.mapn() == num and px == x and py == y
  if not ok then F.L(string.format("  warp %s landed %s", tag or "", where())) end
  return ok
end
local function toHub(tag) return warp(HUB[1], HUB[2], HUB[3], HUB[4], tag) end
local function objectByLocalId(id)
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1 and F.r8(b + S.ObjectEvent.localId) == id then
      return { x = F.rs16(b + 0x10) - 7, y = F.rs16(b + 0x12) - 7 }
    end
  end
  return nil
end
local function pichu() return objectByLocalId(LOCALID_PICHU) end
local function templateXY()
  local t = F.sb1() + TEMPLATES + (LOCALID_PICHU - 1) * TEMPLATE_STRIDE
  return F.r8(t), F.rs16(t + 4), F.rs16(t + 6)
end
local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function debugWarp(t, w, tag)
  local gh, gt, go = d(t.g)
  local mh, mt, mo = d(t.m)
  local wh, wt, wo = d(w)
  return F.warpTo(gh, gt, go, mh, mt, mo, wh, wt, wo, t.g, t.m, tag) and waitControl(600)
end
-- Hold a direction until the map changes and the player has control again.
local function through(dir, dest, tag)
  for _ = 1, 6 do
    F.press(dir, 16)
    for _ = 1, 120 do
      if mapIs(dest) and hasControl() then F.idle(20); return true end
      F.idle(2)
    end
  end
  F.shot(tag .. "_nowarp")
  return false
end
-- From Route 2's arrow cell through the north gate into the forest, all on foot.
local function walkIn(tag)
  return through("Down", NORTH_GATE, tag .. "_gate") and F.route({ { 7, 10 } }, tag .. "_gatewalk")
    and through("Down", FOREST, tag .. "_forest")
end
-- The landing must be ground: a step off it moves the player and a step back returns.
local function walkable(tag)
  local x0, y0 = F.pos()
  for _, pair in ipairs({ { "Left", "Right" }, { "Right", "Left" }, { "Up", "Down" }, { "Down", "Up" } }) do
    local g, m = F.grp(), F.mapn()
    if F.step(pair[1]) then
      local moved = F.grp() == g and F.mapn() == m
      F.step(pair[2])
      local x, y = F.pos()
      if moved and x == x0 and y == y0 then return true end
    end
  end
  F.shot(tag .. "_stuck")
  return false
end

-- ---- battle driver (PichuChaseStress.lua's, without the mash and the victory-catch parts) --------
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
local function ctl() return F.r32(S.gBattlerControllerFuncs) & ~1 end
local function actionReady()
  local fn = ctl()
  for _, p in ipairs(S.ActionInputFunctions) do if fn == (p & ~1) then return true end end
  return false
end
local function moveMenu() return ctl() == (S.HandleInputChooseMove & ~1) end
local function yesNoUp() return ctl() == (S.PlayerHandleYesNoInput & ~1) end
local function inBag() local c = F.cb2(); return c == (S.CB2_Bag & ~1) or c == (S.CB2_BagMenuRun & ~1) end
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
local function quadKey(cur, want)
  if cur == want then return "A" end
  if ((cur ~ want) & 1) ~= 0 then return (want & 1) ~= 0 and "Right" or "Left" end
  return (want & 2) ~= 0 and "Down" or "Up"
end
-- `o.move(r)` -> move slot for this turn, "run" or "bag". Ends when the player has control again.
local function drive(o)
  local r = { texts = {}, bagVisits = 0, crash = false, frozen = false, field = false, turns = 0 }
  local lastVb, stall, pending, lastText = vblank(), 0, nil, ""
  local bagKeys, partyKey, wasBag, wasAction, bagNext = nil, nil, false, false, 0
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
      if F.outcome() ~= 0 then r.outcome = F.outcome() end
      local t = decode(S.gDisplayedStringBattle, 400)
      if t ~= lastText then lastText = t; r.texts[#r.texts + 1] = t end
    end
    if r.sawBattle and hasControl() then r.field = true; break end
    local bag = inBag()
    if bag and not wasBag then
      r.bagVisits = r.bagVisits + 1
      bagKeys = { "A", "A" }
      bagNext = i + 90
    end
    wasBag = bag
    if TRACE and i % TRACE == 0 then
      F.L(string.format("  t%d cb2=%08X ctl=%08X ar=%s mm=%s key=%s text=%s", i, F.cb2(), ctl(), tostring(actionReady()),
        tostring(moveMenu()), tostring(pending), lastText:sub(1, 60)))
    end
    if i % 10 == 0 then
      local key
      local cmd = battle and curCmd() or nil
      if not r.sawBattle then
        key = "A"
      elseif bag then
        if i >= bagNext and F.r8(S.gBagPosition + 5) ~= POCKET_BALLS then key = "Right"; bagNext = i + 40
        elseif i >= bagNext then key = table.remove(bagKeys, 1) or "B"; bagNext = i + 40 end
      elseif F.cb2() == (S.CB2_UpdatePartyMenu & ~1) then
        partyKey = partyKey or F.forcedSwitchKeys()
        key = partyKey()
      elseif not battle then
        key = "A"
      elseif yesNoUp() then
        key = "A"
      elseif actionReady() then
        if not wasAction then
          r.turns = r.turns + 1; r.want = o.move(r)
          if o.shotMenu and r.turns == 1 then F.idle(20); F.shot(o.tag .. "_menu") end
        end
        local want = r.want
        key = quadKey(F.r8(S.gActionSelectionCursor), want == "run" and 3 or (want == "bag" and 1 or 0))
      elseif moveMenu() then
        key = type(r.want) == "number" and quadKey(F.r8(S.gMoveSelectionCursor), r.want) or "B"
      elseif cmd == "nick" and F.r8(S.gBattleCommunication) == 1 then
        key = "B"
      elseif cmd == "give" and F.r8(S.gBattleCommunication) == 2 then
        key = (F.r8(S.gBattleCommunication + 1) ~= 1) and "Down" or "A"
      elseif F.r8(S.sLevelUpSummaryState) == ST_WAIT_PRESS then
        key = "A"
      else
        key = "B"
      end
      wasAction = battle and actionReady()
      pending = key
    end
    if pending and i % 10 < 2 then joypad.set({ [pending] = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return r
end
local function pageToControl()
  for _ = 1, 40 do
    if hasControl() then return true end
    F.press("A", 2); F.idle(20)
  end
  return hasControl()
end

-- ---- the chase ----------------------------------------------------------------------------------
-- Leave the forest and come back beside spot `n`, so ON_TRANSITION places the Pichu.
local function enterBeside(n, tag)
  toHub(tag .. " out")
  local ok = warp(GRP_FOREST, MAP_FOREST, SPOTS[n][1] - 2, SPOTS[n][2], tag .. " in")
  varSet(VAR_REPEL_STEP_COUNT, 250)
  F.idle(30)
  F.step("Right"); F.idle(10)
  local x, y = F.pos()
  return ok and x == SPOTS[n][1] - 1 and y == SPOTS[n][2]
end

local function invariants(tag, before, caught)
  F.check(tag .. ": no crash", not F.reportCrash(tag))
  F.check(tag .. ": the player has control", waitControl(900), where())
  local ok, detail = partySane()
  F.check(tag .. ": party decodes cleanly", ok, detail)
  local after = census()
  F.check(tag .. (caught and ": one Pichu more, nothing duplicated or lost" or ": party and PC unchanged"),
    after.total == before.total + (caught and 1 or 0) and after.dups == before.dups and after.bad == 0
      and after.target == before.target + (caught and 1 or 0),
    string.format("before=%d after=%d dups=%d/%d bad=%d pichu=%d at %s", before.total, after.total, before.dups,
      after.dups, after.bad, after.target, tostring(after.targetWhere)))
  return after
end

-- Talk with A until control returns or a battle starts; collects the field text.
local function talk(tag)
  local texts, last = {}, ""
  F.press("A", 2); F.idle(6)
  local started = scriptStatus() == 0 or F.r8(S.sLockFieldControls) ~= 0
  if not started then return texts, false, false end
  for _ = 1, 400 do
    if inBattle() then return texts, true, true end
    local t = decode(S.gStringVar4, 300)
    if t ~= last then last = t; texts[#texts + 1] = t end
    if hasControl() then break end
    F.press("A", 2); F.idle(10)
  end
  return texts, false, true
end
local function said(texts, needle)
  for _, t in ipairs(texts) do if t:find(needle, 1, true) then return true end end
  return false
end

-- The Pichu stands on spot `n` (nil: nowhere) as object, saved template and hide flag.
local function placed(tag, n)
  local p = pichu()
  local lid, tx, ty = templateXY()
  local detail = string.format("object=%s template lid%d (%d,%d) temp=%s %s", p and string.format("(%d,%d)", p.x, p.y) or "none",
    lid, tx, ty, tostring(flagGet(FLAG_TEMP_1)), state())
  if n then
    return F.check(tag .. ": the Pichu stands on spot " .. n, p ~= nil and p.x == SPOTS[n][1] and p.y == SPOTS[n][2]
      and lid == LOCALID_PICHU and tx == SPOTS[n][1] and ty == SPOTS[n][2] and not flagGet(FLAG_TEMP_1), detail)
  end
  return F.check(tag .. ": no Pichu, its hide flag set", p == nil and flagGet(FLAG_TEMP_1), detail)
end
-- Come back to the forest: the Pichu is on spot `n` (nil: caught) and on neither other spot.
local function onlyAt(tag, n)
  for k = 1, 3 do
    if k ~= n then
      enterBeside(k, tag)
      F.check(tag .. ": spot " .. k .. " is empty", pichu() == nil, state())
    end
  end
  if n then
    F.check(tag .. ": back beside spot " .. n, enterBeside(n, tag), where())
    placed(tag, n)
    F.idle(20); F.shot(tag:gsub("[ :]", "_") .. "_back")
  else
    F.check(tag .. ": hide flag set after the catch", flagGet(FLAG_TEMP_1), state())
  end
end

-- One hint step: the Pichu at spot `n` hops away to spot `n + 1`.
local function hint(n, tag)
  local before = census()
  if not placed(tag, n) then F.shot(tag:gsub(" ", "_") .. "_missing"); return false end
  local texts, battle, started = talk(tag)
  F.check(tag .. ": it answered with the hint", started and not battle
    and said(texts, n == 1 and "sand in the middle" or "flowers"), table.concat(texts, " | "))
  invariants(tag, before, false)
  F.idle(30); F.shot(tag:gsub(" ", "_") .. "_after")
  local lid, tx, ty = templateXY()
  local q = pichu()
  F.check(tag .. ": the chase moved on one step and nothing is left behind", chaseVar() == n and lid == LOCALID_PICHU
    and tx == SPOTS[n + 1][1] and ty == SPOTS[n + 1][2] and not flagGet(FLAG_TEMP_1)
    and (q == nil or (q.x == SPOTS[n + 1][1] and q.y == SPOTS[n + 1][2])),
    string.format("var=%d template lid%d (%d,%d) object=%s", chaseVar(), lid, tx, ty, q and string.format("(%d,%d)", q.x, q.y) or "none"))
  return true
end

-- The battle at the flowers. `o` is a drive() plan.
local function playWith(tag, o, expect)
  local before = census()
  if not placed(tag, 3) then F.shot(tag .. "_missing"); return nil end
  o.tag = tag
  local r = drive(o)
  F.L(string.format("  drive: outcome=%s turns=%d bag=%d field=%s crash=%s frozen=%s", tostring(r.outcome), r.turns,
    r.bagVisits, tostring(r.field), tostring(r.crash), tostring(r.frozen)))
  F.check(tag .. ": no freeze, back on the field", not r.crash and not r.frozen and r.field)
  if expect then F.check(tag .. ": outcome is " .. expect, r.outcome == OUT[expect], "outcome=" .. tostring(r.outcome)) end
  pageToControl()
  r.caught = r.outcome == OUT.CAUGHT
  r.after = invariants(tag, before, r.caught)
  F.idle(30); F.shot(tag .. "_after")
  return r
end

-- ---- ways out -----------------------------------------------------------------------------------
local function inPartyMenu()
  local c = F.cb2()
  return c == S.CB2_UpdatePartyMenu or c == S.CB2_InitPartyMenu or c == S.CB2_PartyMenuFromStartMenu
end
local function inFlyMap()
  local c = F.cb2()
  return c == S.CB2_FlyMap or c == S.CB2_OpenFlyMap
end
-- Wait until the player stands outside the forest with control.
local function landed(tag, frames)
  for i = 1, frames or 1500 do
    if not inForest() and hasControl() then break end
    if i % 60 == 0 and F.reportCrash(tag) then return false end
    if i % 20 == 0 then F.press("B", 2) else F.idle(2) end   -- "used the Escape Rope" waits for a button
  end
  local ok = not inForest() and waitControl(600)
  F.idle(40)
  F.shot(tag:gsub("[ :]", "_") .. "_landed")
  return ok
end
local function escapeRope(tag)
  F.w8(S.gBagPosition + 5, POCKET_ITEMS)
  F.w16(S.gBagPosition + 8 + POCKET_ITEMS * 2, 0)
  F.w16(S.gBagPosition + 18 + POCKET_ITEMS * 2, 0)
  waitControl(300)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_BAG) then return false end
  F.press("A", 2)
  for _ = 1, 150 do if F.cb2() == (S.CB2_BagMenuRun & ~1) then break end; F.idle(2) end
  F.idle(40)
  F.press("A", 2); F.idle(40)
  F.press("A", 2); F.idle(90)
  return landed(tag)
end
local function openParty(tag)
  waitControl(300)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_PARTY) then return false end
  F.press("A", 3)
  for _ = 1, 240 do F.idle(4); if inPartyMenu() then break end end
  F.idle(40)
  if not inPartyMenu() then return false end
  F.press("A", 3); F.idle(50)
  return true
end
local shotActions = false
local function fieldMove(row, tag)
  if not openParty(tag) then return false end
  for _ = 1, row do F.press("Down", 2); F.idle(12) end
  if not shotActions then shotActions = true; F.shot("party_actions") end
  F.press("A", 3); F.idle(60)
  for _ = 1, 20 do
    if not inPartyMenu() then break end
    F.press("Up", 2); F.idle(6); F.press("A", 2); F.idle(30)
  end
  return landed(tag)
end
local function flyMapInfo()
  local p = F.r32(S.sRegionMap)
  if p < 0x02000000 or p >= 0x02040000 then return { sec = -1, typ = -1, cx = -1, cy = -1 } end
  return { sec = F.r16(p), typ = F.r8(p + 2), cx = F.r16(p + 0x54), cy = F.r16(p + 0x56) }
end
local function fly(tag)
  if not openParty(tag) then return false end
  for _ = 1, ROW.FLY do F.press("Down", 2); F.idle(12) end
  F.press("A", 3)
  for _ = 1, 400 do F.idle(4); if inFlyMap() then break end end
  if not inFlyMap() then F.shot(tag:gsub("[ :]", "_") .. "_noflymap"); return false end
  F.idle(60)
  local info = flyMapInfo()
  F.L(string.format("  %s: fly map opens on sec=%d type=%d cursor=(%d,%d)", tag, info.sec, info.typ, info.cx, info.cy))
  -- Viridian City is two cells south of the forest on the Kanto map.
  for _ = 1, 6 do
    if info.typ == MAPSECTYPE_CITY_CANFLY then break end
    F.press("Down", 2); F.idle(24)
    info = flyMapInfo()
  end
  F.L(string.format("  %s: flying to sec=%d type=%d cursor=(%d,%d)", tag, info.sec, info.typ, info.cx, info.cy))
  if not F.plFlyShot then F.plFlyShot = true; F.shot("fly_map") end
  if info.typ ~= MAPSECTYPE_CITY_CANFLY then return false end
  for _ = 1, 10 do
    if not inFlyMap() then break end
    F.press("A", 3); F.idle(40)
  end
  return landed(tag, 2500)
end
local function yesNoActive()
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    local fn = F.r32(a + S.Task.func) & 0xFFFFFFFE
    if F.r8(a + S.Task.isActive) ~= 0 and (fn == S.Task_HandleYesNoInput or fn == S.Task_CallYesOrNoCallback) then return true end
  end
  return false
end
local function hubPass(tag)
  waitControl(300)
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_HUB_RETURN)
  F.press("Select", 2); F.idle(60)
  if not F.plHubShot then F.plHubShot = true; F.shot("hub_pass_prompt") end
  -- Page the confirm text with A; once the Yes/No is up, put the cursor on YES and take it.
  local asked = false
  for _ = 1, 40 do
    if yesNoActive() then asked = true; break end
    if hasControl() then break end
    F.press("A", 2); F.idle(30)
  end
  if not asked then return false end
  F.idle(12)
  for _ = 1, 4 do
    if F.mcur() == 0 then break end
    F.press("Up", 2); F.idle(12)
  end
  F.press("A", 2); F.idle(30)
  return landed(tag) and F.grp() == HUB[1]
end

-- One exit: `how()` leaves the forest; then the chase var, the party and the return are checked.
-- `spot`: where the Pichu must be on coming back (nil: caught, false: checked by the caller).
local function leave(tag, how, wantVar, spot, landMap)
  local before = census()
  local hadPichu = pichu() ~= nil
  local ok = how(tag)
  F.L(string.format("  %s: a Pichu object was loaded=%s, landed %s", tag, tostring(hadPichu), where()))
  F.check(tag .. ": left the forest", ok and not inForest(), where())
  if landMap then F.check(tag .. ": lands on " .. (landMap == ROUTE2 and "Route 2" or "Viridian City"), mapIs(landMap), where()) end
  invariants(tag, before, false)
  F.check(tag .. ": the landing is walkable ground", walkable(tag:gsub("[ :]", "_")), where())
  F.check(tag .. ": the chase var is unchanged", chaseVar() == wantVar and miguelVar() == 0, state())
  if spot ~= false then onlyAt(tag, spot) end
end

-- ---- Miguel on Mt. Moon B2F ---------------------------------------------------------------------
-- Walk onto his trigger cell. Unbeaten, his forced battle must fire; beaten, nothing may start.
local function miguel(tag)
  local wasBeaten = miguelBeaten()
  local chase0 = chaseVar()
  runScript({ 0x25, 0, 0, 0x02 }); F.idle(10)              -- setup: special HealPlayerParty refills PP between his battles
  F.step("Left"); F.idle(4)
  F.step("Left"); F.idle(20)
  local fired = not hasControl()
  F.check(tag .. (wasBeaten and ": beaten Miguel's trigger stays quiet" or ": unbeaten Miguel's forced battle fires"),
    fired == not wasBeaten, string.format("fired=%s at %s %s", tostring(fired), where(), state()))
  if not F.plMiguelShot then F.plMiguelShot = true; F.idle(30); F.shot("miguel_trigger") end
  if not fired then
    F.face("Left"); F.idle(10); F.press("A", 2); F.idle(10)
  end
  local battle = false
  if fired or not wasBeaten then
    local r = drive({ tag = tag:gsub("[ :]", "_"), move = function() return 0 end })
    battle = r.sawBattle
    pageToControl()
    F.check(tag .. ": Miguel is beaten, his var is 1", r.field and r.outcome == OUT.WON and miguelBeaten() and miguelVar() == 1,
      string.format("outcome=%s %s", tostring(r.outcome), state()))
  else
    for _ = 1, 60 do
      if inBattle() then battle = true; break end
      if hasControl() then break end
      F.press("A", 2); F.idle(12)
    end
    if battle then drive({ tag = tag:gsub("[ :]", "_"), move = function() return 0 end }); pageToControl() end
    F.check(tag .. ": talking to beaten Miguel starts no battle and keeps his var", not battle and miguelBeaten() and miguelVar() == 1, state())
  end
  F.check(tag .. ": Miguel's scene leaves the chase var alone, control returns", waitControl(600) and chaseVar() == chase0, state())
end

-- What a save holding shared var `v`, Miguel flag `f` and chase var `c` must become: Miguel's
-- scene only ever writes 0 and 1, and 1 only with his flag set, so anything else was the chase.
local function expected(v, f, c)
  if v == 0 then return { chase = c, mig = 0 } end
  if not f then return { chase = v, mig = 0 } end
  if v >= 2 then return { chase = v, mig = 1 } end
  return { chase = c, mig = 1 }
end
local function varsAre(tag, exp)
  return F.check(tag, chaseVar() == exp.chase and miguelVar() == exp.mig,
    string.format("want chase=%d miguelVar=%d, got %s", exp.chase, exp.mig, state()))
end
local function forestVisit(tag, exp)
  local spot = exp.chase < 3 and (exp.chase + 1) or nil
  for pass = 1, 2 do
    local t = tag .. (pass == 1 and " forest" or " forest again")
    F.check(t .. ": arrived", enterBeside(spot or 3, t), where())
    varsAre(t .. ": both vars", exp)
    placed(t, spot)
    if pass == 1 then F.idle(20); F.shot(t:gsub("[ :]", "_")) end
  end
  if spot then
    local other = spot % 3 + 1
    enterBeside(other, tag)
    F.check(tag .. " forest: spot " .. other .. " is empty", pichu() == nil, state())
  end
end
local function moonVisit(tag, exp)
  for pass = 1, 2 do
    local t = tag .. (pass == 1 and " moon" or " moon again")
    toHub(t)
    F.check(t .. ": arrived", warp(GRP_B2F, MAP_B2F, 16, 11, t), where())
    varsAre(t .. ": both vars", exp)
  end
  miguel(tag .. " moon")
  exp.mig = 1
end
-- `reset()` puts the game back in the state under test before each order.
local function bothOrders(tag, reset)
  local exp = reset()
  if not exp then return end
  forestVisit(tag .. " F>M", exp)
  moonVisit(tag .. " F>M", exp)
  forestVisit(tag .. " F>M after Miguel", exp)
  exp = reset()
  if not exp then return end
  moonVisit(tag .. " M>F", exp)
  forestVisit(tag .. " M>F", exp)
end

local function softReset()
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
end

-- ---- a real old save ----------------------------------------------------------------------------
local function realSave()
  local v, f, c = miguelVar(), miguelBeaten(), chaseVar()
  local savedInForest = inForest()
  F.L(string.format("REAL SAVE: shared var=%d miguelBeaten=%s chase var=%d at %s", v, tostring(f), c, where()))
  local exp0 = expected(v, f, c)
  F.check("old save: Continue reaches the field with control", waitControl(900) and not F.reportCrash("continue"), where())
  local ok, detail = partySane()
  F.check("old save: party decodes cleanly", ok, detail)
  F.check("old save: both vars are in range", c <= 3 and v <= 3, state())
  if F.grp() == 35 and (F.mapn() == 0 or F.mapn() == 3) then
    -- Continue on either map runs the split at once: no chase progress is left in Miguel's var.
    local unsplit = (not f and v >= 1) or (f and v >= 2)
    F.check("old save on the forest or Mt. Moon B2F: the shared var is split on Continue", not unsplit, state())
  end
  if savedInForest then
    F.idle(60); F.shot("continue_in_forest")
    local p = pichu()
    local lid, tx, ty = templateXY()
    F.L(string.format("  continue: pichu object=%s template lid%d (%d,%d) temp=%s", p and string.format("(%d,%d)", p.x, p.y) or "none",
      lid, tx, ty, tostring(flagGet(FLAG_TEMP_1))))
    F.check("old save in the forest: no object spawned from an empty slot", objectByLocalId(0) == nil)
    F.check("old save in the forest: a Pichu, if any, stands on one of its three spots",
      p == nil or (p.x == SPOTS[1][1] and p.y == SPOTS[1][2]) or (p.x == SPOTS[2][1] and p.y == SPOTS[2][2])
        or (p.x == SPOTS[3][1] and p.y == SPOTS[3][2]))
    F.check("old save in the forest: the field is walkable", walkable("continue"), where())
    if TALK_FIRST and p then
      -- Before any transition the split has not run. The Pichu must still act its real progress.
      local texts, battle = talk("talk first")
      F.L("  talk first: " .. table.concat(texts, " | ") .. " battle=" .. tostring(battle))
      if exp0.chase == 2 then
        F.check("talk before leaving: at the flowers it battles", battle, table.concat(texts, " | "))
      else
        F.check("talk before leaving: it gives the hint for its real spot",
          not battle and said(texts, exp0.chase == 0 and "sand in the middle" or "flowers"), table.concat(texts, " | "))
      end
      if battle then drive({ tag = "talk_first", move = function() return "run" end }) end
      pageToControl()
      F.idle(30); F.shot("talk_first_after")
      F.L("  talk first: after " .. state())
      return
    end
  end
  if TALK_FIRST and F.grp() == GRP_B2F and F.mapn() == MAP_B2F then
    -- Saved beside Miguel: before any transition his scene must still act its real state, and
    -- the chase progress must survive it.
    miguel("moon save, Miguel first")
    forestVisit("moon save, Miguel first", { chase = exp0.chase, mig = 1 })
    return
  end
  local first = true
  bothOrders("old save", function()
    if not first then
      softReset()
      if not F.check("old save: Continue again after a soft reset", F.boot(nil, true) and waitControl(900), where()) then return nil end
      F.idle(60)
    end
    first = false
    return expected(v, f, c)
  end)
  -- The chase carries on from where it really was.
  softReset()
  if not F.check("old save: Continue for the next chase step", F.boot(nil, true) and waitControl(900), where()) then return end
  F.idle(60)
  if exp0.chase < 2 then
    enterBeside(exp0.chase + 1, "next step")
    hint(exp0.chase + 1, "old save hint " .. (exp0.chase + 1))
  elseif exp0.chase == 2 then
    enterBeside(3, "next step")
    local r = playWith("old_save_run", { move = function() return "run" end }, "RAN")
    if r then F.check("old save: after running the Pichu stays at the flowers", pichu() ~= nil and chaseVar() == 2, state()) end
  else
    enterBeside(3, "next step")
    placed("old save: caught", nil)
  end
end

-- ---- a fresh game -------------------------------------------------------------------------------
local function fresh()
  for _, id in ipairs({ 0xDCF, 0x51, 0x63F8, 0x94F, 0x95F, 0x63FC, 0x63FD, 0x948, 0x949, 0x61E5, 0x956, 0x63FF,
                        0xD41, 0xD42 }) do flagSet(id, true) end
  for id = 0xA4B, 0xA52 do flagSet(id, true) end             -- Kanto badges: field moves, an obedient Lv. 100
  F.w8(F.sb2() + S.SaveBlock2.introDoneBits, 7)
  setTextSpeed(OPT_TEXT_INSTANT); setBattleStyleSet(false)
  giveMon(9, 100, { MV.SWIFT, MV.FLY, MV.DIG, MV.TELEPORT })
  addItem(ITEM_MASTER_BALL, 3)
  addItem(ITEM_HUB_RETURN, 1)
  ropeFirst(20)
  runScript({ 0x9F, HEAL_LOCATION_VIRIDIAN_CITY, 0, 0x02 }); F.idle(8)   -- setrespawn: Teleport has a Kanto target
  flagSet(FLAG_CAUGHT_CELEBI, true)
  waitControl(600)
  F.check("setup: one Lv. 100 lead, chase not started", partyCount() == 1 and chaseVar() == 0 and miguelVar() == 0, state())

  -- Walk in from Route 2 so the Escape Rope and Dig have a real way out.
  local ok = debugWarp(ROUTE2, 0, "route2") and walkIn("first")
  if not F.check("walked from Route 2 into Viridian Forest", ok, where()) then return end

  -- 1. After the first hint (Instant text).
  F.check("beside the south sand", enterBeside(1, "first"), where())
  hint(1, "hint 1 instant")
  leave("rope after hint 1", escapeRope, 1, false, ROUTE2)
  -- Back in on foot: the template and the flag are right before the Pichu is in sight.
  ok = debugWarp(ROUTE2, 0, "route2_back") and walkIn("back")
  F.check("walked back in after the rope", ok, where())
  local lid, tx, ty = templateXY()
  F.check("walked back in: the Pichu waits on the middle sand", chaseVar() == 1 and lid == LOCALID_PICHU and tx == SPOTS[2][1]
    and ty == SPOTS[2][2] and not flagGet(FLAG_TEMP_1), string.format("lid%d (%d,%d) %s", lid, tx, ty, state()))
  onlyAt("back on foot", 2)
  leave("dig beside it (1)", function(t) return fieldMove(ROW.DIG, t) end, 1, 2, ROUTE2)
  leave("teleport beside it (1)", function(t) return fieldMove(ROW.TELEPORT, t) end, 1, 2, VIRIDIAN)
  leave("fly beside it (1)", fly, 1, 2, VIRIDIAN)
  leave("hub pass beside it (1)", hubPass, 1, 2)

  -- 2. After the second hint (slow text).
  setTextSpeed(0)
  hint(2, "hint 2 slow")
  setTextSpeed(OPT_TEXT_INSTANT)
  leave("rope after hint 2", escapeRope, 2, 3)
  leave("dig beside it (2)", function(t) return fieldMove(ROW.DIG, t) end, 2, 3)
  leave("teleport beside it (2)", function(t) return fieldMove(ROW.TELEPORT, t) end, 2, 3)
  leave("fly beside it (2)", fly, 2, 3)
  leave("hub pass beside it (2)", hubPass, 2, 3)

  -- 3. At the flowers. Set style, Instant text: run, then a rope right beside it.
  setBattleStyleSet(true)
  local r = playWith("run_set", { move = function() return "run" end, shotMenu = true }, "RAN")
  if r then F.check("run (Set): the Pichu stays and the chase holds", pichu() ~= nil and chaseVar() == 2, state()) end
  leave("rope after running", escapeRope, 2, 3)
  -- Teleport as a move in the battle: it must not count as a win.
  r = playWith("teleport_move", { move = function(rr) return rr.turns == 1 and 3 or "run" end })
  if r then
    F.L("  teleport move: outcome=" .. tostring(r.outcome))
    F.check("teleport move: the battle ended without a win", r.outcome == OUT.TELEPORTED or r.outcome == OUT.RAN, "outcome=" .. tostring(r.outcome))
    F.check("teleport move: the chase holds and control is back in the forest or outside it", chaseVar() == 2, state() .. " " .. where())
  end
  onlyAt("after the teleport move", 3)
  -- Shift style: knock it out, then Teleport away from the empty flowers.
  setBattleStyleSet(false)
  r = playWith("faint_shift", { move = function() return 0 end }, "WON")
  if r then F.check("faint (Shift): it is gone for now and the chase holds", pichu() == nil and chaseVar() == 2, state()) end
  leave("teleport after the knock-out", function(t) return fieldMove(ROW.TELEPORT, t) end, 2, 3)
  -- Set style: catch it, then Dig out. It never comes back.
  setBattleStyleSet(true)
  r = playWith("catch_set", { move = function() return "bag" end }, "CAUGHT")
  if r then F.check("catch (Set): the chase is over", chaseVar() == 3 and pichu() == nil, state()) end
  leave("dig after the catch", function(t) return fieldMove(ROW.DIG, t) end, 3, nil)
  F.check("options survive: Set style and Instant text still chosen", (options() & OPT_BATTLE_STYLE_SET) ~= 0 and (options() & 7) == OPT_TEXT_INSTANT,
    string.format("options=%04X", options()))
  setBattleStyleSet(false)

  -- 4. The var split on emulated shared-var saves: the three values are written here.
  local STATES = { { 0, false }, { 1, false }, { 2, false }, { 3, false }, { 1, true }, { 2, true }, { 3, true } }
  for _, st in ipairs(STATES) do
    local v, f = st[1], st[2]
    bothOrders(string.format("split v%d %s", v, f and "beaten" or "unbeaten"), function()
      toHub("split reset")
      setVar(VAR_CHASE, 0); setVar(VAR_MIGUEL, v); setMiguelBeaten(f)
      return expected(v, f, 0)
    end)
  end
  F.check("at the end: no crash, control, party intact", not F.reportCrash("end") and waitControl(600) and select(1, partySane()), where())
end

F.run(function()
  if not F.boot() then F.check("boot to overworld", false); F.finish(); return end
  findOpcodes()
  if flagGet(FLAG_CAUGHT_CELEBI) then realSave() else fresh() end
  F.finish()
end)

-- Rock Smash and the rod inside the Safari Zones, with the last ball and on the last step.
--
-- Rock Smash's battle starts from EventScript_RockSmash (special RockSmashWildEncounter, then
-- waitstate) and the rod's from Task_Fishing; neither spends a step. Each zone is entered through
-- its real counter, and every smash, cast, throw and prompt is real input:
--   rod (kanto, johto, hoenn)  the Super Rod is cast from SELECT on the zone's shore until a bite.
--     lastball   one ball left: the battle is a Safari battle, the throw brings the out-of-balls
--                prompt and NO ends the game at the entrance.
--     laststep   one step left: the cast spends no step, the battle is a Safari battle, RUN leaves
--                the last step, and the next step brings "Time's up!".
--   smash (Hoenn Safari Zone North and Northeast)  A on a breakable rock, YES: the rock is gone and
--                no step or ball is spent; the rocks are smashed in turn until one hides a Pokemon.
--                This ROM keeps a smashed rock gone for good, so each round of rocks is regrown by
--                clearing the save's cleared-obstacle bits (setup) before the warps respawn them.
--     lastball and laststep as for the rod, in each of the two areas.
-- After each ending: the entrance, no Safari game, the party and the Bag's Poke Balls intact, and a
-- walkable field.
--
-- Setup only builds the party (a Rattata with ROCK SMASH leads), gives the Super Rod and registers it
-- on SELECT, sets badges, money and the region, warps to the entrances and to the shore or a rock,
-- regrows smashed rocks, and lowers the ball or step count to one in RAM.
--
-- PW_SRR_ONLY=<text> runs matching names (for example "hoenn_rod_lastball", "north_smash_laststep").
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/SafariRockSmashRod.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "SafariRockSmashRod"
local F = require("lib").new(S, CASE)
local ONLY = os.getenv("PW_SRR_ONLY")

local REGION_KANTO, REGION_JOHTO, REGION_HOENN = 1, 2, 3
local SYS = 0x948
local FLAG_SYS_POKEMON_GET, FLAG_SYS_POKEDEX_GET = SYS, SYS + 1
local FLAG_SYS_SAFARI_MODE = 0x974
local ITEM_POKE_BALL, ITEM_SUPER_ROD, ITEM_POKEBLOCK_CASE = 1, 711, 722
local POCKET_POKE_BALLS = 1
local SPECIES_MEW, SPECIES_RATTATA = 151, 19
local MOVE_SURF, MOVE_SPLASH, MOVE_ROCK_SMASH = 57, 150, 249
local BATTLE_TYPE_SAFARI = 1 << 7
local B_OUTCOME_RAN, B_OUTCOME_CAUGHT, B_OUTCOME_NO_SAFARI_BALLS = 4, 7, 8
local ACT_BALL, ACT_RUN = 0, 3
local CONTEXT_RUNNING = 0
local FISHING_WAIT_FOR_A, FISHING_A_PRESS_NO_MINIGAME, FISHING_START_ENCOUNTER = 8, 9, 12
local MON_SIZE = S.Pokemon.size
local BADGES = { 0x94F, 0x950, 0x951, 0x952, 0x953, 0x954, 0x955, 0x956,
  0xA4B, 0xA4C, 0xA4D, 0xA4E, 0xA4F, 0xA50, 0xA51, 0xA52,
  0x63F8, 0x63F9, 0x63FA, 0x63FB, 0x63FC, 0x63FD, 0x63FE, 0x63FF }

local ZONES = {
  kanto = { name = "kanto", region = REGION_KANTO, entG = 45, entM = 0, zoneG = 35, zoneM = 63,
    warp = { 0, 4, 5, 0, 0, 0, 0, 0, 2 }, approach = { { 4, 4 } }, trigger = "Up",
    shore = { 35, 63, 17, 17, "Right" } },
  johto = { name = "johto", region = REGION_JOHTO, entG = 96, entM = 2, zoneG = 96, zoneM = 4,
    warp = { 0, 9, 6, 0, 0, 2, 0, 0, 1 }, approach = { { 9, 3 } }, trigger = "Up",
    shore = { 96, 6, 15, 14, "Right" } },
  hoenn = { name = "hoenn", region = REGION_HOENN, entG = 23, entM = 0, zoneG = 26, zoneM = 3,
    warp = { 0, 2, 3, 0, 0, 0, 0, 0, 2 }, approach = { { 14, 4 }, { 9, 4 } }, trigger = "Left",
    shore = { 26, 2, 19, 20, "Up" } },
}
-- Breakable rocks (src/data/maps/SafariZone_North*/map.json) and the cell below or beside each.
local ROCKS = {
  north = { g = 26, m = 1, list = { { 25, 10, 25, 11, "Up" }, { 25, 13, 25, 12, "Down" }, { 28, 14, 27, 14, "Right" },
    { 23, 6, 23, 7, "Up" }, { 20, 7, 20, 8, "Up" }, { 27, 7, 27, 8, "Up" } } },
  northeast = { g = 26, m = 12, list = { { 9, 7, 9, 8, "Up" }, { 12, 8, 12, 9, "Up" }, { 8, 10, 9, 10, "Left" },
    { 11, 11, 11, 12, "Up" }, { 8, 13, 9, 13, "Left" } } },
}

-- ---- memory -----------------------------------------------------------------------------------

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function on(g, m) return F.grp() == g and F.mapn() == m end
local function key32() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) end
local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ key32()) end
local function balls() return F.r8(S.gNumSafariBalls) end
local function steps() return F.r16(S.gSafariZoneStepCounter) end
local function flagAddr(n)
  if n >= 0x6000 then return F.sb3() + S.SaveBlock3.johtoFlags + (n - 0x6000) // 8 end
  return F.sb1() + S.SaveBlock1.flags + n // 8
end
local function flag(n) return (F.r8(flagAddr(n)) & (1 << (n % 8))) ~= 0 end
local function setFlagRaw(n) F.w8(flagAddr(n), F.r8(flagAddr(n)) | (1 << (n % 8))) end
local function safari() return flag(FLAG_SYS_SAFARI_MODE) end
local function setRegion(r)
  F.w32(S.gCurrentRegion, r)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, r)
end
local function partyCount() return F.r8(S.gPartiesCount) end
local function inBattle() return (F.cb2() & ~1) == (S.BattleMainCB2 & ~1) end
local function bagCount(item)
  local k = F.r16(F.sb2() + S.SaveBlock2.encryptionKey)
  local base = F.r32(S.gBagPockets + POCKET_POKE_BALLS * S.BagPocket.stride)
  for i = 0, F.pocketCap(POCKET_POKE_BALLS) - 1 do
    if F.r16(base + i * 4) == item then return F.r16(base + i * 4 + 2) ~ k end
  end
  return 0
end
local function partySig()
  local t = {}
  for i = 0, partyCount() - 1 do t[#t + 1] = string.format("%08X", F.r32(S.gParties + i * MON_SIZE)) end
  return table.concat(t, ",")
end
-- An active object standing on (x, y).
local function objectAt(x, y)
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) == 1 and F.rs16(o + S.ObjectEvent.x) - 7 == x and F.rs16(o + S.ObjectEvent.y) - 7 == y then
      return F.r8(o + S.ObjectEvent.localId)
    end
  end
end
local function fishTask()
  for i = 0, S.Task.count - 1 do
    local t = S.gTasks + i * S.Task.stride
    if F.r8(t + S.Task.isActive) ~= 0 and (F.r32(t + S.Task.func) & ~1) == (S.Task_Fishing & ~1) then return t end
  end
end

-- ---- control and text -------------------------------------------------------------------------

local function ctxStatus() return F.r8(S.sGlobalScriptContextStatus) end
local function scriptLive() return ctxStatus() == CONTEXT_RUNNING end
local function hasControl() return F.ow() and F.r8(S.sLockFieldControls) == 0 and not scriptLive() end
local function awaitControl(budget)
  local calm = 0
  for i = 1, budget or 1200 do
    calm = hasControl() and calm + 1 or 0
    if calm >= 20 then return true end
    if calm == 0 and i % 24 == 0 then F.press("B", 2); joypad.set({}) else F.idle(1) end
  end
  return hasControl()
end
local function yesNoLive() return F.taskLive(S.Task_HandleYesNoInput) end

local CH = { [0x00] = " ", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xAE] = "-", [0xB8] = ",", [0xB4] = "'",
             [0xFE] = " ", [0xFA] = " ", [0xFB] = " " }
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
local function decodeStr(addr)
  local t = {}
  for i = 0, 400 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    t[#t + 1] = CH[c] or "~"
  end
  return (table.concat(t):gsub("%s+", " "))
end
local seen = {}
local function clearText() F.w8(S.gStringVar4, 0xFF); F.w8(S.gDisplayedStringBattle, 0xFF); seen = {} end
local function sampleText()
  for _, a in ipairs({ S.gStringVar4, S.gDisplayedStringBattle }) do
    if F.r8(a) ~= 0xFF then
      local s = decodeStr(a)
      if #s > 0 and seen[#seen] ~= s then
        for _, old in ipairs(seen) do if old == s then s = nil; break end end
        if s then seen[#seen + 1] = s end
      end
    end
  end
end
local function saw(p) for _, s in ipairs(seen) do if s:find(p, 1, true) then return s end end end
local function seenText() return table.concat(seen, " | "):sub(1, 500) end

-- ---- setup through injected script commands ---------------------------------------------------

local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 200 do F.idle(4); if hasControl() then break end end
  F.idle(20)
end
local function giveItem(item, qty) local b = { 0x44 }; le16(b, item); le16(b, qty); b[#b + 1] = 0x02; runScript(b) end
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function warpXY(g, m, x, y, tag)
  local b = { 0x39, g, m, 0xFF }
  le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 600 do
    F.idle(4)
    if F.reportCrash("warp_" .. tag) then return false end
    if on(g, m) and F.ow() then awaitControl(600); return true end
  end
  return false
end

-- ---- real input --------------------------------------------------------------------------------

local function settle(answer, maxPresses)
  local calm = 0
  for _ = 1, maxPresses or 300 do
    if F.reportCrash("settle") then return false end
    sampleText()
    if inBattle() then return false end
    if hasControl() then
      calm = calm + 1
      if calm >= 4 then return true end
      F.idle(20)
    else
      calm = 0
      if yesNoLive() then F.press(answer, 2) else F.press("B", 2) end
      joypad.set({})
      F.idle(18)
    end
  end
  return false
end

local function isAction()
  local cb = F.r32(S.gBattlerControllerFuncs) & ~1
  for _, fn in ipairs(S.ActionInputFunctions) do if cb == (fn & ~1) then return true end end
  return false
end
local function choose(action)
  F.press("Up", 2); F.idle(6); F.press("Left", 2); F.idle(6)
  if action == 1 or action == 3 then F.press("Right", 2); F.idle(6) end
  if action >= 2 then F.press("Down", 2); F.idle(6) end
  F.press("A", 2); F.idle(30)
end
local function fight(tag, act)
  local outcome, flags, turn, shot = 0, nil, 0, false
  for i = 1, 20000 do
    if F.outcome() ~= 0 then outcome = F.outcome() end
    if not inBattle() then break end
    sampleText()
    if isAction() then
      F.idle(20)
      turn = turn + 1
      flags = flags or F.battleFlags()
      if not shot then F.shot(tag .. "_action"); shot = true end
      choose(act(turn, flags))
    elseif i % 15 == 0 then
      F.press("B", 2); joypad.set({})
    else
      emu.frameadvance()
    end
    if i % 120 == 0 and F.reportCrash(tag .. "_battle") then break end
  end
  return outcome, flags or 0
end

-- One SELECT cast of the registered Super Rod. Returns true once a battle is live; false after a
-- nibble with the field back.
local function cast(tag)
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_SUPER_ROD)
  F.press("Select", 2); joypad.set({})
  local seenTask, gone = false, 0
  for _ = 1, 3000 do
    local t = fishTask()
    if t then
      seenTask = true
      local st = F.rs16(t + S.Task.data)
      if st == FISHING_WAIT_FOR_A or st == FISHING_A_PRESS_NO_MINIGAME then F.press("A", 2); joypad.set({}) end
    elseif seenTask then
      gone = gone + 1
    end
    if inBattle() then return true end
    if gone > 0 and F.ow() then
      F.press("B", 2); joypad.set({}); F.idle(6); gone = gone + 8
      if gone > 200 and hasControl() then break end
    else
      F.idle(1)
    end
    if F.reportCrash(tag .. "_cast") then return false end
  end
  awaitControl(300)
  return false
end

local function castUntilBite(tag, s0, b0)
  for n = 1, 12 do
    if cast(tag) then F.L(string.format("  %s: a bite on cast %d", tag, n)); return true end
    if steps() ~= s0 or balls() ~= b0 then
      F.check(tag .. ": a cast spends no step or ball", false, string.format("steps %d->%d balls %d->%d", s0, steps(), b0, balls()))
      return false
    end
  end
  return false
end

-- A on the rock, YES to ROCK SMASH. Returns "battle", "smashed" (no Pokemon) or a failure.
local function smash(tag, r)
  F.face(r[5])
  clearText()
  F.press("A", 2); joypad.set({})
  for k = 1, 600 do
    if inBattle() then return "battle" end
    sampleText()
    if yesNoLive() then F.idle(10); F.press("A", 2); joypad.set({})
    elseif not hasControl() then
      if k % 20 == 0 then F.press("B", 2); joypad.set({}) end
    elseif k > 60 then break end
    F.idle(1)
    if F.reportCrash(tag .. "_smash") then return "crash" end
  end
  for _ = 1, 300 do if inBattle() then return "battle" end; if hasControl() then break end; F.idle(1) end
  if inBattle() then return "battle" end
  if objectAt(r[1], r[2]) then return "rock still there: " .. seenText() end
  return "smashed"
end

-- A smashed rock stays gone for good (RecordClearedObstacleFromScript, src/event_object_movement.c),
-- so each round clears every obstacle bit before its warps respawn the rocks.
local function regrowRocks()
  for o = 0, 63 do F.w8(F.sb3() + S.SaveBlock3.clearedObstacleBits + o, 0) end
end

local function retire()
  if not safari() then return end
  awaitControl(600)
  F.press("Start", 2); F.idle(60)
  if F.selectStartIcon(10) then F.press("A", 3); F.idle(60); settle("A", 200) end
  if safari() then F.L("  retire failed at " .. where()) end
end

local function enter(z, tag)
  if not F.warpTo(z.warp[1], z.warp[2], z.warp[3], z.warp[4], z.warp[5], z.warp[6],
      z.warp[7], z.warp[8], z.warp[9], z.entG, z.entM, tag .. "_entrance") then
    return F.check(tag .. ": warp to the entrance", false, where())
  end
  setRegion(z.region)
  settle("B", 30)
  for _, p in ipairs(z.approach) do F.leg(p[1], p[2]) end
  F.step(z.trigger)
  for _ = 1, 400 do
    F.press("A", 2); F.idle(18)
    if on(z.zoneG, z.zoneM) and F.ow() then break end
  end
  settle("B", 60)
  return F.check(tag .. ": the counter lets the player in", on(z.zoneG, z.zoneM) and safari() and balls() == 30,
    string.format("%s safari=%s balls=%d", where(), tostring(safari()), balls()))
end

local function freeAndWalkable()
  return awaitControl(900) and (F.step("Down") or F.step("Up") or F.step("Left") or F.step("Right"))
end

-- ---- endings ---------------------------------------------------------------------------------------

-- The battle is live with one ball left: throw it, then NO at the out-of-balls prompt.
local function lastBallEnding(z, tag, bag)
  clearText()
  local outcome, flags = fight(tag, function(_, fl) return (fl & BATTLE_TYPE_SAFARI) == 0 and ACT_RUN or ACT_BALL end)
  F.L(string.format("  %s: flags=0x%X outcome=%d balls=%d", tag, flags, outcome, balls()))
  F.check(tag .. ": the battle is a Safari battle", (flags & BATTLE_TYPE_SAFARI) ~= 0, string.format("flags=0x%X", flags))
  if outcome ~= B_OUTCOME_CAUGHT and outcome ~= B_OUTCOME_NO_SAFARI_BALLS then
    F.check(tag .. ": the last ball was thrown", false, "outcome=" .. outcome)
    settle("B", 100)
    return retire()
  end
  local sig = partySig()
  settle("B", 300)
  F.L("  " .. tag .. " said: " .. seenText())
  F.shot(tag .. "_out")
  F.check(tag .. ": the out-of-balls prompt follows the battle", saw("run out of SAFARI BALLS") ~= nil
    and saw("continue your") ~= nil, seenText())
  F.check(tag .. ": NO ends the game at the entrance", on(z.entG, z.entM) and not safari() and balls() == 0 and steps() == 0,
    string.format("%s safari=%s balls=%d steps=%d", where(), tostring(safari()), balls(), steps()))
  F.check(tag .. ": the party and the Bag's balls are intact", partySig() == sig and bagCount(ITEM_POKE_BALL) == bag,
    partySig() .. " vs " .. sig)
  F.check(tag .. ": the field is free and walkable", freeAndWalkable(), where())
  F.check(tag .. ": no crash", not F.crashScreen())
end

-- The battle is live with one step left: RUN, then the next step ends the game.
local function lastStepEnding(z, tag, bag, g, m)
  local outcome, flags = fight(tag, function() return ACT_RUN end)
  F.L(string.format("  %s: flags=0x%X outcome=%d balls=%d steps=%d", tag, flags, outcome, balls(), steps()))
  F.check(tag .. ": the battle is a Safari battle", (flags & BATTLE_TYPE_SAFARI) ~= 0, string.format("flags=0x%X", flags))
  local ok = awaitControl(900)
  F.shot(tag .. "_after")
  F.check(tag .. ": RUN leaves the game going with the last step", ok and safari() and steps() == 1 and balls() == 30
    and on(g, m), string.format("%s safari=%s steps=%d balls=%d", where(), tostring(safari()), steps(), balls()))
  local sig = partySig()
  clearText()
  if not (F.step("Down") or F.step("Up") or F.step("Left") or F.step("Right")) then
    F.check(tag .. ": the last step is taken", false, where()); return retire()
  end
  settle("B", 300)
  F.L("  " .. tag .. " said: " .. seenText())
  F.check(tag .. ": the last step ends the game at the entrance", saw("Time's up") ~= nil and on(z.entG, z.entM)
    and not safari(), string.format("%s safari=%s", where(), tostring(safari())))
  F.check(tag .. ": the party and the Bag's balls are intact", partySig() == sig and bagCount(ITEM_POKE_BALL) == bag,
    partySig() .. " vs " .. sig)
  F.check(tag .. ": the field is free and walkable", freeAndWalkable(), where())
  F.check(tag .. ": no crash", not F.crashScreen())
end

-- ---- scenarios ---------------------------------------------------------------------------------

local function rod(z, kind, bag)
  local tag = z.name .. " rod " .. kind
  if not enter(z, tag) then return end
  local s = z.shore
  if not warpXY(s[1], s[2], s[3], s[4], tag) then retire(); return F.check(tag .. ": warp to the shore", false, where()) end
  F.face(s[5])
  if kind == "lastball" then F.w8(S.gNumSafariBalls, 1) else F.w16(S.gSafariZoneStepCounter, 1) end
  local s0, b0 = steps(), balls()
  if not F.check(tag .. ": the Super Rod hooks a Pokemon", castUntilBite(tag, s0, b0), where()) then return retire() end
  F.check(tag .. ": the cast spent no step or ball", steps() == s0 and balls() == b0,
    string.format("steps %d->%d balls %d->%d", s0, steps(), b0, balls()))
  if kind == "lastball" then lastBallEnding(z, tag, bag) else lastStepEnding(z, tag, bag, s[1], s[2]) end
  retire()
end

local function rocks(area, kind, bag)
  local z = ZONES.hoenn
  local R = ROCKS[area]
  local tag = area .. " smash " .. kind
  if not enter(z, tag) then return end
  if kind == "lastball" then F.w8(S.gNumSafariBalls, 1) else F.w16(S.gSafariZoneStepCounter, 1) end
  local s0, b0 = steps(), balls()
  local smashed, battled = 0, false
  for round = 1, 12 do
    regrowRocks()
    for i, r in ipairs(R.list) do
      if not warpXY(R.g, R.m, r[3], r[4], tag .. round .. "_" .. i) then
        retire(); return F.check(tag .. ": warp beside rock " .. i, false, where())
      end
      if objectAt(r[1], r[2]) then
        local res = smash(tag, r)
        if res == "battle" then battled = true; break end
        if res ~= "smashed" then
          F.shot(tag .. "_rock" .. i)
          F.check(tag .. ": ROCK SMASH breaks rock " .. i, false, res .. " at " .. where())
          return retire()
        end
        smashed = smashed + 1
        if steps() ~= s0 or balls() ~= b0 or not safari() then
          F.check(tag .. ": a smash spends no step or ball", false,
            string.format("steps %d->%d balls %d->%d safari=%s", s0, steps(), b0, balls(), tostring(safari())))
          return retire()
        end
      end
    end
    if battled then break end
  end
  F.L(string.format("  %s: %d rocks smashed before the battle", tag, smashed))
  if not F.check(tag .. ": a smashed rock hides a Pokemon", battled, where()) then return retire() end
  F.check(tag .. ": the smash spent no step or ball", steps() == s0 and balls() == b0,
    string.format("steps %d->%d balls %d->%d", s0, steps(), b0, balls()))
  if kind == "lastball" then lastBallEnding(z, tag, bag) else lastStepEnding(z, tag, bag, R.g, R.m) end
  retire()
end

-- ---- run -------------------------------------------------------------------------------------

local function want(n) return not ONLY or n:find(ONLY, 1, true) end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  awaitControl(600)
  setFlagRaw(FLAG_SYS_POKEMON_GET); setFlagRaw(FLAG_SYS_POKEDEX_GET)
  createMon(SPECIES_RATTATA, 30, { MOVE_ROCK_SMASH, MOVE_SPLASH })
  createMon(SPECIES_MEW, 30, { MOVE_SURF, MOVE_SPLASH })
  giveItem(ITEM_POKEBLOCK_CASE, 1)
  giveItem(ITEM_POKE_BALL, 10)
  giveItem(ITEM_SUPER_ROD, 1)
  for _, b in ipairs(BADGES) do setFlagRaw(b) end
  setMoney(99999)
  F.check("setup: a Rattata with ROCK SMASH leads, ten Poke Balls and the Super Rod", partyCount() == 2
    and bagCount(ITEM_POKE_BALL) == 10, string.format("party=%d balls=%d", partyCount(), bagCount(ITEM_POKE_BALL)))
  local bag = bagCount(ITEM_POKE_BALL)
  for _, zn in ipairs({ "kanto", "johto", "hoenn" }) do
    for _, kind in ipairs({ "lastball", "laststep" }) do
      if want(zn .. "_rod_" .. kind) then F.L("== " .. zn .. " rod " .. kind); rod(ZONES[zn], kind, bag) end
    end
  end
  for _, area in ipairs({ "north", "northeast" }) do
    for _, kind in ipairs({ "lastball", "laststep" }) do
      if want(area .. "_smash_" .. kind) then F.L("== " .. area .. " smash " .. kind); rocks(area, kind, bag) end
    end
  end
  F.L("frames used: " .. tostring(emu.framecount()))
  F.check("no crash", not F.crashScreen())
  F.finish()
end)

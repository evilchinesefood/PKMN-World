-- Resetting out of a Battle Pyramid round without saving, and the disqualification that follows.
--
-- The Battle Frontier's lobbies all warn that "If you don't save before interrupting, your
-- challenge will be ruled a loss", and nothing had ever taken them up on it. The Pyramid lobby's
-- OnFrame table turns a save left on CHALLENGE_STATUS_SAVING into
-- EventScript_QuitWithoutSaving: "A major problem, explorer!", the held BAG handed back, the win
-- streak and its active flag cleared. FrontierMidSave seeds a PAUSED Battle Tower challenge and
-- PikeRoomSave saves inside a Pike room; neither resets out of one, and no champion of a Kanto or
-- Johto campaign had been near the path.
--
-- This suite earns a real streak first (one floor climbed with real steps, which is what
-- IncrementWinStreak counts), then holds the four-button reset on the next floor without saving and
-- Continues. PW_REGION picks the campaign: kanto (default), johto or hoenn.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/PyramidQuitWithoutSavingPenalty.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local SUITE = os.getenv("PW_CASE_NAME") or "PyramidQuitWithoutSavingPenalty"
local F = require("lib").new(S, SUITE)
local C = require("frontier_champion")
local R = C.R
local PF = require("pyramid_floor")

local HUB, FRONTIER = 100, 26
local LOBBY, FLOOR = 25, 26
local CONTEXT_RUNNING = 0
local BP = S.SaveBlock2.bp
local STATUS = S.SaveBlock2.frontierChallengeStatus
local PYRAMID_STREAK = 0xE1A             -- SaveBlock2.frontier.pyramidWinStreaks[FRONTIER_LVL_50]
local WIN_STREAK_ACTIVE = 0xCDC
local STREAK_PYRAMID_50 = 1 << 12

local function cb(addr) return F.cb2() == (addr & ~1) end
local function inBattle() return cb(S.BattleMainCB2) end
local function inPartyMenu() return cb(S.CB2_UpdatePartyMenu) or cb(S.CB2_InitPartyMenu) end
local function atTitle() return cb(S.MainCB2_WorldTitleScreen) or cb(S.MainCB2_Intro) end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function floorControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end

local function scriptMenuActive()
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    local fn = F.r32(a + S.Task.func) & 0xFFFFFFFE
    if F.r8(a + S.Task.isActive) ~= 0
      and (fn == S.Task_HandleYesNoInput or fn == S.Task_HandleMultichoiceInput or fn == S.Task_CallYesOrNoCallback) then
      return true
    end
  end
  return false
end

local function menu(want, tag)
  for _ = 1, 80 do
    if scriptMenuActive() then
      F.idle(12)
      for _ = 1, 10 do
        local c = F.mcur()
        if c == want then F.press("A", 2); F.idle(40); return true end
        F.press(c > want and "Up" or "Down", 2); F.idle(12)
      end
      return false
    end
    F.press("A", 2); F.idle(25)
  end
  F.L("  menu " .. tag .. ": never opened")
  return false
end

local function choose(n)
  for _ = 1, 300 do
    if inPartyMenu() then break end
    F.press("A", 2); F.idle(20)
  end
  if not inPartyMenu() then return false end
  F.idle(60)
  for i = 1, n do
    F.press("A", 2); F.idle(30)
    F.press("A", 2); F.idle(40)
    if i < n then F.press("Down", 2); F.idle(20) end
  end
  F.press("Start", 2); F.idle(40)
  for _ = 1, 8 do
    if not inPartyMenu() then break end
    F.press("A", 2); F.idle(60)
  end
  return not inPartyMenu()
end

-- Occupied slots across all five pockets: the lobby hands a held BAG back, so this is what has to
-- come back with it.
local function bagSlots()
  local n = 0
  for p = 0, 4 do
    local ptr = F.r32(S.gBagPockets + p * S.BagPocket.stride)
    local cap = F.pocketCap(p)
    if ptr >= 0x02000000 and ptr < 0x02040000 and cap > 0 and cap < 200 then
      for s = 0, cap - 1 do if F.r16(ptr + s * 4) ~= 0 then n = n + 1 end end
    end
  end
  return n
end

local function fightItOut(tag)
  for f = 1, 30000 do
    if not inBattle() then return true end
    if f % 20 == 0 and F.reportCrash(tag) then return false end
    for b = 1, 3, 2 do
      local a = S.gBattleMons + b * S.BattlePokemon.size
      if F.r16(a + S.BattlePokemon.hp) > 1 then F.w16(a + S.BattlePokemon.hp, 1) end
    end
    for b = 0, 2, 2 do
      local a = S.gBattleMons + b * S.BattlePokemon.size
      local mx = F.r16(a + S.BattlePokemon.maxHP)
      if F.r16(a + S.BattlePokemon.hp) > 0 and mx > 0 then F.w16(a + S.BattlePokemon.hp, mx) end
    end
    if f % 20 == 0 then F.press("A", 2) else F.idle(1) end
  end
  return false
end

F.run(function()
  if not F.boot(HUB) then F.check("boot to the hub", false); F.finish(); return end
  if not C.setup(F, S) then F.finish(); return end

  if not F.warpTo(0, 2, 6, 0, 2, 5, 0, 0, 0, FRONTIER, LOBBY, "pyramid_lobby") then
    F.check("warped to the Pyramid lobby", false); F.finish(); return
  end
  if not F.ensureFree() then F.dismiss(10) end
  local bagBefore = bagSlots()
  local bp0 = F.r16(F.sb2() + BP)
  F.L(string.format("  before the challenge: %d bag slots, %d BP, streak %d", bagBefore, bp0,
    F.r16(F.sb2() + PYRAMID_STREAK)))
  if not F.check("walked to the Pyramid attendant", F.route({ { 7, 14 }, { 7, 13 } }, "attendant"), where()) then
    F.finish(); return
  end
  F.face("Up"); F.press("A", 2); F.idle(40)
  local took = menu(0, "take_challenge") and menu(0, "level_50")
  F.check("took the Lv. 50 Pyramid challenge as a " .. R.name .. " champion", took)
  local chose = took and choose(3)
  F.check("chose three Pokemon", chose)
  local saved = chose and menu(0, "save_before")
  if not F.check("agreed to save before the challenge", saved) then F.finish(); return end

  local arrived = false
  for i = 1, 8000 do
    if F.grp() == FRONTIER and F.mapn() == FLOOR and i % 60 == 0 and floorControl() then
      F.idle(60); arrived = true; break
    end
    if i % 40 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  if not F.check("reached the first Pyramid floor in control", arrived, where()) then F.finish(); return end

  local P = PF.new(F, S)
  -- The lobby writes CHALLENGE_STATUS_SAVING into the save and then puts 0 back in RAM, so a
  -- running challenge reads 0 here while the card still holds SAVING. That saved SAVING is what
  -- the penalty keys on after a reset.
  F.check("the challenge is running", F.r8(F.sb2() + STATUS) == 0, "status=" .. F.r8(F.sb2() + STATUS))

  -- Earn a real streak: climb one floor with real steps, which is what IncrementWinStreak counts.
  local ex, ey = P.exitTile()
  if not F.check("the floor laid an exit tile", ex ~= nil, where()) then F.finish(); return end
  local before = P.floor()
  local climbed = false
  for _ = 1, 500 do
    if F.reportCrash("climb") then break end
    if inBattle() then
      if not fightItOut("climb_fight") then break end
      C.awaitControl(F, S, "climb_afterbattle", 6000)
    end
    if F.grp() ~= FRONTIER or F.mapn() ~= FLOOR then break end
    if P.floor() ~= before then climbed = true; break end
    if not floorControl() then
      for _ = 1, 200 do
        if inBattle() or floorControl() or P.floor() ~= before then break end
        F.press("A", 2); F.idle(8)
      end
    else
      local dir = P.firstStep(function(x, y) return x == ex and y == ey end)
      if not dir then F.L("  no path to the stairs from " .. where()); break end
      F.step(dir)
    end
  end
  if not F.check("climbed one floor with real steps", climbed, where()) then F.finish(); return end
  C.awaitControl(F, S, "floor2", 6000)
  local streakEarned = F.r16(F.sb2() + PYRAMID_STREAK)
  F.shot("floor2_with_a_streak")
  F.check("the climbed floor paid a win streak", streakEarned >= 1, "streak=" .. streakEarned)
  F.check("the streak is active", F.r32(F.sb2() + WIN_STREAK_ACTIVE) & STREAK_PYRAMID_50 ~= 0,
    string.format("flags=%08X", F.r32(F.sb2() + WIN_STREAK_ACTIVE)))
  F.L(string.format("  on floor %d with streak %d, %d bag slots", P.floor() + 1, streakEarned, bagSlots()))

  -- The four-button reset, mid-challenge, with no save of its own.
  F.shot("before_reset")
  for _ = 1, 10 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  F.idle(30)
  local reset = false
  for _ = 1, 3000 do
    if atTitle() then reset = true; break end
    F.idle(2)
  end
  if not F.check("the four-button reset reached the title screen", reset,
      string.format("cb2=%08X at %s", F.cb2(), where())) then F.finish(); return end
  F.shot("title_after_reset")
  if not F.check("Continue after the reset", F.boot(nil, true)) then F.finish(); return end

  -- The lobby's OnFrame table sees CHALLENGE_STATUS_SAVING and disqualifies the run. That runs
  -- during the Continue itself, so F.boot's own scene-dismisser has already paged the message by
  -- the time it returns; `message` expands into gStringVar4 and leaves it there, so read it first,
  -- before anything else writes a string. ★ And press nothing here: the save put the player back
  -- in front of the lobby attendant facing north, so an A press of this suite's own would start a
  -- whole new challenge -- the first run of this suite ended in the party menu, not the lobby.
  local said = C.decode(F, S.gStringVar4, 220)
  if said == "" then said = nil end
  F.shot("disqualified")
  local landed = false
  for _ = 1, 4000 do
    if F.grp() == FRONTIER and F.mapn() == LOBBY then
      landed = true
      if floorControl() then break end
    end
    F.idle(2)
  end
  F.L(string.format("  after Continue: %s, the lobby said %q", where(), tostring(said)))
  F.check("Continue lands the unsaved run in the Pyramid lobby", landed, where())
  F.check("the lobby says the challenge was not saved and hands the BAG back",
    said ~= nil and said:lower():find("did not save") ~= nil and said:find("BAG") ~= nil,
    tostring(said))
  C.awaitControl(F, S, "lobby", 6000)
  F.shot("lobby_after_penalty")
  F.check("the lobby hands the field back", floorControl(), where())
  F.check("the disqualified run lost its win streak", F.r16(F.sb2() + PYRAMID_STREAK) == 0,
    string.format("%d -> %d", streakEarned, F.r16(F.sb2() + PYRAMID_STREAK)))
  F.check("the disqualified run cleared its streak-active flag",
    F.r32(F.sb2() + WIN_STREAK_ACTIVE) & STREAK_PYRAMID_50 == 0,
    string.format("flags=%08X", F.r32(F.sb2() + WIN_STREAK_ACTIVE)))
  F.check("the challenge status is cleared", F.r8(F.sb2() + STATUS) == 0,
    "status=" .. F.r8(F.sb2() + STATUS))
  F.check("the disqualified run paid no Battle Points", F.r16(F.sb2() + BP) == bp0,
    string.format("%d -> %d", bp0, F.r16(F.sb2() + BP)))
  F.check("the player's own bag came through the disqualification intact", bagSlots() == bagBefore,
    string.format("%d -> %d slots", bagBefore, bagSlots()))
  F.check("the lobby is walkable again", F.ensureFree(), where())

  -- The champion's own state must be untouched by the penalty.
  F.check("the campaign survived the disqualification", C.campaign(F, S) == R.id,
    "currentRegion=" .. C.campaign(F, S))
  F.check("the eight " .. R.name .. " badges survived", C.ownBadges(F, S) == 8,
    "badges=" .. C.ownBadges(F, S))
  F.check("no other region's badge was lit", C.otherBadges(F, S) == 0, "others=" .. C.otherBadges(F, S))
  F.check("the champion flag survived", C.flagGet(F, S, R.champion))
  F.check("still HARD difficulty", C.difficulty(F, S) == C.DIFFICULTY_HARD,
    "VAR_DIFFICULTY=" .. C.difficulty(F, S))
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)

-- A real Battle Pyramid battle fought as a League champion.
--
-- The Pyramid is the last facility nobody had entered as a champion. PyramidRestUsm takes the
-- challenge and PyramidBagRefusalAdvice opens the Pyramid bag on the floor, both on the fresh
-- game's own campaign (no badges, no champion flag, NORMAL difficulty) -- neither fights. This
-- suite plays the challenge as a real champion of the campaign PW_REGION names (Kanto by default),
-- walks the dark floor until a Pyramid battle starts and fights it.
--
-- A whole seven-floor round is not scriptable: the floors are dark procedurally laid mazes and
-- F.leg is a greedy walk, not a pathfinder. One real battle on the floor is the coverage that was
-- missing, because the Pyramid is the one facility where the bag IS allowed in battle
-- (BATTLE_TYPE_FRONTIER_NO_PYRAMID leaves the Pyramid out, src/battle_main.c), so it is the
-- control for the "Items can't be used now." refusal the other six print. Obedience cannot differ
-- here: BATTLE_TYPE_FRONTIER covers BATTLE_TYPE_PYRAMID and GetAttackerObedienceForAction returns
-- OBEYS before any badge read.
--
-- What it asserts: the champion state the challenge starts from, the Lv. 50 round's levels (the
-- player's 50, the floor's wild in the 40s, src/battle_pyramid.c subtracts 5 and a little from
-- 50), that the bag opens in a Pyramid battle instead of refusing, that no Pokemon disobeyed,
-- that the campaign, the eight badges in their own bank, the empty other banks, the champion flag
-- and HARD difficulty all survive the battle, and that Retire returns to the lobby paying nothing.
--
-- PW_REGION: kanto (default), johto or hoenn.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/KantoChampionPyramidRound.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local SUITE = os.getenv("PW_CASE_NAME") or "KantoChampionPyramidRound"
local F = require("lib").new(S, SUITE)
local C = require("frontier_champion")
local R = C.R

local HUB, FRONTIER = 100, 26
local LOBBY, FLOOR = 25, 26
local USM_ICO_RETIRE = 10
local BP = S.SaveBlock2.bp
local PYRAMID_STREAK = 0xE1A
local STATUS = S.SaveBlock2.frontierChallengeStatus
local CONTEXT_RUNNING = 0

local function cb(addr) return F.cb2() == (addr & ~1) end
local function inBattle() return cb(S.BattleMainCB2) end
local function inPartyMenu() return cb(S.CB2_UpdatePartyMenu) or cb(S.CB2_InitPartyMenu) end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
-- The Pyramid floor is dark and walled, so a Left/Right step probe is unreliable: read the locks.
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
        if c == want then
          F.shot(tag)
          F.press("A", 2); F.idle(40)
          return true
        end
        F.press(c > want and "Up" or "Down", 2); F.idle(12)
      end
      return false
    end
    F.press("A", 2); F.idle(25)
  end
  F.L("  menu " .. tag .. ": never opened")
  return false
end

-- Pick the first n party slots on the entry party screen, then confirm with Start.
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

-- Every active object on the floor but the player: the floor's trainers, its wild Pokemon and its
-- item balls. Coordinates in the struct are map coordinates + 7.
local DIRS = { "Up", "Right", "Down", "Left" }
local function nearestObject()
  local px, py = F.pos()
  local best
  for i = 1, 15 do
    local a = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(a) & 1) ~= 0 and (F.r8(a + S.ObjectEvent.flags1) & 0x20) == 0 then
      local x = F.r16(a + S.ObjectEvent.x) - 7
      local y = F.r16(a + S.ObjectEvent.y) - 7
      local d = math.abs(x - px) + math.abs(y - py)
      if not best or d < best.d then best = { x = x, y = y, d = d, gfx = F.r16(a + S.ObjectEvent.graphicsId) } end
    end
  end
  return best
end

F.run(function()
  if not F.boot(HUB) then F.check("boot to the hub", false); F.finish(); return end
  if not C.setup(F, S) then F.finish(); return end

  if not F.warpTo(0, 2, 6, 0, 2, 5, 0, 0, 0, FRONTIER, LOBBY, "pyramid lobby") then
    F.check("warped to the Pyramid lobby", false); F.finish(); return
  end
  if not F.ensureFree() then F.dismiss(10) end
  if not F.check("walked to the Pyramid attendant", F.route({ { 7, 14 }, { 7, 13 } }, "attendant"), where()) then
    F.finish(); return
  end
  local bp0 = F.r16(F.sb2() + BP)
  local streak0 = F.r16(F.sb2() + PYRAMID_STREAK)
  F.face("Up"); F.press("A", 2); F.idle(40)
  local took = menu(0, "take_challenge") and menu(0, "level_50")
  F.check("took the Lv. 50 Pyramid challenge as a " .. R.name .. " champion", took)
  local chose = took and choose(3)
  F.check("chose three Pokemon", chose)
  local saved = chose and menu(0, "save_before")
  F.check("agreed to save before the challenge", saved)
  if not saved then F.finish(); return end

  local arrived = false
  for i = 1, 8000 do
    if F.grp() == FRONTIER and F.mapn() == FLOOR and i % 60 == 0 and floorControl() then
      F.idle(60); arrived = true; break
    end
    if i % 40 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  if not F.check("reached the first Pyramid floor in control", arrived, where()) then F.finish(); return end
  F.shot("on_the_floor")
  F.check("the challenge carries three Pokemon", F.r8(S.gPartiesCount) == 3, "n=" .. F.r8(S.gPartiesCount))
  F.check("the floor is the " .. R.name .. " campaign", C.campaign(F, S) == R.id,
    "currentRegion=" .. C.campaign(F, S))
  F.check("the floor sees the eight " .. R.name .. " badges", C.ownBadges(F, S) == 8,
    "badges=" .. C.ownBadges(F, S))
  F.check("the challenge is running", F.r8(F.sb2() + STATUS) == 0, "status=" .. F.r8(F.sb2() + STATUS))

  -- Walk the dark floor towards whatever object is nearest, pressing A when a step is blocked:
  -- that talks to a trainer, bumps a wild Pokemon or picks up a ball. A trainer that spots the
  -- player on the way starts the battle on its own.
  local steps = 0
  for s = 1, 300 do
    if inBattle() then break end
    if F.reportCrash("floor_" .. s) then break end
    steps = s
    local t = nearestObject()
    local px, py = F.pos()
    local dir
    if t then
      if t.x ~= px then dir = t.x > px and "Right" or "Left"
      elseif t.y ~= py then dir = t.y > py and "Down" or "Up" end
    end
    dir = dir or DIRS[(s % 4) + 1]
    if not F.step(dir) then
      F.face(dir); F.press("A", 2); F.idle(40)
      if not inBattle() then F.step(DIRS[(s % 4) + 1]) end
    end
    -- A spotted-trainer script runs for a while before the battle screen comes up.
    if not floorControl() then
      for _ = 1, 120 do
        if inBattle() or floorControl() then break end
        F.press("A", 2); F.idle(8)
      end
    end
  end
  local fought = inBattle()
  F.L(string.format("  the floor gave a battle after %d steps at %s", steps, where()))
  if not F.check("a Pyramid battle started on the floor", fought, where()) then
    F.shot("no_battle"); F.finish(); return
  end

  -- The battle. Hold the player's battlers at full HP and the foes at 1, as the other facility
  -- suites do, so a long Pyramid fight cannot stall the run; the levels, the text and the bag are
  -- what this suite reads.
  local lines, disobeyed, bagLine, bagCursor, shots, bagTries = {}, nil, nil, nil, 0, 0
  local playerLevel, foeLevel = nil, nil
  local DISOBEY = { "won't obey", "is loafing around", "turned away", "ignored orders",
                    "pretended not to notice" }
  local over = false
  for f = 1, 40000 do
    if f % 20 == 0 and F.reportCrash("battle_" .. f) then break end
    if not inBattle() then
      if f > 120 then over = true; break end
      F.idle(1)
    else
      -- gBattleMons is still zeroed on the first frames of BattleMainCB2, so wait for real levels.
      if not playerLevel then
        local p = F.r8(S.gBattleMons + 0 * S.BattlePokemon.size + S.BattlePokemon.level)
        local e = F.r8(S.gBattleMons + 1 * S.BattlePokemon.size + S.BattlePokemon.level)
        if p > 0 and e > 0 then
          playerLevel, foeLevel = p, e
          F.L(string.format("  battle levels: player %d, floor %d, typeFlags=%08X", p, e,
            F.r32(S.gBattleTypeFlags)))
        end
      end
      local line = C.decode(F, S.gDisplayedStringBattle, 120)
      if line ~= "" and line ~= lines[#lines] then lines[#lines + 1] = line end
      for _, bad in ipairs(DISOBEY) do if line:find(bad, 1, true) then disobeyed = line end end
      -- One BAG attempt, while the battle is asking what to do and the cursor is on FIGHT.
      local asking = line:lower():find("will") and line:find("do")
      if not bagLine and bagTries < 8 and asking and f % 10 == 7 then
        bagTries = bagTries + 1
        local cursor0 = F.r8(S.gActionSelectionCursor)
        local ctrl = F.r32(S.gBattlerControllerFuncs) & ~1
        F.L(string.format("  BAG try %d at f=%d: cursor=%d ctrl=%08X", bagTries, f, cursor0, ctrl))
        if cursor0 == 0 and ctrl ~= (S.HandleInputChooseMove & ~1) then
          F.press("Right", 2)
          for _ = 1, 10 do if F.r8(S.gActionSelectionCursor) == 1 then break end; F.idle(2) end
          bagCursor = F.r8(S.gActionSelectionCursor)
          if bagCursor == 1 then
            F.press("A", 2); F.idle(60)
            bagLine = C.decode(F, S.gDisplayedStringBattle, 120)
            F.shot("pyramid_bag")
            F.L(string.format("  BAG in a Pyramid battle: cb2=%08X line=%q", F.cb2(), bagLine))
            -- Back out of whatever opened and put the cursor back on FIGHT, or every later A press
            -- re-opens it and the battle never moves.
            for _ = 1, 12 do
              if inBattle() and F.r8(S.gActionSelectionCursor) == 0 then break end
              F.press("B", 2); F.idle(20)
              if inBattle() and F.r8(S.gActionSelectionCursor) ~= 0 then F.press("Left", 2); F.idle(4) end
            end
          end
        end
      end
      if shots < 1 and asking then shots = shots + 1; F.shot("pyramid_battle") end
      -- Steer: the player's battlers at full HP, the foes at 1.
      for b = 1, 3, 2 do
        local a = S.gBattleMons + b * S.BattlePokemon.size
        if F.r16(a + S.BattlePokemon.hp) > 1 then F.w16(a + S.BattlePokemon.hp, 1) end
      end
      for b = 0, 2, 2 do
        local a = S.gBattleMons + b * S.BattlePokemon.size
        local mx = F.r16(a + S.BattlePokemon.maxHP)
        if F.r16(a + S.BattlePokemon.hp) > 0 and mx > 0 then F.w16(a + S.BattlePokemon.hp, mx) end
      end
      if f % 20 ~= 0 then F.idle(1) else F.press("A", 2) end
    end
  end
  F.check("the Pyramid battle ended", over, string.format("cb2=%08X", F.cb2()))
  F.L("  battle text: " .. table.concat(lines, " | "):sub(1, 600))

  F.check("the player's Pokemon fought at level 50", playerLevel == 50, "level=" .. tostring(playerLevel))
  -- src/battle_pyramid.c, Lv. 50 round: 50 - (5 + Random() % ((TOTAL_PYRAMID_ROUNDS - round)/4)).
  F.check("the floor's Pokemon was scaled under the Lv. 50 cap",
    foeLevel ~= nil and foeLevel >= 30 and foeLevel <= 50, "level=" .. tostring(foeLevel))
  F.check("no Pokemon disobeyed the " .. R.name .. " champion", disobeyed == nil, tostring(disobeyed))
  F.check("the BAG cursor was reachable in a Pyramid battle", bagCursor == 1, "cursor=" .. tostring(bagCursor))
  -- The control for the other six facilities: there BAG prints "Items can't be used now."
  F.check("the Pyramid lets the bag open in battle",
    bagLine ~= nil and bagLine:find("can't be used") == nil, string.format("%q", tostring(bagLine)))

  C.awaitControl(F, S, "after_battle", 6000)
  F.shot("after_battle")
  F.check("back on the Pyramid floor after the battle", F.grp() == FRONTIER and F.mapn() == FLOOR, where())
  F.check("the campaign survived the Pyramid battle", C.campaign(F, S) == R.id,
    "currentRegion=" .. C.campaign(F, S))
  F.check("the eight " .. R.name .. " badges survived the Pyramid battle", C.ownBadges(F, S) == 8,
    "badges=" .. C.ownBadges(F, S))
  F.check("no other region's badge was lit", C.otherBadges(F, S) == 0, "others=" .. C.otherBadges(F, S))
  F.check("the champion flag survived the Pyramid battle", C.flagGet(F, S, R.champion))
  F.check("still HARD difficulty", C.difficulty(F, S) == C.DIFFICULTY_HARD,
    "VAR_DIFFICULTY=" .. C.difficulty(F, S))

  -- Retire: the lobby again, and a round that was never finished pays nothing.
  F.press("Start", 2); F.idle(60)
  local offered = F.selectStartIcon(USM_ICO_RETIRE)
  F.shot("retire_icon")
  F.check("the Pyramid Start menu offers Retire", offered)
  F.press("A", 2); F.idle(120)
  -- The retire prompt is menu.c's own Yes/No, not a script task (ShowSaveMessage ->
  -- BattlePyramidRetireYesNoCallback in src/start_menu.c), so scriptMenuActive never sees it. It
  -- needs no A press to open and it opens on NO -- DisplayYesNoMenuWithDefault(1) -- so an A press
  -- here would cancel the retire. Move the cursor up and read sMenu.cursorPos back instead.
  F.shot("retire_prompt")
  F.press("Up", 2); F.idle(20)
  local yes = F.mcur()
  F.L("  retire prompt cursor after Up: " .. yes)
  F.check("the retire prompt's cursor reached YES", yes == 0, "cursor=" .. yes)
  F.press("A", 2); F.idle(60)
  for i = 1, 6000 do
    if F.grp() == FRONTIER and F.mapn() == LOBBY and floorControl() then break end
    if i % 25 == 0 then F.press("A", 2) else F.idle(1) end
  end
  C.awaitControl(F, S, "lobby", 6000)
  F.shot("retired_to_lobby")
  F.check("Retire puts the player back in the Pyramid lobby", F.grp() == FRONTIER and F.mapn() == LOBBY, where())
  F.check("a retired Pyramid round pays no Battle Points", F.r16(F.sb2() + BP) == bp0,
    string.format("%d -> %d", bp0, F.r16(F.sb2() + BP)))
  F.check("a retired Pyramid round leaves no win streak", F.r16(F.sb2() + PYRAMID_STREAK) == streak0,
    string.format("%d -> %d", streak0, F.r16(F.sb2() + PYRAMID_STREAK)))
  F.check("the champion still has eight badges in the lobby", C.ownBadges(F, S) == 8,
    "badges=" .. C.ownBadges(F, S))
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)

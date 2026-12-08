-- The floor the graphical Start menu names in the Battle Pyramid, on a floor and on the summit.
--
-- The Pyramid has seven floors. BattlePyramid_WarpToNextFloor adds one to FRONTIER_DATA_BATTLE_NUM
-- and, when it reaches 7, warps to the summit, so the summit is battle number 7. The classic
-- menu's sPyramidFloorNames (pokeemerald src/start_menu.c) names entries 0 to 6 "Floor 1" to
-- "Floor 7" and entry 7 "Peak". The graphical menu's info box must say the same.
--
-- The suite takes the real Lv. 50 challenge at the lobby counter, reads the box on floor one, then
-- seeds the floor counter to 6 (setup: the six floors below already climbed), walks this floor's
-- stairs with real steps, lets the stairs script warp to the summit, and opens Start there.
-- The text is read back from gStringVar1, which the box prints from, and shot.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/PyramidPeakStartMenuFloor.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "PyramidPeakStartMenuFloor")
local C = require("frontier_champion")
local PF = require("pyramid_floor")

local HUB, FRONTIER = 100, 26
local LOBBY, FLOOR, TOP = 25, 26, 27
local CONTEXT_RUNNING = 0
local FLOOR_NUM = 0xCB2                  -- SaveBlock2.frontier.curChallengeBattleNum

local function cb(addr) return F.cb2() == (addr & ~1) end
local function inBattle() return cb(S.BattleMainCB2) end
local function inPartyMenu() return cb(S.CB2_UpdatePartyMenu) or cb(S.CB2_InitPartyMenu) end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function control()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function awaitMap(map, budget)
  local calm = 0
  for i = 1, (budget or 9000) do
    calm = (F.mapn() == map and control()) and calm + 1 or 0
    if calm >= 20 then return true end
    if calm == 0 and i % 30 == 0 then F.press("A", 2) else F.idle(1) end
  end
  return F.mapn() == map and control()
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
local function fightItOut(tag)
  for f = 1, 40000 do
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
      for s = 0, 3 do
        if F.r8(a + S.BattlePokemon.pp + s) < 5 then F.w8(a + S.BattlePokemon.pp + s, 5) end
      end
    end
    if f % 30 == 0 then F.press("A", 2) else F.idle(1) end
  end
  F.shot(tag .. "_stuck")
  return false
end

local function usmOpen() return F.r32(S.sUsmMemory) ~= 0 end
-- Open Start, read back the info box's text and shoot it, close again.
local function readFloorBox(tag)
  local opened = false
  for _ = 1, 3 do
    F.idle(40)
    F.w8(S.gStringVar1, 0xFF)
    F.press("Start", 2)
    for _ = 1, 60 do F.idle(2); if usmOpen() then opened = true; break end end
    if opened then break end
  end
  if not opened then return nil end
  F.idle(40)
  local text = C.decode(F, S.gStringVar1, 20)
  F.shot(tag)
  F.press("B", 2)
  for _ = 1, 90 do F.idle(2); if not usmOpen() then break end end
  F.idle(30)
  return text
end

F.run(function()
  if not F.boot(HUB) then F.check("boot to the hub", false); F.finish(); return end
  if not C.setup(F, S) then F.finish(); return end
  if not F.warpTo(0, 2, 6, 0, 2, 5, 0, 0, 0, FRONTIER, LOBBY, "pyramid_lobby") then
    F.check("warped to the Pyramid lobby", false); F.finish(); return
  end
  if not F.ensureFree() then F.dismiss(10) end
  if not F.check("walked to the Pyramid attendant", F.route({ { 7, 14 }, { 7, 13 } }, "attendant"), where()) then
    F.finish(); return
  end
  F.face("Up"); F.press("A", 2); F.idle(40)
  local took = menu(0, "take_challenge") and menu(0, "level_50")
  F.check("took the Lv. 50 Pyramid challenge", took)
  local chose = took and choose(3)
  F.check("chose three Pokemon", chose)
  if not F.check("agreed to save before the challenge", chose and menu(0, "save_before")) then F.finish(); return end
  if not F.check("reached the first Pyramid floor in control", awaitMap(FLOOR, 12000), where()) then F.finish(); return end

  local first = readFloorBox("floor1_start_menu")
  F.check("floor one: the Start menu's box names Floor 1", first == "Floor 1", tostring(first))

  -- Setup: the six floors below already climbed. The stairs below are the seventh floor's.
  F.w16(F.sb2() + FLOOR_NUM, 6)
  local seventh = readFloorBox("floor7_start_menu")
  F.check("seventh floor: the Start menu's box names Floor 7", seventh == "Floor 7", tostring(seventh))

  local P = PF.new(F, S)
  local ex, ey = P.exitTile()
  F.check("the floor laid an exit tile", ex ~= nil, where())
  local reachedTop, visits, blind = false, {}, false
  for _ = 1, 1500 do
    if F.reportCrash("walk") or not ex then break end
    if inBattle() then
      if not fightItOut("fight") then break end
      C.awaitControl(F, S, "afterbattle", 6000)
    end
    if F.mapn() == TOP then reachedTop = true; break end
    if F.mapn() == LOBBY then break end
    if not control() then
      for _ = 1, 200 do
        if inBattle() or control() or F.mapn() ~= FLOOR then break end
        F.press("A", 2); F.idle(8)
      end
    else
      local px, py = F.pos()
      local k = py * 1000 + px
      visits[k] = (visits[k] or 0) + 1
      if visits[k] >= 5 then blind = true end
      local dir = P.firstStep(function(x, y) return x == ex and y == ey end, blind)
      if not dir then dir = P.firstStep(function(x, y) return x == ex and y == ey end, true) end
      if not dir then F.L("  no path to the stairs from " .. where()); break end
      if not F.step(dir) then F.idle(20) end
    end
  end
  if not F.check("the stairs led to the Pyramid summit", reachedTop or awaitMap(TOP, 6000), where()) then
    F.finish(); return
  end
  C.awaitControl(F, S, "top", 6000)
  F.check("the summit is battle number 7", F.r16(F.sb2() + FLOOR_NUM) == 7, "num=" .. F.r16(F.sb2() + FLOOR_NUM))
  local top = readFloorBox("summit_start_menu")
  F.check("summit: the Start menu's box names the Peak, as the classic menu does", top == "Peak", tostring(top))
  F.check("summit: control returns after the menu", control())
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)

-- Stage the Radio Tower state and enter the station. Obtain the Pass from
-- the president, decline a trip, then take the train using normal input.
local S = require("symbols")
local F = require("lib").new(S, "GoldenrodTrainBoarding")
local STATION_GROUP, STATION_MAP, PASS = 84, 23, 883

local function atMap(group, map)
  return F.grp() == group and F.mapn() == map
end

local function free()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= 0
end

local function enter(group, map, x, y)
  local buf = S.gStringVar4 + 900
  local warp = {0x39, group, map, 0xFF, x, 0, y, 0, 0x27, 0x02}
  for i, byte in ipairs(warp) do F.w8(buf + i - 1, byte) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, buf)
  F.w8(S.sGlobalScriptContextStatus, 0)
  for _ = 1, 300 do
    F.idle(4)
    local px, py = F.pos()
    if atMap(group, map) and free() and px == x and py == y then return true end
  end
  return false
end

local function signals()
  local width = F.r32(S.gBackupMapLayout + S.BackupMapLayout.width)
  local grid = F.r32(S.gBackupMapLayout + S.BackupMapLayout.map)
  local left = grid + 2 * (27 * width + 15 + 7)
  return F.r16(left), F.r16(left + 4)
end

local function president()
  for i = 0, 15 do
    local obj = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(obj) & 1) ~= 0 and F.r8(obj + S.ObjectEvent.localId) == 2 then
      return F.rs16(obj + S.ObjectEvent.x) - 7, F.rs16(obj + S.ObjectEvent.y) - 7
    end
  end
end

local function meetPresident()
  for _ = 1, 100 do
    local nx, ny = president()
    if not nx then return false end
    local x, y = F.pos()
    local dx, dy = nx - x, ny - y
    local horizontal = dx > 0 and "Right" or "Left"
    local vertical = dy > 0 and "Down" or "Up"
    local dir = dx ~= 0 and horizontal or vertical
    if math.abs(dx) + math.abs(dy) == 1 then
      F.face(dir)
      F.press("A", 2)
      F.idle(30)
      if not free() then return true end
    elseif not F.step(dir) then
      F.step(vertical)
    end
  end
  return false
end

local function talk()
  F.face("Up")
  F.press("A", 2)
  F.idle(160)
end

local function waitForChoice()
  for _ = 1, 120 do
    if F.taskLive(S.Task_HandleYesNoInput) then
      F.idle(10)
      return true
    end
    F.idle(4)
  end
  return false
end

local function clearDialogue()
  for _ = 1, 60 do
    if free() then return true end
    F.press("B", 2)
    F.idle(24)
  end
  return free()
end

F.run(function()
  F.check("fresh game", F.boot(100))
  local state = F.sb3() + S.SaveBlock3.regionVars + 0x83 * 2
  F.w16(state, 0)
  F.check("reach platform before Radio Tower", enter(STATION_GROUP, STATION_MAP, 16, 21))
  local stopped, right = signals()
  F.check("both stop signals have collision", stopped == right and (stopped & 0xC00) ~= 0)
  F.shot("service_suspended")
  talk()
  F.check("attendant responds while service is suspended", not free())
  F.check("no departure or Pass before clearance", clearDialogue() and atMap(STATION_GROUP, STATION_MAP) and F.itemCount(PASS) == 0)

  F.w16(state, 10)
  F.check("enter restored station", enter(STATION_GROUP, STATION_MAP, 16, 21))
  local ready, other = signals()
  F.check("both signals change while retaining collision and elevation", ready == other and ready ~= stopped and (ready & 0xFC00) == (stopped & 0xFC00))
  F.shot("service_running")
  talk()
  F.check("restored service still requires a Pass", not free() and clearDialogue() and atMap(STATION_GROUP, STATION_MAP))
  F.check("reach the president", enter(STATION_GROUP, STATION_MAP, 20, 25) and meetPresident())
  F.check("receive the Pass", clearDialogue() and F.itemCount(PASS) == 1)
  F.check("approach the attendant with the Pass", enter(STATION_GROUP, STATION_MAP, 16, 21))
  talk()
  F.check("the destination prompt offers a boarding choice", waitForChoice())
  F.shot("confirm_destination")
  F.press("B", 2)
  F.idle(60)
  local x, y = F.pos()
  F.check("decline keeps player and Pass at the platform", free() and atMap(STATION_GROUP, STATION_MAP) and x == 16 and y == 21 and F.itemCount(PASS) == 1)
  talk()
  F.check("the attendant offers the same choice on the next visit", waitForChoice())
  for _ = 1, 130 do
    if atMap(100, 0) then break end
    F.press("A", 2)
    F.idle(30)
  end
  F.idle(140)
  F.check("accept rides to World Transit with the Pass", atMap(100, 0) and F.itemCount(PASS) == 1)
  F.shot("hub_east")
  F.check("reach west side of the concourse", enter(100, 0, 6, 4))
  F.shot("hub_west")
  F.check("walk to the Frontier gate", F.route({{4, 4}, {4, 3}}, "frontier_gate"))
  F.check("Frontier attendant blocks the doorway", not F.step("Up"))
  talk()
  F.check("Frontier gate refuses a trainer without a League win", not free() and clearDialogue() and atMap(100, 0))
  local championFlag = 0xA49
  local byte = F.sb1() + S.SaveBlock1.flags + championFlag // 8
  F.w8(byte, F.r8(byte) | (1 << (championFlag % 8)))
  talk()
  for _ = 1, 40 do
    if atMap(26, 50) then break end
    F.press("A", 2)
    F.idle(30)
  end
  F.check("Frontier gate arrives inside reception", atMap(26, 50))
  F.finish()
end)

-- Issue #735: ripe Kanto berry trees must grow on reachable ground outside map scenery.
-- Warp beside each tree, then use normal game input.
local S = require("symbols")
local F = require("lib").new(S, "KantoBerrySites")

local KANTO_ROUTES = 37
local CONTEXT_RUNNING = 0
-- Route number, map number in KANTO_ROUTES, tree x, tree y, object local ID, optional facing direction.
local sites = {
  { 3, 21, 66, 10, 10}, { 4, 22, 92, 17,  8},
  { 6, 24,  2,  5,  7},
  { 6, 24,  3,  5,  8}, { 7, 25,  5,  2,  1},
  { 8, 26, 65,  6, 16}, {11, 29, 13,  6, 14}, {13, 31,  1, 14, 12, "Down"},
  {16, 34, 17,  8, 11}, {24, 43,  3,  7,  9}, {25, 44, 56,  6, 16, "Left"}, {25, 44, 56,  7, 15},
}

local approachOffsets = {Up = {0, 1}, Down = {0, -1}, Left = {1, 0}}

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end

local function warp(map, x, y)
  local scratch = S.gStringVar4 + 900
  -- warp (group, map, warpId=-1, x, y), waitstate, end.
  local script = {0x39, KANTO_ROUTES, map, 0xFF, x, 0, y, 0, 0x27, 0x02}
  for i, byte in ipairs(script) do F.w8(scratch + i - 1, byte) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, scratch)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 600 do
    F.idle(4)
    local px, py = F.pos()
    if F.grp() == KANTO_ROUTES and F.mapn() == map and px == x and py == y and hasControl() then
      F.idle(180)
      return true
    end
  end
  return false
end

local function groundBlock(x, y)
  local offset = S.BackupMapLayout.mapOffset
  local width = F.r32(S.gBackupMapLayout + S.BackupMapLayout.width)
  local blocks = F.r32(S.gBackupMapLayout + S.BackupMapLayout.map)
  return F.r16(blocks + 2 * ((y + offset) * width + x + offset))
end

local function checkClearedPlots(route, map, xs, y)
  if F.check("arrive at former Route " .. route .. " plots", warp(map, xs[1], y + 1)) then
    F.face("Up")
    F.shot("route_" .. route .. "_cleared")
    for _, x in ipairs(xs) do
      local occupied = false
      for i = 0, 15 do
        local obj = S.gObjectEvents + i * S.ObjectEvent.stride
        if (F.r8(obj) & 1) == 1 and F.rs16(obj + S.ObjectEvent.x) == x + 7
           and F.rs16(obj + S.ObjectEvent.y) == y + 7 then occupied = true end
      end
      F.check("Route " .. route .. " plot " .. x .. " is clear", not occupied)
    end
  end
end

F.run(function()
  if F.check("fresh game boots in hub", F.boot(100)) then
    checkClearedPlots(1, 19, {12}, 17)
    checkClearedPlots(5, 23, {15, 16}, 21)
    for _, site in ipairs(sites) do
      local route, map, x, y, localId, facing = table.unpack(site)
      facing = facing or "Up"
      local offset = approachOffsets[facing]
      local tag = "route_" .. route
      if route == 6 then tag = tag .. (localId == 7 and "_west" or "_east") end
      if route == 25 then tag = tag .. (localId == 16 and "_north" or "_south") end
      if not F.check(tag .. " arrival", warp(map, x + offset[1], y + offset[2])) then break end

      local block = groundBlock(x, y)
      F.check(tag .. " tree on passable elevation-3 ground", (block & 0x0C00) == 0 and (block >> 12) == 3, string.format("block=%04x", block))
      F.face(facing)
      F.shot(tag .. "_tree")
      F.press("A", 2)
      F.idle(100)
      -- Advance the berry count message until the script opens the Yes/No prompt.
      for _ = 1, 4 do
        if F.taskLive(S.Task_HandleYesNoInput) or hasControl() then break end
        F.press("A", 2)
        F.idle(100)
      end
      F.shot(tag .. "_dialog")
      F.check(tag .. " A opens berry picking prompt", F.taskLive(S.Task_HandleYesNoInput))
      F.check(tag .. " talks to berry object", F.r16(S.gSpecialVar_LastTalked) == localId)
      for _ = 1, 10 do
        if hasControl() then break end
        F.press("B", 2)
        F.idle(40)
      end
      F.check(tag .. " decline restores control", hasControl())
    end
  end
  F.finish()
end)

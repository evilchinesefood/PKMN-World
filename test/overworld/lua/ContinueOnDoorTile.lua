-- A save made standing on a door tile that no warp covers must continue on that tile.
--
-- Three rooms let the player stand on one: the back corner of Mahogany's shop (an animated door's
-- behaviour on plain floor), the doorway at the top of the Trainer Hill courtyard and the tile below
-- the S.S. Aqua's lower stairs. CONTINUE treated the tile as the end of a warp and walked the player
-- off it, out of the door: a tile down in the shop, into the wall above the courtyard's doorway and
-- into the stair rail on the ship.
--
-- A scripted warp puts the player on the tile beside it; the step onto it, the save, the soft reset and
-- CONTINUE are real input. The map, the tile and control must come back, and the player must be able to
-- walk back the way it came. The last case saves beside the door as a control.
--
-- The second part saves where a warp or a ride leaves the player: on an arrival mat, a ladder, two
-- kinds of warp pad, stairs both ways, the hub's escalators, open water, underwater, the Mach Bike and
-- plain ground. Scripted warps put the player there. CONTINUE must give back the tile, the avatar state
-- and control, and open the map name popup on the maps that show one and only there.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/ContinueOnDoorTile.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "ContinueOnDoorTile")

local AVATAR_RIDES = 0x1F
local ITEM_MACH_BIKE = 707
local HUB_GROUP, USM_ICO_SAVE, SENTINEL, CONTEXT_SHUTDOWN = 100, 7, 0xFFFF, 2
local CASES = {
  { "shop", 92, 3, 1, 7, "Down", "Up", { 1, 8 } },
  { "courtyard", 87, 3, 7, 2, "Up", "Down", { 7, 1 } },
  { "aqua", 95, 1, 29, 13, "Right", "Left", { 30, 13 } },
  { "control", 87, 3, 7, 3, "Up", "Down", { 7, 2 } },
}

-- tag, map group and number, warp id (0xFF: the coordinates), x, y, popup expected, avatar bits, extra
local PLACES = {
  { "mat", 24, 55, 0, 0, 0, true, 1 },
  { "ladder", 24, 100, 1, 0, 0, true, 1 },
  { "warp_pad", 24, 24, 4, 0, 0, true, 1 },
  { "gym_pad", 14, 0, 2, 0, 0, false, 1 },
  { "stairs_left", 44, 1, 1, 0, 0, true, 1 },
  { "stairs_left_on", 44, 1, 1, 0, 0, true, 1, tile = { 3, 2 } },
  { "stairs_right", 44, 1, 2, 0, 0, true, 1 },
  { "stairs_right_on", 44, 1, 2, 0, 0, true, 1, tile = { 9, 2 } },
  { "escalator_up", 100, 0, 1, 0, 0, false, 1 },
  { "escalator_down", 100, 1, 0, 0, 0, false, 1 },
  { "surfing", 0, 20, 0xFF, 5, 20, true, 8 },
  { "underwater", 0, 50, 0xFF, 10, 4, true, 16 },
  { "plain", 0, 16, 0xFF, 10, 10, true, 1 },
  { "bike", 0, 16, 0xFF, 10, 10, true, 2, bike = true },
}

local function free()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function await(budget)
  for i = 1, budget do
    if free() then return true end
    if i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return free()
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(b)
  for i, v in ipairs(b) do F.w8(SCRIPT_BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0); F.w8(S.sGlobalScriptContext + 1, 1); F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF); F.w8(S.sGlobalScriptContextStatus, 0)
end
local function warp(g, m, x, y, id)
  local b = { 0x39, g, m, id or 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 } -- warp, waitstate, end
  runScript(b)
  F.idle(240)
  return await(900)
end
local function save()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return false end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == 1
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return false
end

-- Press A through the title and the menu until the field is up, then watch the map name popup, which
-- F.boot outlasts. Returns whether the field came up and whether the popup opened.
local function continueWatched(tag)
  for i = 1, 6000 do
    if F.ow() then break end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  joypad.set({})
  local up, seen = F.ow(), 0
  for _ = 1, 90 do
    if F.taskLive(S.Task_MapNamePopUpWindow) then seen = seen + 1 end
    F.idle(1)
  end
  F.shot(tag .. "_popup")
  return up, seen > 0
end
local function rides() return F.r8(S.gPlayerAvatar) & AVATAR_RIDES end
local function walk()
  local from = where()
  for _, dir in ipairs({ "Down", "Right", "Left", "Up" }) do
    F.step(dir)
    if await(300) and where() ~= from then return true end
  end
  return false
end

local function place(c)
  local tag, g, m, id, x, y, shows, ride = table.unpack(c, 1, 8)
  if c.bike then
    runScript({ 0x44, ITEM_MACH_BIKE & 0xFF, ITEM_MACH_BIKE >> 8, 1, 0, 0x02 }); F.idle(10)
    for s = 1, 3 do F.w16(F.sb1() + S.SaveBlock1.registeredItem + 2 * s, 0) end
    F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_MACH_BIKE)
  end
  if not F.check(tag .. ": arrives", warp(g, m, x, y, id) and F.grp() == g and F.mapn() == m, where()) then return end
  F.idle(60); await(600)
  if c.tile then
    for _ = 1, 4 do
      local px, py = F.pos()
      if px == c.tile[1] and py == c.tile[2] then break end
      F.step(px > c.tile[1] and "Left" or px < c.tile[1] and "Right" or py > c.tile[2] and "Up" or "Down")
      await(300)
    end
    local px, py = F.pos()
    if not F.check(tag .. ": stands on the tile", px == c.tile[1] and py == c.tile[2] and F.mapn() == m, where()) then return end
  end
  if c.bike then F.press("Select", 2); F.idle(90); await(300) end
  F.check(tag .. ": the avatar is in the wanted state", rides() == ride, string.format("%02X want %02X", rides(), ride))
  local spot = where()
  F.shot(tag .. "_saved")
  if not F.check(tag .. ": saves", save()) then return end
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({}); F.idle(60)
  local up, shown = continueWatched(tag)
  F.check(tag .. ": the map name popup " .. (shows and "opens" or "stays away"), shown == shows)
  F.check(tag .. ": CONTINUE gives back control", up and await(900))
  F.idle(60)
  F.check(tag .. ": on the saved tile", where() == spot, where() .. " want " .. spot)
  F.check(tag .. ": in the saved avatar state", rides() == ride, string.format("%02X want %02X", rides(), ride))
  F.check(tag .. ": the player can move", walk(), where())
end

F.run(function()
  if not F.check("boot to the hub", F.boot(HUB_GROUP)) then F.finish(); return end
  for _, c in ipairs(CASES) do
    local tag, g, m, x, y, on, back, tile = table.unpack(c)
    local want = string.format("%d/%d (%d,%d)", g, m, tile[1], tile[2])
    F.check(tag .. ": beside the tile", warp(g, m, x, y) and F.grp() == g and F.mapn() == m, where())
    F.step(on)
    if not F.check(tag .. ": the player steps onto the tile", await(300) and where() == want, where() .. " want " .. want) then break end
    F.shot(tag .. "_saved")
    if not F.check(tag .. ": saves there", save()) then break end
    for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
    joypad.set({}); F.idle(60)
    F.check(tag .. ": CONTINUE gives back control", F.boot(nil, true) and await(900))
    F.idle(60)
    F.check(tag .. ": on the saved tile", where() == want, where() .. " want " .. want)
    F.shot(tag .. "_continued")
    F.step(back)
    F.check(tag .. ": the player walks back off it", await(300) and where() == string.format("%d/%d (%d,%d)", g, m, x, y), where())
  end
  for _, c in ipairs(PLACES) do place(c) end
  F.finish()
end)

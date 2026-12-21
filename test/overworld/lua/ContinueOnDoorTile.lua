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
-- Run via test/overworld/mgba-run.sh test/overworld/lua/ContinueOnDoorTile.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "ContinueOnDoorTile")

local HUB_GROUP, USM_ICO_SAVE, SENTINEL, CONTEXT_SHUTDOWN = 100, 7, 0xFFFF, 2
local CASES = {
  { "shop", 92, 3, 1, 7, "Down", "Up", { 1, 8 } },
  { "courtyard", 87, 3, 7, 2, "Up", "Down", { 7, 1 } },
  { "aqua", 95, 1, 29, 13, "Right", "Left", { 30, 13 } },
  { "control", 87, 3, 7, 3, "Up", "Down", { 7, 2 } },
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
local function warp(g, m, x, y)
  local b = { 0x39, g, m, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 } -- warp, waitstate, end
  for i, v in ipairs(b) do F.w8(SCRIPT_BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0); F.w8(S.sGlobalScriptContext + 1, 1); F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF); F.w8(S.sGlobalScriptContextStatus, 0)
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
  F.finish()
end)

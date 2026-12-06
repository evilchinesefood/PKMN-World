-- Route 17's sign says "Press the B Button to stay in place while on a slope", and in FRLG it works.
-- Kanto's Bicycle rides with the Acro Bike's handlers, whose slope state never handed control back to
-- the normal state while the bike was rolling, so B was never read: the slope carried a braking rider
-- all the way to the bottom, and Start could not open the menu mid-slope.
--
-- The suite enters through Route 18's gate with the Bicycle (the gate puts the player on it), rides up
-- Route 17 holding Up, lets go so the slope starts to pull, then holds B. Oracle: the bike stops within a
-- couple of tiles and stays put while B is held, Start opens the menu there, and with B released the
-- slope pulls again. Hoenn's Acro Bike rides the road with the same handler and the same avatar state.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/CyclingRoadSlopeBrake.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "CyclingRoadSlopeBrake")

local HUB = 100
local ROUTE17, ROUTE18, GATE18 = { 37, 35 }, { 37, 36 }, { 60, 0 }
local ITEM_BICYCLE = 706
local FLAG_GOT_BICYCLE = 0xA40 + 0x271
local AVATAR_BIKE = 0x02 | 0x04
local CONTEXT_RUNNING = 0
local BUF = S.gStringVar4 + 960

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function at(x, y) local px, py = F.pos(); return px == x and py == y end
local function mapIs(m) return F.grp() == m[1] and F.mapn() == m[2] end
local function onBike() return F.r8(S.gPlayerAvatar) & AVATAR_BIKE ~= 0 end
local function y() return select(2, F.pos()) end
local function flagSet(id) local a = F.sb1() + S.SaveBlock1.flags + id // 8; F.w8(a, F.r8(a) | (1 << (id % 8))) end
local function state()
  return string.format("%s avatar=%02X acro=%d", where(), F.r8(S.gPlayerAvatar), F.r8(S.gPlayerAvatar + 8))
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 600 do F.idle(1); if F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING then break end end
end
local function addItem(id) runScript({ 0x44, id & 0xFF, id >> 8, 1, 0, 0x02 }) end
local function createMon(species, level)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for _ = 1, 4 do le16(b, 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function waitControl(max)
  for _ = 1, (max or 600) do if hasControl() then return true end; F.idle(1) end
  return false
end
local function warpXY(m, x, yy)
  runScript({ 0x39, m[1], m[2], 0xFF, x & 0xFF, x >> 8, yy & 0xFF, yy >> 8, 0x27, 0x02 })
  for _ = 1, 600 do
    F.idle(4)
    if mapIs(m) and at(x, yy) and hasControl() then F.idle(30); return true end
  end
  return false
end
local function pushInto(dir, target)
  for _ = 1, 400 do
    if mapIs(target) then break end
    joypad.set({ [dir] = true }); emu.frameadvance()
  end
  joypad.set({})
  waitControl(600)
  return mapIs(target)
end
-- Hold the D-pad through each corner (any release on Route 17 lets the slope pull).
local function holdPath(pts)
  for i = 2, #pts do
    local b, vertical = pts[i], pts[i - 1][1] == pts[i][1]
    local ok = false
    for _ = 1, 2400 do
      local px, py = F.pos()
      if (vertical and py == b[2]) or (not vertical and px == b[1]) then ok = true; break end
      local dir
      if vertical then dir = (b[2] > py) and "Down" or "Up" else dir = (b[1] > px) and "Right" or "Left" end
      joypad.set({ [dir] = true }); emu.frameadvance()
    end
    if not ok then joypad.set({}); return false end
  end
  return true
end
local function ride(dir)
  local x0, y0 = F.pos()
  for _ = 1, 40 do
    joypad.set({ [dir] = true }); emu.frameadvance()
    local x, yy = F.pos()
    if x ~= x0 or yy ~= y0 then F.idle(16); return true end
  end
  return false
end

local function brake(tag)
  F.check(tag .. ": at Route 18 east of the gate", warpXY(ROUTE18, 49, 9), state())
  F.check(tag .. ": into the gate on foot", pushInto("Left", GATE18), state())
  F.check(tag .. ": across the gate", F.leg(2, 6), state())
  F.check(tag .. ": out on the road on the bike", pushInto("Left", ROUTE18) and onBike(), state())
  F.idle(30)
  -- Route 18's west end to its north edge, then hold Up into Route 17 and up its slope.
  local x = F.pos()
  for _ = 1, 40 do if x == 12 then break end; ride("Left"); x = F.pos() end
  F.check(tag .. ": below Route 17 at (12,9)", at(12, 9), state())
  F.check(tag .. ": onto Route 17", holdPath({ { 12, 9 }, { 12, 0 } }) and pushInto("Up", ROUTE17), state())
  F.check(tag .. ": climbed to (16,140)", holdPath({ { 12, 159 }, { 12, 157 }, { 16, 157 }, { 16, 140 } }), state())
  joypad.set({})
  local y0 = y()
  F.idle(24)
  local y1 = y()
  F.check(tag .. ": released, the slope pulls the bike down", y1 > y0, string.format("y %d -> %d %s", y0, y1, state()))
  for _ = 1, 40 do joypad.set({ B = true }); emu.frameadvance() end
  local y2 = y()
  for _ = 1, 120 do joypad.set({ B = true }); emu.frameadvance() end
  local y3 = y()
  F.check(tag .. ": holding B stops the bike on the slope", y3 == y2 and y3 <= y1 + 3, string.format("y %d -> %d -> %d %s", y1, y2, y3, state()))
  F.shot(tag .. "_braked")
  -- Start with B still held: the menu opens where the bike stands.
  for _ = 1, 2 do joypad.set({ B = true, Start = true }); emu.frameadvance() end
  joypad.set({}); F.idle(40)
  local p = F.r32(S.sUsmState)
  local opened = p >= 0x02000000 and p < 0x02040000 and F.r8(p + 23) > 0
  F.check(tag .. ": Start opens the menu mid-slope", opened and y() == y3, string.format("usm=%08X %s", p, state()))
  F.shot(tag .. "_menu")
  for _ = 1, 8 do if hasControl() then break end; F.press("B", 2); F.idle(20) end
  waitControl(300)
  local y4 = y()
  F.idle(40)
  F.check(tag .. ": with B released the slope pulls again", y() > y4, string.format("y %d -> %d %s", y4, y(), state()))
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  createMon(25, 30)
  for i = 0, 79 do F.w8(F.sb3() + S.SaveBlock3.kantoTrainerFlags + i, 0xFF) end
  addItem(ITEM_BICYCLE); flagSet(FLAG_GOT_BICYCLE)
  brake("bicycle")
  F.finish()
end)

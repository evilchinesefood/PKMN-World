-- A player with no bike at all can reach Kanto's Cycling Road side on foot with the Sky Charm. The
-- first tile inside Route 18's gate from that side armed the road (VAR_MAP_SCENE_ROUTE16 = 1), so
-- stepping straight back out made Route 18 force a bike on them that the Bag did not hold: they rode an
-- Acro Bike they could not get off, the Sky Charm refused to take off from it, and the gate's guard
-- then stopped the "pedestrian" who was riding. A walker with no bike must stay on foot. A player
-- carrying a bike who does the same is still put on it, as FRLG puts every bike owner on the road.
--
-- Kanto's third badge unlocks the Sky Charm. The suite takes off east of Route 18's gate, flies over it,
-- lands on the road side, walks into the gate's west door, takes one step in and walks back out. It does
-- the same at Route 16's north gate, whose road-side tiles run the same script, then repeats Route 18
-- carrying a Mach Bike.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/CyclingRoadNoBikeWalker.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "CyclingRoadNoBikeWalker")

local HUB = 100
local ROUTE16, GATE16, ROUTE18, GATE18 = { 37, 34 }, { 59, 1 }, { 37, 36 }, { 60, 0 }
local FUCHSIA_PC = { 45, 5 }
local ITEM_BICYCLE, ITEM_MACH_BIKE, ITEM_ACRO_BIKE = 706, 707, 708
local ITEM_SKY_CHARM = 891
local FLAG_SYS_ON_CYCLING_ROAD = 0xDC6
local FLAG_KANTO_BADGE_3 = 0xA40 + 0x0D
local VAR_MAP_SCENE_ROUTE16 = 0xA037
local AVATAR_BIKE = 0x02 | 0x04
local CONTEXT_RUNNING = 0
local BUF = S.gStringVar4 + 960

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function at(x, y) local px, py = F.pos(); return px == x and py == y end
local function mapIs(m) return F.grp() == m[1] and F.mapn() == m[2] end
local function onBike() return F.r8(S.gPlayerAvatar) & AVATAR_BIKE ~= 0 end
local function flying() return F.r8(S.sFlightActive) ~= 0 end
local function flagGet(id) return (F.r8(F.sb1() + S.SaveBlock1.flags + id // 8) >> (id % 8)) & 1 == 1 end
local function flagSet(id) local a = F.sb1() + S.SaveBlock1.flags + id // 8; F.w8(a, F.r8(a) | (1 << (id % 8))) end
local function flagClear(id) local a = F.sb1() + S.SaveBlock1.flags + id // 8; F.w8(a, F.r8(a) & ~(1 << (id % 8))) end
local function scene16Addr() return F.sb3() + S.SaveBlock3.regionVars + (VAR_MAP_SCENE_ROUTE16 - 0xA000) * 2 end
local function scene16() return F.r16(scene16Addr()) end
local function state()
  return string.format("%s avatar=%02X road=%s scene16=%d flying=%s", where(), F.r8(S.gPlayerAvatar),
    tostring(flagGet(FLAG_SYS_ON_CYCLING_ROAD)), scene16(), tostring(flying()))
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
local function warpXY(m, x, y)
  runScript({ 0x39, m[1], m[2], 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
  for _ = 1, 600 do
    F.idle(4)
    if mapIs(m) and at(x, y) and hasControl() then F.idle(30); return true end
  end
  return false
end
local function warpW(m, w)
  runScript({ 0x39, m[1], m[2], w, 0, 0, 0, 0, 0x27, 0x02 })
  for _ = 1, 600 do
    F.idle(4)
    if mapIs(m) and hasControl() then F.idle(30); return true end
  end
  return false
end
local function pushInto(dir, target)
  for _ = 1, 300 do
    if mapIs(target) then break end
    joypad.set({ [dir] = true }); emu.frameadvance()
  end
  joypad.set({})
  waitControl(600); F.idle(60)
  return mapIs(target)
end
local function skyCharm()
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_SKY_CHARM)
  F.press("Select", 2); F.idle(150)
  for _ = 1, 10 do
    if hasControl() then break end
    F.press("B", 2); F.idle(40)
  end
  F.idle(20)
end
local function flyTo(tx, ty)
  for _ = 1, 40 do
    local x, y = F.pos()
    if x == tx and y == ty then return true end
    local dir = (x < tx) and "Right" or (x > tx) and "Left" or (y < ty) and "Down" or "Up"
    for _ = 1, 30 do
      joypad.set({ [dir] = true }); emu.frameadvance()
      local nx, ny = F.pos()
      if nx ~= x or ny ~= y then break end
    end
    F.idle(24)
  end
  return at(tx, ty)
end

-- Take off east of a gate, land on its road (west) side, walk in by its west door, one step in, and back
-- out the same door.
local R18 = { tag = "r18", route = ROUTE18, gate = GATE18, takeoff = { 52, 9 }, land = { 38, 9 }, door = { 40, 9 } }
local R16 = { tag = "r16", route = ROUTE16, gate = GATE16, takeoff = { 29, 13 }, land = { 18, 13 }, door = { 19, 13 } }
-- Each part starts from a clean road and on foot: an earlier part that left a forced bike behind must
-- not decide this one. Fuchsia's Pokemon Center is indoors, so arriving there puts the player on foot.
local function resetRoad()
  F.w16(scene16Addr(), 0); flagClear(FLAG_SYS_ON_CYCLING_ROAD)
  warpW(FUCHSIA_PC, 0)
end
local function stepInAndOut(tag, g)
  tag = tag .. " " .. g.tag
  resetRoad()
  F.check(tag .. ": on foot east of the gate", warpXY(g.route, g.takeoff[1], g.takeoff[2]) and not onBike(), state())
  skyCharm()
  F.check(tag .. ": took off with the Sky Charm", flying(), state())
  F.check(tag .. ": flew west over the gate", flyTo(g.land[1], g.land[2]), state())
  skyCharm()
  F.check(tag .. ": landed on the road side on foot", not flying() and not onBike() and scene16() == 0, state())
  F.check(tag .. ": walked to the gate's west door", F.leg(g.door[1], g.door[2]), state())
  F.check(tag .. ": into the gate", pushInto("Right", g.gate), state())
  F.check(tag .. ": one step in", F.step("Right"), state())
  F.step("Left")
  F.check(tag .. ": back out the west door", pushInto("Left", g.route), state())
  F.shot(tag:gsub(" ", "_") .. "_outside")
end
local function walkerStaysOnFoot(g)
  stepInAndOut("walker", g)
  F.check("walker " .. g.tag .. ": a player with no bike stays on foot", not onBike(), state())
  F.check("walker " .. g.tag .. ": the road is not armed for them", scene16() == 0 and not flagGet(FLAG_SYS_ON_CYCLING_ROAD), state())
  skyCharm()
  F.check("walker " .. g.tag .. ": and the Sky Charm still takes off", flying(), state())
  if flying() then skyCharm() end
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  createMon(25, 30)
  addItem(ITEM_SKY_CHARM)
  flagSet(FLAG_KANTO_BADGE_3)
  for i = 0, 79 do F.w8(F.sb3() + S.SaveBlock3.kantoTrainerFlags + i, 0xFF) end
  F.check("setup: no bike of any kind", F.itemCount(ITEM_BICYCLE) + F.itemCount(ITEM_MACH_BIKE) + F.itemCount(ITEM_ACRO_BIKE) == 0, "")

  walkerStaysOnFoot(R18)
  walkerStaysOnFoot(R16)

  addItem(ITEM_MACH_BIKE)
  stepInAndOut("rider", R18)
  F.check("rider: a bike owner is put on the Mach Bike", F.r8(S.gPlayerAvatar) & 0x02 ~= 0, state())
  F.check("rider: and the road is armed", scene16() == 1 and flagGet(FLAG_SYS_ON_CYCLING_ROAD), state())
  F.finish()
end)

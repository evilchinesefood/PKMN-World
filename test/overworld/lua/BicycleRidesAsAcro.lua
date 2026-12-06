-- Kanto's Bicycle rides as Hoenn's Acro Bike, and by the owner's decision on #1145 it stays that
-- way: it hops sideways on Route 119's rails and wheelies with B, which FireRed's Bicycle cannot.
-- This suite pins that ride.
--
-- Reference: the Acro Bike and the Mach Bike are mounted with SELECT on Route 119 and their avatar
-- state and player graphics recorded. The Bicycle, mounted the same way, must match the Acro Bike in
-- both and the Mach Bike in neither, then ride onto the rail and along it, hop sideways onto the
-- isolated stone and back, and wheelie and bunny hop with B. In each region (Route 2 in Kanto, Route
-- 32 in Johto, Route 106 in Hoenn) it mounts, wheelies and rides into a cave through its entrance, a
-- walked warp that stores the avatar state for the next map; in the cave it must still be the Acro
-- Bike and still wheelie. Last, saved on the rail and continued after a soft reset, it is still the
-- Acro Bike on the same tile and still hops sideways.
--
-- Setup is debug-side: the party, the bikes in the Bag, the bike on SELECT, coordinate warps, the
-- region, beaten trainers and a Repel. Every mount, ride, hop, warp step, save and Continue is input.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "BicycleRidesAsAcro")

local HUB = 100
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local REGION_KANTO, REGION_JOHTO, REGION_HOENN = 1, 2, 3
local ITEM_BICYCLE, ITEM_MACH_BIKE, ITEM_ACRO_BIKE = 706, 707, 708
local FLAG_GOT_BICYCLE = 0xA40 + 0x271
local TRAINER_FLAGS_START, TRAINER_FLAGS_END = 0x500, 0x947
local VAR_REPEL_STEP_COUNT = 0x4021
local SPECIES_LAPRAS, MOVE_SURF = 131, 57
local AVATAR_STATE, AVATAR_MACH, AVATAR_ACRO = 0x1F, 0x02, 0x04
local ACRO_NORMAL, ACRO_WHEELIE, ACRO_HOP = 0, 2, 3
local USM_ICO_SAVE = 7
local SENTINEL = 0xFFFF
local ROUTE119 = { 0, 34 }
local ROUTE106, GRANITE_CAVE_1F = { 0, 21 }, { 24, 7 }
local ROUTE2, DIGLETTS_CAVE_NORTH = { 37, 20 }, { 35, 36 }
local ROUTE32, UNION_CAVE_1F = { 75, 5 }, { 82, 2 }

-- ---- memory -------------------------------------------------------------------------------------
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function mapIs(m) return F.grp() == m[1] and F.mapn() == m[2] end
local function at(m, x, y) local px, py = F.pos(); return mapIs(m) and px == x and py == y end
local function avatar() return F.r8(S.gPlayerAvatar) end
local function acroState() return F.r8(S.gPlayerAvatar + 8) end
local function tts() return F.r8(S.gPlayerAvatar + S.PlayerAvatar.tileTransitionState) end
local function playerObj() return S.gObjectEvents + F.r8(S.gPlayerAvatar + 5) * S.ObjectEvent.stride end
local function gfx() return F.r16(playerObj() + S.ObjectEvent.graphicsId) end
local function state()
  return string.format("%s avatar=%02X acro=%d gfx=%d lock=%d ctx=%d", where(), avatar(), acroState(), gfx(),
    F.r8(S.sLockFieldControls), F.r8(S.sGlobalScriptContextStatus))
end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function setRegion(r)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, r)
  F.w32(S.gCurrentRegion, r)
end
local function setFlagBits(first, last)
  for id = first, last do
    local a = F.sb1() + S.SaveBlock1.flags + id // 8
    F.w8(a, F.r8(a) | (1 << (id % 8)))
  end
end

-- ---- injected scripts (setup only) --------------------------------------------------------------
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
  for _ = 1, 300 do F.idle(1); if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then break end end
end
local function setvar(id, v) local b = { 0x16 }; le16(b, id); le16(b, v); b[#b + 1] = 0x02; runScript(b) end
local function addItem(id) local b = { 0x44 }; le16(b, id); le16(b, 1); b[#b + 1] = 0x02; runScript(b) end
local function createmon(species, level, move)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  le16(b, move); for _ = 2, 4 do le16(b, 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
-- A scripted warp (it resets the avatar, so the player arrives on foot), waitstate, end.
local function warp(m, x, y)
  for _ = 1, 30 do
    if hasControl() then break end
    F.press("B", 2); F.idle(20)
  end
  local b = { 0x39, m[1], m[2], 0xFF }; le16(b, x); le16(b, y)
  b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 600 do
    F.idle(4)
    if at(m, x, y) and hasControl() then F.idle(30); return true end
  end
  return false
end

-- ---- the bike -----------------------------------------------------------------------------------
local function settle(max)
  for _ = 1, (max or 120) do
    if tts() == 0 and hasControl() then return true end
    F.idle(1)
  end
  return false
end
-- SELECT with the bike registered, as a player mounts or gets off it.
local function pressSelect(item)
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, item)
  F.press("Select", 2); F.idle(60)
  settle()
end
local function onBike() return avatar() & (AVATAR_MACH | AVATAR_ACRO) ~= 0 end
-- One tile: hold the direction until the coordinates change, then let go.
local function ride(dir)
  local x0, y0 = F.pos()
  for _ = 1, 40 do
    joypad.set({ [dir] = true }); emu.frameadvance()
    local x, y = F.pos()
    if x ~= x0 or y ~= y0 then joypad.set({}); return true end
  end
  joypad.set({}); F.idle(10); settle()
  return false
end
local function rideTo(dir, m, x, y)
  for _ = 1, 20 do
    if at(m, x, y) then return true end
    if not ride(dir) then break end
    settle(); F.idle(2)
  end
  return at(m, x, y)
end
-- Hold a direction into a warp tile until the map changes and control returns.
local function rideInto(dir, m)
  for _ = 1, 400 do
    if mapIs(m) then break end
    joypad.set({ [dir] = true }); emu.frameadvance()
  end
  joypad.set({})
  for _ = 1, 600 do if mapIs(m) and hasControl() then break end; F.idle(1) end
  F.idle(30); settle()
  return mapIs(m)
end
-- B and a direction tapped together from standing: the sideways hop.
local function sideJump(dir)
  F.idle(6)
  local x0, y0 = F.pos()
  for _ = 1, 3 do joypad.set({ B = true, [dir] = true }); emu.frameadvance() end
  for _ = 1, 40 do
    joypad.set({}); emu.frameadvance()
    local x, y = F.pos()
    if x ~= x0 or y ~= y0 then return true end
  end
  return false
end

-- ---- oracles ------------------------------------------------------------------------------------
local REF = {}
local function isAcro(tag)
  F.check(tag .. ": the avatar state is the Acro Bike's", avatar() & AVATAR_STATE == REF.acroState,
    state() .. string.format(" acroRef=%02X machRef=%02X", REF.acroState, REF.machState))
  F.check(tag .. ": the player draws on the Acro Bike", gfx() == REF.acroGfx,
    state() .. " acroGfx=" .. REF.acroGfx .. " machGfx=" .. REF.machGfx)
end
-- B held from standing: a wheelie at once, a bunny hop by 50 frames, a normal ride once let go.
local function wheelie(tag)
  settle(); F.idle(10)
  local x0, y0 = F.pos()
  for _ = 1, 6 do joypad.set({ B = true }); emu.frameadvance() end
  local w = acroState()
  for _ = 1, 44 do joypad.set({ B = true }); emu.frameadvance() end
  local h = acroState()
  F.shot(tag:gsub("%W", "_") .. "_hop")
  joypad.set({}); F.idle(40); settle()
  local x1, y1 = F.pos()
  F.check(tag .. ": B pops a standing wheelie", w == ACRO_WHEELIE, state() .. " acro after 6 frames=" .. w)
  F.check(tag .. ": B held on turns it into a bunny hop", h == ACRO_HOP, "acro after 50 frames=" .. h)
  F.check(tag .. ": B let go lands a normal ride on the same tile", acroState() == ACRO_NORMAL and hasControl()
    and x0 == x1 and y0 == y1, state())
end

-- Mount the Bicycle at (x,y) in region r and check it is the Acro Bike, then ride into the cave.
local function cave(tag, region, outside, x, y, inside)
  setRegion(region)
  if not F.check(tag .. ": reached " .. outside[1] .. "/" .. outside[2] .. " (" .. x .. "," .. y .. ")",
    warp(outside, x, y), where()) then return end
  pressSelect(ITEM_BICYCLE)
  if not F.check(tag .. ": SELECT mounts the Bicycle", onBike(), state()) then return end
  isAcro(tag .. " outside")
  wheelie(tag .. " outside")
  local before = avatar()
  local entered = rideInto("Up", inside)
  F.L(string.format("  %s: avatar %02X on the step into the entrance, %02X in the cave", tag, before, avatar()))
  if not F.check(tag .. ": rode the Bicycle into the cave", entered and onBike(), state()) then return end
  F.shot(tag:gsub("%W", "_") .. "_in_cave")
  isAcro(tag .. " in the cave")
  F.check(tag .. ": rides on in the cave", ride("Up") and settle(), state())
  wheelie(tag .. " in the cave")
end

local function driveSave()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  -- A Start pressed on the frame a rail ride settles is not read (on the master ROM too); wait.
  F.idle(30)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == 1 and "done" or "failed"
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout"
end
local function softReset()
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  createmon(SPECIES_LAPRAS, 100, MOVE_SURF)
  addItem(ITEM_BICYCLE); addItem(ITEM_MACH_BIKE); addItem(ITEM_ACRO_BIKE)
  setFlagBits(FLAG_GOT_BICYCLE, FLAG_GOT_BICYCLE)
  setFlagBits(TRAINER_FLAGS_START, TRAINER_FLAGS_END)
  for i = 0, 79 do F.w8(F.sb3() + S.SaveBlock3.kantoTrainerFlags + i, 0xFF) end
  for i = 0, 31 do F.w8(F.sb3() + S.SaveBlock3.johtoTrainerFlags + i, 0xFF) end
  setvar(VAR_REPEL_STEP_COUNT, 0x3FFF)

  -- The reference bikes on Route 119.
  setRegion(REGION_HOENN)
  if not F.check("reference: reached Route 119 (13,20)", warp(ROUTE119, 13, 20), where()) then F.finish(); return end
  local footGfx = gfx()
  pressSelect(ITEM_ACRO_BIKE)
  REF.acroState, REF.acroGfx = avatar() & AVATAR_STATE, gfx()
  F.check("reference: SELECT mounts the Acro Bike", REF.acroState == AVATAR_ACRO and REF.acroGfx ~= footGfx, state())
  pressSelect(ITEM_ACRO_BIKE)
  F.check("reference: SELECT again gets off it", not onBike() and gfx() == footGfx, state())
  pressSelect(ITEM_MACH_BIKE)
  REF.machState, REF.machGfx = avatar() & AVATAR_STATE, gfx()
  F.check("reference: SELECT mounts the Mach Bike, a different bike", REF.machState == AVATAR_MACH
    and REF.machGfx ~= footGfx and REF.machGfx ~= REF.acroGfx, state())
  pressSelect(ITEM_MACH_BIKE)
  F.check("reference: and gets off it", not onBike(), state())

  -- The Bicycle on Route 119's rails: the first rail runs (15,18) to (17,18) over the river, with an
  -- isolated stone at (17,17) that only a sideways hop reaches.
  pressSelect(ITEM_BICYCLE)
  F.check("r119: SELECT mounts the Bicycle", onBike(), state())
  isAcro("r119")
  F.check("r119: rides onto the rail's first tile (15,18)", rideTo("Up", ROUTE119, 13, 18)
    and rideTo("Right", ROUTE119, 15, 18), state())
  F.check("r119: rides along the rail to its end (17,18)", rideTo("Right", ROUTE119, 17, 18), state())
  F.shot("r119_rail_end")
  F.check("r119: hops sideways onto the isolated stone (17,17)", sideJump("Up") and settle() and at(ROUTE119, 17, 17), state())
  F.shot("r119_stone")
  F.check("r119: and back down to the rail (17,18)", sideJump("Down") and settle() and at(ROUTE119, 17, 18), state())
  F.check("r119: rides back off the rail to (14,18)", rideTo("Left", ROUTE119, 14, 18), state())
  wheelie("r119")
  isAcro("r119 after the tricks")

  -- A walked warp into a cave in each region.
  cave("hoenn", REGION_HOENN, ROUTE106, 48, 17, GRANITE_CAVE_1F)
  cave("kanto", REGION_KANTO, ROUTE2, 17, 12, DIGLETTS_CAVE_NORTH)
  cave("johto", REGION_JOHTO, ROUTE32, 17, 92, UNION_CAVE_1F)

  -- Save on the rail, soft reset, Continue.
  setRegion(REGION_HOENN)
  if F.check("continue: reached Route 119 (13,20)", warp(ROUTE119, 13, 20), where()) then
    pressSelect(ITEM_BICYCLE)
    F.check("continue: rode the Bicycle to the rail's end (17,18)", onBike() and rideTo("Up", ROUTE119, 13, 18)
      and rideTo("Right", ROUTE119, 17, 18), state())
    local status = driveSave()
    F.check("continue: saved on the rail", status == "done", status)
    local saved = where()
    softReset(); F.idle(60)
    F.check("continue: reached the field", F.boot(nil, true))
    for _ = 1, 600 do if hasControl() then break end; F.idle(1) end
    F.idle(30); settle()
    F.shot("continue_rail")
    F.check("continue: same map and tile", where() == saved, where() .. " vs " .. saved)
    F.check("continue: still on the bike", onBike(), state())
    isAcro("continue")
    F.check("continue: hops sideways onto the stone (17,17)", sideJump("Up") and settle() and at(ROUTE119, 17, 17), state())
    F.check("continue: and back down to the rail (17,18)", sideJump("Down") and settle() and at(ROUTE119, 17, 18), state())
    F.check("continue: rides back off the rail to (14,18)", rideTo("Left", ROUTE119, 14, 18), state())
    wheelie("continue")
  end
  F.finish()
end)

-- Strength boulders dropped down holes, spin panels and warp pads.
--
-- Nothing drove a Strength boulder into a hole, and the two ports wire that drop up differently:
-- Kanto's Seafoam boulders name the flag that reveals the boulder one floor down, while Johto's
-- Ice Path boulders name the flag that remembers the drop. Both go through
-- HandleBoulderFallThroughHole, so both are played here from the map entrance with real pushes.
--
-- Scenarios (PW_BLD_ONLY=<name> runs one):
--   icepath   push the Ice Path B1F boulder at (14,13) into the hole at (11,16), then leave the
--             floor and come back: the drop must stick, and B2F must show the frozen boulder the
--             floor's own on-load script places for it.
--   seafoam   the same for Seafoam Islands B1F, where the drop reveals the boulder on B2F.
--   spin      a seeded mash over Rocket Hideout B2F's spin panels.
--   warppads  a seeded mash over Mossdeep Gym's warp pads.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/BoulderHolesAndPanels.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "BoulderHolesAndPanels")

local HUB_GROUP = 100
local CONTEXT_SHUTDOWN = 2
local FLAG_SYS_USE_STRENGTH = 0x971
local FLAG_JOHTO_BASE = 0x6000
local FLAG_ICE_PATH_BOULDER_2_DROPPED = FLAG_JOHTO_BASE + 0x261
local METATILE_IcePath_FrozenBoulder = 0x33F
local GFX_PUSHABLE_BOULDER = 60   -- read back at runtime, see boulderAt

local BASE = tonumber(os.getenv("PW_BLD_SEED")) or 1
local ONLY = os.getenv("PW_BLD_ONLY")

local seed = BASE
local function rnd(n)
  seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF
  return (seed >> 8) % n
end
local function reseed(tag)
  local h = BASE & 0x7FFFFFFF
  for i = 1, #tag do h = ((h ~ tag:byte(i)) * 16777619) & 0x7FFFFFFF end
  seed = h
  F.L(string.format("== %s == seed=%d", tag, seed))
end

local function locked() return F.r8(S.sLockFieldControls) ~= 0 end
local function hasControl()
  return F.ow() and not locked() and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function awaitControl(maxT)
  for _ = 1, (maxT or 600) do
    if hasControl() then return true end
    F.idle(1)
  end
  return hasControl()
end
local function at() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end

-- the live map grid, so "walkable" is the game's own answer and not a copy of the layout file
local function gridEntry(x, y)
  local w = F.r32(S.gBackupMapLayout)
  local p = F.r32(S.gBackupMapLayout + 8)
  if p < 0x02000000 then return 0x03FF end
  return F.r16(p + 2 * ((y + 7) * w + (x + 7)))
end
local function metatileAt(x, y) return gridEntry(x, y) & 0x3FF end
local function walkableHere()
  local x, y = F.pos()
  return ((gridEntry(x, y) >> 10) & 3) == 0
end

local USM_ICO_SAVE = 7
local SAVE_SENTINEL = 0xFFFF

local function openStart()
  for _ = 1, 200 do
    if hasControl() then break end
    F.press("B", 2); F.idle(8)
  end
  for _ = 1, 40 do
    F.press("Start", 1); F.idle(1)
    if F.r8(S.sLockFieldControls) ~= 0 then F.idle(60); return true end
  end
  return false
end

local function driveSave()
  F.w16(S.gSaveAttemptStatus, SAVE_SENTINEL)
  if not openStart() then return "nomenu" end
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SAVE_SENTINEL then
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

local function flagByte(base, id) return base + (id >> 3), 1 << (id & 7) end
local function sysFlag(id, on)
  local a, b = flagByte(F.sb1() + S.SaveBlock1.flags, id)
  local v = F.r8(a)
  F.w8(a, on and (v | b) or (v & ~b))
  return (F.r8(a) & b) ~= 0
end
local function johtoFlag(id)
  local a, b = flagByte(F.sb3() + S.SaveBlock3.johtoFlags, id - FLAG_JOHTO_BASE)
  return (F.r8(a) & b) ~= 0
end

-- the live object list, so a boulder is "there" only if the game has one standing on that tile
local function objectAt(x, y)
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) ~= 0 and F.r16(o + S.ObjectEvent.x) == x + 7 and F.r16(o + S.ObjectEvent.y) == y + 7 then
      return o, F.r16(o + 0x04)
    end
  end
end

local DELTA = { Up = { 0, -1 }, Down = { 0, 1 }, Left = { -1, 0 }, Right = { 1, 0 } }

-- one tile of walking. A Strength push is not a walk: PushBoulder_Move walks the player in place
-- while the boulder moves, so the push and the step into the vacated tile are two presses.
local function walkStep(dir)
  -- Turning up beside a signpost reads it (#1244), as the Ice Path B1F sign by the ladder does.
  -- Pressing away closes that box; the step is then walked.
  if locked() and F.r8(S.gMsgBoxIsCancelable) ~= 0 then
    for _ = 1, 120 do
      joypad.set({ [dir] = true }); emu.frameadvance()
      if not locked() then break end
    end
    joypad.set({}); F.idle(4)
    F.L("    closed a sign read by walking in, with " .. dir)
  end
  local x0, y0 = F.pos()
  for _ = 1, 40 do
    joypad.set({ [dir] = true }); emu.frameadvance()
    local x, y = F.pos()
    if x ~= x0 or y ~= y0 then
      for _ = 1, 14 do joypad.set({ [dir] = true }); emu.frameadvance() end
      joypad.set({}); F.idle(4)
      return true
    end
    if locked() or not F.ow() then break end
  end
  joypad.set({}); F.idle(4)
  return false
end

local function pushStep(dir)
  local px, py = F.pos()
  local d = DELTA[dir]
  local bx, by = px + d[1], py + d[2]
  if not objectAt(bx, by) then return false, "nothing to push" end
  for _ = 1, 240 do
    joypad.set({ [dir] = true }); emu.frameadvance()
    if not objectAt(bx, by) and hasControl() then
      joypad.set({}); F.idle(10)
      -- the player pushed in place; walk into the tile the boulder left
      local nx, ny = F.pos()
      if nx == px and ny == py then return walkStep(dir), "pushed" end
      return true, "pushed and walked"
    end
  end
  joypad.set({}); F.idle(10)
  return false, "boulder did not move"
end

-- hold a direction until the player leaves the tile, then let a panel or slide ride play out
local function rideStep(dir)
  local x0, y0 = F.pos()
  for _ = 1, 60 do
    joypad.set({ [dir] = true }); emu.frameadvance()
    local x, y = F.pos()
    if x ~= x0 or y ~= y0 then break end
    if locked() or not F.ow() then break end
  end
  joypad.set({})
  local still, lx, ly = 0, F.pos()
  for _ = 1, 900 do
    emu.frameadvance()
    local x, y = F.pos()
    if x == lx and y == ly then still = still + 1 else still = 0; lx, ly = x, y end
    if locked() or not F.ow() then break end
    if still > 22 and F.r8(S.gPlayerAvatar + 3) == 0 then break end
  end
  local x, y = F.pos()
  return x, y, x ~= x0 or y ~= y0
end

local function walkPlan(plan, tag)
  for i, s in ipairs(plan) do
    local kind, dir = s[1], s[2]
    local moved
    if kind == "push" then moved = pushStep(dir) else moved = walkStep(dir) end
    if not moved then
      local px, py = F.pos()
      for _, d in ipairs({ { 1, 0, "E" }, { -1, 0, "W" }, { 0, 1, "S" }, { 0, -1, "N" } }) do
        local gx, gy = px + d[1], py + d[2]
        local e = gridEntry(gx, gy)
        local o = objectAt(gx, gy)
        F.L(string.format("    %s (%d,%d) metatile=%03X col=%d elev=%d object=%s",
          d[3], gx, gy, e & 0x3FF, (e >> 10) & 3, (e >> 12) & 0xF, o and "yes" or "no"))
      end
      for i2 = 0, 15 do
        local o = S.gObjectEvents + i2 * S.ObjectEvent.stride
        if (F.r8(o) & 1) ~= 0 then
          F.L(string.format("    obj %2d gfx=%3d local=%d (%d,%d) elev=%d", i2, F.r16(o + 0x04),
            F.r8(o + S.ObjectEvent.localId), F.r16(o + S.ObjectEvent.x) - 7,
            F.r16(o + S.ObjectEvent.y) - 7, F.r8(o + 0x0B)))
        end
      end
      F.check(tag .. ": the push plan walks through", false,
        string.format("step %d %s %s stuck at %s", i, kind, dir, at()))
      F.shot(tag .. "_stuck")
      return false
    end
    if F.reportCrash(tag .. "_" .. i) then
      F.check(tag .. ": no crash screen", false, string.format("step %d at %s", i, at()))
      return false
    end
  end
  return true
end

local function plan(spec)
  local out = {}
  for word in spec:gmatch("%S+") do
    local kind, dir = word:match("^(%a)(%a+)$")
    out[#out + 1] = { kind == "p" and "push" or "walk", dir }
  end
  return out
end

----------------------------------------------------------------------------------------------
local cases = {}

-- Ice Path B1F (94,8), warp 0 is the ladder from 1F at (9,20). Shortest plan from there that
-- pushes the boulder at (14,13) into the hole at (11,16).
local ICEPATH_PLAN = plan([[
wLeft wUp wLeft wUp wLeft wUp wUp wUp wUp wUp wUp wUp wUp wRight
wUp wUp wRight wUp wRight wRight wRight wDown wDown wDown wDown wDown wDown wRight
wRight pRight wUp wRight pDown pDown pDown wRight wDown wDown wLeft pUp wRight wUp
pLeft pLeft pLeft pLeft pLeft wRight wRight wDown wDown wLeft wLeft wLeft wUp wLeft
wUp wUp wRight pDown wLeft wDown pRight
]])

cases.icepath = function()
  reseed("icepath")
  if not F.warpTo(0, 9, 4, 0, 0, 8, 0, 0, 0, 94, 8, "icepath") then
    F.check("icepath: reached Ice Path B1F", false); return
  end
  F.L("  strength flag now " .. tostring(sysFlag(FLAG_SYS_USE_STRENGTH, true)))
  local _, gfx = objectAt(14, 13)
  F.check("icepath: the boulder stands at (14,13)", gfx ~= nil, string.format("gfx=%s", tostring(gfx)))
  if not gfx then return end
  F.check("icepath: the drop flag starts clear", not johtoFlag(FLAG_ICE_PATH_BOULDER_2_DROPPED))
  if not walkPlan(ICEPATH_PLAN, "icepath") then return end
  F.check("icepath: control returns after the drop", awaitControl(900), at())
  F.check("icepath: the player is on a walkable tile", walkableHere(), at())
  F.check("icepath: the boulder fell down the hole", objectAt(11, 16) == nil, at())
  F.shot("icepath_dropped")
  F.check("icepath: the drop is remembered", johtoFlag(FLAG_ICE_PATH_BOULDER_2_DROPPED), at())
  -- down to B2F and back: a dropped boulder must not be standing on B1F again
  if not F.warpTo(0, 9, 4, 0, 0, 9, 0, 0, 0, 94, 9, "icepath_b2f") then
    F.check("icepath: reached Ice Path B2F", false); return
  end
  F.check("icepath: B2F shows the boulder that fell", metatileAt(12, 17) == METATILE_IcePath_FrozenBoulder,
    string.format("metatile %03X at (12,17)", metatileAt(12, 17)))
  F.shot("icepath_b2f")
  if not F.warpTo(0, 9, 4, 0, 0, 8, 0, 0, 0, 94, 8, "icepath_back") then
    F.check("icepath: re-entered Ice Path B1F", false); return
  end
  local _, again = objectAt(14, 13)
  F.check("icepath: the dropped boulder does not come back", again == nil,
    string.format("gfx=%s", tostring(again)))
  -- save on the floor the boulder fell through and Continue: the floor keeps its own migration
  -- hook (RefreshSavedIcePath), so a save made here must come back on the same tile
  local bx, by = F.pos()
  F.check("icepath: saved inside Ice Path B1F", driveSave() == "done", at())
  softReset(); F.idle(60)
  F.check("icepath: continued to the field", F.boot(nil, true))
  F.check("icepath: no crash screen after the reload", not F.reportCrash("icepath_continue"))
  F.check("icepath: control returns after the reload", awaitControl(900), at())
  local cx, cy = F.pos()
  F.check("icepath: Continue comes back on the same tile",
    F.grp() == 94 and F.mapn() == 8 and cx == bx and cy == by,
    string.format("%s, saved at (%d,%d)", at(), bx, by))
  local _, afterLoad = objectAt(14, 13)
  F.check("icepath: the drop survives the reload", afterLoad == nil and
    johtoFlag(FLAG_ICE_PATH_BOULDER_2_DROPPED), string.format("gfx=%s", tostring(afterLoad)))
  F.shot("icepath_continue")
end

-- Seafoam Islands B1F (35,84). Warp 9 is the drop from 1F at (21,8), one tile west of the
-- boulder that sits beside the hole at (23,8): a single push drops it to B2F.
cases.seafoam = function()
  reseed("seafoam")
  if not F.warpTo(0, 3, 5, 0, 8, 4, 0, 0, 9, 35, 84, "seafoam") then
    F.check("seafoam: reached Seafoam Islands B1F", false); return
  end
  sysFlag(FLAG_SYS_USE_STRENGTH, true)
  local _, gfx = objectAt(22, 8)
  F.check("seafoam: the boulder stands beside the hole", gfx ~= nil, string.format("gfx=%s", tostring(gfx)))
  if not gfx then return end
  local pushed, why = pushStep("Right")
  F.check("seafoam: the boulder can be pushed into the hole", pushed, tostring(why))
  F.check("seafoam: control returns after the drop", awaitControl(900), at())
  F.check("seafoam: no crash screen", not F.reportCrash("seafoam_drop"))
  F.check("seafoam: the boulder fell down the hole", objectAt(23, 8) == nil, at())
  F.shot("seafoam_dropped")
  -- the drop reveals the boulder one floor down: B2F (35,85) keeps its own copy at (22,8)
  if not F.warpTo(0, 3, 5, 0, 8, 5, 0, 0, 4, 35, 85, "seafoam_b2f") then
    F.check("seafoam: reached Seafoam Islands B2F", false); return
  end
  local _, below = objectAt(22, 8)
  F.check("seafoam: the boulder appears on the floor below", below ~= nil,
    string.format("gfx=%s at %s", tostring(below), at()))
  F.shot("seafoam_b2f")
  if not F.warpTo(0, 3, 5, 0, 8, 4, 0, 0, 9, 35, 84, "seafoam_back") then
    F.check("seafoam: re-entered Seafoam Islands B1F", false); return
  end
  local _, again = objectAt(22, 8)
  F.check("seafoam: the dropped boulder does not come back", again == nil,
    string.format("gfx=%s", tostring(again)))
end

-- a seeded mash: the point is the panel ride, so the D-pad is pressed much more often than the
-- buttons, and every rest is checked against the live grid.
local MASH_KEYS = { "Up", "Down", "Left", "Right", "Up", "Down", "Left", "Right", "A", "B",
                    "Start", "Select", "L", "R" }
local function mashFloor(tag, rounds, allow)
  local worst = nil
  for i = 1, rounds do
    local key = MASH_KEYS[rnd(#MASH_KEYS) + 1]
    for _ = 1, 2 + rnd(12) do joypad.set({ [key] = true }); emu.frameadvance() end
    joypad.set({})
    for _ = 1, 4 + rnd(30) do emu.frameadvance() end
    if F.reportCrash(string.format("%s_%d", tag, i)) then
      F.check(tag .. ": no crash screen", false, string.format("round %d at %s", i, at()))
      return false
    end
    if not F.ow() then
      -- a menu or a battle: clear it and carry on
      for _ = 1, 600 do
        joypad.set({ B = true }); emu.frameadvance(); joypad.set({}); emu.frameadvance()
        if F.ow() and not locked() then break end
      end
    end
    local key2 = string.format("%d/%d", F.grp(), F.mapn())
    if allow and not allow[key2] then worst = worst or key2 end
  end
  joypad.set({})
  -- the mash presses A as well, so it can leave a sign or an NPC talking: page out of it first
  local free = false
  for _ = 1, 1500 do
    if hasControl() then free = true; break end
    joypad.set({ B = true }); emu.frameadvance(); joypad.set({}); emu.frameadvance()
  end
  F.check(tag .. ": control returns after the mash", free,
    string.format("%s lock=%d cb2=%08X", at(), F.r8(S.sLockFieldControls), F.cb2()))
  F.check(tag .. ": the player rests on a walkable tile", walkableHere(), at())
  if allow then F.check(tag .. ": the mash never leaves the floors it can reach", worst == nil,
    tostring(worst)) end
  F.shot(tag .. "_end")
  return true
end

-- Rocket Hideout B2F (35,43): twelve stop tiles and 42 spin panels, warp 0 at (21,2).
cases.spin = function()
  reseed("spin")
  if not F.warpTo(0, 3, 5, 0, 4, 3, 0, 0, 0, 35, 43, "spin") then
    F.check("spin: reached Rocket Hideout B2F", false); return
  end
  -- from the B3F ladder to the tile east of the first panel, then one press onto the panels:
  -- the ride crosses the whole maze and must end on the stop tile at (1,4)
  for _, d in ipairs({ "Left", "Left", "Down", "Down", "Down", "Left", "Left", "Down" }) do
    rideStep(d)
  end
  local sx, sy = F.pos()
  F.check("spin: reached the panel entrance", sx == 17 and sy == 6, at())
  local rx, ry = rideStep("Left")
  F.check("spin: no crash screen on the ride", not F.reportCrash("spin_ride"))
  F.check("spin: the panel ride ends on the stop tile", rx == 1 and ry == 4, at())
  F.check("spin: control returns after the ride", awaitControl(900), at())
  F.check("spin: the ride ends on a walkable tile", walkableHere(), at())
  F.shot("spin_ride")
  mashFloor("spin", 220, { ["35/43"] = true, ["35/42"] = true, ["35/44"] = true, ["35/46"] = true })
end

-- Mossdeep Gym (14,0): thirteen warp pads, the door at (6,35). The pads are plain map warps, so
-- the test is that each one lands the player on its partner with control and nothing in between.
local function padHop(tag, waypoints, dir, ex, ey)
  for _, w in ipairs(waypoints) do
    -- the gym's trainers wander across the lanes, so a blocked step is usually a lass in the way
    local there = false
    for _ = 1, 4 do
      if F.leg(w[1], w[2]) then there = true; break end
      F.idle(60)
    end
    if not there then
      F.check("warppads: the walk to " .. tag .. " goes through", false, at()); return false
    end
  end
  rideStep(dir)
  F.idle(40)
  local x, y = F.pos()
  F.check(string.format("warppads: %s lands on (%d,%d)", tag, ex, ey), x == ex and y == ey, at())
  F.check("warppads: " .. tag .. " keeps the player in the gym", F.grp() == 14 and F.mapn() == 0, at())
  F.check("warppads: " .. tag .. " returns control", awaitControl(600), at())
  F.check("warppads: " .. tag .. " lands on a walkable tile", walkableHere(), at())
  F.check("warppads: " .. tag .. " does not crash", not F.reportCrash("warppads_" .. tag))
  return x == ex and y == ey
end

cases.warppads = function()
  reseed("warppads")
  if not F.warpTo(0, 1, 4, 0, 0, 0, 0, 0, 0, 14, 0, "warppads") then
    F.check("warppads: reached Mossdeep Gym", false); return
  end
  if not padHop("the first pad", { { 3, 35 }, { 3, 29 } }, "Up", 1, 23) then return end
  -- step off the landing pad and back onto it: it must send the player back where they came from
  rideStep("Up")
  if not padHop("the pad back", { { 1, 22 } }, "Down", 3, 28) then return end
  if not padHop("the second pad", { { 3, 31 }, { 1, 32 } }, "Down", 20, 24) then return end
  F.shot("warppads_hops")
  mashFloor("warppads", 200, { ["14/0"] = true, ["0/6"] = true })
end

----------------------------------------------------------------------------------------------
local ORDER = { "icepath", "seafoam", "spin", "warppads" }

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot", false); F.finish(); return end
  F.w16(F.sb2() + S.SaveBlock2.optionsU16, (F.r16(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | 3)
  F.L(string.format("seed %d", BASE))
  for _, name in ipairs(ORDER) do
    if not ONLY or ONLY == name then cases[name]() end
  end
  F.finish()
end)

-- The Goldenrod Underground switch room's shutters, played panel by panel.
--
-- The room is the Johto port of Crystal's Goldenrod Underground Switch Room Entrances. Six
-- shutters, three on each of the two door rows, are the only way between the panel corridor at
-- the top, the three middle chambers and the bottom corridor that holds the exit warp to the
-- Underground Storage. Three wall panels toggle them, and only the order 3 -> 2 -> 1 leaves the
-- pattern that opens a path to the exit.
--
-- Upstream (pokecrystal maps/GoldenrodUndergroundSwitchRoomEntrances.asm) each door is a pair of
-- blocks with a closed id and an open id: the map's own block data ships them closed, and the
-- MAPCALLBACK_TILES callback swaps in the open block only for doors whose event is set.
--
-- A shut shutter here is NOT sealed by the collision bit. Its middle column has collision 0 on
-- every row; what seals it is the metatile behaviour, the way the engine's own
-- IsMetatileDirectionallyImpassable reads it: the shutter's upper row is MB_IMPASSABLE_NORTH, so
-- its north edge is wall, and the lower row is MB_IMPASSABLE_SOUTH, so its south edge is wall.
-- The map's scripts therefore pass FALSE to setmetatile throughout, and reading collision alone
-- says the room is wide open when it is not. Every reachability answer in this suite goes through
-- the same rule the engine uses, so it tests the room rather than one bit of it.
--
-- This suite asserts the invariant that makes the room a puzzle: a shutter drawn shut cannot be
-- stepped through from either side, a shutter drawn open can, and only 3 -> 2 -> 1 opens a route
-- to the exit. It is played with nothing but D-pad and A: every panel press is a real read of the
-- wall panel, and every route is planned over the live map grid.
--
-- Scenarios (PW_GSR_ONLY=<name> runs one, PW_GSR_SEED=<n> reseeds the mash):
--   closed    walk in and try to leave the panel corridor before touching a panel: every shutter
--             is drawn shut, so every shutter must block and the exit must be out of reach.
--   toggle    press panel 3 (opens shutters 1 and 4), walk down through shutter 1, then press
--             panel 3 again, which closes all six: the shutters must block again.
--   sequence  solve 3 -> 2 -> 1, then check the pattern it leaves and walk the opened route to
--             the exit warp.
--   leave     press a panel, leave by the entrance warp, come back: the room resets to shut.
--   continuesave  solve the room, save on the spot, soft reset and Continue.
--   partial   save after 3 -> 2, then finish with panel 1 after Continue.
--   west      reopen the west chambers after solving, save inside and walk back out after Continue.
--   mash      a seeded mash of every button but the soft-reset chord in front of a shut shutter.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/GoldenrodSwitchRoomShutters.lua <rom>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "GoldenrodSwitchRoomShutters")

local HUB_GROUP = 100
local CONTEXT_SHUTDOWN = 2
local GROUP, MAPNUM = 84, 26
local WARP_IN = 1          -- (34,2), the stair down from the Underground Tunnel
local EXIT_X, EXIT_Y = 30, 11  -- the warp to the Underground Storage, in the bottom-right shaft
local FLAG_JOHTO_BASE = 0x6000
local FLAG_COMPLETED_SWITCHES = FLAG_JOHTO_BASE + 0xC0

-- Each shutter is two rows tall and three columns wide; only the middle column is a doorway, the
-- two outer columns are the jambs. Closed and open metatile ids come from the map's own scripts.
local MID_SHUT_TOP, MID_SHUT_BOT = 0x39A, 0x3A2
local MID_OPEN_TOP, MID_OPEN_BOT = 0x379, 0x381
local DOORS = {
  { id = 1, x = 6,  y = 7 },
  { id = 2, x = 15, y = 7 },
  { id = 3, x = 24, y = 7 },
  { id = 4, x = 6,  y = 11 },
  { id = 5, x = 15, y = 11 },
  { id = 6, x = 24, y = 11 },
}
-- the wall panels are bg events on row 1, read from row 2 facing up
local PANELS = { [1] = { 22, 2 }, [2] = { 13, 2 }, [3] = { 5, 2 } }

local BASE = tonumber(os.getenv("PW_GSR_SEED")) or 1
local ONLY = os.getenv("PW_GSR_ONLY")
local seed = BASE
local function rnd(n)
  seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF
  return (seed >> 8) % n
end
local function reseed(tag)
  local h = BASE & 0x7FFFFFFF
  for i = 1, #tag do h = ((h ~ tag:byte(i)) * 16777619) & 0x7FFFFFFF end
  seed = h
  F.L(string.format("== %s == seed=%d frame=%d", tag, seed, emu.framecount()))
end

local function at() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function locked() return F.r8(S.sLockFieldControls) ~= 0 end
local function scriptDone() return F.ow() and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN end
local function hasControl() return F.ow() and not locked() and scriptDone() end
local function inRoom() return F.grp() == GROUP and F.mapn() == MAPNUM end
-- Johto's flags have their own array in SaveBlock3 (include/constants/region_flags.h)
local function jFlag(id)
  local n = id - FLAG_JOHTO_BASE
  return (F.r8(F.sb3() + S.SaveBlock3.johtoFlags + (n >> 3)) & (1 << (n & 7))) ~= 0
end

local function gridW() return F.r32(S.gBackupMapLayout) end
local function gridH() return F.r32(S.gBackupMapLayout + 4) end
local function gridEntry(x, y)
  local p = F.r32(S.gBackupMapLayout + 8)
  if p < 0x02000000 then return 0x03FF end
  return F.r16(p + 2 * ((y + 7) * gridW() + (x + 7)))
end
local function metatileAt(x, y) return gridEntry(x, y) & 0x3FF end
local function passable(x, y)
  if x < 0 or y < 0 or x >= gridW() - 15 or y >= gridH() - 14 then return false end
  return ((gridEntry(x, y) >> 10) & 3) == 0
end
local function walkableHere() local x, y = F.pos(); return passable(x, y) end
local function objectAt(x, y)
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    local id = F.r8(o + S.ObjectEvent.localId)
    if (F.r8(o) & 1) ~= 0 and id ~= 254 and id ~= 255
      and F.r16(o + S.ObjectEvent.x) == x + 7 and F.r16(o + S.ObjectEvent.y) == y + 7 then
      return id
    end
  end
end

-- Metatile behaviour, read the way src/fieldmap.c reads it: the attribute width follows the
-- tileset's own hasFrlgAttributes bit, and the primary half is 640 metatiles on a Johto layout.
local function behaviorAt(x, y)
  local mid = metatileAt(x, y)
  local layout = F.r32(S.gMapHeader + S.MapHeader.mapLayout)
  if layout < 0x02000000 then return 0 end
  local wide = F.r8(layout + S.MapLayout.isFrlg) ~= 0 or F.r8(layout + S.MapLayout.isJohto) ~= 0
  local split = wide and 640 or 512
  local ts, idx
  if mid < split then ts, idx = F.r32(layout + S.MapLayout.primaryTileset), mid
  else ts, idx = F.r32(layout + S.MapLayout.secondaryTileset), mid - split end
  if ts < 0x02000000 then return 0 end
  local attrs = F.r32(ts + S.Tileset.metatileAttributes)
  if attrs < 0x02000000 then return 0 end
  if (F.r8(ts + S.Tileset.flags1) & S.Tileset.hasFrlgAttributesBit) ~= 0 then
    return F.r32(attrs + 4 * idx) & 0x1FF
  end
  return F.r16(attrs + 2 * idx) & 0xFF
end

-- src/metatile_behavior.c: which edges of a tile are wall
local NORTH_BLOCKED = { [0x32] = true, [0x34] = true, [0x35] = true, [0xC0] = true }
local SOUTH_BLOCKED = { [0x33] = true, [0x36] = true, [0x37] = true, [0xC0] = true }
local EAST_BLOCKED  = { [0x30] = true, [0x34] = true, [0x36] = true, [0xC1] = true, [0xBE] = true }
local WEST_BLOCKED  = { [0x31] = true, [0x35] = true, [0x37] = true, [0xC1] = true, [0xBE] = true }
-- IsMetatileDirectionallyImpassable (src/event_object_movement.c): a step is refused when the
-- tile stood on blocks the edge it leaves by, or the tile stepped onto blocks the edge it is
-- entered by.
local EDGE = {
  Down  = { SOUTH_BLOCKED, NORTH_BLOCKED },
  Up    = { NORTH_BLOCKED, SOUTH_BLOCKED },
  Left  = { WEST_BLOCKED,  EAST_BLOCKED },
  Right = { EAST_BLOCKED,  WEST_BLOCKED },
}
local function stepBlocked(cx, cy, nx, ny, dir)
  local e = EDGE[dir]
  return e[1][behaviorAt(cx, cy)] == true or e[2][behaviorAt(nx, ny)] == true
end

local DIRS = { { 1, 0, "Right" }, { -1, 0, "Left" }, { 0, -1, "Up" }, { 0, 1, "Down" } }

-- The room has no ledges and no holes, so the planner only has to keep off the two warp tiles,
-- which would end the scenario the moment the walker crossed one. Either is allowed as a goal.
local function isWarpTile(x, y)
  return (x == EXIT_X and y == EXIT_Y) or (x == 34 and y == 2)
end
local function planTo(tx, ty)
  local sx, sy = F.pos()
  local goal = ty * 4096 + tx
  local prev = { [sy * 4096 + sx] = false }
  local q, head = { { sx, sy } }, 1
  while head <= #q do
    local c = q[head]; head = head + 1
    if c[1] == tx and c[2] == ty then
      local out, k = {}, c
      while prev[k[2] * 4096 + k[1]] do
        local p = prev[k[2] * 4096 + k[1]]
        out[#out + 1] = { p[1], p[2], p[3], p[4], p[5] }; k = { p[1], p[2] }
      end
      local rev = {}
      for i = #out, 1, -1 do rev[#rev + 1] = out[i] end
      return rev
    end
    for _, d in ipairs(DIRS) do
      local nx, ny = c[1] + d[1], c[2] + d[2]
      local key = ny * 4096 + nx
      if passable(nx, ny) and not objectAt(nx, ny) and prev[key] == nil
        and not stepBlocked(c[1], c[2], nx, ny, d[3])
        and (key == goal or not isWarpTile(nx, ny)) then
        prev[key] = { c[1], c[2], d[3], nx, ny }
        q[#q + 1] = { nx, ny }
      end
    end
  end
  return nil
end

-- The player's coordinates change at the start of a step, so the button is released the moment
-- they change; holding past that point starts a second step and walks the plan off course.
local function walkStep(dir)
  local x0, y0 = F.pos()
  for _ = 1, 40 do
    joypad.set({ [dir] = true }); emu.frameadvance()
    local x, y = F.pos()
    if x ~= x0 or y ~= y0 then
      joypad.set({}); F.idle(16)
      return true
    end
    if locked() or not F.ow() then break end
  end
  joypad.set({}); F.idle(4)
  return false
end

local function settle(maxT)
  local calm = 0
  for _ = 1, (maxT or 3000) do
    if scriptDone() then calm = calm + 1 else calm = 0 end
    if calm >= 6 then return true end
    if F.reportCrash("settle") then return false end
    -- the Rocket grunts in the corridors are trainers: a battle they start is won rather than
    -- fled, because fleeing is refused and the suite is not testing them
    if F.cb2() == (S.BattleMainCB2 & ~1) then
      for b = 1, 3, 2 do
        local a = S.gBattleMons + b * S.BattlePokemon.size
        if F.r16(a + S.BattlePokemon.hp) > 1 then F.w16(a + S.BattlePokemon.hp, 1) end
      end
      if F.r16(S.gBattleMons + S.BattlePokemon.hp) > 0 then
        F.w16(S.gBattleMons + S.BattlePokemon.maxHP, 999); F.w16(S.gBattleMons + S.BattlePokemon.hp, 999)
      end
      if (F.r32(S.gBattlerControllerFuncs) & ~1) == (S.HandleInputChooseMove & ~1) then
        F.press("Up", 2); F.idle(4); F.press("Left", 2); F.idle(4)
      end
    end
    if calm == 0 then F.press("A", 2) end
    F.idle(10)
  end
  return scriptDone()
end

local function walkTo(tx, ty, tag)
  for _ = 1, 10 do
    settle(1200)
    local x, y = F.pos()
    if x == tx and y == ty then return true end
    local plan = planTo(tx, ty)
    if not plan then
      F.L(string.format("  walk %s: no route from (%d,%d) to (%d,%d)", tag, x, y, tx, ty))
      F.idle(240)
      plan = planTo(tx, ty)
      if not plan then return false end
    end
    for _, st in ipairs(plan) do
      if not walkStep(st[3]) then break end
      local ax, ay = F.pos()
      if ax ~= st[4] or ay ~= st[5] then break end
      if not F.ow() or locked() then break end
    end
    settle(1200)
    local nx, ny = F.pos()
    if nx == tx and ny == ty then return true end
    F.L(string.format("  walk %s: stopped at (%d,%d), replanning for (%d,%d)", tag, nx, ny, tx, ty))
  end
  local x, y = F.pos()
  return x == tx and y == ty
end

-- Both ways out of the room are arrow warps, not stairs: TryArrowWarp (src/field_control_avatar.c)
-- fires only while the player stands on the tile, faces the arrow's direction and holds it, so
-- the walker steps onto the tile from the side and then leans on the button.
local function takeArrowWarp(tx, ty, approachX, approachY, step, dir, tag)
  if not walkTo(approachX, approachY, tag .. "_approach") then return false end
  if not walkStep(step) then return false end
  local px, py = F.pos()
  if px ~= tx or py ~= ty then return false end
  for _ = 1, 150 do
    joypad.set({ [dir] = true }); emu.frameadvance()
    if not F.ow() or not inRoom() then break end
  end
  joypad.set({})
  settle(2500)
  return not inRoom()
end

local function drawnShut(d)
  return metatileAt(d.x, d.y) == MID_SHUT_TOP and metatileAt(d.x, d.y + 1) == MID_SHUT_BOT
end
local function drawnOpen(d)
  return metatileAt(d.x, d.y) == MID_OPEN_TOP and metatileAt(d.x, d.y + 1) == MID_OPEN_BOT
end
-- A shutter is sealed when no column of it can be entered from the corridor above or from the
-- chamber below, by the engine's own rule.
local function doorSealed(d)
  for dx = -1, 1 do
    local x = d.x + dx
    if passable(x, d.y) and not stepBlocked(x, d.y - 1, x, d.y, "Down") then return false end
    if passable(x, d.y + 1) and not stepBlocked(x, d.y + 2, x, d.y + 1, "Up") then return false end
  end
  return true
end
-- and it is open when its middle column can be walked straight through, both ways
local function doorOpenPath(d)
  local x = d.x
  return passable(x, d.y) and passable(x, d.y + 1)
     and not stepBlocked(x, d.y - 1, x, d.y, "Down")
     and not stepBlocked(x, d.y, x, d.y + 1, "Down")
     and not stepBlocked(x, d.y + 1, x, d.y + 2, "Down")
     and not stepBlocked(x, d.y + 2, x, d.y + 1, "Up")
     and not stepBlocked(x, d.y + 1, x, d.y, "Up")
     and not stepBlocked(x, d.y, x, d.y - 1, "Up")
end
local function doorState(d)
  local out = { string.format("shutter %d (%d,%d):", d.id, d.x, d.y) }
  for dy = 0, 1 do
    for dx = -1, 1 do
      out[#out + 1] = string.format("(%d,%d)=%03X/c%d/b%02X", d.x + dx, d.y + dy,
        metatileAt(d.x + dx, d.y + dy), passable(d.x + dx, d.y + dy) and 0 or 1,
        behaviorAt(d.x + dx, d.y + dy))
    end
  end
  return table.concat(out, " ")
end

-- The invariant the room is built on: what a shutter is drawn as is what the shutter does.
local function checkDoors(tag, open)
  for _, d in ipairs(DOORS) do
    local want = open and open[d.id] or false
    if want then
      F.check(string.format("%s: shutter %d is drawn open", tag, d.id), drawnOpen(d), doorState(d))
      F.check(string.format("%s: shutter %d drawn open can be walked through", tag, d.id),
        doorOpenPath(d), doorState(d))
    else
      F.check(string.format("%s: shutter %d is drawn shut", tag, d.id), drawnShut(d), doorState(d))
      F.check(string.format("%s: shutter %d drawn shut is sealed on both sides", tag, d.id),
        doorSealed(d), doorState(d))
    end
  end
end

local function pressPanel(n, tag)
  local p = PANELS[n]
  if not walkTo(p[1], p[2], string.format("%s_panel%d", tag, n)) then
    F.check(string.format("%s: reached panel %d", tag, n), false, at())
    return false
  end
  F.face("Up")
  F.press("A", 2)
  settle(2500)
  F.L(string.format("  pressed panel %d at %s", n, at()))
  return hasControl()
end

local function enter(tag)
  if not F.warpTo(0, 8, 4, 0, 2, 6, 0, 0, WARP_IN, GROUP, MAPNUM, tag) then
    F.check(tag .. ": warped into the switch room", false, at())
    return false
  end
  settle(1500)
  return inRoom()
end

local SAVE_SENTINEL, USM_ICO_SAVE = 0xFFFF, 7
local function openStart()
  for _ = 1, 200 do
    if hasControl() then break end
    F.press("B", 2); F.idle(8)
  end
  for _ = 1, 40 do
    F.press("Start", 1); F.idle(1)
    if locked() then F.idle(60); return true end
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

local MASH = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }
local function mash(frames)
  for i = 1, frames do
    if i % 3 == 0 then joypad.set({ [MASH[rnd(#MASH) + 1]] = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  joypad.set({})
end

-- 3 -> 2 -> 1 is the only order that completes the room; it leaves shutters 2, 3 and 5 open.
local SOLVED_OPEN = { [2] = true, [3] = true, [5] = true }

local cases = {}

cases.closed = function()
  reseed("closed")
  if not enter("closed") then return end
  F.L("  arrival " .. at())
  F.check("closed: the room is not already completed", not jFlag(FLAG_COMPLETED_SWITCHES))
  checkDoors("closed", nil)
  F.shot("closed_arrival")

  -- walk up to the shut shutter and press into it: the player must not get through
  if not walkTo(DOORS[1].x, DOORS[1].y - 1, "closed_approach") then
    F.check("closed: reached the tile above shutter 1", false, at())
    return
  end
  for i = 1, 3 do
    walkStep("Down")
    local x, y = F.pos()
    F.L(string.format("  press %d into shutter 1: %s", i, at()))
    if y > DOORS[1].y - 1 then
      F.check("closed: walking into a shut shutter does not pass it", false,
        string.format("reached (%d,%d), %s", x, y, doorState(DOORS[1])))
      break
    end
  end
  local px, py = F.pos()
  F.check("closed: the player is still above shutter 1", px == DOORS[1].x and py == DOORS[1].y - 1, at())
  F.check("closed: the exit warp cannot be reached before a panel is pressed",
    planTo(EXIT_X, EXIT_Y) == nil, at())
  F.check("closed: the player is on a walkable tile", walkableHere(), at())
  F.check("closed: control returns", hasControl(), at())
  F.shot("closed_blocked")
end

cases.toggle = function()
  reseed("toggle")
  if not enter("toggle") then return end
  if not pressPanel(3, "toggle") then
    F.check("toggle: control returns after panel 3", false, at()); return
  end
  -- panel 3 opens shutters 1 and 4 and shuts the rest
  checkDoors("toggle_on", { [1] = true, [4] = true })
  F.check("toggle: the opened shutter 1 can be walked down through",
    walkTo(DOORS[1].x, DOORS[1].y + 2, "toggle_through"), at())
  F.shot("toggle_opened")

  -- pressing the same panel again shuts every shutter in the room
  if not pressPanel(3, "toggle2") then
    F.check("toggle: control returns after the second press", false, at()); return
  end
  checkDoors("toggle_off", nil)
  if walkTo(DOORS[1].x, DOORS[1].y - 1, "toggle_back") then
    walkStep("Down")
    local x, y = F.pos()
    F.check("toggle: the re-shut shutter 1 blocks the player again",
      x == DOORS[1].x and y == DOORS[1].y - 1,
      string.format("at (%d,%d), %s", x, y, doorState(DOORS[1])))
  end
  F.check("toggle: the exit warp is out of reach again", planTo(EXIT_X, EXIT_Y) == nil, at())
  F.check("toggle: control returns", hasControl(), at())
  F.shot("toggle_reshut")
end

cases.sequence = function()
  reseed("sequence")
  if not enter("sequence") then return end
  for _, n in ipairs({ 3, 2, 1 }) do
    if not pressPanel(n, "sequence") then
      F.check(string.format("sequence: control returns after panel %d", n), false, at()); return
    end
  end
  F.check("sequence: 3 -> 2 -> 1 completes the room", jFlag(FLAG_COMPLETED_SWITCHES))
  checkDoors("sequence", SOLVED_OPEN)
  local plan = planTo(EXIT_X, EXIT_Y)
  F.check("sequence: the solved room opens a route to the exit warp", plan ~= nil, at())
  F.shot("sequence_solved")
  if plan then
    if F.check("sequence: the route to the exit warp can be walked",
        walkTo(EXIT_X, EXIT_Y + 1, "sequence_exit"), at()) then
      F.shot("sequence_at_exit")
      F.check("sequence: the exit warp leads out of the switch room",
        takeArrowWarp(EXIT_X, EXIT_Y, EXIT_X, EXIT_Y + 1, "Up", "Left", "sequence_warp"), at())
      F.check("sequence: control returns on the far side", hasControl(), at())
      F.check("sequence: the player is on a walkable tile", walkableHere(), at())
      F.shot("sequence_through_exit")
      return
    end
  end
  F.check("sequence: the player is on a walkable tile", walkableHere(), at())
  F.check("sequence: control returns", hasControl(), at())
  F.shot("sequence_exit")
end

cases.leave = function()
  reseed("leave")
  if not enter("leave") then return end
  if not pressPanel(3, "leave") then
    F.check("leave: control returns after panel 3", false, at()); return
  end
  -- go down through the shutter that panel 3 opened, then walk back out by the entrance stair
  F.check("leave: walked down through the opened shutter",
    walkTo(DOORS[1].x, DOORS[1].y + 2, "leave_down"), at())
  F.check("leave: the entrance stair takes the player out of the room",
    takeArrowWarp(34, 2, 34, 3, "Up", "Right", "leave_up"), at())
  F.check("leave: control returns outside", hasControl(), at())
  F.shot("leave_outside")

  if not enter("leave_back") then return end
  F.check("leave: the puzzle is not completed by walking out", not jFlag(FLAG_COMPLETED_SWITCHES))
  checkDoors("leave_back", nil)
  F.check("leave: the exit warp is out of reach after coming back",
    planTo(EXIT_X, EXIT_Y) == nil, at())
  F.check("leave: the player is on a walkable tile", walkableHere(), at())
  F.check("leave: control returns after coming back", hasControl(), at())
  F.shot("leave_back")
end

local function saveAndContinue(tag)
  local sx, sy = F.pos()
  if not F.check(tag .. ": saved in the switch room", driveSave() == "done", at()) then return false end
  softReset(); F.idle(60)
  if not F.check(tag .. ": continued to the field", F.boot(nil, true)) then return false end
  settle(1500)
  local cx, cy = F.pos()
  return F.check(tag .. ": Continue comes back on the same tile",
    inRoom() and cx == sx and cy == sy, string.format("%s, saved at (%d,%d)", at(), sx, sy))
end

cases.continuesave = function()
  reseed("continuesave")
  if not enter("continuesave") then return end
  for _, n in ipairs({ 3, 2, 1 }) do
    if not pressPanel(n, "continuesave") then
      F.check(string.format("continuesave: control returns after panel %d", n), false, at()); return
    end
  end
  F.check("continuesave: the room is completed before saving", jFlag(FLAG_COMPLETED_SWITCHES))
  if not saveAndContinue("continuesave") then return end
  F.check("continuesave: the room is still completed after Continue", jFlag(FLAG_COMPLETED_SWITCHES))
  checkDoors("continuesave", SOLVED_OPEN)
  F.check("continuesave: the route to the exit warp survives Continue",
    planTo(EXIT_X, EXIT_Y) ~= nil, at())
  F.check("continuesave: the player is on a walkable tile", walkableHere(), at())
  F.check("continuesave: control returns after Continue", hasControl(), at())
  F.shot("continuesave_after")
end

cases.partial = function()
  reseed("partial")
  if not enter("partial") then return end
  for _, n in ipairs({ 3, 2 }) do
    if not F.check("partial: pressed panel " .. n, pressPanel(n, "partial"), at()) then return end
  end
  if not saveAndContinue("partial") then return end
  F.check("partial: no shortcut to the exit", not jFlag(FLAG_COMPLETED_SWITCHES) and not planTo(EXIT_X, EXIT_Y), at())
  checkDoors("partial", { [2] = true, [3] = true })
  F.shot("partial_after")
  F.check("partial: panel 1 finishes the saved sequence",
    pressPanel(1, "partial") and jFlag(FLAG_COMPLETED_SWITCHES) and planTo(EXIT_X, EXIT_Y) ~= nil, at())
  checkDoors("partial_solved", SOLVED_OPEN)
end

cases.west = function()
  reseed("west")
  if not enter("west") then return end
  -- After solving the room, turn panel 3 off and on to reach the item on the left.
  for _, n in ipairs({ 3, 2, 1, 3, 3 }) do
    if not F.check("west: pressed panel " .. n, pressPanel(n, "west"), at()) then return end
  end
  if not F.check("west: walked inside the solved room's west chamber",
      jFlag(FLAG_COMPLETED_SWITCHES) and walkTo(8, 10, "west_in"), at()) then return end
  F.shot("west_before")
  if not saveAndContinue("west") then return end
  F.shot("west_after")
  F.check("west: room is still completed", jFlag(FLAG_COMPLETED_SWITCHES))
  checkDoors("west", { [1] = true, [4] = true })
  F.check("west: walked back to panel 3 after Continue", walkTo(5, 2, "west_out") and hasControl(), at())
  F.shot("west_out")
end

cases.mash = function()
  reseed("mash")
  if not enter("mash") then return end
  if not walkTo(DOORS[1].x, DOORS[1].y - 1, "mash_approach") then
    F.check("mash: reached the tile above shutter 1", false, at()); return
  end
  for round = 1, 3 do
    for _ = 1, 10 do joypad.set({ Down = true }); emu.frameadvance() end
    mash(160)
    if F.reportCrash("mash_" .. round) then
      F.check("mash: no crash screen", false, string.format("round %d at %s", round, at()))
      return
    end
    local back = false
    for _ = 1, 12 do
      F.dismiss(10); settle(1200)
      if hasControl() then back = true; break end
      F.press("B", 2); F.idle(20)
    end
    if not back then
      F.check("mash: control returns", false, string.format("round %d at %s", round, at()))
      return
    end
  end
  F.check("mash: no crash screen through the mash", not F.crashScreen(), at())
  F.check("mash: the player is still in the switch room", inRoom(), at())
  -- whatever the mash pressed, every shutter must still do what it is drawn as
  for _, d in ipairs(DOORS) do
    local shut, open = drawnShut(d), drawnOpen(d)
    F.check(string.format("mash: shutter %d is drawn either shut or open", d.id), shut or open, doorState(d))
    if shut then
      F.check(string.format("mash: shutter %d drawn shut is still sealed", d.id), doorSealed(d), doorState(d))
    elseif open then
      F.check(string.format("mash: shutter %d drawn open can still be walked through", d.id),
        doorOpenPath(d), doorState(d))
    end
  end
  F.check("mash: the player is on a walkable tile", walkableHere(), at())
  F.check("mash: control returns", hasControl(), at())
  F.shot("mash_end")
end

local function sdigits(n) n = n - 1; return n // 100, (n // 10) % 10, n % 10 end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot", false); F.finish(); return end
  F.w16(F.sb2() + S.SaveBlock2.optionsU16, (F.r16(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | 3)
  F.dbg(); F.idle(30); F.bOut(4)
  F.dbg(); F.sel(3); F.sel(1); F.idle(20); F.spin(sdigits(4)); F.idle(20); F.spin(0, 1, 0); F.idle(60); F.bOut(4)
  F.check("setup: one Pokemon in the party", F.r8(S.gPartiesCount) == 1)
  local base = F.out .. "GoldenrodSwitchRoomShutters_base.ss"
  client.savestate(base)
  for _, name in ipairs({ "closed", "toggle", "sequence", "leave", "continuesave", "partial", "west", "mash" }) do
    if not ONLY or name:find(ONLY, 1, true) then
      client.loadstate(base); F.idle(10)
      local ok, err = pcall(cases[name])
      if not ok then F.check(name .. ": no Lua error", false, tostring(err)) end
    end
  end
  F.check("no crash screen in the run", not F.crashScreen())
  F.finish()
end)

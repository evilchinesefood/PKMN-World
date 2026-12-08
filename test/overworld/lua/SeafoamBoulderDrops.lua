-- Seafoam Islands' boulder drops, pushed for real.
--
-- The two currents under Seafoam are stopped by dropping boulders down the holes above them, and
-- that is the whole puzzle: a boulder pushed onto a hole tile is removed from the floor and
-- clears the hide flag named in its own template's trainerType field, which is the flag of the
-- boulder waiting on the floor below (HandleBoulderFallThroughHole, src/field_control_avatar.c).
-- Two boulders in a floor's water make its ON_TRANSITION set the stopped-current flag and swap in
-- the CURRENT_STOPPED layout.
--
-- SeafoamCurrents.lua already rides both currents, but it writes the boulder hide flags straight
-- into the save: no suite had ever pushed one of these boulders, and the pushes are the part that
-- can silently stop working. They are not simple. On B3F the boulder that reveals B4F's second
-- one sits at (12,16) with a wall at (11,16) and a dead-end pocket above it that can only be
-- entered after the decoy boulder beside it is shoved out of the way twice, so the floor takes
-- nine pushes in a forced order, worked out against the floor's own collision.
--
-- Every scenario starts by walking the puzzle's reset, which lives on Route 20's ON_TRANSITION
-- and is what a player passes on the way in. The B2F boulders are revealed with the two hide
-- flags the B1F drop would clear, because the B1F and 1F drops are the same mechanic one floor up;
-- everything after that is real D-pad input.
--
-- Scenarios (PW_SBD_ONLY=<name> runs one, PW_SBD_SEED=<n> reseeds the mash, PW_SBD_RNG=<n> writes
-- the game's RNG state at the start of each scenario, which moves every wild Pokemon):
--   b4f       the nine-push B3F solution: both B4F boulders are revealed and B4F's current stops.
--   b3f       both B2F boulders pushed into the B2F holes: both B3F boulders are revealed and
--             B3F's current stops.
--   continuesave  a drop, then save, soft reset and Continue.
--   mash      a seeded mash of every button but the soft-reset chord during the pushes.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/SeafoamBoulderDrops.lua <rom>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "SeafoamBoulderDrops")

local HUB_GROUP = 100
local CONTEXT_WAITING, CONTEXT_SHUTDOWN = 1, 2
local SEA_GROUP, B2F, B3F, B4F = 35, 85, 86, 87
local ROUTE20_GROUP, ROUTE20_MAP = 37, 38
local FLAG_SYS_USE_STRENGTH = 0x971
local K = function(n) return 0xA40 + n end
local HIDE_B2F = { K(0x44), K(0x45) }
local HIDE_B3F = { K(0x46), K(0x47) }
local HIDE_B4F = { K(0x4C), K(0x4D) }
local STOPPED_B3F, STOPPED_B4F = K(0x2D2), K(0x2D3)

-- The two layouts differ in these tiles, so one read says which one the floor is on: B3F's
-- current water turns impassable when the current stops, and B4F's turns from current to ocean.
local B3F_PROBE_X, B3F_PROBE_Y = 15, 5
local B4F_PROBE_X, B4F_PROBE_Y = 3, 1
local MB_OCEAN_WATER = 0x15

local BASE = tonumber(os.getenv("PW_SBD_SEED")) or 1
local ONLY = os.getenv("PW_SBD_ONLY")
local RNG = tonumber(os.getenv("PW_SBD_RNG") or "")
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
-- A battle with one of the wandering wild Pokemon comes back with its encounter script parked on
-- its waitstate (CONTEXT_WAITING) and the controls free, and it stays there until the next script
-- starts. Nothing is left to run, so that is done too; WAITING with the controls locked is a scene
-- still playing.
local function scriptDone()
  if not F.ow() then return false end
  local status = F.r8(S.sGlobalScriptContextStatus)
  return status == CONTEXT_SHUTDOWN or (status == CONTEXT_WAITING and not locked())
end
local function hasControl() return F.ow() and not locked() and scriptDone() end
local function onMap(m) return F.grp() == SEA_GROUP and F.mapn() == m end
local function flagAddr(id) return F.sb1() + S.SaveBlock1.flags + (id >> 3), 1 << (id & 7) end
local function flag(id) local a, b = flagAddr(id); return (F.r8(a) & b) ~= 0 end
local function setFlag(id, on)
  local a, b = flagAddr(id)
  F.w8(a, on and (F.r8(a) | b) or (F.r8(a) & (~b & 255)))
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
-- metatile behaviour, read the way src/fieldmap.c reads it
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
local function objectAt(x, y)
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    local id = F.r8(o + S.ObjectEvent.localId)
    if (F.r8(o) & 1) ~= 0 and id ~= 254 and id ~= 255
      and F.r16(o + S.ObjectEvent.x) == x + 7 and F.r16(o + S.ObjectEvent.y) == y + 7 then
      return id, F.r16(o + 0x04)
    end
  end
end
local function dumpObjects(tag)
  local out = {}
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) ~= 0 then
      out[#out + 1] = string.format("%d@(%d,%d)gfx=%d", F.r8(o + S.ObjectEvent.localId),
        F.r16(o + S.ObjectEvent.x) - 7, F.r16(o + S.ObjectEvent.y) - 7, F.r16(o + 0x04))
    end
  end
  F.L("  objs " .. tag .. ": " .. table.concat(out, " "))
end

-- A hole takes the player to the floor below and a ladder takes them off the floor, so both are
-- walls to the planner; so is the hole the boulders are being aimed at.
local MB_HOLE, MB_LADDER = 0x0F, 0x61
local AVOID = { [MB_HOLE] = true, [MB_LADDER] = true, [0x62] = true, [0x63] = true,
                [0x64] = true, [0x65] = true, [0x60] = true, [0x6B] = true, [0x6C] = true }
local DIRS = { { 1, 0, "Right" }, { -1, 0, "Left" }, { 0, -1, "Up" }, { 0, 1, "Down" } }
local DELTA = { Up = { 0, -1 }, Down = { 0, 1 }, Left = { -1, 0 }, Right = { 1, 0 } }

-- Each Seafoam floor is two levels joined by a few stairs. The game refuses a step onto another
-- level's tile unless the player or the tile is at elevation 0 (a stair), and the player takes the
-- elevation of every tile but a 15 (IsElevationMismatchAt, ObjectEventUpdateElevation in
-- src/event_object_movement.c), so the plan carries the player's elevation with each tile.
local function elevAt(x, y) return gridEntry(x, y) >> 12 end
local function playerElevation()
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) ~= 0 and F.r8(o + S.ObjectEvent.localId) == 255 then
      return F.r8(o + 0x0B) & 15 -- currentElevation
    end
  end
  return 0
end

local function planTo(tx, ty)
  local function key(x, y, e) return (e * 4096 + y) * 4096 + x end
  local sx, sy = F.pos()
  local start = { sx, sy, playerElevation() }
  local prev = { [key(sx, sy, start[3])] = false }
  local q, head = { start }, 1
  while head <= #q do
    local c = q[head]; head = head + 1
    if c[1] == tx and c[2] == ty then
      local out, p = {}, prev[key(c[1], c[2], c[3])]
      while p do
        out[#out + 1] = { p[1], p[2], p[3], p[4], p[5] }
        p = prev[key(p[1], p[2], p.from)]
      end
      local rev = {}
      for i = #out, 1, -1 do rev[#rev + 1] = out[i] end
      return rev
    end
    for _, d in ipairs(DIRS) do
      local nx, ny = c[1] + d[1], c[2] + d[2]
      local e = elevAt(nx, ny)
      local ne = e == 15 and c[3] or e
      local k = key(nx, ny, ne)
      if (c[3] == 0 or e == 0 or e == 15 or e == c[3])
        and passable(nx, ny) and not objectAt(nx, ny) and prev[k] == nil
        and ((nx == tx and ny == ty) or not AVOID[behaviorAt(nx, ny)]) then
        prev[k] = { c[1], c[2], d[3], nx, ny, from = c[3] }
        q[#q + 1] = { nx, ny, ne }
      end
    end
  end
  return nil
end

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
    if F.cb2() == (S.BattleMainCB2 & ~1) then
      for b = 1, 3, 2 do
        local a = S.gBattleMons + b * S.BattlePokemon.size
        if F.r16(a + S.BattlePokemon.hp) > 1 then F.w16(a + S.BattlePokemon.hp, 1) end
      end
      if F.r16(S.gBattleMons + S.BattlePokemon.hp) > 0 then
        F.w16(S.gBattleMons + S.BattlePokemon.maxHP, 999); F.w16(S.gBattleMons + S.BattlePokemon.hp, 999)
      end
      -- Up, Left puts both the move cursor and the action cursor on their first entry. The mash
      -- can leave the action cursor on BAG or POKEMON, and B moves it to RUN, which a foe's
      -- Mean Look turns into "You can't escape!" forever.
      if (F.r32(S.gBattlerControllerFuncs) & ~1) == (S.HandleInputChooseMove & ~1)
        or F.r8(S.gActionSelectionCursor) ~= 0 then
        F.press("Up", 2); F.idle(4); F.press("Left", 2); F.idle(4)
      end
    end
    if calm == 0 then F.press("A", 2) end
    F.idle(10)
  end
  return scriptDone()
end

-- Seafoam has walking wild Pokemon (local ids 249..252). One that parks in a one-tile corridor
-- will not always move on, and the floor has several. Walking into it is what a player does: it
-- starts the battle, and settle wins it, which takes it off the floor.
local function clearBlocker()
  local x, y = F.pos()
  for _, d in ipairs(DIRS) do
    local id = objectAt(x + d[1], y + d[2])
    if id and id >= 249 and id <= 252 then
      F.L(string.format("  walking into the wild Pokemon at (%d,%d)", x + d[1], y + d[2]))
      walkStep(d[3]); settle(3000)
      return true
    end
  end
  return false
end

local function clearAt(tx, ty)
  local id = objectAt(tx, ty)
  if not (id and id >= 249 and id <= 252) then return false end
  for _, d in ipairs(DIRS) do
    local ax, ay = tx - d[1], ty - d[2]
    -- planTo lets its goal be a hole, so a wild Pokemon beside one must not be met from it
    if passable(ax, ay) and not objectAt(ax, ay) and not AVOID[behaviorAt(ax, ay)] then
      local plan = planTo(ax, ay)
      if plan then
        for _, st in ipairs(plan) do
          if not walkStep(st[3]) then break end
          if not F.ow() or locked() then break end
        end
        settle(1500)
        local px, py = F.pos()
        if px == ax and py == ay then
          F.L(string.format("  walking into the wild Pokemon standing on (%d,%d)", tx, ty))
          walkStep(d[3]); settle(3000)
          return true
        end
      end
    end
  end
  return false
end

local function clearAnyOwe()
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    local id = F.r8(o + S.ObjectEvent.localId)
    if (F.r8(o) & 1) ~= 0 and id >= 249 and id <= 252 then
      if clearAt(F.r16(o + S.ObjectEvent.x) - 7, F.r16(o + S.ObjectEvent.y) - 7) then return true end
    end
  end
  return false
end

local function walkTo(tx, ty, tag)
  local lastX, lastY, stalls = -1, -1, 0
  for _ = 1, 16 do
    settle(1500)
    local x, y = F.pos()
    if x == tx and y == ty then return true end
    local plan = planTo(tx, ty)
    if not plan then
      F.L(string.format("  walk %s: no route yet from (%d,%d) to (%d,%d)", tag, x, y, tx, ty))
      F.idle(300)
      plan = planTo(tx, ty)
      if not plan and (clearAt(tx, ty) or clearBlocker() or clearAnyOwe()) then
        plan = planTo(tx, ty)
      end
      if not plan then
        stalls = stalls + 1
        if stalls >= 5 then dumpObjects(tag); return false end
      end
    end
    if plan then
      for _, st in ipairs(plan) do
        if not walkStep(st[3]) then break end
        local ax, ay = F.pos()
        if ax ~= st[4] or ay ~= st[5] then break end
        if not F.ow() or locked() then break end
      end
      settle(1500)
      local nx, ny = F.pos()
      if nx == tx and ny == ty then return true end
      F.L(string.format("  walk %s: stopped at (%d,%d), replanning for (%d,%d)", tag, nx, ny, tx, ty))
      if nx == lastX and ny == lastY then clearBlocker() end
      lastX, lastY = nx, ny
    end
  end
  local x, y = F.pos()
  return x == tx and y == ty
end

local function pushOnce(dir, bx, by)
  local moved = false
  for _ = 1, 300 do
    joypad.set(moved and {} or { [dir] = true }); emu.frameadvance()
    if not moved and not objectAt(bx, by) then moved = true end
    if moved and hasControl() then
      joypad.set({}); F.idle(10)
      return true
    end
    if not F.ow() then break end
  end
  joypad.set({}); F.idle(6)
  return not objectAt(bx, by) and hasControl()
end

-- Leaving a map clears FLAG_SYS_USE_STRENGTH (src/overworld.c), so it is set again before every
-- push rather than once.
local function pushStep(dir)
  local d = DELTA[dir]
  for attempt = 1, 6 do
    settle(2000)
    setFlag(FLAG_SYS_USE_STRENGTH, true)
    local px, py = F.pos()
    local bx, by = px + d[1], py + d[2]
    if not objectAt(bx, by) then
      dumpObjects("nothing_to_push")
      return false, string.format("nothing to push at (%d,%d)", bx, by)
    end
    if objectAt(bx + d[1], by + d[2]) then
      F.L(string.format("  push %s: something is in the boulder's way", dir))
      F.idle(600)
    elseif pushOnce(dir, bx, by) then
      local lx, ly = -1, -1
      for _ = 1, 10 do
        F.idle(12)
        local o = objectAt(bx + d[1], by + d[2])
        local nx2, ny2 = F.pos()
        if o and nx2 == lx and ny2 == ly then break end
        lx, ly = nx2, ny2
      end
      return true, string.format("boulder is now at (%d,%d)", bx + d[1], by + d[2])
    elseif attempt == 6 then
      dumpObjects("push_" .. dir)
    end
  end
  return false, "boulder did not move"
end

local function runPushes(plan, tag, from, to)
  for i = (from or 1), (to or #plan) do
    local step = plan[i]
    if not walkTo(step[1], step[2], string.format("%s_w%d", tag, i)) then
      F.check(string.format("%s: reached the push tile for step %d", tag, i), false, at())
      F.shot(tag .. "_stuck")
      return false
    end
    local ok, why = pushStep(step[3])
    F.L(string.format("  %s push %d (%s from %d,%d): %s", tag, i, step[3], step[1], step[2], why))
    if not ok then
      F.check(string.format("%s: push %d (%s) moves the boulder", tag, i, step[3]), false,
        string.format("%s at %s", why, at()))
      F.shot(tag .. "_push_stuck")
      return false
    end
  end
  return true
end

local function digits(n) return n // 100, (n // 10) % 10, n % 10 end
local function sdigits(n) n = n - 1; return n // 100, (n // 10) % 10, n % 10 end
local function warp(g, m, w, eg, em, tag)
  local a, b, c = digits(g); local d, e, f = digits(m); local h, i, j = digits(w)
  return F.warpTo(a, b, c, d, e, f, h, i, j, eg, em, tag)
end
-- The debug menu cannot open over a battle, so a wild Pokemon that walks into the player after
-- the last push is fought first, and once more if one starts while the warp is under way.
local function enter(m, w, tag)
  for _ = 1, 2 do
    settle(2000)
    if warp(SEA_GROUP, m, w, SEA_GROUP, m, tag) then
      settle(2000)
      return onMap(m)
    end
  end
  F.check(tag .. ": warped into the floor", false, at())
  return false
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

-- B3F, solved against the floor's own collision. The decoy at (13,16) has to be shoved twice into
-- the dead end above before the player can get round to the top of the boulder at (12,16), and the
-- decoy at (9,16) has to go east rather than west or it walls off the last push.
local PLAN_B3F = {
  { 13, 17, "Up" },    -- decoy 6 (13,16) -> (13,15)
  { 13, 16, "Up" },    -- decoy 6 (13,15) -> (13,14), opening the pocket
  { 12, 15, "Down" },  -- boulder 5 (12,16) -> (12,17)
  { 13, 17, "Left" },  -- boulder 5 -> (11,17)
  { 12, 17, "Left" },  -- boulder 5 -> (10,17)
  { 11, 17, "Left" },  -- boulder 5 -> (9,17)
  { 8, 16, "Right" },  -- decoy 4 (9,16) -> (10,16), clearing the tile above the hole
  { 9, 16, "Down" },   -- boulder 5 -> (9,18), the hole: reveals B4F boulder 2
  { 6, 16, "Down" },   -- boulder 3 (6,17) -> (6,18), the hole: reveals B4F boulder 1
}
-- B2F: each boulder is in its own pocket, reached by its own hole from B1F
local PLAN_B2F_LEFT = { { 21, 8, "Right" }, { 22, 8, "Right" } }
local PLAN_B2F_RIGHT = { { 31, 8, "Left" }, { 30, 8, "Left" }, { 29, 8, "Left" } }

local cases = {}

local function checkReset(tag)
  F.check(tag .. ": Route 20 hides the fallen B3F boulders", flag(HIDE_B3F[1]) and flag(HIDE_B3F[2]))
  F.check(tag .. ": Route 20 hides the fallen B4F boulders", flag(HIDE_B4F[1]) and flag(HIDE_B4F[2]))
end

cases.b4f = function()
  reseed("b4f")
  if not enter(B3F, 0, "b4f") then return end
  checkReset("b4f")
  F.check("b4f: B4F's current is running before the drops", not flag(STOPPED_B4F))
  F.check("b4f: the two holes are open floor the boulders can be pushed onto",
    behaviorAt(6, 18) == MB_HOLE and behaviorAt(9, 18) == MB_HOLE,
    string.format("(6,18) beh %02X (9,18) beh %02X", behaviorAt(6, 18), behaviorAt(9, 18)))
  F.shot("b4f_arrival")

  if not runPushes(PLAN_B3F, "b4f", 1, 8) then return end
  F.check("b4f: the first drop reveals one B4F boulder and only one",
    not flag(HIDE_B4F[2]) and flag(HIDE_B4F[1]),
    string.format("hidden: %s %s", tostring(flag(HIDE_B4F[1])), tostring(flag(HIDE_B4F[2]))))
  if not runPushes(PLAN_B3F, "b4f", 9, 9) then return end
  F.check("b4f: the boulder dropped into (9,18) is gone from the floor", objectAt(9, 18) == nil, at())
  F.check("b4f: the boulder dropped into (6,18) is gone from the floor", objectAt(6, 18) == nil, at())
  F.check("b4f: both drops have revealed both B4F boulders",
    not flag(HIDE_B4F[1]) and not flag(HIDE_B4F[2]))
  F.check("b4f: a B3F drop leaves B3F's own current alone", not flag(STOPPED_B3F))
  settle(2000) -- a wild Pokemon may walk up to the player right after the drop; fight it first
  F.check("b4f: the player still has control after the drops", hasControl(), at())
  F.check("b4f: the player is on a walkable tile", walkableHere(), at())
  F.shot("b4f_dropped")

  if not enter(B4F, 0, "b4f_below") then return end
  F.check("b4f: B4F records the stopped current", flag(STOPPED_B4F))
  F.check("b4f: B4F loads the stopped-current layout",
    behaviorAt(B4F_PROBE_X, B4F_PROBE_Y) == MB_OCEAN_WATER,
    string.format("(%d,%d) mid %03X beh %02X", B4F_PROBE_X, B4F_PROBE_Y,
      metatileAt(B4F_PROBE_X, B4F_PROBE_Y), behaviorAt(B4F_PROBE_X, B4F_PROBE_Y)))
  F.check("b4f: control returns on B4F", hasControl(), at())
  F.shot("b4f_stopped")
end

cases.b3f = function()
  reseed("b3f")
  -- the B1F drop is the same mechanic one floor up, so its two reveals are written rather than
  -- replayed; the pushes below are real
  setFlag(HIDE_B2F[1], false); setFlag(HIDE_B2F[2], false)
  if not enter(B2F, 7, "b3f_left") then return end
  F.check("b3f: B3F's current is running before the drops", not flag(STOPPED_B3F))
  if not runPushes(PLAN_B2F_LEFT, "b3f_left") then return end
  F.check("b3f: the left drop reveals B3F's boulder", not flag(HIDE_B3F[1]))
  F.check("b3f: the dropped boulder is gone from B2F", objectAt(24, 8) == nil, at())
  F.shot("b3f_left")

  if not enter(B2F, 8, "b3f_right") then return end
  if not runPushes(PLAN_B2F_RIGHT, "b3f_right") then return end
  F.check("b3f: the right drop reveals B3F's other boulder", not flag(HIDE_B3F[2]))
  settle(2000)
  F.check("b3f: the player still has control after the drops", hasControl(), at())
  F.shot("b3f_right")

  if not enter(B3F, 0, "b3f_below") then return end
  F.check("b3f: B3F records the stopped current", flag(STOPPED_B3F))
  F.check("b3f: B3F loads the stopped-current layout",
    not passable(B3F_PROBE_X, B3F_PROBE_Y),
    string.format("(%d,%d) mid %03X passable=%s", B3F_PROBE_X, B3F_PROBE_Y,
      metatileAt(B3F_PROBE_X, B3F_PROBE_Y), tostring(passable(B3F_PROBE_X, B3F_PROBE_Y))))
  F.check("b3f: control returns on B3F", hasControl(), at())
  F.shot("b3f_stopped")
end

cases.continuesave = function()
  reseed("continuesave")
  setFlag(HIDE_B2F[1], false)
  if not enter(B2F, 7, "continuesave") then return end
  if not runPushes(PLAN_B2F_LEFT, "continuesave") then return end
  local sx, sy = F.pos()
  F.check("continuesave: the drop reveals B3F's boulder before saving", not flag(HIDE_B3F[1]))
  F.check("continuesave: saved on B2F after the drop", driveSave() == "done", at())
  softReset(); F.idle(60)
  F.check("continuesave: continued to the field", F.boot(nil, true))
  settle(2000)
  local cx, cy = F.pos()
  F.check("continuesave: Continue comes back on the same tile",
    onMap(B2F) and cx == sx and cy == sy, string.format("%s, saved at (%d,%d)", at(), sx, sy))
  F.check("continuesave: the reveal survives Continue", not flag(HIDE_B3F[1]))
  F.check("continuesave: the dropped boulder is still gone", objectAt(24, 8) == nil, at())
  F.check("continuesave: control returns after Continue", hasControl(), at())
  F.check("continuesave: the player is on a walkable tile", walkableHere(), at())
  F.shot("continuesave_after")
end

cases.mash = function()
  reseed("mash")
  setFlag(HIDE_B2F[1], false)
  if not enter(B2F, 7, "mash") then return end
  for i, step in ipairs(PLAN_B2F_LEFT) do
    if not walkTo(step[1], step[2], "mash_w" .. i) then break end
    setFlag(FLAG_SYS_USE_STRENGTH, true)
    for _ = 1, 10 do joypad.set({ [step[3]] = true }); emu.frameadvance() end
    mash(150)
    if F.reportCrash("mash_" .. i) then
      F.check("mash: no crash screen while pushing", false, string.format("push %d at %s", i, at()))
      return
    end
    local back = false
    for _ = 1, 12 do
      F.dismiss(10); settle(1500)
      if hasControl() then back = true; break end
      F.press("B", 2); F.idle(20)
    end
    if not back then
      F.check("mash: control returns during the pushes", false, string.format("push %d at %s", i, at()))
      return
    end
  end
  F.check("mash: no crash screen through the mashed pushes", not F.crashScreen(), at())
  F.check("mash: the player is still on B2F", onMap(B2F), at())
  F.check("mash: control returns", hasControl(), at())
  F.check("mash: the player is on a walkable tile", walkableHere(), at())
  F.check("mash: no boulder is standing on the player's tile", objectAt(F.pos()) == nil, at())
  dumpObjects("mash_end")
  F.shot("mash_end")
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot", false); F.finish(); return end
  F.w16(F.sb2() + S.SaveBlock2.optionsU16, (F.r16(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | 3)
  F.dbg(); F.idle(30); F.bOut(4)
  F.dbg(); F.sel(3); F.sel(1); F.idle(20); F.spin(sdigits(4)); F.idle(20); F.spin(0, 1, 0); F.idle(60); F.bOut(4)
  F.check("setup: one Pokemon in the party", F.r8(S.gPartiesCount) == 1)
  -- Route 20's ON_TRANSITION is the puzzle's reset and is what a player walks through on the way
  -- in, so the run starts by passing it rather than by writing the starting flags.
  local a, b, c = digits(ROUTE20_GROUP); local d, e, f = digits(ROUTE20_MAP)
  F.warpTo(a, b, c, d, e, f, 0, 0, 0, ROUTE20_GROUP, ROUTE20_MAP, "route20")
  settle(2000)
  F.check("setup: walked through Route 20, which resets the Seafoam boulders",
    F.grp() == ROUTE20_GROUP and F.mapn() == ROUTE20_MAP, at())
  local base = F.out .. "SeafoamBoulderDrops_base.ss"
  client.savestate(base)
  for _, name in ipairs({ "b4f", "b3f", "continuesave", "mash" }) do
    if not ONLY or name:find(ONLY, 1, true) then
      client.loadstate(base); F.idle(10)
      if RNG then F.w32(S.gRngValue, RNG) end
      local ok, err = pcall(cases[name])
      if not ok then F.check(name .. ": no Lua error", false, tostring(err)) end
    end
  end
  F.check("no crash screen in the run", not F.crashScreen())
  F.finish()
end)

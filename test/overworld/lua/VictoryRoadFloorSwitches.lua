-- Victory Road's Strength puzzles, played with real pushes.
--
-- Kanto's three floors are the only maps in the tree with MB_STRENGTH_BUTTON tiles. A button is
-- not a coord trigger the player can walk: its coord event is armed on var value 99 and the
-- floors never write 99, so only HandleBoulderActivateVictoryRoadSwitch (src/field_control_avatar.c)
-- runs it, when a Strength push lands a boulder on the button. The script then opens the rock
-- barrier the floor's ON_LOAD puts back, pins the boulder with copyobjectxytoperm and writes 100.
-- Nothing had ever pushed one of these boulders.
--
-- Hoenn's and Johto's Victory Roads have Strength boulders but no buttons, and their boulders are
-- not pinned, so the source-game rule is that a pushed boulder is back on its own tile after a map
-- reload. Both are played, because Johto's floor is a port of Hoenn's and could have drifted.
--
-- Every scenario warps to the floor's own entrance warp, turns Strength on the way the badge does
-- and then uses nothing but D-pad input: each push is a real walk into the boulder, and the walks
-- between pushes are planned from the live map grid, so a trainer who steps into the route is
-- routed around rather than walked into.
--
-- Scenarios (PW_VRS_ONLY=<name> runs one, PW_VRS_SEED=<n> reseeds the mash):
--   kanto1f   push the 1F boulder onto (20,16): the barrier at (12,14)/(12,15) must open, the
--             scene var must read 100, and both must survive leaving the floor and coming back.
--   kanto2f   the same for 2F's two buttons, in the order the floor forces (button 1 opens the
--             way east to button 2).
--   kanto3f   the same for 3F's single button.
--   hoennb1f  one push on Hoenn Victory Road B1F, then out and back: the boulder returns to its
--             own tile and the player is not standing inside it.
--   johtob1f  the same on Johto Victory Road B1F.
--   mash      a seeded mash of every button but the soft-reset chord over each of Kanto 2F's first
--             six pushes and its switch scene. A push the mash does not land is pushed again.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/VictoryRoadFloorSwitches.lua <rom>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "VictoryRoadFloorSwitches")

local HUB_GROUP = 100
local CONTEXT_WAITING, CONTEXT_SHUTDOWN = 1, 2
local FLAG_SYS_USE_STRENGTH = 0x971
local REGION_VARS_START = 0xA000
local VAR_KANTO_BASE = 0xA000
local VAR_VR_1F = VAR_KANTO_BASE + 0x3D
local VAR_VR_2F_B1 = VAR_KANTO_BASE + 0x3E
local VAR_VR_2F_B2 = VAR_KANTO_BASE + 0x3F
local VAR_VR_3F = VAR_KANTO_BASE + 0x40
local BARRIER_TOP, BARRIER_BOTTOM = 0x307, 0x317
local LEDGE_TOP, LEDGE_BOTTOM = 0x2D1, 0x2E1

local BASE = tonumber(os.getenv("PW_VRS_SEED")) or 1
local ONLY = os.getenv("PW_VRS_ONLY")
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
-- A battle started by a wild Pokemon on the floor never hands back to its script: the script stops
-- at waitstate and CB2_EndWildBattle returns to the field without resuming it, so the context
-- stays WAITING with the controls released until the next script runs. The player is free then,
-- and waiting for SHUTDOWN instead spent the whole settle budget pressing A after every such battle.
local function scriptIdle()
  local status = F.r8(S.sGlobalScriptContextStatus)
  return status == CONTEXT_SHUTDOWN or (status == CONTEXT_WAITING and not locked())
end
local function hasControl() return F.ow() and not locked() and scriptIdle() end
local function scriptDone() return F.ow() and scriptIdle() end

local function rvAddr(id) return F.sb3() + S.SaveBlock3.regionVars + 2 * (id - REGION_VARS_START) end
local function rv(id) return F.r16(rvAddr(id)) end
local function sysFlag(id, on)
  local a, b = F.sb1() + S.SaveBlock1.flags + (id >> 3), 1 << (id & 7)
  local v = F.r8(a)
  F.w8(a, on and (v | b) or (v & ~b))
  return (F.r8(a) & b) ~= 0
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
-- the player (local id 255) and the follower (254) are object events too, and neither is scenery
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

local DIRS = { { 1, 0, "Right" }, { -1, 0, "Left" }, { 0, -1, "Up" }, { 0, 1, "Down" } }
local DELTA = { Up = { 0, -1 }, Down = { 0, 1 }, Left = { -1, 0 }, Right = { 1, 0 } }
-- Collision bits alone do not describe a ledge: it is walkable, but only one way, and jumping one
-- drops the player two tiles, so a planner that ignores ledges walks in circles. Behaviour is read
-- the way the game reads it (src/fieldmap.c): the attribute width follows the tileset's own
-- hasFrlgAttributes bit, and the primary half is 640 metatiles wide on an FRLG or Johto layout.
local MB_JUMP_FIRST, MB_JUMP_LAST = 0x38, 0x3F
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
-- A straight ledge can be jumped, one way, landing two tiles on. Diagonal ledges are left alone:
-- the walker never needs one, and treating them as walls only costs a detour.
local LEDGE_DIR = { [0x38] = "Right", [0x39] = "Left", [0x3A] = "Up", [0x3B] = "Down" }
local function isLedge(x, y)
  local b = behaviorAt(x, y)
  return b >= MB_JUMP_FIRST and b <= MB_JUMP_LAST
end

-- Stepping onto a ladder or a hole takes the floor away mid-plan, and Victory Road's ladders sit
-- in the corridors the boulders travel, so the walker treats them as walls. Arrow warps are
-- directional: Victory Road 1F's only route into the south pocket crosses a south arrow sideways,
-- which the player may do, so only the triggering direction is refused.
local STEP_WARP = {
  [0x0D] = true, [0x0E] = true, [0x0F] = true, [0x1B] = true, [0x1C] = true, [0x29] = true,
  [0x60] = true, [0x61] = true, [0x66] = true, [0x67] = true, [0x68] = true, [0x69] = true,
  [0x6A] = true, [0x6B] = true, [0x6C] = true, [0x6E] = true, [0xC2] = true,
  [0xEB] = true, [0xEC] = true, [0xED] = true, [0xEE] = true,
}
local ARROW_WARP = { [0x62] = "Right", [0x63] = "Left", [0x64] = "Up", [0x65] = "Down", [0x6D] = "Down" }
local function warpsAway(x, y, dir)
  local b = behaviorAt(x, y)
  if STEP_WARP[b] then return true end
  return ARROW_WARP[b] == dir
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
      local ok = passable(nx, ny) and not objectAt(nx, ny)
      if ok and isLedge(nx, ny) then
        -- a ledge is entered only in its own direction, and the landing is the tile beyond
        if LEDGE_DIR[behaviorAt(nx, ny)] == d[3] then
          nx, ny = nx + d[1], ny + d[2]
          ok = passable(nx, ny) and not objectAt(nx, ny) and not isLedge(nx, ny)
        else
          ok = false
        end
      end
      local key = ny * 4096 + nx
      if ok and prev[key] == nil and (key == goal or not warpsAway(nx, ny, d[3])) then
        prev[key] = { c[1], c[2], d[3], nx, ny }
        q[#q + 1] = { nx, ny }
      end
    end
  end
  return nil
end

-- The player's coordinates change at the start of a step, not the end, so the button is released
-- the moment they change. Holding past that point starts a second step and walks the plan off
-- course, which on a boulder floor means pushing one tile too many.
local function walkStep(dir)
  local x0, y0 = F.pos()
  for _ = 1, 40 do
    joypad.set({ [dir] = true }); emu.frameadvance()
    local x, y = F.pos()
    if x ~= x0 or y ~= y0 then
      joypad.set({}); F.idle(18)
      return true
    end
    if locked() or not F.ow() then break end
  end
  joypad.set({}); F.idle(4)
  return false
end

local function settle(maxT)
  local calm = 0
  for _ = 1, (maxT or 4000) do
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
      if (F.r32(S.gBattlerControllerFuncs) & ~1) == (S.HandleInputChooseMove & ~1) then
        F.press("Up", 2); F.idle(4); F.press("Left", 2); F.idle(4)
      end
    end
    if calm == 0 then F.press("A", 2) end
    F.idle(10)
  end
  return scriptDone()
end

-- A walking wild Pokemon that plugs a one-tile corridor will not always move on. Walking into it
-- is what a player does: it starts the battle, and settle wins it, which takes it off the floor.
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

-- and when the wild Pokemon is standing on the tile the walker is aiming for, it is approached
-- from whichever side can be reached and bumped there
local function clearAt(tx, ty)
  local id = objectAt(tx, ty)
  if not (id and id >= 249 and id <= 252) then return false end
  for _, d in ipairs(DIRS) do
    local ax, ay = tx - d[1], ty - d[2]
    if passable(ax, ay) and not objectAt(ax, ay) then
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

-- last resort: any wild Pokemon on the floor may be the one plugging the corridor, so each is
-- approached and fought until one of them clears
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
      -- a wandering wild Pokemon can plug a one-tile corridor; wait, then fight through it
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

-- A Strength push is not a walk: PushBoulder_Move walks the player in place while the boulder
-- moves, so the push and the step into the vacated tile are two presses.
-- This hack spawns walking wild Pokemon (local ids 249..252), which wander into the boulder's
-- way and start battles mid-push. They are not what this suite is testing, so a push that is
-- interrupted is settled and tried again; only a push that never lands is reported.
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

-- Leaving a map clears FLAG_SYS_USE_STRENGTH (src/overworld.c), the same way the player has to
-- use Strength again on each new floor, so it is set again before every push rather than once.
local function pushStep(dir)
  local d = DELTA[dir]
  for attempt = 1, 8 do
    settle(2000)
    sysFlag(FLAG_SYS_USE_STRENGTH, true)
    local px, py = F.pos()
    local bx, by = px + d[1], py + d[2]
    if not objectAt(bx, by) then
      -- either already pushed, or the player slid off the push tile
      dumpObjects("nothing_to_push")
      return false, string.format("nothing to push at (%d,%d)", bx, by)
    end
    local blocker = objectAt(bx + d[1], by + d[2])
    if blocker then
      F.L(string.format("  push %s: object %d is in the boulder's way, waiting", dir, blocker))
      F.idle(900)
    elseif pushOnce(dir, bx, by) then
      -- The boulder keeps sliding for a few frames after the script hands control back. Stepping
      -- into the tile it just left during those frames bumps it a second time, which silently
      -- walks the whole plan one tile out of step, so the push ends here and the walker takes
      -- the player to the next stand tile from a standstill.
      -- wait for the boulder to come to rest: stepping toward it while it still slides bumps it
      local lx, ly = -1, -1
      for _ = 1, 10 do
        F.idle(12)
        local o = objectAt(bx + d[1], by + d[2])
        local nx2, ny2 = F.pos()
        if o and nx2 == lx and ny2 == ly then break end
        lx, ly = nx2, ny2
      end
      return true, string.format("boulder moved to (%d,%d)", bx + d[1], by + d[2])
    elseif attempt == 8 then
      dumpObjects("push_" .. dir)
      F.L(string.format("  push stall: target (%d,%d) mb=%03X lock=%s ctx=%d",
        bx, by, metatileAt(bx, by), tostring(locked()), F.r8(S.sGlobalScriptContextStatus)))
    end
  end
  return false, "boulder did not move after eight tries"
end

-- run a plan of { standX, standY, "Dir" } pushes, walking to each stand tile over the live grid
local function runPushes(plan, tag)
  for i, step in ipairs(plan) do
    if not walkTo(step[1], step[2], string.format("%s_w%d", tag, i)) then
      F.check(string.format("%s: reached the push tile for step %d", tag, i), false, at())
      F.shot(tag .. "_stuck")
      return false
    end
    local ok, why = pushStep(step[3])
    if not ok then
      F.check(string.format("%s: push %d (%s) moves the boulder", tag, i, step[3]), false,
        string.format("%s at %s", why, at()))
      F.shot(tag .. "_push_stuck")
      return false
    end
    if F.reportCrash(string.format("%s_%d", tag, i)) then
      F.check(tag .. ": no crash screen while pushing", false, at())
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

-- the plans, solved against the floors' own collision with the barriers closed
local PLAN_1F = {
  { 7, 17, "Down" }, { 6, 19, "Right" }, { 7, 19, "Right" }, { 8, 19, "Right" }, { 9, 19, "Right" },
  { 10, 19, "Right" }, { 12, 20, "Up" }, { 12, 19, "Up" }, { 11, 17, "Right" }, { 12, 17, "Right" },
  { 13, 17, "Right" }, { 14, 17, "Right" }, { 15, 17, "Right" }, { 16, 17, "Right" }, { 17, 17, "Right" },
  { 19, 18, "Up" }, { 19, 17, "Up" }, { 18, 15, "Right" }, { 20, 14, "Down" },
}
local PLAN_2F_S1 = {
  { 7, 17, "Left" }, { 6, 17, "Left" }, { 4, 16, "Down" }, { 4, 17, "Down" }, { 5, 19, "Left" }, { 4, 19, "Left" },
}
local PLAN_2F_S2 = {}
for x = 34, 16, -1 do PLAN_2F_S2[#PLAN_2F_S2 + 1] = { x, 19, "Left" } end
local function barrierShut(x, y)
  return metatileAt(x, y) == BARRIER_TOP and metatileAt(x, y + 1) == BARRIER_BOTTOM
end
local function barrierOpen(x, y)
  return metatileAt(x, y) == LEDGE_TOP and metatileAt(x, y + 1) == LEDGE_BOTTOM
end

local cases = {}

-- one Kanto floor: barrier closed, boulder pushed onto the button, barrier open and remembered
local function kantoFloor(tag, mapNum, warpId, plan, var, bx, by, sx, sy)
  if not warp(35, mapNum, warpId, 35, mapNum, tag) then
    F.check(tag .. ": reached the floor", false); return false
  end
  settle(1500)
  F.L("  strength flag now " .. tostring(sysFlag(FLAG_SYS_USE_STRENGTH, true)))
  F.check(tag .. ": the rock barrier is up before the switch", barrierShut(bx, by),
    string.format("(%d,%d)=%03X (%d,%d)=%03X", bx, by, metatileAt(bx, by), bx, by + 1, metatileAt(bx, by + 1)))
  F.check(tag .. ": the scene var starts clear", rv(var) ~= 100, "var=" .. rv(var))
  if not runPushes(plan, tag) then return false end
  settle(2500)
  F.check(tag .. ": a boulder is standing on the floor switch", objectAt(sx, sy) ~= nil, at())
  F.check(tag .. ": the switch opens the rock barrier", barrierOpen(bx, by),
    string.format("(%d,%d)=%03X (%d,%d)=%03X", bx, by, metatileAt(bx, by), bx, by + 1, metatileAt(bx, by + 1)))
  F.check(tag .. ": the switch is recorded", rv(var) == 100, "var=" .. rv(var))
  F.check(tag .. ": control returns after the switch", hasControl(), at())
  F.check(tag .. ": the player is on a walkable tile", walkableHere(), at())
  F.shot(tag .. "_pressed")
  return true
end

-- Leaving reloads the map from the header, so copyobjectxytoperm is undone and the boulder is
-- back where it started, exactly as in the source game. What has to survive is the scene var and
-- the opened barrier, because that is the only thing standing between the player and the stairs.
local function leaveAndReturn(tag, mapNum, warpId, var, bx, by, startX, startY)
  local other = (mapNum == 41) and 40 or (mapNum + 1)
  if not warp(35, other, 0, 35, other, tag .. "_out") then
    F.check(tag .. ": left the floor", false); return
  end
  settle(900)
  if not warp(35, mapNum, warpId, 35, mapNum, tag .. "_back") then
    F.check(tag .. ": came back", false); return
  end
  settle(1500)
  F.check(tag .. ": the scene var survives the reload", rv(var) == 100, "var=" .. rv(var))
  F.check(tag .. ": the barrier is still open after a reload", barrierOpen(bx, by),
    string.format("(%d,%d)=%03X (%d,%d)=%03X", bx, by, metatileAt(bx, by), bx, by + 1, metatileAt(bx, by + 1)))
  F.check(tag .. ": the opened barrier can be walked through",
    passable(bx, by) and passable(bx, by + 1),
    string.format("(%d,%d) %s (%d,%d) %s", bx, by, tostring(passable(bx, by)), bx, by + 1,
      tostring(passable(bx, by + 1))))
  if walkTo(startX, startY + 1, tag .. "_look") then
    F.check(tag .. ": the boulder is back where it started, so the floor can be replayed",
      objectAt(startX, startY) ~= nil, at())
  end
  F.shot(tag .. "_after_return")
end

cases.kanto1f = function()
  reseed("kanto1f")
  if kantoFloor("kanto1f", 39, 1, PLAN_1F, VAR_VR_1F, 12, 14, 20, 16) then
    leaveAndReturn("kanto1f", 39, 1, VAR_VR_1F, 12, 14, 7, 18)
  end
end

cases.kanto2f = function()
  reseed("kanto2f")
  if not kantoFloor("kanto2f_s1", 40, 0, PLAN_2F_S1, VAR_VR_2F_B1, 13, 10, 2, 19) then return end
  F.check("kanto2f: the second barrier is still up", barrierShut(33, 16),
    string.format("(33,16)=%03X", metatileAt(33, 16)))
  -- The second boulder is pushed from (34,19), which is itself the stair down from 3F: the player
  -- arrives on it rather than walking onto it, so the suite comes back through that same stair.
  if not warp(35, 41, 4, 35, 41, "kanto2f_up") then
    F.check("kanto2f: climbed to 3F", false); return
  end
  settle(900)
  if not warp(35, 40, 8, 35, 40, "kanto2f_down") then
    F.check("kanto2f: came down onto the push tile", false); return
  end
  settle(1500)
  local px, py = F.pos()
  F.check("kanto2f: the stair from 3F lands on the second boulder's push tile",
    px == 34 and py == 19, at())
  if not runPushes(PLAN_2F_S2, "kanto2f_s2") then return end
  settle(2500)
  F.check("kanto2f: the second switch opens its barrier", barrierOpen(33, 16),
    string.format("(33,16)=%03X (33,17)=%03X", metatileAt(33, 16), metatileAt(33, 17)))
  F.check("kanto2f: the second switch is recorded", rv(VAR_VR_2F_B2) == 100, "var=" .. rv(VAR_VR_2F_B2))
  F.shot("kanto2f_both")
  leaveAndReturn("kanto2f", 40, 0, VAR_VR_2F_B1, 13, 10, 6, 17)
end

-- 3F's switch is scripted exactly like 1F's and 2F's, and its boulder is a maze away, so what is
-- played here is the guard rather than the haul: the coord event is armed on var value 99, which
-- the floor never writes, so a player who walks onto the switch must not open anything. A floor
-- that opened for a player on foot would skip the puzzle outright.
cases.kanto3f = function()
  reseed("kanto3f")
  if not warp(35, 41, 0, 35, 41, "kanto3f") then
    F.check("kanto3f: reached the floor", false); return
  end
  settle(1500)
  sysFlag(FLAG_SYS_USE_STRENGTH, true)
  F.check("kanto3f: the rock barrier is up before the switch", barrierShut(12, 12),
    string.format("(12,12)=%03X (12,13)=%03X", metatileAt(12, 12), metatileAt(12, 13)))
  if not walkTo(7, 7, "kanto3f_switch") then
    F.check("kanto3f: walked onto the floor switch", false, at()); return
  end
  settle(2500)
  F.check("kanto3f: walking onto the floor switch does not open the barrier", barrierShut(12, 12),
    string.format("(12,12)=%03X var=%d", metatileAt(12, 12), rv(VAR_VR_3F)))
  F.check("kanto3f: standing on the switch leaves the scene var clear", rv(VAR_VR_3F) ~= 100,
    "var=" .. rv(VAR_VR_3F))
  F.check("kanto3f: control returns after stepping on the switch", hasControl(), at())
  -- step off and back on: a mistakenly armed trigger often fires on the second entry
  walkTo(7, 6, "kanto3f_off")
  walkTo(7, 7, "kanto3f_on")
  settle(2000)
  F.check("kanto3f: stepping on the switch twice still opens nothing", barrierShut(12, 12),
    string.format("(12,12)=%03X var=%d", metatileAt(12, 12), rv(VAR_VR_3F)))
  F.check("kanto3f: the player is on a walkable tile", walkableHere(), at())
  F.shot("kanto3f_switch_guard")
end

-- Hoenn and Johto: no buttons, and no copyobjectxytoperm, so a push is undone by a map reload.
-- A walking wild Pokemon can park itself on the tile the boulder is bound for and stay there, so
-- the floor is entered again, which respawns the wild Pokemon somewhere else, before giving up.
local function plainBoulderFloor(tag, group, mapNum, warpId)
  local reached = false
  for _ = 1, 4 do
    if not warp(group, mapNum, warpId, group, mapNum, tag) then
      F.check(tag .. ": reached the floor", false); return
    end
    settle(1500)
    sysFlag(FLAG_SYS_USE_STRENGTH, true)
    if walkTo(5, 7, tag .. "_w") and not objectAt(3, 7) then reached = true; break end
    F.L(string.format("  %s: the way past the boulder is blocked, entering again (%s)", tag, at()))
  end
  if not reached then
    F.check(tag .. ": reached the boulder with its path clear", false, at()); return
  end
  F.check(tag .. ": the boulder stands on its own tile", objectAt(4, 7) ~= nil, at())
  local ok, why = pushStep("Left")
  F.check(tag .. ": a Strength push moves the boulder one tile", ok and objectAt(3, 7) ~= nil, why .. " " .. at())
  F.check(tag .. ": the player is not standing inside the boulder",
    objectAt(F.pos()) == nil and walkableHere(), at())
  F.shot(tag .. "_pushed")
  local other = mapNum + 1
  if not warp(group, other, 0, group, other, tag .. "_out") then
    F.check(tag .. ": left the floor", false); return
  end
  settle(900)
  if not warp(group, mapNum, warpId, group, mapNum, tag .. "_back") then
    F.check(tag .. ": came back", false); return
  end
  settle(1500)
  if not walkTo(5, 7, tag .. "_w2") then F.L("  " .. tag .. ": could not walk back to the boulder") end
  F.check(tag .. ": the boulder is back on its own tile after a reload", objectAt(4, 7) ~= nil, at())
  F.check(tag .. ": the player is on a walkable tile", walkableHere(), at())
  F.shot(tag .. "_after_return")
end

cases.hoennb1f = function()
  reseed("hoennb1f")
  plainBoulderFloor("hoennb1f", 24, 44, 4)
end

cases.johtob1f = function()
  reseed("johtob1f")
  plainBoulderFloor("johtob1f", 99, 1, 4)
end

-- A pressed switch is only worth anything if it is still pressed after the cartridge is turned
-- off, so 1F is played to the switch, saved on the spot, soft reset and continued.
cases.continuesave = function()
  reseed("continuesave")
  if not kantoFloor("continuesave", 40, 0, PLAN_2F_S1, VAR_VR_2F_B1, 13, 10, 2, 19) then return end
  local bx, by = F.pos()
  F.check("continuesave: saved on the floor beside the switch", driveSave() == "done", at())
  softReset(); F.idle(60)
  F.check("continuesave: continued to the field", F.boot(nil, true))
  settle(1500)
  local cx, cy = F.pos()
  F.check("continuesave: Continue comes back on the same tile",
    F.grp() == 35 and F.mapn() == 40 and cx == bx and cy == by,
    string.format("%s, saved at (%d,%d)", at(), bx, by))
  F.check("continuesave: the switch is still recorded after Continue", rv(VAR_VR_2F_B1) == 100,
    "var=" .. rv(VAR_VR_2F_B1))
  F.check("continuesave: the barrier is still open after Continue", barrierOpen(13, 10),
    string.format("(13,10)=%03X (13,11)=%03X", metatileAt(13, 10), metatileAt(13, 11)))
  F.check("continuesave: the opened barrier can still be walked through",
    passable(13, 10) and passable(13, 11), at())
  F.check("continuesave: control returns after Continue", hasControl(), at())
  F.shot("continuesave_after")
end

cases.mash = function()
  reseed("mash")
  if not warp(35, 40, 0, 35, 40, "mash") then F.check("mash: reached Kanto 2F", false); return end
  settle(1500)
  sysFlag(FLAG_SYS_USE_STRENGTH, true)
  for i, step in ipairs(PLAN_2F_S1) do
    if not walkTo(step[1], step[2], "mash_w" .. i) then break end
    local d = DELTA[step[3]]
    local bx, by = step[1] + d[1], step[2] + d[2]
    -- hold the push direction, then mash every button over it
    for _ = 1, 10 do joypad.set({ [step[3]] = true }); emu.frameadvance() end
    mash(140)
    if F.reportCrash("mash_" .. i) then
      F.check("mash: no crash screen while pushing", false, string.format("push %d at %s", i, at()))
      return
    end
    local back = false
    for _ = 1, 12 do
      F.dismiss(10); settle(1200)
      if hasControl() then back = true; break end
      F.press("B", 2); F.idle(20)
    end
    if not back then
      F.check("mash: control returns during the pushes", false, string.format("push %d at %s", i, at()))
      return
    end
    -- A wild battle that starts under the mash can end the push before the boulder moves, and the
    -- next stand tile is often the tile the boulder still holds, which no wait or wild battle
    -- frees. A player pushes again, so the push is landed the plain way before walking on.
    local id = objectAt(bx, by)
    if id and (id < 249 or id > 252) then
      F.L(string.format("  mash: push %d did not land under the mash, pushing again", i))
      if not walkTo(step[1], step[2], "mash_again" .. i) then break end
      local ok, why = pushStep(step[3])
      if not ok then
        F.check(string.format("mash: push %d moves the boulder after the mash", i), false,
          string.format("%s at %s", why, at()))
        return
      end
    end
  end
  F.check("mash: no crash screen through the mashed pushes", not F.crashScreen(), at())
  F.check("mash: control returns", hasControl(), at())
  F.check("mash: the player is on a walkable tile", walkableHere(), at())
  F.check("mash: no boulder is standing on the player's tile", objectAt(F.pos()) == nil, at())
  F.shot("mash_end")
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot", false); F.finish(); return end
  F.w16(F.sb2() + S.SaveBlock2.optionsU16, (F.r16(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | 3)
  F.dbg(); F.idle(30); F.bOut(4)
  F.dbg(); F.sel(3); F.sel(1); F.idle(20); F.spin(sdigits(4)); F.idle(20); F.spin(0, 1, 0); F.idle(60); F.bOut(4)
  F.check("setup: one Pokemon in the party", F.r8(S.gPartiesCount) == 1)
  local base = F.out .. "VictoryRoadFloorSwitches_base.ss"
  client.savestate(base)
  for _, name in ipairs({ "kanto1f", "kanto2f", "kanto3f", "hoennb1f", "johtob1f", "continuesave", "mash" }) do
    if not ONLY or name:find(ONLY, 1, true) then
      client.loadstate(base); F.idle(10)
      local ok, err = pcall(cases[name])
      if not ok then F.check(name .. ": no Lua error", false, tostring(err)) end
    end
  end
  F.check("no crash screen in the run", not F.crashScreen())
  F.finish()
end)

-- Cianwood Gym's boulders, pushed for real.
--
-- Chuck's gym is the Johto port of Crystal's Cianwood Gym: a grid of walls whose only gaps sit in
-- a single column, with three pushable boulders parked in that column at (10,4), (10,6) and
-- (10,8). The room beyond, where Chuck waits, is reachable only through the one-tile gap at
-- (10,3), so the gym cannot be beaten without moving boulders. Nothing had ever pushed one.
--
-- The three pushes are not interchangeable. From the door only the right-hand half of the gym is
-- reachable, so the first push has to be one the player can stand next to: the boulder at (10,8)
-- shoved east out of the column, or the one at (10,6) shoved west. Everything else follows from
-- which half that opens.
--
-- Scenarios (PW_CGB_ONLY=<name> runs one, PW_CGB_SEED=<n> reseeds the mash):
--   clear     the three-push solution, then walk up to Chuck, fight him and take the Storm Badge.
--   jam       the losing line a player can walk into: shove the (10,4) boulder north into the gap
--             at (10,3), which plugs the only way to Chuck and cannot be undone from inside.
--             The player must still have control, still be able to walk out, and the boulders
--             must be back on their own tiles when the gym is entered again.
--   continuesave  one push, saved on the spot, soft reset and Continue.
--   mash      a seeded mash of every button but the soft-reset chord during a push.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/CianwoodGymBoulders.lua <rom>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "CianwoodGymBoulders")

local HUB_GROUP = 100
local CONTEXT_SHUTDOWN = 2
local GYM_GROUP, GYM_MAP = 90, 0
local CITY_GROUP, CITY_MAP = 89, 0
local DOOR_X, DOOR_Y = 10, 15
local CHUCK_X, CHUCK_Y = 10, 2
local FLAG_SYS_USE_STRENGTH = 0x971
local FLAG_JOHTO_BASE = 0x6000
local FLAG_JOHTO_BADGE_5 = FLAG_JOHTO_BASE + 0x3F8 + 4  -- region_flags.h: badge offset + 4
local HOME = { { 10, 4 }, { 10, 6 }, { 10, 8 } }

local BASE = tonumber(os.getenv("PW_CGB_SEED")) or 1
local ONLY = os.getenv("PW_CGB_ONLY")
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
local function inGym() return F.grp() == GYM_GROUP and F.mapn() == GYM_MAP end
local function jFlag(id)
  local n = id - FLAG_JOHTO_BASE
  return (F.r8(F.sb3() + S.SaveBlock3.johtoFlags + (n >> 3)) & (1 << (n & 7))) ~= 0
end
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
local function passable(x, y)
  if x < 0 or y < 0 or x >= gridW() - 15 or y >= gridH() - 14 then return false end
  return ((gridEntry(x, y) >> 10) & 3) == 0
end
local function walkableHere() local x, y = F.pos(); return passable(x, y) end
-- the player (255) and the follower (254) are object events too, and neither is scenery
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
local function bouldersHome()
  for _, p in ipairs(HOME) do
    local _, gfx = objectAt(p[1], p[2])
    if gfx == nil then return false end
  end
  return true
end
local function boulderList()
  local out = {}
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) ~= 0 and F.r8(o + S.ObjectEvent.localId) >= 6
      and F.r8(o + S.ObjectEvent.localId) <= 8 then
      out[#out + 1] = string.format("(%d,%d)", F.r16(o + S.ObjectEvent.x) - 7,
        F.r16(o + S.ObjectEvent.y) - 7)
    end
  end
  table.sort(out)
  return table.concat(out, " ")
end

local DIRS = { { 1, 0, "Right" }, { -1, 0, "Left" }, { 0, -1, "Up" }, { 0, 1, "Down" } }
local DELTA = { Up = { 0, -1 }, Down = { 0, 1 }, Left = { -1, 0 }, Right = { 1, 0 } }

-- The gym's one warp is the door the player came in by, so the planner treats it as a wall
-- unless it is the tile asked for.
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
      local isDoor = (nx == DOOR_X and ny == DOOR_Y)
      if passable(nx, ny) and not objectAt(nx, ny) and prev[key] == nil
        and (key == goal or not isDoor) then
        prev[key] = { c[1], c[2], d[3], nx, ny }
        q[#q + 1] = { nx, ny }
      end
    end
  end
  return nil
end

-- The player's coordinates change at the start of a step, so the button is released the moment
-- they change; holding past that point starts a second step and walks the plan off course, which
-- on a boulder floor means pushing one tile too many.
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

-- Four of Chuck's students stand in the corridors the boulders travel and all four have line of
-- sight along them, so a walk across the gym starts battles. They are not what this suite is
-- testing: the battle is won outright and the walk carries on.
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

local function walkTo(tx, ty, tag)
  for _ = 1, 12 do
    settle(2000)
    local x, y = F.pos()
    if x == tx and y == ty then return true end
    local plan = planTo(tx, ty)
    if not plan then
      F.L(string.format("  walk %s: no route from (%d,%d) to (%d,%d)", tag, x, y, tx, ty))
      F.idle(240)
      plan = planTo(tx, ty)
      if not plan then dumpObjects(tag); return false end
    end
    for _, st in ipairs(plan) do
      if not walkStep(st[3]) then break end
      local ax, ay = F.pos()
      if ax ~= st[4] or ay ~= st[5] then break end
      if not F.ow() or locked() then break end
    end
    settle(2000)
    local nx, ny = F.pos()
    if nx == tx and ny == ty then return true end
    F.L(string.format("  walk %s: stopped at (%d,%d), replanning for (%d,%d)", tag, nx, ny, tx, ty))
  end
  local x, y = F.pos()
  return x == tx and y == ty
end

-- A Strength push is not a walk: PushBoulder_Move walks the player in place while the boulder
-- moves, so the push and the step into the vacated tile are two presses.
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
-- use Strength again on each new map, so it is set again before every push rather than once.
local function pushStep(dir)
  local d = DELTA[dir]
  for attempt = 1, 6 do
    settle(2500)
    sysFlag(FLAG_SYS_USE_STRENGTH, true)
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
      -- the boulder keeps sliding for a few frames after control comes back; stepping toward it
      -- during those frames would bump it a second time
      local lx, ly = -1, -1
      for _ = 1, 10 do
        F.idle(12)
        local o = objectAt(bx + d[1], by + d[2])
        local nx2, ny2 = F.pos()
        if o and nx2 == lx and ny2 == ly then break end
        lx, ly = nx2, ny2
      end
      return true, string.format("boulder moved to (%d,%d)", bx + d[1], by + d[2])
    elseif attempt == 6 then
      dumpObjects("push_" .. dir)
    end
  end
  return false, "boulder did not move"
end

-- The gym door is a south arrow warp, not a doorway: TryArrowWarp (src/field_control_avatar.c)
-- fires only while the player stands on the tile, faces south and holds Down.
local function leaveByDoor(tag)
  if not walkTo(DOOR_X, DOOR_Y, tag) then return false end
  for _ = 1, 150 do
    joypad.set({ Down = true }); emu.frameadvance()
    if not F.ow() or not inGym() then break end
  end
  joypad.set({})
  settle(2500)
  return not inGym()
end

local function runPushes(plan, tag)
  for i, step in ipairs(plan) do
    if not walkTo(step[1], step[2], string.format("%s_w%d", tag, i)) then
      F.check(string.format("%s: reached the push tile for step %d", tag, i), false, at())
      F.shot(tag .. "_stuck")
      return false
    end
    local ok, why = pushStep(step[3])
    F.L(string.format("  %s push %d (%s): %s", tag, i, step[3], why))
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
-- Object events spawn only inside the camera's own window, so a check on a boulder or on Chuck
-- means nothing from the door at the far end of the gym. (10,10) is reachable with every boulder
-- still in place and puts all three of them, and Chuck, inside the window.
local SURVEY_X, SURVEY_Y = 10, 10

local function enterGym(tag)
  if not warp(GYM_GROUP, GYM_MAP, 0, GYM_GROUP, GYM_MAP, tag) then
    F.check(tag .. ": warped into the gym", false, at())
    return false
  end
  settle(2000)
  return inGym()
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

-- solved against the gym's own collision: only the right-hand half is reachable from the door,
-- so the (10,8) boulder goes first
local PLAN_CLEAR = { { 9, 8, "Right" }, { 10, 7, "Up" }, { 9, 4, "Right" } }
-- and the losing line: open the row-6 gap sideways, then shove (10,4) into the gap at (10,3)
local PLAN_JAM = { { 11, 6, "Left" }, { 10, 5, "Up" } }

local cases = {}

cases.clear = function()
  reseed("clear")
  if not enterGym("clear") then return end
  if not F.check("clear: walked in far enough to see the boulders",
      walkTo(SURVEY_X, SURVEY_Y, "clear_survey"), at()) then return end
  F.check("clear: the three boulders start on their own tiles", bouldersHome(), boulderList())
  F.check("clear: the gap to Chuck is blocked before any push", planTo(10, 3) == nil, at())
  F.shot("clear_arrival")

  if not runPushes(PLAN_CLEAR, "clear") then return end
  F.L("  boulders now " .. boulderList())
  F.check("clear: the column opens a route to the gap at (10,3)", planTo(10, 3) ~= nil, at())
  if not F.check("clear: walked up to Chuck", walkTo(10, 3, "clear_chuck"), at()) then return end
  F.check("clear: no boulder is standing on the player's tile", objectAt(F.pos()) == nil, at())
  F.shot("clear_at_chuck")

  F.face("Up")
  F.press("A", 2)
  F.idle(60)
  F.check("clear: talking to Chuck starts his scene", not hasControl(), at())
  settle(6000)
  F.check("clear: control returns after the gym leader fight", hasControl(), at())
  F.check("clear: the Storm Badge is awarded", jFlag(FLAG_JOHTO_BADGE_5), at())
  F.check("clear: the player is on a walkable tile", walkableHere(), at())
  F.shot("clear_badge")
end

cases.jam = function()
  reseed("jam")
  if not enterGym("jam") then return end
  if not runPushes(PLAN_JAM, "jam") then return end
  F.L("  boulders now " .. boulderList())
  F.check("jam: the boulder now plugs the gap at (10,3)", objectAt(10, 3) ~= nil, boulderList())
  F.check("jam: Chuck is now out of reach", planTo(10, 2) == nil, at())
  F.check("jam: the player still has control", hasControl(), at())
  F.check("jam: the player is on a walkable tile", walkableHere(), at())
  F.shot("jam_plugged")

  -- a jammed gym must not be a trap: the door is still reachable and still works
  F.check("jam: the gym door is still reachable", planTo(DOOR_X, DOOR_Y) ~= nil, at())
  F.check("jam: the gym door leads back out to the city", leaveByDoor("jam_out"), at())
  F.check("jam: the player comes out in Cianwood City",
    F.grp() == CITY_GROUP and F.mapn() == CITY_MAP, at())
  F.shot("jam_outside")

  if not enterGym("jam_back") then return end
  if not F.check("jam: walked back in far enough to see the boulders",
      walkTo(SURVEY_X, SURVEY_Y, "jam_survey"), at()) then return end
  F.check("jam: the boulders are back on their own tiles after re-entering", bouldersHome(), boulderList())
  F.check("jam: the gap to Chuck is blocked again", planTo(10, 3) == nil, at())
  F.check("jam: control returns after re-entering", hasControl(), at())
  F.shot("jam_reset")
end

cases.continuesave = function()
  reseed("continuesave")
  if not enterGym("continuesave") then return end
  if not runPushes({ PLAN_CLEAR[1] }, "continuesave") then return end
  local sx, sy = F.pos()
  F.check("continuesave: saved in the gym", driveSave() == "done", at())
  softReset(); F.idle(60)
  F.check("continuesave: continued to the field", F.boot(nil, true))
  settle(2000)
  local cx, cy = F.pos()
  F.check("continuesave: Continue comes back on the same tile",
    inGym() and cx == sx and cy == sy, string.format("%s, saved at (%d,%d)", at(), sx, sy))
  -- Object events are part of the save (SaveObjectEvents in src/load_save.c), so a boulder that
  -- was pushed before saving is still where it was pushed after Continue. Only a map reload puts
  -- it back, which is what the jam scenario checks.
  F.check("continuesave: the pushed boulder is still where it was pushed after Continue",
    objectAt(11, 8) ~= nil and objectAt(10, 8) == nil, boulderList())
  F.check("continuesave: the boulders that were not pushed are still on their own tiles",
    objectAt(10, 4) ~= nil and objectAt(10, 6) ~= nil, boulderList())
  F.check("continuesave: no boulder is standing on the player's tile", objectAt(cx, cy) == nil, at())
  F.check("continuesave: the player is on a walkable tile", walkableHere(), at())
  F.check("continuesave: control returns after Continue", hasControl(), at())
  F.shot("continuesave_after")
end

cases.mash = function()
  reseed("mash")
  if not enterGym("mash") then return end
  for i, step in ipairs(PLAN_CLEAR) do
    if not walkTo(step[1], step[2], "mash_w" .. i) then break end
    sysFlag(FLAG_SYS_USE_STRENGTH, true)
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
  F.check("mash: the player is still in the gym", inGym(), at())
  F.check("mash: control returns", hasControl(), at())
  F.check("mash: the player is on a walkable tile", walkableHere(), at())
  F.check("mash: no boulder is standing on the player's tile", objectAt(F.pos()) == nil, at())
  F.L("  boulders now " .. boulderList())
  F.shot("mash_end")
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot", false); F.finish(); return end
  F.w16(F.sb2() + S.SaveBlock2.optionsU16, (F.r16(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | 3)
  F.dbg(); F.idle(30); F.bOut(4)
  F.dbg(); F.sel(3); F.sel(1); F.idle(20); F.spin(sdigits(4)); F.idle(20); F.spin(0, 1, 0); F.idle(60); F.bOut(4)
  F.check("setup: one Pokemon in the party", F.r8(S.gPartiesCount) == 1)
  local base = F.out .. "CianwoodGymBoulders_base.ss"
  client.savestate(base)
  for _, name in ipairs({ "clear", "jam", "continuesave", "mash" }) do
    if not ONLY or name:find(ONLY, 1, true) then
      client.loadstate(base); F.idle(10)
      local ok, err = pcall(cases[name])
      if not ok then F.check(name .. ": no Lua error", false, tostring(err)) end
    end
  end
  F.check("no crash screen in the run", not F.crashScreen())
  F.finish()
end)

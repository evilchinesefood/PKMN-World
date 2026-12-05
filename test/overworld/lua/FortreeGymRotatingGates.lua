-- Fortree Gym's rotating gates, pushed for real.
--
-- The gates are not tiles and not object events: they are eight sprites with arms, described by
-- sRotatingGate_FortreePuzzleConfig (src/rotating_gate.c), and their rotations live in four
-- temporary vars. VAR_TEMP_0 is read as a byte array, one byte per gate, by
-- RotatingGate_GetGateOrientation; the gym's ON_TRANSITION runs the RotatingGate_InitPuzzle
-- special, which writes each gate's configured orientation back into that array, and its
-- ON_WARP_INTO_MAP_TABLE entry rebuilds the sprites from it.
--
-- A step into a gate is not a normal collision. CheckForRotatingGatePuzzleCollision looks up the
-- step in the rotation tables, and if the tile the player stepped from holds an arm it either
-- rotates the gate and lets the step through, or, when the rotation itself is blocked, refuses the
-- step. So a push both moves the player and changes the puzzle, and the only record of the change
-- is that byte array.
--
-- This suite therefore watches the array. A push has to move exactly one gate by exactly one
-- quarter turn and leave the other seven alone; every gate has to stay inside 0..3; the player has
-- to keep control and stand on a tile the map agrees is walkable; and because the orientations are
-- temporary vars that the gym's own ON_TRANSITION rewrites, re-entering the gym and continuing
-- from a save both have to put the gates back exactly as the config describes them.
--
-- Scenarios (PW_FGG_ONLY=<name> runs one, PW_FGG_SEED=<n> reseeds the mash):
--   rotate    the fixed line west along row 22, one assertion per step on the whole array.
--   reentry   rotate gates, leave by the gym door and come back: the config is restored.
--   continuesave  rotate gates, save, soft reset and Continue.
--   soak      a long push session aimed at Winona: dozens of pushes and refusals with the
--             invariants checked at every step. It is not expected to solve the gym.
--   mash      a seeded mash of every button but the soft-reset chord while pushing a gate.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/FortreeGymRotatingGates.lua <rom>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "FortreeGymRotatingGates")

local HUB_GROUP = 100
local CONTEXT_SHUTDOWN = 2
local GYM_GROUP, GYM_MAP = 12, 1
local CITY_GROUP, CITY_MAP = 0, 4
local DOOR = { 15, 24 }
local WINONA_FACE = { 15, 3 }
local NGATES = 8
-- sRotatingGate_FortreePuzzleConfig, in order: the orientation each gate is built with
local CONFIG = { 1, 2, 1, 1, 0, 0, 0, 2 }

local BASE = tonumber(os.getenv("PW_FGG_SEED")) or 1
local ONLY = os.getenv("PW_FGG_ONLY")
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

-- VAR_TEMP_0 is the first var in the block, so the gate array starts at the array's own base
local function gateBase() return F.sb1() + S.SaveBlock1.vars end
local function gates()
  local out = {}
  for i = 0, NGATES - 1 do out[i + 1] = F.r8(gateBase() + i) end
  return out
end
local function gateStr(g)
  g = g or gates()
  return table.concat(g, ",")
end
local function gatesValid(g)
  for _, v in ipairs(g or gates()) do if v < 0 or v > 3 then return false end end
  return true
end
local function sameGates(a, b)
  for i = 1, NGATES do if a[i] ~= b[i] then return false end end
  return true
end
-- which gates differ, and whether each difference is one quarter turn either way
local function diffGates(a, b)
  local moved, quarter = {}, true
  for i = 1, NGATES do
    if a[i] ~= b[i] then
      moved[#moved + 1] = i
      local d = (b[i] - a[i]) % 4
      if d ~= 1 and d ~= 3 then quarter = false end
    end
  end
  return moved, quarter
end

-- Whether the gates exist at all is EWRAM, not the save: RotatingGate_LoadPuzzleConfig sets the
-- config pointer and the count, and CheckForRotatingGatePuzzleCollision returns at once when the
-- count is zero, which would leave a gym with no gates in it.
local function gateCount() return F.r8(S.sRotatingGate_PuzzleCount) end
local function gateConfigLoaded() return F.r32(S.sRotatingGate_PuzzleConfig) >= 0x08000000 end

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

-- A gate rotation animation runs while the step completes, so the button is held until the
-- coordinates change and then released, and the gate array is read once the map is quiet again.
local function walkStep(dir)
  local x0, y0 = F.pos()
  for _ = 1, 90 do
    joypad.set({ [dir] = true }); emu.frameadvance()
    local x, y = F.pos()
    if x ~= x0 or y ~= y0 then
      joypad.set({}); F.idle(20)
      return true
    end
    if locked() or not F.ow() then break end
  end
  joypad.set({}); F.idle(12)
  return false
end

local DIRS = { { 1, 0, "Right" }, { -1, 0, "Left" }, { 0, -1, "Up" }, { 0, 1, "Down" } }

-- The gates are invisible to tile collision, so a plan can walk straight at an arm; that is
-- wanted, because pushing is how the player gets through. The trainers are walls.
local function planTo(tx, ty)
  local sx, sy = F.pos()
  local goal = ty * 64 + tx
  local prev = { [sy * 64 + sx] = false }
  local q, head = { { sx, sy } }, 1
  while head <= #q do
    local c = q[head]; head = head + 1
    if c[1] == tx and c[2] == ty then
      local out, k = {}, c
      while prev[k[2] * 64 + k[1]] do
        local p = prev[k[2] * 64 + k[1]]
        out[#out + 1] = { p[3], p[4], p[5] }; k = { p[1], p[2] }
      end
      local rev = {}
      for i = #out, 1, -1 do rev[#rev + 1] = out[i] end
      return rev
    end
    for _, d in ipairs(DIRS) do
      local nx, ny = c[1] + d[1], c[2] + d[2]
      local key = ny * 64 + nx
      local isDoor = (ny == DOOR[2] and (nx == DOOR[1] or nx == DOOR[1] + 1))
      if passable(nx, ny) and prev[key] == nil and not objectAt(nx, ny)
        and (key == goal or not isDoor) then
        prev[key] = { c[1], c[2], d[3], nx, ny }
        q[#q + 1] = { nx, ny }
      end
    end
  end
  return nil
end

local function walkTo(tx, ty, tag)
  for _ = 1, 30 do
    settle(2000)
    local x, y = F.pos()
    if x == tx and y == ty then return true end
    local plan = planTo(tx, ty)
    if not plan then
      F.L(string.format("  walk %s: no route from (%d,%d) to (%d,%d)", tag, x, y, tx, ty))
      F.idle(180)
      plan = planTo(tx, ty)
      if not plan then return false end
    end
    for _, st in ipairs(plan) do
      if not walkStep(st[1]) then break end
      local ax, ay = F.pos()
      if ax ~= st[2] or ay ~= st[3] then break end
      if not F.ow() or locked() then break end
    end
    settle(2000)
    local nx, ny = F.pos()
    if nx == tx and ny == ty then return true end
  end
  local x, y = F.pos()
  return x == tx and y == ty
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

local function digits(n) return n // 100, (n // 10) % 10, n % 10 end
local function warp(g, m, w, tag)
  local a, b, c = digits(g); local d, e, f = digits(m); local h, i, j = digits(w)
  return F.warpTo(a, b, c, d, e, f, h, i, j, g, m, tag)
end
local function enterGym(tag)
  if not warp(GYM_GROUP, GYM_MAP, 0, tag) then
    F.check(tag .. ": warped into the gym", false, at())
    return false
  end
  settle(2000)
  return inGym()
end
local function leaveByDoor(tag)
  if not walkTo(DOOR[1], DOOR[2], tag) then return false end
  for _ = 1, 150 do
    joypad.set({ Down = true }); emu.frameadvance()
    if not F.ow() or not inGym() then break end
  end
  joypad.set({})
  settle(2500)
  return not inGym()
end

-- The fixed line: up out of the doorway, then west along row 22, which runs past the arms of the
-- (12,22) and (6,23) gates.
local LINE = { "Up", "Up", "Left", "Left", "Left", "Left", "Left", "Left", "Left", "Left",
               "Left", "Left", "Left", "Left" }

-- Walk the line, asserting the whole gate array after every step. Returns the number of gates
-- that moved in all.
local function walkLine(tag)
  local rotations = 0
  local prev = gates()
  for i, dir in ipairs(LINE) do
    local px, py = F.pos()
    local moved = walkStep(dir)
    settle(1500)
    local now = gates()
    local changed, quarter = diffGates(prev, now)
    F.L(string.format("  %s %2d %-5s moved=%-5s %s gates %s", tag, i, dir, tostring(moved), at(),
      gateStr(now)))
    if not F.check(string.format("%s: step %d moves at most one gate", tag, i), #changed <= 1,
        string.format("%s -> %s", gateStr(prev), gateStr(now))) then return rotations end
    if not F.check(string.format("%s: step %d turns a gate by one quarter at most", tag, i), quarter,
        string.format("%s -> %s", gateStr(prev), gateStr(now))) then return rotations end
    if not F.check(string.format("%s: step %d leaves every gate in a real orientation", tag, i),
        gatesValid(now), gateStr(now)) then return rotations end
    if not F.check(string.format("%s: step %d leaves the player on a walkable tile", tag, i),
        walkableHere(), at()) then return rotations end
    if not F.check(string.format("%s: step %d returns control", tag, i), hasControl(), at()) then
      return rotations
    end
    if not moved then
      -- a refused push must leave the player exactly where it was: no clipping into the arm
      local nx, ny = F.pos()
      if not F.check(string.format("%s: step %d refused the push without moving the player", tag, i),
          nx == px and ny == py, string.format("(%d,%d) -> %s", px, py, at())) then
        return rotations
      end
    end
    rotations = rotations + #changed
    prev = now
  end
  return rotations
end

local cases = {}

cases.rotate = function()
  reseed("rotate")
  if not enterGym("rotate") then return end
  F.check("rotate: the gates start in the orientations the config names", sameGates(gates(), CONFIG),
    gateStr() .. " vs " .. table.concat(CONFIG, ","))
  F.shot("rotate_arrival")
  local rotations = walkLine("rotate")
  F.check("rotate: walking the line turned at least one gate", rotations >= 1,
    "rotations=" .. rotations)
  F.check("rotate: the gates are no longer in their starting orientations",
    not sameGates(gates(), CONFIG), gateStr())
  F.shot("rotate_end")
end

cases.reentry = function()
  reseed("reentry")
  if not enterGym("reentry") then return end
  walkLine("reentry")
  local turned = gates()
  if not F.check("reentry: the line turned gates before leaving", not sameGates(turned, CONFIG),
      gateStr(turned)) then return end
  if not F.check("reentry: left the gym by its door", leaveByDoor("reentry_out"), at()) then
    F.shot("reentry_stuck")
    return
  end
  F.check("reentry: the door leads back to Fortree City",
    F.grp() == CITY_GROUP and F.mapn() == CITY_MAP, at())
  if not enterGym("reentry_back") then return end
  -- the gym's ON_TRANSITION runs RotatingGate_InitPuzzle, which writes the config back
  F.check("reentry: coming back in puts every gate back where the config has it",
    sameGates(gates(), CONFIG), gateStr() .. " vs " .. table.concat(CONFIG, ","))
  F.check("reentry: the player walks in onto a walkable tile", walkableHere(), at())
  F.check("reentry: control returns on re-entry", hasControl(), at())
  F.shot("reentry_back")
end

cases.continuesave = function()
  reseed("continuesave")
  if not enterGym("continuesave") then return end
  F.check("continuesave: the gym loads all eight gates", gateCount() == NGATES and gateConfigLoaded(),
    "count=" .. gateCount())
  walkLine("continuesave")
  local turned = gates()
  local sx, sy = F.pos()
  F.check("continuesave: saved among the gates", driveSave() == "done", at())
  softReset(); F.idle(60)
  F.check("continuesave: continued to the field", F.boot(nil, true))
  settle(2000)
  local x, y = F.pos()
  F.check("continuesave: Continue comes back on the same tile",
    inGym() and x == sx and y == sy, string.format("%s, saved at (%d,%d)", at(), sx, sy))
  -- Continue runs the map's ON_RESUME and its ON_WARP_INTO_MAP_TABLE entry, not its ON_TRANSITION,
  -- so RotatingGate_InitPuzzle does not run and the rotations the save holds in VAR_TEMP_0 are
  -- the ones that come back. The sprites are rebuilt from the same bytes, so the gates the player
  -- sees are the gates they left.
  F.check("continuesave: Continue brings the gates back as they were saved",
    sameGates(gates(), turned),
    string.format("%s vs saved %s", gateStr(), gateStr(turned)))
  F.check("continuesave: every gate is in a real orientation", gatesValid(), gateStr())
  F.check("continuesave: Continue reloads the puzzle itself, gates and all",
    gateCount() == NGATES and gateConfigLoaded(), "count=" .. gateCount())
  F.check("continuesave: the player is on a walkable tile", walkableHere(), at())
  F.check("continuesave: control returns after Continue", hasControl(), at())
  -- and the gates still turn: walking back east over the arms the line came through
  local before = gates()
  local rotated = 0
  for _ = 1, 4 do
    walkStep("Right"); settle(1500)
    local moved = diffGates(before, gates())
    rotated = #moved
    if rotated > 0 then break end
  end
  F.check("continuesave: a push after Continue still turns a gate", rotated >= 1,
    gateStr(before) .. " -> " .. gateStr())
  F.check("continuesave: and turns only one of them", rotated <= 1,
    gateStr(before) .. " -> " .. gateStr())
  F.shot("continuesave_after")
end

-- A long push session, aimed at Winona. The gates are invisible to tile collision, so a plan
-- happily aims at an arm, and an arm that cannot rotate refuses the step; the walk remembers which
-- (tile, direction) pairs were refused, plans around them, and forgets them again whenever a push
-- turns a gate, because the gym has changed shape. Solving Winona's puzzle this way is not the
-- point and the walk is not expected to: the point is dozens of real pushes and refusals in a row
-- with the invariants held at every one of them.
cases.soak = function()
  reseed("soak")
  if not enterGym("winona") then return end
  local refused = {}
  local function planAvoiding(tx, ty)
    local sx, sy = F.pos()
    local goal = ty * 64 + tx
    local prev = { [sy * 64 + sx] = false }
    local q, head = { { sx, sy } }, 1
    while head <= #q do
      local c = q[head]; head = head + 1
      if c[1] == tx and c[2] == ty then
        local out, k = {}, c
        while prev[k[2] * 64 + k[1]] do
          local p = prev[k[2] * 64 + k[1]]
          out[#out + 1] = { p[3], p[4], p[5] }; k = { p[1], p[2] }
        end
        local rev = {}
        for i = #out, 1, -1 do rev[#rev + 1] = out[i] end
        return rev
      end
      for _, d in ipairs(DIRS) do
        local nx, ny = c[1] + d[1], c[2] + d[2]
        local key = ny * 64 + nx
        local edge = string.format("%d:%d:%s", c[1], c[2], d[3])
        local isDoor = (ny == DOOR[2] and (nx == DOOR[1] or nx == DOOR[1] + 1))
        if passable(nx, ny) and prev[key] == nil and not objectAt(nx, ny) and not refused[edge]
          and (key == goal or not isDoor) then
          prev[key] = { c[1], c[2], d[3], nx, ny }
          q[#q + 1] = { nx, ny }
        end
      end
    end
    return nil
  end

  local ok, pushes = false, 0
  for _ = 1, 60 do
    settle(2000)
    local x, y = F.pos()
    if x == WINONA_FACE[1] and y == WINONA_FACE[2] then ok = true; break end
    local plan = planAvoiding(WINONA_FACE[1], WINONA_FACE[2])
    if not plan then
      F.L(string.format("  winona: no route left from (%d,%d), clearing refusals", x, y))
      refused = {}
      plan = planAvoiding(WINONA_FACE[1], WINONA_FACE[2])
      if not plan then break end
    end
    for _, st in ipairs(plan) do
      local px, py = F.pos()
      local before = gates()
      local moved = walkStep(st[1])
      settle(1200)
      local changed = diffGates(before, gates())
      if #changed > 0 then
        pushes = pushes + 1
        refused = {}
      end
      if not F.check("soak: the gates stay in real orientations while pushing", gatesValid(),
          gateStr()) then return end
      if not moved then
        local qx, qy = F.pos()
        if not F.check("soak: a refused push leaves the player where it was",
            qx == px and qy == py, string.format("(%d,%d) -> %s", px, py, at())) then return end
        refused[string.format("%d:%d:%s", px, py, st[1])] = true
        break
      end
      local ax, ay = F.pos()
      if ax ~= st[2] or ay ~= st[3] then break end
      if not F.ow() or locked() then break end
    end
  end
  F.L(string.format("  soak: %d rotations, reached Winona=%s, ended %s", pushes, tostring(ok), at()))
  F.check("soak: the session actually pushed gates, many times", pushes >= 20,
    "rotations=" .. pushes)
  F.check("soak: every gate is still in a real orientation", gatesValid(), gateStr())
  F.check("soak: the player is on a walkable tile", walkableHere(), at())
  F.check("soak: control returns", hasControl(), at())
  F.check("soak: no crash screen through the session", not F.crashScreen(), at())
  F.shot("soak_end")
end

cases.mash = function()
  reseed("mash")
  if not enterGym("mash") then return end
  if not F.check("mash: walked to the arm of the row 22 gate", walkTo(12, 22, "mash_approach"), at()) then
    return
  end
  local before = gates()
  for _ = 1, 30 do joypad.set({ Left = true }); emu.frameadvance() end
  mash(420)
  if F.reportCrash("mash") then
    F.check("mash: no crash screen while a gate turns", false, at())
    return
  end
  local back = false
  for _ = 1, 20 do
    F.dismiss(10); settle(2000)
    if hasControl() then back = true; break end
    F.press("B", 2); F.idle(20)
  end
  F.check("mash: control returns after a mashed push", back, at())
  F.check("mash: the player is still in the gym", inGym(), at())
  F.check("mash: the player is on a walkable tile", walkableHere(), at())
  F.check("mash: every gate is still in a real orientation", gatesValid(), gateStr())
  F.L("  mash gates " .. gateStr(before) .. " -> " .. gateStr())
  F.check("mash: no crash screen through the mash", not F.crashScreen(), at())
  F.shot("mash_end")
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot", false); F.finish(); return end
  F.w16(F.sb2() + S.SaveBlock2.optionsU16, (F.r16(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | 3)
  for _, name in ipairs({ "rotate", "reentry", "continuesave", "soak", "mash" }) do
    if not ONLY or ONLY == name then cases[name]() end
  end
  F.finish()
end)

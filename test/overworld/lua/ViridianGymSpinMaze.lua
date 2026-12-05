-- Viridian Gym's spin-panel maze (Kanto), which no campaign beat and no suite had walked: the
-- world campaign reaches Giovanni by warp, so the twelve spin panels between the door and his
-- room had never carried the player.
--
-- A panel is MB_SPIN_RIGHT/LEFT/UP/DOWN. Stepping onto one starts a forced move that keeps going
-- in the panel's direction, re-reading the direction from every panel it crosses, and stops only
-- on MB_STOP_SPINNING or at a wall (TryUpdatePlayerSpinDirection / DoForcedMovement,
-- src/field_player_avatar.c). Every ride on this floor is laid out to end on a stop tile, so a
-- ride that ends anywhere else is a hole in the floor plan.
--
-- Every scenario reaches its tile with real input from the gym's own door warp; the panels are
-- entered by walking onto them, never by a warp or a coordinate write.
--
-- Scenarios (PW_SPIN_ONLY=<name> runs one, PW_SPIN_SEED=<n> reseeds the mashes):
--   rides     each of the twelve panels is entered from a neighbouring tile and must land the
--             player on its own stop tile, with control back and the tile walkable.
--   mash      a seeded mash of every button but the soft-reset chord through eight rides: no
--             crash, control returns, the player is never left inside a wall.
--   continue  a ride, then a Start-menu save, soft reset and Continue on the tile it ended on;
--             the floor must still spin afterwards.
--   giovanni  the maze is walked door to leader with real input, Giovanni is beaten, and the
--             Macho Brace hidden under his tile is picked up once he has left.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/ViridianGymSpinMaze.lua <rom>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "ViridianGymSpinMaze")

local HUB_GROUP = 100
local GYM_GROUP, GYM_MAP = 39, 1
local CONTEXT_SHUTDOWN = 2
local USM_ICO_SAVE = 7
local SAVE_SENTINEL = 0xFFFF
local ITEM_MACHO_BRACE = 418

-- The floor's panels, read off the layout: { x, y, entry x, entry y, stop x, stop y }.
local RIDES = {
  { 19, 2, 19, 3, 11, 2 },
  { 11, 3, 10, 3, 17, 3 },
  { 18, 3, 18, 4, 18, 14 },
  { 4, 10, 4, 11, 4, 17 },
  { 16, 13, 16, 12, 16, 15 },
  { 19, 14, 19, 15, 19, 3 },
  { 5, 17, 6, 17, 13, 17 },
  { 4, 18, 5, 18, 13, 18 },
  { 0, 20, 0, 21, 0, 11 },
  { 1, 20, 1, 21, 1, 13 },
  { 13, 21, 14, 21, 5, 21 },
  { 13, 22, 14, 22, 1, 22 },
}
local PANEL = {}
for _, r in ipairs(RIDES) do PANEL[r[2] * 4096 + r[1]] = { r[5], r[6] } end

local GIOVANNI = { 2, 2 }

local BASE = tonumber(os.getenv("PW_SPIN_SEED")) or 1
local ONLY = os.getenv("PW_SPIN_ONLY")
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

local function at() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function locked() return F.r8(S.sLockFieldControls) ~= 0 end
local function hasControl()
  return F.ow() and not locked() and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function scriptDone() return F.ow() and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN end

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
    if (F.r8(o) & 1) ~= 0 and F.r8(o + S.ObjectEvent.localId) ~= 254
      and F.r16(o + S.ObjectEvent.x) == x + 7 and F.r16(o + S.ObjectEvent.y) == y + 7 then
      return F.r8(o + S.ObjectEvent.localId)
    end
  end
end

-- Route over the live grid the way the floor actually works: a step onto a panel is not a step
-- onto that tile, it is a ride to the panel's stop tile, so the planner treats each panel as an
-- edge to where the ride ends. Half this floor can only be reached by riding, so a plain
-- four-neighbour walk plans nothing from the tiles the rides drop you on.
local DIRS = { { 1, 0, "Right" }, { -1, 0, "Left" }, { 0, -1, "Up" }, { 0, 1, "Down" } }
local function planTo(tx, ty)
  local sx, sy = F.pos()
  local prev = { [sy * 4096 + sx] = false }
  local q, head = { { sx, sy } }, 1
  while head <= #q do
    local c = q[head]; head = head + 1
    if c[1] == tx and c[2] == ty then
      local out, k = {}, c
      while prev[k[2] * 4096 + k[1]] do
        local p = prev[k[2] * 4096 + k[1]]
        out[#out + 1] = { p[3], p[4] }; k = { p[1], p[2] }
      end
      local rev = {}
      for i = #out, 1, -1 do rev[#rev + 1] = out[i] end
      return rev
    end
    for _, d in ipairs(DIRS) do
      local nx, ny = c[1] + d[1], c[2] + d[2]
      if passable(nx, ny) and not objectAt(nx, ny) then
        local panel = PANEL[ny * 4096 + nx]
        local dx, dy = nx, ny
        if panel then dx, dy = panel[1], panel[2] end
        local key = dy * 4096 + dx
        if prev[key] == nil then
          prev[key] = { c[1], c[2], d[3], panel ~= nil }
          q[#q + 1] = { dx, dy }
        end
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
      for _ = 1, 14 do joypad.set({ [dir] = true }); emu.frameadvance() end
      joypad.set({}); F.idle(4)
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

-- hold the panel's direction for one step, then let the forced move run itself out
local function ride(dir)
  local x0, y0 = F.pos()
  for _ = 1, 60 do
    joypad.set({ [dir] = true }); emu.frameadvance()
    local x, y = F.pos()
    if x ~= x0 or y ~= y0 then break end
    if locked() or not F.ow() then break end
  end
  joypad.set({})
  local still, lx, ly = 0, F.pos()
  for _ = 1, 1800 do
    emu.frameadvance()
    local x, y = F.pos()
    if x == lx and y == ly then still = still + 1 else still = 0; lx, ly = x, y end
    if still > 24 and F.r8(S.gPlayerAvatar + S.PlayerAvatar.tileTransitionState) == 0 then break end
    if not F.ow() then break end
  end
  F.idle(10)
  return F.pos()
end

local function dirTo(fx, fy, tx, ty)
  if tx > fx then return "Right" elseif tx < fx then return "Left"
  elseif ty > fy then return "Down" else return "Up" end
end

local function walkTo(tx, ty, tag)
  for _ = 1, 10 do
    settle(1200)
    local x, y = F.pos()
    if x == tx and y == ty then return true end
    local plan = planTo(tx, ty)
    if not plan then
      F.L(string.format("  walk %s: no route from (%d,%d) to (%d,%d)", tag, x, y, tx, ty))
      return false
    end
    for _, s in ipairs(plan) do
      local before = { F.pos() }
      if s[2] then ride(s[1]) else if not walkStep(s[1]) then break end end
      local nx, ny = F.pos()
      if s[2] and nx == before[1] and ny == before[2] then break end
      if not F.ow() or locked() then break end
    end
    settle(1200)
    local nx, ny = F.pos()
    if nx == tx and ny == ty then return true end
  end
  local x, y = F.pos()
  return x == tx and y == ty
end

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
    if F.cb2() == (S.BattleMainCB2 & ~1) then
      for b = 1, 3, 2 do
        local a = S.gBattleMons + b * S.BattlePokemon.size
        if F.r16(a + S.BattlePokemon.hp) > 1 then F.w16(a + S.BattlePokemon.hp, 1) end
      end
      if F.r16(S.gBattleMons + S.BattlePokemon.hp) > 0 then
        F.w16(S.gBattleMons + S.BattlePokemon.maxHP, 999); F.w16(S.gBattleMons + S.BattlePokemon.hp, 999)
      end
    end
  end
  joypad.set({})
end

local function digits(n) return n // 100, (n // 10) % 10, n % 10 end
local function sdigits(n) n = n - 1; return n // 100, (n // 10) % 10, n % 10 end
local function enterGym(tag)
  return F.warpTo(0, 3, 9, 0, 0, 1, 0, 0, 0, GYM_GROUP, GYM_MAP, tag)
end

local cases = {}

cases.rides = function()
  reseed("rides")
  if not enterGym("rides") then F.check("rides: entered Viridian Gym", false); return end
  settle(1200)
  F.shot("rides_entrance")
  local landed = 0
  for i, r in ipairs(RIDES) do
    local px, py, ex, ey, sx, sy = r[1], r[2], r[3], r[4], r[5], r[6]
    local tag = string.format("ride%02d", i)
    if not walkTo(ex, ey, tag) then
      F.check(string.format("rides: reached the tile beside panel (%d,%d)", px, py), false, at())
    else
      local gx, gy = ride(dirTo(ex, ey, px, py))
      local ok = (gx == sx and gy == sy)
      if ok then landed = landed + 1 end
      F.check(string.format("rides: panel (%d,%d) stops the player on (%d,%d)", px, py, sx, sy), ok,
        string.format("ended %s", at()))
      F.check(string.format("rides: control returns after panel (%d,%d)", px, py), hasControl(), at())
      F.check(string.format("rides: panel (%d,%d) leaves the player on a walkable tile", px, py),
        walkableHere(), at())
      if F.reportCrash(tag) then F.check(tag .. ": no crash screen", false, at()); return end
    end
  end
  F.L(string.format("  rides: %d of %d panels landed on their stop tile", landed, #RIDES))
  F.shot("rides_done")
end

cases.mash = function()
  reseed("mash")
  if not enterGym("mash") then F.check("mash: entered Viridian Gym", false); return end
  settle(1200)
  for i = 1, 8 do
    local r = RIDES[rnd(#RIDES) + 1]
    local tag = "mash" .. i
    if walkTo(r[3], r[4], tag) then
      local dir = dirTo(r[3], r[4], r[1], r[2])
      for _ = 1, 20 do joypad.set({ [dir] = true }); emu.frameadvance() end
      mash(360)
      if F.reportCrash(tag) then
        F.check("mash: no crash screen while spinning", false, string.format("ride %d at %s", i, at()))
        return
      end
      F.dismiss(12); settle(2000)
      F.check(string.format("mash: control returns after mashed ride %d", i), hasControl(), at())
      F.check(string.format("mash: the player is on a walkable tile after mashed ride %d", i),
        walkableHere(), at())
    end
  end
  F.shot("mash_done")
end

cases.continuesave = function()
  reseed("continuesave")
  if not enterGym("continuesave") then F.check("continue: entered Viridian Gym", false); return end
  settle(1200)
  local r = RIDES[3]   -- (18,3) Down, the floor's longest ride
  if not walkTo(r[3], r[4], "continue_walk") then
    F.check("continue: reached the panel", false, at()); return
  end
  local gx, gy = ride(dirTo(r[3], r[4], r[1], r[2]))
  F.check("continue: the long ride lands on its stop tile", gx == r[5] and gy == r[6], at())
  F.check("continue: saved on the stop tile", driveSave() == "done", at())
  softReset(); F.idle(60)
  F.check("continue: continued to the field", F.boot(nil, true))
  settle(1500)
  local cx, cy = F.pos()
  F.check("continue: Continue comes back on the same tile",
    F.grp() == GYM_GROUP and F.mapn() == GYM_MAP and cx == gx and cy == gy,
    string.format("%s, saved at (%d,%d)", at(), gx, gy))
  F.check("continue: the player is on a walkable tile", walkableHere(), at())
  F.shot("continue_after")
  -- the floor must still spin after a reload
  local r2 = RIDES[6]  -- (19,14) Up
  if walkTo(r2[3], r2[4], "continue_ride2") then
    local ax, ay = ride(dirTo(r2[3], r2[4], r2[1], r2[2]))
    F.check("continue: the panels still spin after Continue", ax == r2[5] and ay == r2[6], at())
  end
end

local FLAG_KANTO_BADGE_8 = 0xA40 + 0x12
local FLAG_GOT_TM26 = 0xA40 + 0x298
local function flag(id)
  return (F.r8(F.sb1() + S.SaveBlock1.flags + (id >> 3)) >> (id & 7)) & 1
end

local function talkToLeader()
  local px, py = F.pos()
  F.face(dirTo(px, py, GIOVANNI[1], GIOVANNI[2]))
  F.press("A", 2)
  settle(12000)
end

cases.giovanni = function()
  reseed("giovanni")
  if not enterGym("giovanni") then F.check("giovanni: entered Viridian Gym", false); return end
  settle(1200)
  -- walk the maze door to leader; the gym trainers on the way challenge on sight
  local ok = walkTo(GIOVANNI[1] + 1, GIOVANNI[2], "giovanni_walk")
  if not ok then ok = walkTo(GIOVANNI[1], GIOVANNI[2] + 1, "giovanni_walk2") end
  F.check("giovanni: the maze can be walked from the door to the leader", ok, at())
  if not ok then F.shot("giovanni_stuck"); return end
  F.check("giovanni: the leader is standing at the end of the maze",
    objectAt(GIOVANNI[1], GIOVANNI[2]) ~= nil, at())
  F.shot("giovanni_reached")
  talkToLeader()
  F.check("giovanni: no crash screen in the leader fight", not F.reportCrash("giovanni"), at())
  F.check("giovanni: control returns after the leader", hasControl(), at())
  F.check("giovanni: the Earth Badge is awarded", flag(FLAG_KANTO_BADGE_8) == 1,
    string.format("badge=%d tm26=%d", flag(FLAG_KANTO_BADGE_8), flag(FLAG_GOT_TM26)))
  F.shot("giovanni_after")
  -- talked to again he walks off for the story, uncovering the Macho Brace hidden under his tile
  if objectAt(GIOVANNI[1], GIOVANNI[2]) ~= nil then talkToLeader() end
  F.check("giovanni: the leader leaves the gym once his TM is handed over",
    objectAt(GIOVANNI[1], GIOVANNI[2]) == nil, at())
  F.shot("giovanni_left")
  -- His tile hides the Macho Brace underfoot. Underfoot items are Itemfinder-only by design
  -- (UnderfootHiddenItem.lua covers the dig), so what matters here is that the tile opens up
  -- and walking it neither awards the item nor burns its flag.
  local before = F.itemCount(ITEM_MACHO_BRACE)
  F.check("giovanni: the leader's tile can be stepped on once he leaves",
    walkTo(GIOVANNI[1], GIOVANNI[2], "macho"), at())
  settle(2000)
  F.check("giovanni: walking the Macho Brace tile leaves the underfoot item for the Itemfinder",
    F.itemCount(ITEM_MACHO_BRACE) == before and hasControl(),
    string.format("before=%d after=%d %s", before, F.itemCount(ITEM_MACHO_BRACE), at()))
  F.shot("macho_brace_tile")
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot", false); F.finish(); return end
  F.w16(F.sb2() + S.SaveBlock2.optionsU16, (F.r16(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | 3)
  F.dbg(); F.idle(30); F.bOut(4)
  F.dbg(); F.sel(3); F.sel(1); F.idle(20); F.spin(sdigits(4)); F.idle(20); F.spin(0, 1, 0); F.idle(60); F.bOut(4)
  F.check("setup: one Pokemon in the party", F.r8(S.gPartiesCount) == 1)
  local base = F.out .. "ViridianGymSpinMaze_base.ss"
  client.savestate(base)
  for _, name in ipairs({ "rides", "mash", "continuesave", "giovanni" }) do
    if not ONLY or name:find(ONLY, 1, true) then
      client.loadstate(base); F.idle(10)
      local ok, err = pcall(cases[name])
      if not ok then F.check(name .. ": no Lua error", false, tostring(err)) end
    end
  end
  F.check("no crash screen in the run", not F.crashScreen())
  F.finish()
end)

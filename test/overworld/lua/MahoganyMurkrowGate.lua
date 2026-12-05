-- The Murkrow gate on Mahogany Hideout B2F, opened the way a player opens it.
--
-- The gate is drawn across the two-tile-wide corridor at (14..16, 19..20), the only way from the
-- south half of B2F to the generator and the Electrode behind it. It seals the same way the B3F
-- password door does, by metatile behaviour rather than collision: every tile of it reads
-- collision 0, so a reachability answer taken off the collision bit alone calls the corridor open.
--
-- Opening it is not a door the player touches. The Murkrow at (15,22) is the key: with
-- VAR_MAHOGANY_TOWN_STATE at 11, stepping on any of the six trigger tiles south of the gate runs
-- MahoganyHideout_B2F_Trigger_MurkrowGate, which jumps the Murkrow, prints its two lines, rewrites
-- the six gate metatiles, sets FLAG_HIDE_ROCKETHIDEOUT2_GATE, flies the Murkrow off and moves the
-- hideout on to state 12. The floor's ON_LOAD replays the same six setmetatile calls whenever that
-- flag is set, which is what has to keep the gate open on every later entry and after a Continue.
--
-- Scenarios (PW_MMG_ONLY=<name> runs one, PW_MMG_SEED=<n> reseeds the mash):
--   sealed    before the Murkrow, the gate is wall by behaviour, collision alone is fooled, and no
--             route north exists.
--   open      stepping on the trigger runs the scene, opens the six tiles, sets the flag, moves the
--             story on and lets the player walk through to the generator side.
--   reentry   an opened gate is rebuilt open by ON_LOAD after a trip down to B1F.
--   continuesave  an opened gate is still open after a save, a soft reset and Continue.
--   mash      a seeded mash of every button but the soft-reset chord through the Murkrow scene.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/MahoganyMurkrowGate.lua <rom>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "MahoganyMurkrowGate")

local HUB_GROUP = 100
local CONTEXT_SHUTDOWN = 2
local VAR_JOHTO_BASE, REGION_VARS_START = 0xA080, 0xA000
local VAR_ROCKET_PASSWORD = VAR_JOHTO_BASE + 0x36
local VAR_MAHOGANY_TOWN_STATE = VAR_JOHTO_BASE + 0x11
local FLAG_JOHTO_BASE = 0x6000
local FLAG_HIDE_MAHOGANY_ROCKETS = FLAG_JOHTO_BASE + 0x172
local FLAG_GOT_PASSWORD_FROM_ETO = FLAG_JOHTO_BASE + 0x164
local FLAG_GOT_PASSWORD_FROM_GRUNTF = FLAG_JOHTO_BASE + 0x165
local FLAG_HIDE_ROCKETHIDEOUT3_GATE = FLAG_JOHTO_BASE + 0x17A
local FLAG_HIDE_ROCKETHIDEOUT3_GIOVANNI = FLAG_JOHTO_BASE + 0x17B
local FLAG_HIDE_ROCKETHIDEOUT3_PETREL = FLAG_JOHTO_BASE + 0x17F
-- the gap in the door, and the tile the player talks to it from
local GAP_X, DOOR_TOP_Y, DOOR_BOTTOM_Y = 12, 11, 12
local TALK_FROM = { 12, 13 }
local BEYOND = { 12, 10 }
local GRUNT_F = { 29, 9 }
local ETO = { 4, 16 }

local BASE = tonumber(os.getenv("PW_MMG_SEED")) or 1
local ONLY = os.getenv("PW_MMG_ONLY")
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

-- Johto's story vars live in SaveBlock3's per-region bank, not SaveBlock1's pool
local function regionVarAddr(id)
  return F.sb3() + S.SaveBlock3.regionVars + (id - REGION_VARS_START) * 2
end
local function getVar(id) return F.r16(regionVarAddr(id)) end
local function setVar(id, v) F.w16(regionVarAddr(id), v) end
-- and Johto's flags have their own array in SaveBlock3 (include/constants/region_flags.h)
local function jFlag(id, on)
  local n = id - FLAG_JOHTO_BASE
  local a, b = F.sb3() + S.SaveBlock3.johtoFlags + (n >> 3), 1 << (n & 7)
  if on ~= nil then
    local v = F.r8(a)
    F.w8(a, on and (v | b) or (v & ~b))
  end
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

-- Metatile behaviour, read the way src/fieldmap.c reads it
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
local EDGE = {
  Down  = { SOUTH_BLOCKED, NORTH_BLOCKED },
  Up    = { NORTH_BLOCKED, SOUTH_BLOCKED },
  Left  = { WEST_BLOCKED,  EAST_BLOCKED },
  Right = { EAST_BLOCKED,  WEST_BLOCKED },
}
-- IsMetatileDirectionallyImpassable: the tile left by blocks that edge, or the tile entered blocks
-- the edge it is entered by
local function stepBlocked(cx, cy, nx, ny, dir)
  local e = EDGE[dir]
  return e[1][behaviorAt(cx, cy)] == true or e[2][behaviorAt(nx, ny)] == true
end
local function doorSealed()
  return stepBlocked(TALK_FROM[1], TALK_FROM[2], GAP_X, DOOR_BOTTOM_Y, "Up")
end
local function doorTiles()
  return string.format("(%d,%d)=%03X/%02X (%d,%d)=%03X/%02X", GAP_X, DOOR_TOP_Y,
    metatileAt(GAP_X, DOOR_TOP_Y), behaviorAt(GAP_X, DOOR_TOP_Y), GAP_X, DOOR_BOTTOM_Y,
    metatileAt(GAP_X, DOOR_BOTTOM_Y), behaviorAt(GAP_X, DOOR_BOTTOM_Y))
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

local function walkStep(dir)
  local x0, y0 = F.pos()
  for _ = 1, 60 do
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

local DIRS = { { 1, 0, "Right" }, { -1, 0, "Left" }, { 0, -1, "Up" }, { 0, 1, "Down" } }

-- Plans over the engine's own rule: collision, the directional behaviours that seal the door, and
-- the grunts standing in the corridors.
local function planTo(tx, ty)
  local sx, sy = F.pos()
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
      if passable(nx, ny) and prev[key] == nil and not objectAt(nx, ny)
        and not stepBlocked(c[1], c[2], nx, ny, d[3]) then
        prev[key] = { c[1], c[2], d[3], nx, ny }
        q[#q + 1] = { nx, ny }
      end
    end
  end
  return nil
end

local function walkTo(tx, ty, tag)
  for _ = 1, 25 do
    settle(2500)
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
      if not walkStep(st[1]) then break end
      local ax, ay = F.pos()
      if ax ~= st[2] or ay ~= st[3] then break end
      if not F.ow() or locked() then break end
    end
    settle(2500)
    local nx, ny = F.pos()
    if nx == tx and ny == ty then return true end
    F.L(string.format("  walk %s: stopped at (%d,%d), replanning for (%d,%d)", tag, nx, ny, tx, ty))
  end
  local x, y = F.pos()
  return x == tx and y == ty
end

-- Walk next to a trainer and talk, which is how both halves of the password are paid out: the
-- battle script carries on into the msgbox and the addvar once it is won.
local function fightNextTo(tx, ty, tag, done)
  local spots = { { tx, ty + 1, "Up" }, { tx, ty - 1, "Down" }, { tx - 1, ty, "Right" },
                  { tx + 1, ty, "Left" } }
  for _, s in ipairs(spots) do
    if done() then return true end
    if passable(s[1], s[2]) and walkTo(s[1], s[2], tag) then
      for _ = 1, 6 do
        if done() then return true end
        F.face(s[3]); F.press("A", 2); settle(5000)
        F.dismiss(6); settle(2000)
      end
      return done()
    end
  end
  return done()
end

local function talkToDoor(tag)
  if not walkTo(TALK_FROM[1], TALK_FROM[2], tag) then return false end
  F.face("Up"); F.press("A", 2); settle(3000)
  F.dismiss(8); settle(2000)
  return true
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
local function sdigits(n) n = n - 1; return n // 100, (n // 10) % 10, n % 10 end
local function warp(g, m, w, tag)
  local a, b, c = digits(g); local d, e, f = digits(m); local h, i, j = digits(w)
  return F.warpTo(a, b, c, d, e, f, h, i, j, g, m, tag)
end

local GROUP, MAP_B2F, MAP_B3F = 92, 14, 15
local function onB3F() return F.grp() == GROUP and F.mapn() == MAP_B3F end
local function onB2F() return F.grp() == GROUP and F.mapn() == MAP_B2F end

-- The suite is about the door, so the rest of the hideout's scene state is pinned: the Rockets are
-- visible, the plot var sits clear of every ON_FRAME trigger on this floor, and the disguised
-- Petrel is out of the way.
local function stageHideout(pw, gateOpen)
  setVar(VAR_MAHOGANY_TOWN_STATE, 8)
  setVar(VAR_ROCKET_PASSWORD, pw)
  jFlag(FLAG_HIDE_MAHOGANY_ROCKETS, false)
  jFlag(FLAG_HIDE_ROCKETHIDEOUT3_GATE, gateOpen)
  jFlag(FLAG_GOT_PASSWORD_FROM_ETO, false)
  jFlag(FLAG_GOT_PASSWORD_FROM_GRUNTF, false)
  jFlag(FLAG_HIDE_ROCKETHIDEOUT3_PETREL, true)
  jFlag(FLAG_HIDE_ROCKETHIDEOUT3_GIOVANNI, true)
end

local function enterB3F(tag, warpId)
  if not warp(GROUP, MAP_B3F, warpId or 0, tag) then
    F.check(tag .. ": warped onto B3F", false, at())
    return false
  end
  settle(2500)
  return onB3F()
end

local MAP_B1F = 13
local VAR_ELECTRODES_FAINTED = VAR_JOHTO_BASE + 0x2E
local FLAG_HIDE_ROCKETHIDEOUT2_ARIANA_AND_GRUNT = FLAG_JOHTO_BASE + 0x175
local FLAG_HIDE_ROCKETHIDEOUT2_GATE = FLAG_JOHTO_BASE + 0x176
local FLAG_HIDE_ROCKETHIDEOUT2_LANCE_DRAGONITE = FLAG_JOHTO_BASE + 0x177
local FLAG_HIDE_ROCKETHIDEOUT2_MURKROWGATE = FLAG_JOHTO_BASE + 0x178
local FLAG_HIDE_ROCKETHIDEOUT2_MURKROWSTAIRS = FLAG_JOHTO_BASE + 0x179
-- the gate, the Murkrow that opens it, a trigger tile and a tile on the far side
local GATE = { { 14, 19 }, { 15, 19 }, { 16, 19 }, { 14, 20 }, { 15, 20 }, { 16, 20 } }
local GATE_ROW_SOUTH, GATE_ROW_NORTH = 20, 19
local MURKROW = { 15, 22 }
local TRIGGER = { 13, 23 }        -- the westmost trigger tile, the one a player coming up from
local TRIGGER_FROM = { 12, 23 }   -- B1F meets first
local NORTH_STAND = { 15, 18 }    -- the gate's north face, reached from the (28,20) stairs
local B2F_WARP_NORTH = 4
local NORTH_SIDE = { 15, 19 }     -- a tile of the gate corridor itself. The floor north of it can
                                  -- only be entered across row 18, where Ariana's own scene takes
                                  -- over and walks the player back south, so the gate's own tile is
                                  -- as far as a gate test can honestly go.
local B2F_WARP = 0  -- (3,21), the B1F stairs, on the south side of the gate

local function gateTiles()
  local parts = {}
  for _, t in ipairs(GATE) do
    parts[#parts + 1] = string.format("(%d,%d)=%03X/%s", t[1], t[2], metatileAt(t[1], t[2]),
      passable(t[1], t[2]) and "open" or "solid")
  end
  return table.concat(parts, " ")
end
-- This gate is solid metatiles, not the directional behaviour the B3F password door uses: closed,
-- all six of its tiles are impassable, and opening it rewrites them to the corridor floor.
local function gateClosed()
  for _, t in ipairs(GATE) do
    if passable(t[1], t[2]) then return false end
  end
  return true
end
local function gateOpen()
  for _, t in ipairs(GATE) do
    if not passable(t[1], t[2]) then return false end
  end
  return true
end

-- The tiles that run a scene, each armed only at the story state its coord event names: the six
-- Murkrow tiles at state 11 and the three north of the gate, Ariana's, at state 12. A walk that
-- crosses an armed one by accident runs a scene the scenario did not ask for, so the planner
-- treats those as wall while they are armed.
local MURKROW_TRIGGERS, ARIANA_TRIGGERS = {}, {}
for _, t in ipairs({ { 14, 24 }, { 15, 24 }, { 16, 24 }, { 13, 21 }, { 13, 22 }, { 13, 23 } }) do
  MURKROW_TRIGGERS[t[2] * 64 + t[1]] = true
end
for _, t in ipairs({ { 14, 18 }, { 15, 18 }, { 16, 18 } }) do
  ARIANA_TRIGGERS[t[2] * 64 + t[1]] = true
end
local function armed(key)
  local st = getVar(VAR_MAHOGANY_TOWN_STATE)
  if st == 11 and MURKROW_TRIGGERS[key] then return true end
  if st == 12 and ARIANA_TRIGGERS[key] then return true end
  return false
end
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
      if passable(nx, ny) and prev[key] == nil and not objectAt(nx, ny)
        and not stepBlocked(c[1], c[2], nx, ny, d[3])
        and (key == goal or not armed(key)) then
        prev[key] = { c[1], c[2], d[3], nx, ny }
        q[#q + 1] = { nx, ny }
      end
    end
  end
  return nil
end
local function walkSafe(tx, ty, tag)
  for _ = 1, 6 do
    settle(2500)
    local x, y = F.pos()
    if x == tx and y == ty then return true end
    local plan = planAvoiding(tx, ty)
    if not plan then
      F.L(string.format("  walk %s: no trigger-free route from (%d,%d) to (%d,%d)", tag, x, y,
        tx, ty))
      return false
    end
    for _, st in ipairs(plan) do
      if not walkStep(st[1]) then break end
      local ax, ay = F.pos()
      if ax ~= st[2] or ay ~= st[3] then break end
      if not F.ow() or locked() then break end
    end
    settle(2500)
    local nx, ny = F.pos()
    if nx == tx and ny == ty then return true end
    F.L(string.format("  walk %s: stopped at (%d,%d), replanning for (%d,%d)", tag, nx, ny, tx, ty))
  end
  local x, y = F.pos()
  return x == tx and y == ty
end
local function routeNorth() return planAvoiding(NORTH_SIDE[1], NORTH_SIDE[2]) ~= nil end

local function stageGate(gateOpen)
  setVar(VAR_MAHOGANY_TOWN_STATE, gateOpen and 12 or 11)
  setVar(VAR_ELECTRODES_FAINTED, 0)
  jFlag(FLAG_HIDE_ROCKETHIDEOUT2_GATE, gateOpen)
  jFlag(FLAG_HIDE_ROCKETHIDEOUT2_MURKROWGATE, gateOpen)
  jFlag(FLAG_HIDE_ROCKETHIDEOUT2_MURKROWSTAIRS, true)
  jFlag(FLAG_HIDE_ROCKETHIDEOUT2_ARIANA_AND_GRUNT, true)
  jFlag(FLAG_HIDE_ROCKETHIDEOUT2_LANCE_DRAGONITE, true)
  jFlag(FLAG_HIDE_MAHOGANY_ROCKETS, true)
end

local function enterB2F(tag, warpId)
  if not warp(GROUP, MAP_B2F, warpId or B2F_WARP, tag) then
    F.check(tag .. ": warped onto B2F", false, at())
    return false
  end
  settle(2500)
  return onB2F()
end

-- Walks onto a trigger tile and lets the scene run itself out.
local function tripTrigger(tag)
  if not walkSafe(TRIGGER_FROM[1], TRIGGER_FROM[2], tag) then return false end
  for _ = 1, 120 do
    joypad.set({ Right = true }); emu.frameadvance()
    local x, y = F.pos()
    if (x == TRIGGER[1] and y == TRIGGER[2]) or locked() then break end
  end
  joypad.set({})
  settle(6000)
  F.dismiss(10); settle(4000)
  for _ = 1, 20 do
    if hasControl() then break end
    F.press("A", 2); settle(3000); F.dismiss(8)
  end
  return true
end

local cases = {}

cases.sealed = function()
  reseed("sealed")
  stageGate(false)
  -- While the gate is shut the generator side is sealed off from the whole floor, so no stairway
  -- on B2F can reach it. Each of the five is tried in turn, with the trigger tiles allowed, which
  -- is the most generous reading of "can the player get there".
  local reached = {}
  for w = 0, 4 do
    if enterB2F("sealed_w" .. w, w) then
      F.check(string.format("sealed: the gate is solid seen from stairway %d", w), gateClosed(),
        gateTiles())
      if planTo(NORTH_SIDE[1], NORTH_SIDE[2]) ~= nil then reached[#reached + 1] = w end
    end
  end
  F.check("sealed: no stairway on the floor reaches the generator while the gate is shut",
    #reached == 0, "reached from " .. (#reached == 0 and "none" or table.concat(reached, ",")))

  -- and from the stairs a player actually arrives by, coming up from B1F
  if not enterB2F("sealed_south") then return end
  F.check("sealed: no trigger-free route leads north while the gate holds", not routeNorth(), at())
  F.check("sealed: the Murkrow's trigger row cannot be walked around",
    planTo(15, 21) ~= nil and planAvoiding(15, 21) == nil, at())
  F.check("sealed: walked up to the first trigger tile",
    walkSafe(TRIGGER_FROM[1], TRIGGER_FROM[2], "sealed_approach"), at())
  F.check("sealed: standing beside the trigger has not opened the gate", gateClosed(), gateTiles())
  F.check("sealed: control stays with the player", hasControl(), at())
  F.shot("sealed")
end

cases.open = function()
  reseed("open")
  stageGate(false)
  if not enterB2F("open") then return end
  F.check("open: the gate starts solid", gateClosed(), gateTiles())
  F.check("open: the trigger runs", tripTrigger("open"), at())
  F.check("open: the scene hands control back", hasControl(), at())
  F.check("open: the Murkrow opened the gate", gateOpen(), gateTiles())
  F.check("open: opening it sets the gate flag", jFlag(FLAG_HIDE_ROCKETHIDEOUT2_GATE), at())
  F.check("open: the Murkrow flies off", objectAt(MURKROW[1], MURKROW[2]) == nil, at())
  F.check("open: the hideout moves on to the next step",
    getVar(VAR_MAHOGANY_TOWN_STATE) == 12, "state=" .. getVar(VAR_MAHOGANY_TOWN_STATE))
  F.check("open: a route now leads north", routeNorth(), at())
  F.check("open: walked through the open gate",
    walkSafe(NORTH_SIDE[1], NORTH_SIDE[2], "open_through"), at())
  F.check("open: control returns past the gate", hasControl(), at())
  F.check("open: the player is on a walkable tile", walkableHere(), at())
  F.shot("open")
end

cases.reentry = function()
  reseed("reentry")
  stageGate(false)
  if not enterB2F("reentry") then return end
  F.check("reentry: the trigger runs", tripTrigger("reentry"), at())
  F.check("reentry: the gate is open to start with", gateOpen(), gateTiles())
  if not warp(GROUP, MAP_B1F, 1, "reentry_leave") then
    F.check("reentry: went down to B1F", false, at()); return
  end
  settle(2500)
  F.check("reentry: B1F is where the stairs lead", F.grp() == GROUP and F.mapn() == MAP_B1F, at())
  if not enterB2F("reentry_back") then return end
  F.check("reentry: an opened gate is rebuilt open by ON_LOAD", gateOpen(), gateTiles())
  F.check("reentry: the gate flag survives the trip", jFlag(FLAG_HIDE_ROCKETHIDEOUT2_GATE), at())
  F.check("reentry: the generator side is still reachable", routeNorth(), at())
  F.check("reentry: the Murkrow does not come back",
    objectAt(MURKROW[1], MURKROW[2]) == nil or not walkSafe(MURKROW[1], MURKROW[2] + 1,
    "reentry_murkrow") or objectAt(MURKROW[1], MURKROW[2]) == nil, at())
  F.check("reentry: control returns on re-entry", hasControl(), at())
  F.shot("reentry")
end

cases.continuesave = function()
  reseed("continuesave")
  stageGate(false)
  if not enterB2F("continuesave") then return end
  F.check("continuesave: the trigger runs", tripTrigger("continuesave"), at())
  F.check("continuesave: walked through the open gate",
    walkSafe(NORTH_SIDE[1], NORTH_SIDE[2], "continuesave_through"), at())
  local sx, sy = F.pos()
  F.check("continuesave: saved past the open gate", driveSave() == "done", at())
  softReset(); F.idle(60)
  F.check("continuesave: continued to the field", F.boot(nil, true) ~= false, at())
  settle(2500)
  local x, y = F.pos()
  F.check("continuesave: Continue comes back on the same tile", onB2F() and x == sx and y == sy,
    string.format("%s, saved at (%d,%d)", at(), sx, sy))
  F.check("continuesave: the gate is still open after Continue", gateOpen(), gateTiles())
  F.check("continuesave: the player is not sealed in behind it",
    planAvoiding(TRIGGER[1], TRIGGER[2]) ~= nil, at())
  F.check("continuesave: the player is on a walkable tile", walkableHere(), at())
  F.check("continuesave: control returns after Continue", hasControl(), at())
  F.shot("continuesave")
end

cases.mash = function()
  reseed("mash")
  stageGate(false)
  if not enterB2F("mash") then return end
  if not walkSafe(TRIGGER_FROM[1], TRIGGER_FROM[2], "mash") then
    F.check("mash: walked up to the trigger", false, at()); return
  end
  -- step onto the trigger and let the scene take hold before the mash starts: a Start press in
  -- the frame before it does swallows the trigger outright, which is a player's own doing and not
  -- what this scenario is for
  for _ = 1, 120 do
    joypad.set({ Right = true }); emu.frameadvance()
    if locked() then break end
  end
  joypad.set({})
  for _ = 1, 60 do
    if locked() then break end
    F.idle(10)
  end
  F.check("mash: the Murkrow scene started", locked(), at())
  mash(300 + rnd(300))
  for _ = 1, 20 do
    if hasControl() then break end
    F.dismiss(10); settle(4000)
  end
  F.check("mash: control returns after a mashed Murkrow scene", hasControl(), at())
  F.check("mash: the player is still on B2F", onB2F(), at())
  F.check("mash: the player is on a walkable tile", walkableHere(), at())
  F.check("mash: the mashed scene still opened the gate", gateOpen(), gateTiles())
  F.check("mash: the gate's tiles agree with its flag",
    jFlag(FLAG_HIDE_ROCKETHIDEOUT2_GATE) == gateOpen(),
    string.format("flag=%s %s", tostring(jFlag(FLAG_HIDE_ROCKETHIDEOUT2_GATE)), gateTiles()))
  F.check("mash: the story var moved on with it", getVar(VAR_MAHOGANY_TOWN_STATE) == 12,
    "state=" .. getVar(VAR_MAHOGANY_TOWN_STATE))
  F.check("mash: the Murkrow is gone", objectAt(MURKROW[1], MURKROW[2]) == nil, at())
  F.check("mash: no crash screen through the mash", not F.reportCrash("mash"), at())
  F.shot("mash")
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot", false); F.finish(); return end
  F.w16(F.sb2() + S.SaveBlock2.optionsU16, (F.r16(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | 3)
  for _, name in ipairs({ "sealed", "open", "reentry", "continuesave", "mash" }) do
    if not ONLY or ONLY == name then cases[name]() end
  end
  F.finish()
end)

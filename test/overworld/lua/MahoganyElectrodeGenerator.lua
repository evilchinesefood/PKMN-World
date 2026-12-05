-- The Rocket hideout's generator Electrode, fought the way a player fights them.
--
-- Mahogany Hideout B2F guards the Lake of Rage generator with three Electrode at (11,9), (11,12)
-- and (11,15), each running MahoganyHideout_B2F_EventScript_Electrode: a cry, then a real wild
-- battle against a level 30 Electrode, and on any outcome that is not RAN or TELEPORTED a
-- `removeobject VAR_LAST_TALKED` and `addvar VAR_ELECTRODES_FAINTED, 1`. Three more Electrode sit
-- on the machine itself at x=20 and share the same three hide flags, crossed, so beating a guard
-- takes one off the machine too. At three the floor's own trigger at (14,16..18) runs the Lance
-- scene, which deactivates the generator, pins the counter at 4 and hands over HM Whirlpool.
--
-- The counter and the objects have to stay in step, because the trigger tests the counter for
-- exactly 3 (`goto_if_eq VAR_ELECTRODES_FAINTED, 3`) while the floor's ON_LOAD tests it for 4 or
-- more. If a beaten Electrode could come back while the counter kept its count, a player who left
-- the floor and fought one again would push the counter past 3 and the scene, and with it the HM,
-- would be out of reach for good. It cannot: `removeobject` goes through
-- RemoveObjectEventByLocalIdAndMap, which sets the object's own hide flag before despawning it
-- (src/event_object_movement.c), and those flags are only ever cleared once, by Mahogany Town's
-- own scene. This suite plays that out rather than reading it: it leaves the floor between
-- battles, saves and Continues between them, and checks after each trip that the Electrode that
-- were beaten are still gone and the counter still matches how many were beaten.
--
-- Scenarios (PW_MEG_ONLY=<name> runs one, PW_MEG_SEED=<n> reseeds the mash):
--   guards    the three guards and the three machine Electrode are where the map file puts them,
--             the counter starts at 0 and the generator is still solid.
--   fight     beat all three, leaving the floor after the first and saving and Continuing after
--             the second: each one counts once, stays gone, and the counter never runs past 3.
--   trigger   with the counter at 3 the generator trigger fires, the wall opens and HM Whirlpool
--             is handed over.
--   refight   a Continue mid-puzzle cannot resurrect a beaten Electrode, so the counter cannot be
--             pushed past what the trigger tests for.
--   mash      a seeded mash of every button but the soft-reset chord through one Electrode battle.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/MahoganyElectrodeGenerator.lua <rom>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "MahoganyElectrodeGenerator")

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

local BASE = tonumber(os.getenv("PW_MEG_SEED")) or 1
local ONLY = os.getenv("PW_MEG_ONLY")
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

local VAR_ELECTRODES_FAINTED = VAR_JOHTO_BASE + 0x2E
local FLAG_HIDE_ROCKETHIDEOUT2_ARIANA_AND_GRUNT = FLAG_JOHTO_BASE + 0x175
local FLAG_HIDE_ROCKETHIDEOUT2_GATE = FLAG_JOHTO_BASE + 0x176
local FLAG_HIDE_ROCKETHIDEOUT2_LANCE_DRAGONITE = FLAG_JOHTO_BASE + 0x177
local FLAG_HIDE_ROCKETHIDEOUT2_MURKROWGATE = FLAG_JOHTO_BASE + 0x178
local FLAG_HIDE_ROCKETHIDEOUT2_MURKROWSTAIRS = FLAG_JOHTO_BASE + 0x179
local FLAG_HIDE_ROCKETHIDEOUT_ELECTRODE = {
  FLAG_JOHTO_BASE + 0x181, FLAG_JOHTO_BASE + 0x182, FLAG_JOHTO_BASE + 0x183,
}
local ITEM_HM_WHIRLPOOL = 689  -- ITEM_HM08, include/constants/items.h
-- The three guards, each with the machine Electrode that shares its hide flag. The pairing in
-- data/maps/MahoganyHideout_B2F/events.inc is crossed: the top guard shares flag 1 with the
-- bottom machine Electrode.
local GUARDS = {
  { x = 11, y = 9, flag = 1, machine = { 20, 15 } },
  { x = 11, y = 12, flag = 2, machine = { 20, 12 } },
  { x = 11, y = 15, flag = 3, machine = { 20, 9 } },
}
local TRIGGER = { 14, 18 }
local TRIGGER_FROM = { 14, 19 }
local GEN_X0, GEN_X1, GEN_Y0, GEN_Y1 = 13, 17, 8, 15
local MAP_B1F = 13
local B2F_WARP = 0  -- (3,21), the B1F stairs; the other four land in pockets the
                    -- generator side of the floor cannot be walked to

local function electrodeCount() return getVar(VAR_ELECTRODES_FAINTED) end
local function guardPresent(g) return objectAt(g.x, g.y) ~= nil end
local function machinePresent(g) return objectAt(g.machine[1], g.machine[2]) ~= nil end

local function generatorState()
  local parts = {}
  for y = GEN_Y0, GEN_Y1 do
    for x = GEN_X0, GEN_X1 do parts[#parts + 1] = string.format("%03X", metatileAt(x, y)) end
  end
  local h = 2166136261
  local s = table.concat(parts)
  for i = 1, #s do h = ((h ~ s:byte(i)) * 16777619) & 0xFFFFFFFF end
  return h
end
local function generatorOff()
  for y = GEN_Y0, GEN_Y1 do
    for x = GEN_X0, GEN_X1 do
      if metatileAt(x, y) ~= 0x303 then return false end
    end
  end
  return true
end

-- The floor as a player reaches it with the generator still running: Ariana's scene is over, the
-- Rockets on this floor are done, the Murkrow have finished their doors, and Lance is waiting at
-- the generator, which is where VAR_MAHOGANY_TOWN_STATE 13 puts him.
local function stageGenerator(beaten)
  setVar(VAR_MAHOGANY_TOWN_STATE, 13)
  setVar(VAR_ELECTRODES_FAINTED, beaten or 0)
  for i = 1, 3 do jFlag(FLAG_HIDE_ROCKETHIDEOUT_ELECTRODE[i], i <= (beaten or 0)) end
  jFlag(FLAG_HIDE_ROCKETHIDEOUT2_LANCE_DRAGONITE, false)
  jFlag(FLAG_HIDE_ROCKETHIDEOUT2_ARIANA_AND_GRUNT, true)
  jFlag(FLAG_HIDE_MAHOGANY_ROCKETS, true)
  jFlag(FLAG_HIDE_ROCKETHIDEOUT2_MURKROWGATE, true)
  jFlag(FLAG_HIDE_ROCKETHIDEOUT2_MURKROWSTAIRS, true)
  jFlag(FLAG_HIDE_ROCKETHIDEOUT2_GATE, true)
end

local function enterB2F(tag, warpId)
  if not warp(GROUP, MAP_B2F, warpId or B2F_WARP, tag) then
    F.check(tag .. ": warped onto B2F", false, at())
    return false
  end
  settle(2500)
  return onB2F()
end

-- Walks next to a guard and talks to it. The script locks, plays the cry, runs a real wild battle
-- and only then counts, so the battle is won through settle and the counter is what says it
-- happened.
local function fightGuard(g, tag)
  local spots = { { g.x + 1, g.y, "Left" }, { g.x, g.y + 1, "Up" }, { g.x, g.y - 1, "Down" },
                  { g.x - 1, g.y, "Right" } }
  local before = electrodeCount()
  for _, s in ipairs(spots) do
    if passable(s[1], s[2]) and walkTo(s[1], s[2], tag) then
      for _ = 1, 6 do
        if electrodeCount() > before then return true end
        F.face(s[3]); F.press("A", 2); settle(6000)
        F.dismiss(8); settle(2500)
      end
      return electrodeCount() > before
    end
  end
  return false
end

local cases = {}

cases.guards = function()
  reseed("guards")
  stageGenerator(0)
  if not enterB2F("guards") then return end
  F.check("guards: the counter starts at nothing", electrodeCount() == 0,
    "fainted=" .. electrodeCount())
  local seen = 0
  for i, g in ipairs(GUARDS) do
    if walkTo(g.x + 1, g.y, "guards" .. i) then
      if guardPresent(g) then seen = seen + 1 end
      F.check(string.format("guards: the guard at (%d,%d) is on its tile", g.x, g.y),
        guardPresent(g), at())
      F.check(string.format("guards: the machine Electrode at (%d,%d) is on its tile",
        g.machine[1], g.machine[2]), machinePresent(g), at())
    end
  end
  F.check("guards: all three guards are standing", seen == 3, "seen=" .. seen)
  F.check("guards: the generator is still running", not generatorOff(),
    string.format("gen=%08X", generatorState()))
  F.check("guards: Lance is waiting at the generator", objectAt(19, 16) ~= nil, at())
  F.shot("guards")
end

cases.fight = function()
  reseed("fight")
  stageGenerator(0)
  if not enterB2F("fight") then return end
  local genBefore = generatorState()

  -- first guard, then off the floor and back: a beaten Electrode must not come back
  F.check("fight: beat the first guard", fightGuard(GUARDS[1], "fight1"), at())
  F.check("fight: the first win counts once", electrodeCount() == 1, "fainted=" .. electrodeCount())
  F.check("fight: the beaten guard is gone", not guardPresent(GUARDS[1]), at())
  F.check("fight: its hide flag was set, so it is gone for good",
    jFlag(FLAG_HIDE_ROCKETHIDEOUT_ELECTRODE[GUARDS[1].flag]), at())
  if not warp(GROUP, MAP_B1F, 1, "fight_leave") then
    F.check("fight: left the floor", false, at()); return
  end
  settle(2500)
  if not enterB2F("fight_back") then return end
  F.check("fight: the counter survives the trip off the floor", electrodeCount() == 1,
    "fainted=" .. electrodeCount())
  if walkTo(GUARDS[1].x + 1, GUARDS[1].y, "fight_check1") then
    F.check("fight: the beaten guard did not come back", not guardPresent(GUARDS[1]), at())
    F.check("fight: the machine Electrode it shares a flag with is gone too",
      not machinePresent(GUARDS[1]), at())
  end

  -- second guard, then a save and Continue
  F.check("fight: beat the second guard", fightGuard(GUARDS[2], "fight2"), at())
  F.check("fight: the second win counts once", electrodeCount() == 2, "fainted=" .. electrodeCount())
  F.check("fight: saved between battles", driveSave() == "done", at())
  softReset(); F.idle(60)
  F.check("fight: continued to the field", F.boot(nil, true) ~= false, at())
  settle(2500)
  F.check("fight: Continue comes back on B2F", onB2F(), at())
  F.check("fight: the counter survives Continue", electrodeCount() == 2,
    "fainted=" .. electrodeCount())
  F.check("fight: neither beaten guard came back after Continue",
    not guardPresent(GUARDS[1]) and not guardPresent(GUARDS[2]), at())

  -- third guard: the counter has to land on exactly the three the trigger tests for
  F.check("fight: beat the third guard", fightGuard(GUARDS[3], "fight3"), at())
  F.check("fight: three wins make exactly three", electrodeCount() == 3,
    "fainted=" .. electrodeCount())
  F.check("fight: no guard is left standing", not guardPresent(GUARDS[1])
    and not guardPresent(GUARDS[2]) and not guardPresent(GUARDS[3]), at())
  F.check("fight: the generator is still running until the scene", generatorState() == genBefore,
    string.format("gen=%08X before=%08X", generatorState(), genBefore))
  F.check("fight: control is the player's at the end", hasControl(), at())
  F.shot("fight")
end

cases.trigger = function()
  reseed("trigger")
  stageGenerator(3)
  if not enterB2F("trigger") then return end
  F.check("trigger: the floor opens with the counter at three", electrodeCount() == 3,
    "fainted=" .. electrodeCount())
  F.check("trigger: the generator is running before the scene", not generatorOff(),
    string.format("gen=%08X", generatorState()))
  local whirlpoolBefore = F.itemCount(ITEM_HM_WHIRLPOOL)
  if not walkTo(TRIGGER_FROM[1], TRIGGER_FROM[2], "trigger") then
    F.check("trigger: walked up to the generator", false, at()); return
  end
  for _ = 1, 90 do
    joypad.set({ Up = true }); emu.frameadvance()
    local x, y = F.pos()
    if (x == TRIGGER[1] and y == TRIGGER[2]) or locked() then break end
  end
  joypad.set({})
  settle(8000)
  F.dismiss(10); settle(6000)
  for _ = 1, 20 do
    if hasControl() then break end
    F.press("A", 2); settle(4000); F.dismiss(6)
  end
  F.check("trigger: the scene runs and hands control back", hasControl(), at())
  F.check("trigger: it pins the counter at four", electrodeCount() == 4,
    "fainted=" .. electrodeCount())
  F.check("trigger: the hideout moves on to the next story step",
    getVar(VAR_MAHOGANY_TOWN_STATE) >= 14, "state=" .. getVar(VAR_MAHOGANY_TOWN_STATE))
  F.check("trigger: the generator is shut down", generatorOff(),
    string.format("gen=%08X", generatorState()))
  F.check("trigger: HM Whirlpool is in the bag",
    F.itemCount(ITEM_HM_WHIRLPOOL) == whirlpoolBefore + 1,
    "whirlpool=" .. F.itemCount(ITEM_HM_WHIRLPOOL))
  F.check("trigger: the player is on a walkable tile", walkableHere(), at())
  F.shot("trigger")
end

cases.refight = function()
  reseed("refight")
  stageGenerator(2)
  if not enterB2F("refight") then return end
  F.check("refight: two beaten, one left", electrodeCount() == 2, "fainted=" .. electrodeCount())
  F.check("refight: saved mid-puzzle", driveSave() == "done", at())
  softReset(); F.idle(60)
  F.check("refight: continued to the field", F.boot(nil, true) ~= false, at())
  settle(2500)
  local standing = 0
  for i, g in ipairs(GUARDS) do
    if walkTo(g.x + 1, g.y, "refight" .. i) and guardPresent(g) then standing = standing + 1 end
  end
  F.check("refight: Continue does not resurrect a beaten Electrode", standing == 1,
    "standing=" .. standing)
  F.check("refight: the counter still matches what was beaten", electrodeCount() == 2,
    "fainted=" .. electrodeCount())
  F.check("refight: beating the last one lands on three, not past it",
    fightGuard(GUARDS[3], "refight3") and electrodeCount() == 3,
    "fainted=" .. electrodeCount())
  F.check("refight: the trigger's own test is satisfiable", electrodeCount() == 3,
    "fainted=" .. electrodeCount())
  F.shot("refight")
end

cases.mash = function()
  reseed("mash")
  stageGenerator(0)
  if not enterB2F("mash") then return end
  local g = GUARDS[1]
  if not walkTo(g.x + 1, g.y, "mash") then
    F.check("mash: walked up to a guard", false, at()); return
  end
  F.face("Left"); F.press("A", 2)
  mash(300 + rnd(300))
  for _ = 1, 20 do
    if hasControl() then break end
    F.dismiss(10); settle(4000)
  end
  F.check("mash: control returns after a mashed Electrode battle", hasControl(), at())
  F.check("mash: the player is still on B2F", onB2F(), at())
  F.check("mash: the player is on a walkable tile", walkableHere(), at())
  F.check("mash: the mash counted at most the one Electrode", electrodeCount() <= 1,
    "fainted=" .. electrodeCount())
  F.check("mash: the guard is gone exactly when it was counted",
    guardPresent(g) == (electrodeCount() == 0), string.format("%s fainted=%d", at(),
    electrodeCount()))
  F.check("mash: no crash screen through the mash", not F.reportCrash("mash"), at())
  F.shot("mash")
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot", false); F.finish(); return end
  F.w16(F.sb2() + S.SaveBlock2.optionsU16, (F.r16(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | 3)
  -- the Electrode are real wild battles, and a player with no Pokemon cannot have one
  F.dbg(); F.idle(30); F.bOut(4)
  F.dbg(); F.sel(3); F.sel(1); F.idle(20); F.spin(sdigits(4)); F.idle(20); F.spin(0, 1, 0); F.idle(60); F.bOut(4)
  F.check("setup: one Pokemon in the party", F.r8(S.gPartiesCount) == 1,
    "party=" .. F.r8(S.gPartiesCount))
  for _, name in ipairs({ "guards", "fight", "trigger", "refight", "mash" }) do
    if not ONLY or ONLY == name then cases[name]() end
  end
  F.finish()
end)

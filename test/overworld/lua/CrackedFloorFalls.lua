-- Cracked floors and the holes they leave, played on all four of them.
--
-- Hoenn has six floors on the cracked-floor step callback: Granite Cave B1F, Mt Pyre 2F, Mirage
-- Tower 2F and 3F, and Sky Pillar 2F and 4F (setstepcallback STEP_CB_CRACKED_FLOOR in each map's
-- scripts.inc). Two different mechanics hide behind them.
--
-- The cracked floors proper (MB_CRACKED_FLOOR) are handled by CrackedFloorPerStepCallback in
-- src/field_tasks.c. Stepping onto one at anything less than PLAYER_SPEED_FASTEST zeroes
-- VAR_ICE_STEP_COUNT, which is what the map's ON_FRAME_TABLE entry waits for, so the player falls
-- then and there; at full Mach Bike speed the var is left alone and the floor only crumbles three
-- ticks later, behind the player, into MB_CRACKED_FLOOR_HOLE. Stepping onto a hole zeroes the var
-- at any speed. The fall itself is `warphole MAP_UNDEFINED`, which keeps the player's x and y and
-- takes the map from sFixedHoleWarp, armed by the map's ON_RESUME script (setholewarp).
--
-- Mt Pyre's single hole is the other mechanic: behaviour MB_MT_PYRE_HOLE, caught in
-- TryStartWarpEventScript (src/field_control_avatar.c) and sent through a real warp event, so it
-- lands on the coordinates the map file names rather than the ones the player fell from.
--
-- Two things here can break quietly. The coordinate-preserving fall can drop the player onto a
-- tile the floor below has no floor on, and the hole warp can be left unarmed, in which case
-- SetWarpDestinationToFixedHoleWarp falls back to gLastUsedWarp and the fall throws the player
-- back out of the dungeon instead of down a floor. Every cracked tile on all six floors was
-- checked offline against the collision of the floor below and they all land on open ground; one
-- Sky Pillar 2F crack, (0,8), lands on an impassable tile of 1F, but that pair of layouts is
-- byte-identical to pokeemerald's, the player can walk straight off it, and it is vanilla
-- behaviour rather than something this hack introduced.
--
-- Scenarios (PW_CFF_ONLY=<name> runs one, PW_CFF_SEED=<n> reseeds the mash):
--   granite   walk onto a Granite Cave B1F crack, land on B2F at the same coordinates, and find
--             the floor whole again on the way back in.
--   mtpyre    step into Mt Pyre 2F's hole and land on 1F's warp.
--   mirage    the Mirage Tower chain: 3F down to 2F, then 2F down to 1F.
--   skypillar the Mach Bike crossing: full speed over three cracks without falling, the floor
--             crumbling behind, then a step back onto a hole and down to 1F.
--   continuesave  save on the cracked floor, soft reset, Continue, then fall: the hole warp has
--             to be armed again by ON_RESUME or the fall goes to the last warp used.
--   mash      a seeded mash of every button but the soft-reset chord through a fall.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/CrackedFloorFalls.lua <rom>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "CrackedFloorFalls")

local HUB_GROUP = 100
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2  -- include/script.h
local HOENN = 24
local GRANITE_B1F, GRANITE_B2F = 8, 9
local PYRE_1F, PYRE_2F = 15, 16
local SKY_1F, SKY_2F = 79, 80
local MIRAGE_1F, MIRAGE_2F, MIRAGE_3F = 94, 95, 96
local VAR_SKY_PILLAR_STATE = 0x40CA
local VAR_ICE_STEP_COUNT = 0x4022  -- include/constants/vars.h
local ITEM_MACH_BIKE = 707
local MB_CRACKED_FLOOR, MB_CRACKED_FLOOR_HOLE, MB_MT_PYRE_HOLE = 0xD2, 0x66, 0x0F

local BASE = tonumber(os.getenv("PW_CFF_SEED")) or 1
local ONLY = os.getenv("PW_CFF_ONLY")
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
local function onMap(m) return F.grp() == HOENN and F.mapn() == m end
local function varAddr(id) return F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2 end
local function getVar(id) return F.r16(varAddr(id)) end
local function setVar(id, v) F.w16(varAddr(id), v) end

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

-- Metatile behaviour, read the way src/fieldmap.c reads it: the attribute width follows the
-- tileset's own hasFrlgAttributes bit, and the primary half is 640 metatiles on an FRLG or Johto
-- layout. These are Hoenn maps, so the answers come out of the u16 path, but the suite shares the
-- reader with the Johto suites rather than assuming which path a map takes.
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
local function isCrack(x, y) return behaviorAt(x, y) == MB_CRACKED_FLOOR end
local function isHole(x, y) return behaviorAt(x, y) == MB_CRACKED_FLOOR_HOLE end

local settleFwd  -- settle is defined below; addItem needs it
local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  F.idle(20)
end
-- additem (SCR_OP_ADDITEM) through the global script context. It only runs on a map that is
-- settled and not already running a script, so it is driven in a loop and checked against the bag.
local function addItem(id)
  for _ = 1, 8 do
    if F.itemCount(id) > 0 then return true end
    settleFwd(1000)
    runScript({ 0x44, id & 0xFF, id >> 8, 1, 0, 0x02 })
    F.idle(90)
  end
  return F.itemCount(id) > 0
end

-- Caves and tower floors roll wild encounters on nearly every step, and a battle and a stuck walk
-- look the same from outside: the coordinates stop changing. The battles are not what this suite
-- is testing, so they are won outright and the walk carries on.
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
      if (F.r32(S.gBattlerControllerFuncs) & ~1) == (S.HandleInputChooseMove & ~1) then
        F.press("Up", 2); F.idle(4); F.press("Left", 2); F.idle(4)
      end
    end
    if calm == 0 then F.press("A", 2) end
    F.idle(10)
  end
  return scriptDone()
end

settleFwd = settle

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

-- A route over a cracked floor is a route into a hole, so cracks and holes are walls to the
-- planner unless the tile asked for is one of them.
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
        out[#out + 1] = { p[3], p[4], p[5] }; k = { p[1], p[2] }
      end
      local rev = {}
      for i = #out, 1, -1 do rev[#rev + 1] = out[i] end
      return rev
    end
    for _, d in ipairs(DIRS) do
      local nx, ny = c[1] + d[1], c[2] + d[2]
      local key = ny * 4096 + nx
      local b = behaviorAt(nx, ny)
      local sinks = (b == MB_CRACKED_FLOOR or b == MB_CRACKED_FLOOR_HOLE or b == MB_MT_PYRE_HOLE)
      if passable(nx, ny) and prev[key] == nil and (key == goal or not sinks) then
        prev[key] = { c[1], c[2], d[3], nx, ny }
        q[#q + 1] = { nx, ny }
      end
    end
  end
  return nil
end

local function walkTo(tx, ty, tag)
  for _ = 1, 20 do
    settle(1500)
    local x, y = F.pos()
    if x == tx and y == ty then return true end
    local plan = planTo(tx, ty)
    if not plan then
      F.L(string.format("  walk %s: no route from (%d,%d) to (%d,%d)", tag, x, y, tx, ty))
      return false
    end
    for _, st in ipairs(plan) do
      if not walkStep(st[1]) then break end
      local ax, ay = F.pos()
      if ax ~= st[2] or ay ~= st[3] then break end
      if not F.ow() or locked() then break end
    end
    settle(1500)
    local nx, ny = F.pos()
    if nx == tx and ny == ty then return true end
    F.L(string.format("  walk %s: stopped at (%d,%d), replanning for (%d,%d)", tag, nx, ny, tx, ty))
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

local function enter(mapNum, warpId, tag)
  if not warp(HOENN, mapNum, warpId, tag) then
    F.check(tag .. ": warped onto the floor", false, at())
    return false
  end
  settle(1500)
  return onMap(mapNum)
end

-- Fall off the edge of a step: hold the direction until the map changes or the hold runs out, so
-- the fall script's own lock does not look like a stuck walk.
local function stepAndFall(dir, destMap, tag)
  for _ = 1, 240 do
    joypad.set({ [dir] = true }); emu.frameadvance()
    if onMap(destMap) then break end
  end
  joypad.set({})
  settle(2500)
  return onMap(destMap)
end

local function waitControl(tries)
  for _ = 1, (tries or 60) do
    if hasControl() then return true end
    F.idle(10)
  end
  return hasControl()
end

local function landingOk(tag, destMap, ex, ey)
  local x, y = F.pos()
  local ok = true
  ok = F.check(tag .. ": the fall lands on the floor below", onMap(destMap), at()) and ok
  if ex then
    ok = F.check(string.format("%s: the fall keeps the player's coordinates (%d,%d)", tag, ex, ey),
      x == ex and y == ey, at()) and ok
  end
  ok = F.check(tag .. ": control returns after the fall", waitControl(), at()) and ok
  ok = F.check(tag .. ": the player lands on a walkable tile", walkableHere(), at()) and ok
  ok = F.check(tag .. ": the player can walk off the landing tile", (function()
    local x0, y0 = F.pos()
    for _, d in ipairs(DIRS) do
      if passable(x0 + d[1], y0 + d[2]) and walkStep(d[3]) then return true end
    end
    return false
  end)(), at()) and ok
  return ok
end

-- Granite Cave B1F: in by the B2F ladder at (29,2), down the east wall and west along row 4 to
-- the edge of the crack field, which starts at (24,4).
local GRANITE_WARP, GRANITE_EDGE = 6, { 25, 4 }
local GRANITE_CRACK = { 24, 4 }
-- and the short way in: the B2F ladder at (8,5) is two tiles from the row-5 crack block, which
-- keeps the walks that are not about the walk itself away from the cave's wild encounters
local GRANITE_WARP_NEAR, GRANITE_EDGE_NEAR = 4, { 6, 5 }
local GRANITE_CRACK_NEAR = { 5, 5 }

local cases = {}

cases.granite = function()
  reseed("granite")
  if not enter(GRANITE_B1F, GRANITE_WARP, "granite") then return end
  if not F.check("granite: walked to the edge of the crack field",
      walkTo(GRANITE_EDGE[1], GRANITE_EDGE[2], "granite_edge"), at()) then return end
  F.check("granite: the tile west is a cracked floor", isCrack(GRANITE_CRACK[1], GRANITE_CRACK[2]),
    string.format("beh=%02X", behaviorAt(GRANITE_CRACK[1], GRANITE_CRACK[2])))
  F.check("granite: the floor is armed to fall to B2F", getVar(VAR_ICE_STEP_COUNT) ~= 0,
    "ice step count=" .. getVar(VAR_ICE_STEP_COUNT))
  F.shot("granite_edge")

  stepAndFall("Left", GRANITE_B2F, "granite")
  landingOk("granite", GRANITE_B2F, GRANITE_CRACK[1], GRANITE_CRACK[2])
  F.shot("granite_landed")

  -- A crumbled floor lives in the map grid, not the save, so coming back in restores it.
  if not enter(GRANITE_B1F, GRANITE_WARP, "granite_back") then return end
  F.check("granite: the cracked floor is whole again on the way back in",
    isCrack(GRANITE_CRACK[1], GRANITE_CRACK[2]),
    string.format("beh=%02X", behaviorAt(GRANITE_CRACK[1], GRANITE_CRACK[2])))
  F.check("granite: re-entry does not drop the player straight back down", onMap(GRANITE_B1F), at())
  F.check("granite: control returns on re-entry", hasControl(), at())
end

-- Mt Pyre 2F's hole is a warp event at (11,9); the route there crosses the floor's one gap at
-- column 7.
local PYRE_ROUTE = { { 2, 5 }, { 5, 5 }, { 5, 7 }, { 7, 7 }, { 7, 10 }, { 11, 10 } }

cases.mtpyre = function()
  reseed("mtpyre")
  if not enter(PYRE_2F, 0, "mtpyre") then return end
  for i, p in ipairs(PYRE_ROUTE) do
    if not F.check(string.format("mtpyre: walked to waypoint %d", i),
        walkTo(p[1], p[2], "mtpyre_w" .. i), at()) then
      F.shot("mtpyre_stuck")
      return
    end
  end
  F.check("mtpyre: the tile north is Mt Pyre's hole", behaviorAt(11, 9) == MB_MT_PYRE_HOLE,
    string.format("beh=%02X", behaviorAt(11, 9)))
  F.shot("mtpyre_edge")

  stepAndFall("Up", PYRE_1F, "mtpyre")
  -- This one is a warp event, so the landing is the coordinates 1F names, not the ones fallen from
  landingOk("mtpyre", PYRE_1F)
  F.shot("mtpyre_landed")
end

cases.mirage = function()
  reseed("mirage")
  if not enter(MIRAGE_3F, 0, "mirage") then return end
  if not F.check("mirage: walked under 3F's crack", walkTo(18, 8, "mirage_3f"), at()) then return end
  F.check("mirage: 3F's tile north is a cracked floor", isCrack(18, 7),
    string.format("beh=%02X", behaviorAt(18, 7)))
  stepAndFall("Up", MIRAGE_2F, "mirage_3f")
  if not landingOk("mirage_3f", MIRAGE_2F, 18, 7) then F.shot("mirage_3f_landed"); return end

  if not F.check("mirage: walked across 2F to its crack field", walkTo(4, 7, "mirage_2f"), at()) then
    F.shot("mirage_2f_stuck")
    return
  end
  F.check("mirage: 2F's tile west is a cracked floor", isCrack(3, 7),
    string.format("beh=%02X", behaviorAt(3, 7)))
  stepAndFall("Left", MIRAGE_1F, "mirage_2f")
  landingOk("mirage_2f", MIRAGE_1F, 3, 7)
  F.shot("mirage_1f_landed")
end

-- Sky Pillar 2F's west block: column 2 runs four solid tiles, three cracks and out onto solid
-- ground again, which is the Mach Bike line.
local SKY_RUN_START = { 2, 2 }
local SKY_CRACKS = { { 2, 7 }, { 2, 8 }, { 2, 9 } }
local SKY_RUN_END = { 2, 10 }
local AVATAR_MACH_BIKE = 1 << 1

cases.skypillar = function()
  reseed("skypillar")
  -- The clean layouts are only swapped in while VAR_SKY_PILLAR_STATE is under 2
  setVar(VAR_SKY_PILLAR_STATE, 2)
  if not enter(SKY_2F, 1, "skypillar") then return end
  F.check("skypillar: the Mach Bike is in the bag", addItem(ITEM_MACH_BIKE),
    "count=" .. F.itemCount(ITEM_MACH_BIKE))
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_MACH_BIKE)
  if not F.check("skypillar: the cracked layout is the one that loaded", isCrack(2, 7),
      string.format("beh=%02X", behaviorAt(2, 7))) then
    F.shot("skypillar_layout")
    return
  end
  if not F.check("skypillar: walked to the top of the run",
      walkTo(SKY_RUN_START[1], SKY_RUN_START[2], "skypillar_start"), at()) then return end

  F.L(string.format("  bike in bag: %d, registered=%d, slot=%d", F.itemCount(ITEM_MACH_BIKE),
    F.r16(F.sb1() + S.SaveBlock1.registeredItem), (F.keyItemSlot(ITEM_MACH_BIKE))))
  for _ = 1, 6 do
    if (F.r8(S.gPlayerAvatar) & AVATAR_MACH_BIKE) ~= 0 then break end
    F.press("Select", 2); F.idle(90)
  end
  if not F.check("skypillar: the Mach Bike is under the player",
      (F.r8(S.gPlayerAvatar) & AVATAR_MACH_BIKE) ~= 0,
      string.format("avatar=%02X", F.r8(S.gPlayerAvatar))) then
    F.shot("skypillar_nobike")
    return
  end

  -- One unbroken hold: the Mach Bike only reaches PLAYER_SPEED_FASTEST after a few tiles, and
  -- letting go for a frame on a cracked tile is what the floor is waiting for.
  for _ = 1, 400 do
    joypad.set({ Down = true }); emu.frameadvance()
    local x, y = F.pos()
    if not onMap(SKY_2F) then break end
    if y >= SKY_RUN_END[2] and x == SKY_RUN_END[1] then break end
  end
  joypad.set({})
  settle(2000)
  F.check("skypillar: full speed carries the player over the cracks without falling", onMap(SKY_2F), at())
  F.check("skypillar: the ride ends past the crack field", select(2, F.pos()) >= SKY_RUN_END[2], at())
  F.idle(120)
  local crumbled = 0
  for _, c in ipairs(SKY_CRACKS) do if isHole(c[1], c[2]) then crumbled = crumbled + 1 end end
  F.check("skypillar: the crossed floor crumbles into holes behind the bike", crumbled >= 2,
    string.format("%d of %d holes", crumbled, #SKY_CRACKS))
  F.shot("skypillar_crossed")

  -- and a hole takes the player at any speed
  stepAndFall("Up", SKY_1F, "skypillar")
  landingOk("skypillar", SKY_1F, SKY_CRACKS[3][1], SKY_CRACKS[3][2])
  F.shot("skypillar_landed")
end

cases.continuesave = function()
  reseed("continuesave")
  if not enter(GRANITE_B1F, GRANITE_WARP_NEAR, "continuesave") then return end
  if not F.check("continuesave: walked to the edge of the crack field",
      walkTo(GRANITE_EDGE_NEAR[1], GRANITE_EDGE_NEAR[2], "continuesave_edge"), at()) then return end
  F.check("continuesave: saved on the cracked floor", driveSave() == "done", at())
  softReset(); F.idle(60)
  F.check("continuesave: continued to the field", F.boot(nil, true))
  settle(2000)
  local x, y = F.pos()
  F.check("continuesave: Continue comes back on the same tile",
    onMap(GRANITE_B1F) and x == GRANITE_EDGE_NEAR[1] and y == GRANITE_EDGE_NEAR[2], at())
  F.check("continuesave: the crack is still a crack after Continue",
    isCrack(GRANITE_CRACK_NEAR[1], GRANITE_CRACK_NEAR[2]),
    string.format("beh=%02X", behaviorAt(GRANITE_CRACK_NEAR[1], GRANITE_CRACK_NEAR[2])))

  -- ON_RESUME arms the hole warp. Unarmed, SetWarpDestinationToFixedHoleWarp falls back to
  -- gLastUsedWarp and this fall would land on Granite Cave 1F instead of B2F.
  stepAndFall("Left", GRANITE_B2F, "continuesave")
  landingOk("continuesave", GRANITE_B2F, GRANITE_CRACK_NEAR[1], GRANITE_CRACK_NEAR[2])
  F.shot("continuesave_landed")
end

cases.mash = function()
  reseed("mash")
  if not enter(GRANITE_B1F, GRANITE_WARP_NEAR, "mash") then return end
  if not F.check("mash: walked to the edge of the crack field",
      walkTo(GRANITE_EDGE_NEAR[1], GRANITE_EDGE_NEAR[2], "mash_edge"), at()) then return end
  for _ = 1, 60 do
    joypad.set({ Left = true }); emu.frameadvance()
    if not onMap(GRANITE_B1F) then break end
  end
  joypad.set({})
  mash(420)
  if F.reportCrash("mash") then
    F.check("mash: no crash screen through the fall", false, at())
    return
  end
  local back = false
  for _ = 1, 20 do
    F.dismiss(10); settle(1500)
    if hasControl() then back = true; break end
    F.press("B", 2); F.idle(20)
  end
  F.check("mash: control returns after a mashed fall", back, at())
  F.check("mash: the mashed fall still lands on B2F", onMap(GRANITE_B2F), at())
  F.check("mash: the player lands on a walkable tile", walkableHere(), at())
  F.check("mash: no crash screen through the fall", not F.crashScreen(), at())
  F.shot("mash_landed")
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot", false); F.finish(); return end
  -- text speed fast, so the fall and battle messages do not dominate the run
  F.w16(F.sb2() + S.SaveBlock2.optionsU16, (F.r16(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | 3)
  for _, name in ipairs({ "granite", "mtpyre", "mirage", "skypillar", "continuesave", "mash" }) do
    if not ONLY or ONLY == name then cases[name]() end
  end
  F.finish()
end)

-- Ecruteak Gym's invisible floor, played from the door to Morty and down every kind of hole.
--
-- The gym is one 17x48 room whose floor is drawn as a grid of panels with no visible edge between
-- a panel that holds and a panel that does not. Nearly every tile of it carries
-- MB_MT_PYRE_HOLE (0x0F): 592 of the layout's 816 tiles do. The behaviour alone is therefore not
-- what makes a tile a hole. TryStartWarpEventScript (src/field_control_avatar.c) only falls through
-- MetatileBehavior_IsMtPyreHole after GetWarpEventAtMapPosition has already found a warp event on
-- that tile, so the real holes are the 104 hole tiles that also carry a warp event, every one of
-- them pointing at warp 1, the pad at (10,43) just inside the door. The other hole-behaviour tiles
-- are the path: they look exactly the same and do nothing. Four more warp events sit on impassable
-- tiles and can never fire.
--
-- That split is the thing worth testing, because either half can break quietly. A missing warp
-- event turns a hole into ordinary floor and the puzzle stops being a puzzle; a warp event that
-- lands on a hole, or a landing pad that is itself a hole, drops the player into a fall that never
-- ends; and a hole on the only route to a trainer or to Morty makes the badge unreachable. The
-- route this suite walks is 51 tiles long and it is not the only one: Martha and Grace stand on
-- the shortest line and the planner steps around them.
--
-- Scenarios (PW_EGI_ONLY=<name> runs one, PW_EGI_SEED=<n> reseeds the mash):
--   floor     the live warp table against the live grid: every hole that can fire is a
--             MB_MT_PYRE_HOLE tile pointing at warp 1, the pad is solid floor and not a hole, and a
--             hole-free route still exists to all four trainers and to Morty.
--   path      walk the whole floor, from the door to a tile beside each trainer and then to Morty,
--             without once falling.
--   fall      step into holes in three different parts of the gym: each one lands on the pad,
--             hands control back and lets the player walk away.
--   leave     walk in, walk back out of the door into Ecruteak City, and come back: the floor is
--             the same floor and the player is back at the door.
--   continuesave  save deep in the gym beside a hole, soft reset, Continue: same tile, no fall on
--             arrival, and the hole still works afterwards.
--   mash      a seeded mash of every button but the soft-reset chord through a fall.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/EcruteakGymInvisibleFloor.lua <rom>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "EcruteakGymInvisibleFloor")

local HUB_GROUP = 100
local CONTEXT_SHUTDOWN = 2  -- include/script.h
local GYM_GROUP, GYM_MAP = 86, 0
local CITY_GROUP, CITY_MAP = 85, 0
local DOOR = { 10, 46 }
local PAD = { 10, 43 }        -- warp 1, where every hole in the gym lands
local PAD_WARP_ID = 1
local MB_MT_PYRE_HOLE = 0x0F
local MB_SOUTH_ARROW_WARP = 0x65
-- Object events of the gym, from data/maps/EcruteakCity_Gym/map.json. Each trainer is named with
-- the tile a player has to stand on to talk to them; Martha and Grace have two such tiles and the
-- walk is sent to the one off the shortest line, to prove the detour exists.
local TRAINERS = {
  { "Jeffrey", 13, 33, 13, 32 },
  { "Martha", 13, 25, 14, 25 },
  { "Ping", 7, 25, 7, 24 },
  { "Grace", 5, 14, 4, 14 },
}
local MORTY = { 4, 4 }
local MORTY_FACE = { 4, 5 }

local BASE = tonumber(os.getenv("PW_EGI_SEED")) or 1
local ONLY = os.getenv("PW_EGI_ONLY")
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

local function gridW() return F.r32(S.gBackupMapLayout) end
local function gridH() return F.r32(S.gBackupMapLayout + 4) end
local function gridEntry(x, y)
  local p = F.r32(S.gBackupMapLayout + 8)
  if p < 0x02000000 then return 0x03FF end
  return F.r16(p + 2 * ((y + 7) * gridW() + (x + 7)))
end
local function metatileAt(x, y) return gridEntry(x, y) & 0x3FF end
local function inBounds(x, y) return x >= 0 and y >= 0 and x < gridW() - 15 and y < gridH() - 14 end
local function passable(x, y)
  if not inBounds(x, y) then return false end
  return ((gridEntry(x, y) >> 10) & 3) == 0
end

-- Metatile behaviour, read the way src/fieldmap.c reads it: the attribute width follows the
-- tileset's own hasFrlgAttributes bit and the primary half is 640 metatiles on a Johto layout.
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

-- The live warp table of the map the player is standing on, read out of gMapHeader.events.
local function warpTable()
  local ev = F.r32(S.gMapHeader + S.MapHeader.events)
  if ev < 0x02000000 then return {} end
  local n = F.r8(ev + S.MapEvents.warpCount)
  local p = F.r32(ev + S.MapEvents.warps)
  if p < 0x02000000 then return {} end
  local out = {}
  for i = 0, n - 1 do
    local w = p + i * S.WarpEvent.size
    out[#out + 1] = {
      x = F.r16(w + S.WarpEvent.x), y = F.r16(w + S.WarpEvent.y),
      warpId = F.r8(w + S.WarpEvent.warpId),
      mapNum = F.r8(w + S.WarpEvent.mapNum), mapGroup = F.r8(w + S.WarpEvent.mapGroup),
    }
  end
  return out
end

-- A hole is a tile that both carries the hole behaviour and has a warp event on it, which is
-- exactly the pair TryStartWarpEventScript needs before it falls.
local holeSet = {}
local function key(x, y) return y * 4096 + x end
local function loadHoles()
  holeSet = {}
  local n = 0
  for _, w in ipairs(warpTable()) do
    if behaviorAt(w.x, w.y) == MB_MT_PYRE_HOLE and passable(w.x, w.y) then
      holeSet[key(w.x, w.y)] = true
      n = n + 1
    end
  end
  return n
end
local function isHole(x, y) return holeSet[key(x, y)] == true end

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
  for _ = 1, (maxT or 2000) do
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
    if x ~= x0 or y ~= y0 then joypad.set({}); F.idle(16); return true end
    if locked() or not F.ow() then break end
  end
  joypad.set({}); F.idle(4)
  return false
end
local function waitControl(tries)
  for _ = 1, (tries or 300) do
    if hasControl() then return true end
    F.idle(10)
  end
  return hasControl()
end

local DIRS = { { 1, 0, "Right" }, { -1, 0, "Left" }, { 0, -1, "Up" }, { 0, 1, "Down" } }

-- Holes, the door and the tiles trainers stand on are walls to the planner unless the goal is the
-- tile asked for, so a route it returns is a route that does not fall and does not leave the gym.
local function planTo(tx, ty)
  local sx, sy = F.pos()
  local goal = key(tx, ty)
  local prev = { [key(sx, sy)] = false }
  local q, head = { { sx, sy } }, 1
  while head <= #q do
    local c = q[head]; head = head + 1
    if c[1] == tx and c[2] == ty then
      local out, k = {}, c
      while prev[key(k[1], k[2])] do
        local p = prev[key(k[1], k[2])]
        out[#out + 1] = { p[3], p[4], p[5] }; k = { p[1], p[2] }
      end
      local rev = {}
      for i = #out, 1, -1 do rev[#rev + 1] = out[i] end
      return rev
    end
    for _, d in ipairs(DIRS) do
      local nx, ny = c[1] + d[1], c[2] + d[2]
      local k = key(nx, ny)
      local sinks = isHole(nx, ny) or behaviorAt(nx, ny) == MB_SOUTH_ARROW_WARP
      if passable(nx, ny) and prev[k] == nil and not objectAt(nx, ny) and (k == goal or not sinks) then
        prev[k] = { c[1], c[2], d[3], nx, ny }
        q[#q + 1] = { nx, ny }
      end
    end
  end
  return nil
end

local function reaches(tx, ty) return planTo(tx, ty) ~= nil end

-- Walks a planned route one step at a time. Every step is checked as it lands: the gym is still
-- the map, the tile is the planned tile, and control came back. A fall shows up as the first
-- mismatch, which is what `path` is for.
local function walkTo(tx, ty, tag)
  for attempt = 1, 6 do
    settle(1200)
    local x, y = F.pos()
    if x == tx and y == ty then return true end
    local plan = planTo(tx, ty)
    if not plan then
      F.L(string.format("  walk %s: no hole-free route from (%d,%d) to (%d,%d)", tag, x, y, tx, ty))
      return false
    end
    for _, st in ipairs(plan) do
      if not walkStep(st[1]) then break end
      local ax, ay = F.pos()
      if ax ~= st[2] or ay ~= st[3] then break end
      if not F.ow() or locked() then break end
    end
    settle(1200)
    local nx, ny = F.pos()
    if nx == tx and ny == ty then return true end
    F.L(string.format("  walk %s: stopped at (%d,%d), replanning for (%d,%d) [%d]", tag, nx, ny,
      tx, ty, attempt))
  end
  local x, y = F.pos()
  return x == tx and y == ty
end

-- Walks a route and asserts nothing on it ever drops the player. A step that is refused outright,
-- which is what a trainer standing on the planned tile looks like once the camera has spawned
-- them, is replanned around; a step that moves the player somewhere the plan did not ask for is a
-- fall and fails the scenario.
local function walkWithoutFalling(tx, ty, tag)
  local walked, refused, fell, lost = 0, 0, false, false
  local planned = 0
  for attempt = 1, 8 do
    local x0, y0 = F.pos()
    if x0 == tx and y0 == ty then break end
    local plan = planTo(tx, ty)
    if not plan then
      F.check(tag .. ": a hole-free route exists", false, at())
      return false
    end
    if attempt == 1 then planned = #plan end
    local replan = false
    for i, st in ipairs(plan) do
      local px, py = F.pos()
      walkStep(st[1])
      settle(900)
      local ax, ay = F.pos()
      if not inGym() then
        fell = true
        F.L(string.format("  %s step %d (%s) left the gym: %s", tag, i, st[1], at()))
        break
      end
      if ax == st[2] and ay == st[3] then
        walked = walked + 1
      elseif ax == px and ay == py then
        refused = refused + 1
        F.L(string.format("  %s step %d (%s) was refused at (%d,%d), replanning", tag, i, st[1],
          px, py))
        replan = true
        break
      else
        fell = true
        F.L(string.format("  %s step %d (%s) wanted (%d,%d), got (%d,%d)", tag, i, st[1], st[2],
          st[3], ax, ay))
        break
      end
      if not waitControl(120) then
        lost = true
        F.L(string.format("  %s step %d (%s) never handed control back", tag, i, st[1]))
        break
      end
    end
    if fell or lost then break end
    if not replan then
      local nx, ny = F.pos()
      if nx == tx and ny == ty then break end
    end
  end
  F.check(string.format("%s: the %d-step route never dropped the player", tag, planned),
    not fell, at())
  F.check(string.format("%s: control came back after every one of its %d steps", tag, walked),
    not lost, at())
  local x, y = F.pos()
  F.check(string.format("%s: the walk arrived at (%d,%d)", tag, tx, ty), x == tx and y == ty,
    string.format("%s walked=%d refused=%d", at(), walked, refused))
  return not fell and not lost and x == tx and y == ty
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
-- The mash holds directions too, so the player can walk off the pad again before it ends. The
-- landing is therefore watched for while the mash runs rather than read off the end of it.
local function mash(frames, watch)
  local saw = false
  for i = 1, frames do
    if i % 3 == 0 then joypad.set({ [MASH[rnd(#MASH) + 1]] = true }) else joypad.set({}) end
    emu.frameadvance()
    if watch and not saw and watch() then saw = true end
  end
  joypad.set({})
  return saw
end

local function digits(n) return n // 100, (n // 10) % 10, n % 10 end
local function warp(g, m, w, tag)
  local a, b, c = digits(g); local d, e, f = digits(m); local h, i, j = digits(w)
  return F.warpTo(a, b, c, d, e, f, h, i, j, g, m, tag)
end
local function enterGym(tag)
  if not warp(GYM_GROUP, GYM_MAP, 0, tag) then
    F.check(tag .. ": warped in through the gym door", false, at())
    return false
  end
  settle(1500)
  loadHoles()
  return inGym()
end

-- A hole to fall into and the tile to step from: a hole next to a tile the planner can reach.
local function fallSpots(limit)
  local out = {}
  for yy = 0, gridH() - 15 do
    for xx = 0, gridW() - 16 do
      if isHole(xx, yy) then
        for _, d in ipairs(DIRS) do
          local sx, sy = xx + d[1], yy + d[2]
          if passable(sx, sy) and not isHole(sx, sy) and not objectAt(sx, sy)
            and behaviorAt(sx, sy) ~= MB_SOUTH_ARROW_WARP then
            local back = { { -d[1], 0, nil }, }
            local dir
            if d[1] == 1 then dir = "Left" elseif d[1] == -1 then dir = "Right"
            elseif d[2] == 1 then dir = "Up" else dir = "Down" end
            out[#out + 1] = { hx = xx, hy = yy, sx = sx, sy = sy, dir = dir }
            break
          end
        end
      end
      if limit and #out >= limit then return out end
    end
  end
  return out
end

-- Steps into a hole and waits for the fall to finish.
local function fallFrom(spot, tag)
  if not walkTo(spot.sx, spot.sy, tag) then
    F.check(string.format("%s: walked to (%d,%d), beside the hole at (%d,%d)", tag, spot.sx,
      spot.sy, spot.hx, spot.hy), false, at())
    return false
  end
  local x0, y0 = F.pos()
  for _ = 1, 240 do
    joypad.set({ [spot.dir] = true }); emu.frameadvance()
    local x, y = F.pos()
    if (x == PAD[1] and y == PAD[2]) or locked() or not F.ow() then break end
    if x ~= x0 or y ~= y0 then
      if not (x == spot.hx and y == spot.hy) then break end
    end
  end
  joypad.set({})
  settle(1500)
  waitControl()
  return true
end

local function padState()
  return string.format("pad=(%d,%d) beh=%02X hole=%s passable=%s", PAD[1], PAD[2],
    behaviorAt(PAD[1], PAD[2]), tostring(isHole(PAD[1], PAD[2])),
    tostring(passable(PAD[1], PAD[2])))
end

local function scenarioFloor()
  reseed("floor")
  if not enterGym("floor") then return end
  F.check("floor: warped in at the gym door", inGym() and select(1, F.pos()) == DOOR[1]
    and select(2, F.pos()) == DOOR[2], at())

  local warps = warpTable()
  local holes, strangers, badDest, onHoleBeh, padWarps = 0, 0, 0, 0, 0
  for _, w in ipairs(warps) do
    if w.x == PAD[1] and w.y == PAD[2] then
      -- The pad carries a warp event of its own, the one every hole points at, and it points back
      -- at itself. It is harmless only because its tile is ordinary floor, so nothing in
      -- IsWarpMetatileBehavior ever matches it.
      padWarps = padWarps + 1
    elseif w.mapGroup == GYM_GROUP and w.mapNum == GYM_MAP then
      if w.warpId ~= PAD_WARP_ID then badDest = badDest + 1 end
      if behaviorAt(w.x, w.y) ~= MB_MT_PYRE_HOLE then onHoleBeh = onHoleBeh + 1 end
      if passable(w.x, w.y) and behaviorAt(w.x, w.y) == MB_MT_PYRE_HOLE then holes = holes + 1 end
    elseif not (w.x == DOOR[1] and w.y == DOOR[2]) then
      strangers = strangers + 1
    end
  end
  F.check("floor: the gym's warp table is the invisible floor", #warps > 100,
    "warps=" .. #warps)
  F.check("floor: every hole in it lands on the pad just inside the door", badDest == 0,
    "offTarget=" .. badDest)
  F.check("floor: every one of them sits on a hole-behaviour tile", onHoleBeh == 0,
    "wrongBehaviour=" .. onHoleBeh)
  F.check("floor: the only way out of the gym is its door", strangers == 0,
    "otherExits=" .. strangers)
  F.check("floor: more than a hundred of the holes can actually fire", holes >= 100,
    "live=" .. holes)
  F.check("floor: the pad's own warp event is the one the holes aim at", padWarps == 1,
    "padWarps=" .. padWarps)

  -- The pad has to be ordinary floor. A pad that is itself a hole is a fall with no end.
  F.check("floor: the landing pad is walkable", passable(PAD[1], PAD[2]), padState())
  F.check("floor: the landing pad is not a hole itself", not isHole(PAD[1], PAD[2]), padState())
  F.check("floor: the landing pad is not even hole-behaviour", behaviorAt(PAD[1], PAD[2])
    ~= MB_MT_PYRE_HOLE, padState())
  F.check("floor: the door is the arrow warp out", behaviorAt(DOOR[1], DOOR[2])
    == MB_SOUTH_ARROW_WARP, string.format("door beh=%02X", behaviorAt(DOOR[1], DOOR[2])))

  -- The puzzle has to be solvable: a hole-free route from the pad to each trainer and to Morty.
  if not walkTo(PAD[1], PAD[2], "floor") then
    F.check("floor: walked onto the landing pad", false, at())
    return
  end
  for _, t in ipairs(TRAINERS) do
    F.check(string.format("floor: a hole-free route reaches %s at (%d,%d)", t[1], t[2], t[3]),
      reaches(t[4], t[5]), string.format("talk tile (%d,%d)", t[4], t[5]))
  end
  F.check("floor: a hole-free route reaches Morty", reaches(MORTY_FACE[1], MORTY_FACE[2]),
    string.format("face tile (%d,%d)", MORTY_FACE[1], MORTY_FACE[2]))
  F.shot("floor")
end

local function scenarioPath()
  reseed("path")
  if not enterGym("path") then return end
  if not walkTo(PAD[1], PAD[2], "path") then
    F.check("path: walked onto the landing pad", false, at()); return
  end
  for _, t in ipairs(TRAINERS) do
    if reaches(t[4], t[5]) then
      local ok = walkWithoutFalling(t[4], t[5], "path " .. t[1])
      F.check(string.format("path: stood next to %s without falling", t[1]), ok, at())
      F.check(string.format("path: %s is right there to talk to", t[1]),
        objectAt(t[2], t[3]) ~= nil, at())
    else
      F.L(string.format("  path: %s has no hole-free approach, skipped", t[1]))
    end
  end
  local ok = walkWithoutFalling(MORTY_FACE[1], MORTY_FACE[2], "path Morty")
  F.check("path: reached the tile in front of Morty without falling", ok, at())
  F.check("path: Morty is standing on his tile", objectAt(MORTY[1], MORTY[2]) ~= nil, at())
  F.check("path: control is the player's at the end of the walk", hasControl(), at())
  F.shot("path")
end

local function scenarioFall()
  reseed("fall")
  if not enterGym("fall") then return end
  if not walkTo(PAD[1], PAD[2], "fall") then
    F.check("fall: walked onto the landing pad", false, at()); return
  end
  local spots = fallSpots()
  F.check("fall: the floor offers holes to step into", #spots >= 3, "spots=" .. #spots)
  if #spots < 1 then return end
  -- three holes from different parts of the gym: the nearest, the farthest and one in between
  table.sort(spots, function(a, b) return (a.hy * 100 + a.hx) > (b.hy * 100 + b.hx) end)
  local picks = { spots[1], spots[#spots // 2], spots[#spots] }
  for i, spot in ipairs(picks) do
    local tag = string.format("fall %d", i)
    if fallFrom(spot, tag) then
      local x, y = F.pos()
      F.check(string.format("fall: the hole at (%d,%d) drops the player on the pad", spot.hx,
        spot.hy), inGym() and x == PAD[1] and y == PAD[2], at())
      F.check(string.format("fall: control comes back after the fall from (%d,%d)", spot.hx,
        spot.hy), hasControl(), at())
      F.check(string.format("fall: the player can walk off the pad after falling from (%d,%d)",
        spot.hx, spot.hy), walkStep("Down") and select(2, F.pos()) == PAD[2] + 1, at())
      F.check("fall: the fall never leaves the gym", inGym(), at())
    end
  end
  F.shot("fall")
end

local function scenarioLeave()
  reseed("leave")
  if not enterGym("leave") then return end
  local holesBefore = loadHoles()
  if not walkTo(PAD[1], PAD[2], "leave") then
    F.check("leave: walked onto the landing pad", false, at()); return
  end
  local mid = TRAINERS[2]
  F.check("leave: walked in as far as Martha", walkTo(mid[4], mid[5], "leave"), at())
  -- back out through the door: the arrow warp fires on a step south onto it
  F.check("leave: walked back to the door tile", walkTo(DOOR[1], DOOR[2], "leave_door"), at())
  for _ = 1, 120 do
    joypad.set({ Down = true }); emu.frameadvance()
    if F.grp() ~= GYM_GROUP then break end
  end
  joypad.set({})
  settle(1500)
  waitControl()
  F.check("leave: the door puts the player in Ecruteak City", F.grp() == CITY_GROUP
    and F.mapn() == CITY_MAP, at())
  F.check("leave: control comes back outside", hasControl(), at())
  if not enterGym("leave_back") then return end
  local x, y = F.pos()
  F.check("leave: coming back in starts at the door again", x == DOOR[1] and y == DOOR[2], at())
  local holesAfter = loadHoles()
  F.check("leave: the floor has the same holes it had before", holesAfter == holesBefore,
    string.format("before=%d after=%d", holesBefore, holesAfter))
  F.check("leave: the pad is still solid floor", not isHole(PAD[1], PAD[2]), padState())
  F.check("leave: a hole-free route still reaches Morty", reaches(MORTY_FACE[1], MORTY_FACE[2]), at())
  F.shot("leave")
end

local function scenarioContinueSave()
  reseed("continuesave")
  if not enterGym("continuesave") then return end
  if not walkTo(PAD[1], PAD[2], "continuesave") then
    F.check("continuesave: walked onto the landing pad", false, at()); return
  end
  local spots = fallSpots()
  if #spots < 1 then F.check("continuesave: found a hole to sit beside", false, at()); return end
  local spot = spots[#spots // 2]
  if not walkTo(spot.sx, spot.sy, "continuesave") then
    F.check(string.format("continuesave: walked deep in, beside the hole at (%d,%d)", spot.hx,
      spot.hy), false, at())
    return
  end
  local sx, sy = F.pos()
  F.check("continuesave: standing beside a hole deep in the gym", inGym(),
    string.format("%s hole=(%d,%d)", at(), spot.hx, spot.hy))
  local saved = driveSave()
  F.check("continuesave: saved on the invisible floor", saved == "done", "save=" .. saved)
  if saved ~= "done" then return end
  softReset()
  F.check("continuesave: continued to the field", F.boot(nil, true) ~= false, at())
  settle(1500)
  loadHoles()
  local x, y = F.pos()
  F.check("continuesave: Continue comes back on the same tile", inGym() and x == sx and y == sy,
    string.format("%s, saved at (%d,%d)", at(), sx, sy))
  F.check("continuesave: arriving next to a hole does not drop the player", not (x == PAD[1]
    and y == PAD[2]), at())
  F.check("continuesave: the player is on a walkable tile", passable(x, y), at())
  F.check("continuesave: control returns after Continue", waitControl(), at())
  F.check("continuesave: the hole is still a hole after Continue", isHole(spot.hx, spot.hy),
    string.format("(%d,%d) beh=%02X", spot.hx, spot.hy, behaviorAt(spot.hx, spot.hy)))
  if fallFrom(spot, "continuesave") then
    local fx, fy = F.pos()
    F.check("continuesave: the hole still drops the player on the pad after Continue",
      inGym() and fx == PAD[1] and fy == PAD[2], at())
    F.check("continuesave: control comes back after that fall", hasControl(), at())
  end
  F.shot("continuesave")
end

local function scenarioMash()
  reseed("mash")
  if not enterGym("mash") then return end
  if not walkTo(PAD[1], PAD[2], "mash") then
    F.check("mash: walked onto the landing pad", false, at()); return
  end
  local spots = fallSpots()
  if #spots < 1 then F.check("mash: found a hole to mash into", false, at()); return end
  local spot = spots[1]
  if not walkTo(spot.sx, spot.sy, "mash") then
    F.check("mash: walked beside the hole", false, at()); return
  end
  -- step in, then mash every button but the soft-reset chord while the fall plays out
  for _ = 1, 40 do
    joypad.set({ [spot.dir] = true }); emu.frameadvance()
    local x, y = F.pos()
    if x == spot.hx and y == spot.hy then break end
  end
  joypad.set({})
  local sawPad = mash(240 + rnd(240), function()
    local px, py = F.pos()
    return inGym() and px == PAD[1] and py == PAD[2]
  end)
  -- the mash will have opened the Start menu more than once, and only B closes those
  for _ = 1, 12 do
    if hasControl() then break end
    F.dismiss(10); settle(2000)
  end
  waitControl()
  loadHoles()
  local x, y = F.pos()
  F.check("mash: control returns after a mashed fall", hasControl(), at())
  F.check("mash: the player is still in the gym", inGym(), at())
  F.check("mash: the mashed fall landed on the pad", sawPad or (x == PAD[1] and y == PAD[2]),
    string.format("%s sawPad=%s", at(), tostring(sawPad)))
  F.check("mash: the player is on a walkable tile", passable(x, y), at())
  F.check("mash: the mash did not leave the player standing in a hole", not isHole(x, y), at())
  F.check("mash: the floor still has its holes", isHole(spot.hx, spot.hy),
    string.format("(%d,%d) beh=%02X", spot.hx, spot.hy, behaviorAt(spot.hx, spot.hy)))
  F.check("mash: no crash screen through the mash", not F.reportCrash("mash"), at())
  F.shot("mash")
end

local SCENARIOS = {
  { "floor", scenarioFloor },
  { "path", scenarioPath },
  { "fall", scenarioFall },
  { "leave", scenarioLeave },
  { "continuesave", scenarioContinueSave },
  { "mash", scenarioMash },
}

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot: reached the field", false, at()); F.finish(); return end
  -- instant text, so the walks are not waiting on message boxes
  F.w16(F.sb2() + S.SaveBlock2.optionsU16, (F.r16(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | 3)
  for _, sc in ipairs(SCENARIOS) do
    if not ONLY or ONLY == sc[1] then sc[2]() end
  end
  F.finish()
end)

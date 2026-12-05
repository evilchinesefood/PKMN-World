-- The Rocket hideout's password door, opened the way a player opens it.
--
-- Mahogany Hideout B3F has a locked door at (11..13, 11..12) with three sign events along its
-- bottom edge (data/maps/MahoganyHideout_B3F/map.json). Talking to it runs
-- MahoganyHideout_B3F_EventScript_Door: already open, say nothing; VAR_ROCKET_PASSWORD at 2, play
-- the click, rewrite the six door metatiles and set FLAG_HIDE_ROCKETHIDEOUT3_GATE; otherwise print
-- that the door needs a password. The password is two halves, one from the grunt at (29,9) and one
-- from Eto at (4,16), each guarded by its own flag so it can only be collected once, and the map's
-- ON_LOAD replays the same six setmetatile calls whenever the gate flag is set, so an opened door
-- stays open across every later entry.
--
-- The door seals the same way the Goldenrod Underground shutters do, and reading collision alone
-- says it is wide open: the gap at x=12 has collision 0 on both rows, and the opened tiles are
-- written with FALSE. What seals it is the metatile behaviour. The upper row is
-- MB_IMPASSABLE_NORTH and the lower row MB_IMPASSABLE_SOUTH, so both edges of the gap are wall
-- under IsMetatileDirectionallyImpassable (src/event_object_movement.c). Every reachability
-- answer in this suite therefore goes through the engine's rule rather than the collision bit.
--
-- Scenarios (PW_MPD_ONLY=<name> runs one, PW_MPD_SEED=<n> reseeds the mash):
--   locked    with no password the door is sealed, says so, and stays sealed.
--   password  beat both grunts for the two halves, which pay once each, then open the door and
--             walk through the gap.
--   reentry   an opened door is still open after a trip up to B2F and back.
--   continuesave  an opened door is still open after a save, a soft reset and Continue.
--   mash      a seeded mash of every button but the soft-reset chord while the door opens.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/MahoganyPasswordDoor.lua <rom>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "MahoganyPasswordDoor")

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

local BASE = tonumber(os.getenv("PW_MPD_SEED")) or 1
local ONLY = os.getenv("PW_MPD_ONLY")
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

local cases = {}

cases.locked = function()
  reseed("locked")
  stageHideout(0, false)
  if not enterB3F("locked") then return end
  dumpObjects("locked_arrival")
  F.L("  door " .. doorTiles())
  F.check("locked: the door seals the gap it is drawn across", doorSealed(), doorTiles())
  F.check("locked: collision alone would call the gap open",
    passable(GAP_X, DOOR_BOTTOM_Y) and passable(GAP_X, DOOR_TOP_Y), doorTiles())
  F.check("locked: the floor beyond the door cannot be reached", planTo(BEYOND[1], BEYOND[2]) == nil,
    at())
  if not F.check("locked: walked up to the door", talkToDoor("locked_talk"), at()) then return end
  F.check("locked: talking to a locked door does not open it", doorSealed(), doorTiles())
  F.check("locked: talking to a locked door hands out no password",
    getVar(VAR_ROCKET_PASSWORD) == 0, "password=" .. getVar(VAR_ROCKET_PASSWORD))
  F.check("locked: the gate flag is still clear", not jFlag(FLAG_HIDE_ROCKETHIDEOUT3_GATE))
  F.check("locked: control returns after the door's refusal", hasControl(), at())
  F.check("locked: the player is on a walkable tile", walkableHere(), at())
  F.shot("locked_door")
end

-- B3F is cut into regions that only connect through B2F: the stairs at (3,2) and (3,8) land in the
-- western block that holds the door, and the stairs at (29,18) land in the eastern one that holds
-- both grunts. Collecting the password and using it therefore means going back up and down the
-- other stairs, which is what this scenario walks.
cases.password = function()
  reseed("password")
  stageHideout(0, false)
  if not enterB3F("password", 3) then return end
  F.check("password: the password starts at nothing", getVar(VAR_ROCKET_PASSWORD) == 0,
    "password=" .. getVar(VAR_ROCKET_PASSWORD))

  F.check("password: fought the grunt holding the first half",
    fightNextTo(GRUNT_F[1], GRUNT_F[2], "password_gruntf",
      function() return jFlag(FLAG_GOT_PASSWORD_FROM_GRUNTF) end), at())
  local half = getVar(VAR_ROCKET_PASSWORD)
  F.check("password: the first grunt hands over one half", half == 1,
    "password=" .. half .. " flag=" .. tostring(jFlag(FLAG_GOT_PASSWORD_FROM_GRUNTF)))

  F.check("password: fought Eto for the second half",
    fightNextTo(ETO[1], ETO[2], "password_eto",
      function() return jFlag(FLAG_GOT_PASSWORD_FROM_ETO) end), at())
  F.check("password: both halves make a password of 2", getVar(VAR_ROCKET_PASSWORD) == 2,
    "password=" .. getVar(VAR_ROCKET_PASSWORD))
  F.check("password: each half is only paid once",
    jFlag(FLAG_GOT_PASSWORD_FROM_ETO) and jFlag(FLAG_GOT_PASSWORD_FROM_GRUNTF))
  F.shot("password_collected")

  -- back up to B2F and down the western stairs, the only way to the door
  if not F.check("password: went back up to B2F", warp(GROUP, MAP_B2F, 1, "password_up"), at()) then
    return
  end
  settle(2000)
  if not enterB3F("password_west", 0) then return end
  F.check("password: the door is still sealed before anyone talks to it", doorSealed(), doorTiles())
  if not F.check("password: walked back to the door", talkToDoor("password_talk"), at()) then return end
  F.check("password: the password opens the door", not doorSealed(), doorTiles())
  F.check("password: opening the door sets the gate flag", jFlag(FLAG_HIDE_ROCKETHIDEOUT3_GATE))
  F.check("password: the floor beyond the door can now be reached",
    planTo(BEYOND[1], BEYOND[2]) ~= nil, at())
  F.check("password: walked through the open door", walkTo(BEYOND[1], BEYOND[2], "password_through"),
    at())
  F.check("password: control returns past the door", hasControl(), at())
  F.check("password: the player is on a walkable tile", walkableHere(), at())
  F.shot("password_through")

  -- talking to an open door says nothing and changes nothing
  local tiles = doorTiles()
  if talkToDoor("password_again") then
    F.check("password: talking to an open door changes nothing",
      doorTiles() == tiles and not doorSealed(), doorTiles())
    F.check("password: control returns after talking to an open door", hasControl(), at())
  end
end

cases.reentry = function()
  reseed("reentry")
  stageHideout(2, true)
  if not enterB3F("reentry") then return end
  F.check("reentry: an opened door is rebuilt open by ON_LOAD", not doorSealed(), doorTiles())
  if not F.check("reentry: walked through the open door",
      walkTo(BEYOND[1], BEYOND[2], "reentry_through"), at()) then return end
  -- out to B2F by the stairs the player came down, and back
  if not F.check("reentry: went up to B2F", warp(GROUP, MAP_B2F, 1, "reentry_up"), at()) then return end
  settle(2000)
  F.check("reentry: B2F is where the stairs lead", onB2F(), at())
  if not enterB3F("reentry_back") then return end
  F.check("reentry: the door is still open on the way back in", not doorSealed(), doorTiles())
  F.check("reentry: the gate flag survives the trip", jFlag(FLAG_HIDE_ROCKETHIDEOUT3_GATE))
  F.check("reentry: the floor beyond the door is still reachable",
    planTo(BEYOND[1], BEYOND[2]) ~= nil, at())
  F.check("reentry: control returns on re-entry", hasControl(), at())
  F.shot("reentry_back")
end

cases.continuesave = function()
  reseed("continuesave")
  stageHideout(2, true)
  if not enterB3F("continuesave") then return end
  if not F.check("continuesave: walked through the open door",
      walkTo(BEYOND[1], BEYOND[2], "continuesave_through"), at()) then return end
  local sx, sy = F.pos()
  F.check("continuesave: saved past the open door", driveSave() == "done", at())
  softReset(); F.idle(60)
  F.check("continuesave: continued to the field", F.boot(nil, true))
  settle(2500)
  local x, y = F.pos()
  F.check("continuesave: Continue comes back on the same tile",
    onB3F() and x == sx and y == sy, string.format("%s, saved at (%d,%d)", at(), sx, sy))
  F.check("continuesave: the door is still open after Continue", not doorSealed(), doorTiles())
  F.check("continuesave: the player is not sealed in behind the door",
    planTo(TALK_FROM[1], TALK_FROM[2]) ~= nil, at())
  F.check("continuesave: the player is on a walkable tile", walkableHere(), at())
  F.check("continuesave: control returns after Continue", hasControl(), at())
  F.shot("continuesave_after")
end

cases.mash = function()
  reseed("mash")
  stageHideout(2, false)
  if not enterB3F("mash") then return end
  if not F.check("mash: walked up to the door", walkTo(TALK_FROM[1], TALK_FROM[2], "mash_walk"),
      at()) then return end
  F.face("Up"); F.press("A", 2)
  mash(420)
  if F.reportCrash("mash") then
    F.check("mash: no crash screen while the door opens", false, at())
    return
  end
  local back = false
  for _ = 1, 20 do
    F.dismiss(10); settle(2500)
    if hasControl() then back = true; break end
    F.press("B", 2); F.idle(20)
  end
  F.check("mash: control returns after a mashed door", back, at())
  F.check("mash: the player is still on B3F", onB3F(), at())
  F.check("mash: the player is on a walkable tile", walkableHere(), at())
  F.check("mash: the door's tiles agree with its flag",
    jFlag(FLAG_HIDE_ROCKETHIDEOUT3_GATE) == (not doorSealed()),
    string.format("flag=%s %s", tostring(jFlag(FLAG_HIDE_ROCKETHIDEOUT3_GATE)), doorTiles()))
  F.check("mash: no crash screen through the mash", not F.crashScreen(), at())
  F.shot("mash_end")
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot", false); F.finish(); return end
  F.w16(F.sb2() + S.SaveBlock2.optionsU16, (F.r16(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | 3)
  -- a trainer refuses to battle a player with no Pokemon ("Hold on! You don't have a single
  -- POKEMON with you!"), and the password is paid out by two trainer scripts, so the debug menu
  -- puts one in the party first
  F.dbg(); F.idle(30); F.bOut(4)
  F.dbg(); F.sel(3); F.sel(1); F.idle(20); F.spin(sdigits(4)); F.idle(20); F.spin(0, 1, 0); F.idle(60); F.bOut(4)
  F.check("setup: one Pokemon in the party", F.r8(S.gPartiesCount) == 1,
    "party=" .. F.r8(S.gPartiesCount))
  for _, name in ipairs({ "locked", "password", "reentry", "continuesave", "mash" }) do
    if not ONLY or ONLY == name then cases[name]() end
  end
  F.finish()
end)

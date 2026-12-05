-- Mauville Gym's beam barriers, switched for real.
--
-- Wattson's gym is four floor switches and two complete barrier layouts. Standing on a switch runs
-- its coord event (data/maps/MauvilleCity_Gym/scripts.inc): the script refuses if
-- VAR_MAUVILLE_GYM_STATE already names that switch or the gym is beaten, otherwise it records the
-- switch in the var and runs MauvilleGymSetDefaultBarriers and MauvilleGymPressSwitch
-- (src/field_specials.c), which walk the barrier block and swap every green and red beam between
-- its on and off metatile, impassable bit included. The press then toggles
-- FLAG_MAUVILLE_GYM_BARRIERS_STATE, and the map's ON_LOAD rebuilds the whole block from that flag
-- and the var on every entry, so the barriers are not in the save as tiles: they are rebuilt from
-- two numbers each time the map loads.
--
-- That is what can break quietly. The suite therefore never trusts what the map file draws: it
-- reads the live map grid, hashes the whole barrier block, and compares the hash across a press,
-- an exit and re-entry, and a save and Continue. It also asks the grid itself whether Wattson is
-- reachable from the door rather than assuming which layout opens the route.
--
-- Scenarios (PW_MGB_ONLY=<name> runs one, PW_MGB_SEED=<n> reseeds the mash):
--   flip      the route to Wattson is shut on arrival, the switch at (4,12) opens it, the switch
--             at (3,9) shuts it again, and standing on the same switch twice does nothing.
--   rebuild   press a switch, leave by the gym door and come back: ON_LOAD has to rebuild the
--             same barriers, not the default ones.
--   continuesave  press a switch, save, soft reset and Continue.
--   defeated  with the gym beaten the puzzle is deactivated: every beam is down, the route is
--             open and the switches do nothing.
--   mash      a seeded mash of every button but the soft-reset chord while a switch is pressed.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/MauvilleGymBeamSwitches.lua <rom>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "MauvilleGymBeamSwitches")

local HUB_GROUP = 100
local CONTEXT_SHUTDOWN = 2
local GYM_GROUP, GYM_MAP = 10, 0
local CITY_GROUP, CITY_MAP = 0, 2
local DOOR = { 4, 20 }
local WATTSON = { 5, 3 }
local VAR_MAUVILLE_GYM_STATE = 0x4093
local FLAG_MAUVILLE_GYM_BARRIERS_STATE = 0x63
local FLAG_DEFEATED_MAUVILLE_GYM = 0x4F2
-- the block MauvilleGymSetDefaultBarriers walks, plus the rows the door and Wattson sit in
local BX0, BX1, BY0, BY1 = 0, 9, 2, 20
local SWITCHES = { { 0, 15 }, { 4, 12 }, { 3, 9 }, { 8, 9 } }

local BASE = tonumber(os.getenv("PW_MGB_SEED")) or 1
local ONLY = os.getenv("PW_MGB_ONLY")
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
local function varAddr(id) return F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2 end
local function getVar(id) return F.r16(varAddr(id)) end
local function flag(id, on)
  local a, b = F.sb1() + S.SaveBlock1.flags + (id >> 3), 1 << (id & 7)
  if on ~= nil then
    local v = F.r8(a)
    F.w8(a, on and (v | b) or (v & ~b))
  end
  return (F.r8(a) & b) ~= 0
end

local function gridW() return F.r32(S.gBackupMapLayout) end
local function gridEntry(x, y)
  local p = F.r32(S.gBackupMapLayout + 8)
  if p < 0x02000000 then return 0x03FF end
  return F.r16(p + 2 * ((y + 7) * gridW() + (x + 7)))
end
local function metatileAt(x, y) return gridEntry(x, y) & 0x3FF end
local function passable(x, y)
  if x < BX0 or x > BX1 or y < 0 or y > BY1 then return false end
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

-- One string for the whole barrier block: metatile and impassable bit of every tile. Two layouts
-- that differ anywhere differ here, and a rebuild that lost a beam shows up as a different hash.
local function isSwitchTile(x, y)
  for _, sw in ipairs(SWITCHES) do if sw[1] == x and sw[2] == y then return true end end
  return false
end
local function blockState(skipSwitches)
  local out = {}
  for y = BY0, BY1 do
    for x = BX0, BX1 do
      if not (skipSwitches and isSwitchTile(x, y)) then
        out[#out + 1] = string.format("%03X%d", metatileAt(x, y), passable(x, y) and 0 or 1)
      end
    end
  end
  return table.concat(out, "")
end
local function blockTag(s)
  local h = 2166136261
  for i = 1, #s do h = ((h ~ s:byte(i)) * 16777619) & 0xFFFFFFFF end
  return string.format("%08X", h)
end

-- Can the door reach a tile with the beams as they stand? Objects are not walls here: the gym's
-- trainers move, and a route that only an NPC blocks is still a route.
local function reaches(fromX, fromY, tx, ty)
  local seen = { [fromY * 64 + fromX] = true }
  local q, head = { { fromX, fromY } }, 1
  while head <= #q do
    local c = q[head]; head = head + 1
    if c[1] == tx and c[2] == ty then return true end
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
      local nx, ny = c[1] + d[1], c[2] + d[2]
      if passable(nx, ny) and not seen[ny * 64 + nx] then
        seen[ny * 64 + nx] = true
        q[#q + 1] = { nx, ny }
      end
    end
  end
  return false
end
local function routeToWattson() return reaches(DOOR[1], DOOR[2], WATTSON[1], WATTSON[2]) end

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

-- The five gym trainers stand in the corridors, so a plan that walks through one stalls; the
-- planner treats their tiles as walls and replans after every battle.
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
      local blocked = (nx == DOOR[1] and ny == DOOR[2]) or (nx == DOOR[1] + 1 and ny == DOOR[2])
      if passable(nx, ny) and prev[key] == nil and not objectAt(nx, ny)
        and (key == goal or not blocked) then
        prev[key] = { c[1], c[2], d[3], nx, ny }
        q[#q + 1] = { nx, ny }
      end
    end
  end
  return nil
end

local function walkTo(tx, ty, tag)
  for _ = 1, 20 do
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
    F.L(string.format("  walk %s: stopped at (%d,%d), replanning for (%d,%d)", tag, nx, ny, tx, ty))
  end
  local x, y = F.pos()
  return x == tx and y == ty
end

-- Pressing a switch is standing on it, so the player has to step off before it can be pressed
-- again. The step off is to whichever neighbour is open.
local function stepOff(tag)
  for _, d in ipairs(DIRS) do
    local x, y = F.pos()
    local nx, ny = x + d[1], y + d[2]
    if passable(nx, ny) and not objectAt(nx, ny) and walkStep(d[3]) then
      settle(1500)
      return true
    end
  end
  F.L("  " .. tag .. ": nowhere to step off to from " .. at())
  return false
end

local function pressSwitch(n, tag)
  local sw = SWITCHES[n]
  if not walkTo(sw[1], sw[2], tag) then
    F.check(string.format("%s: reached switch %d at (%d,%d)", tag, n, sw[1], sw[2]), false, at())
    F.shot(tag .. "_stuck")
    return false
  end
  settle(2500)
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

-- The gym door is a south arrow warp: TryArrowWarp fires only while the player stands on the tile
-- and holds Down (src/field_control_avatar.c).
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

local cases = {}

cases.flip = function()
  reseed("flip")
  if not enterGym("flip") then return end
  F.check("flip: the gym starts on switch state 0", getVar(VAR_MAUVILLE_GYM_STATE) == 0,
    "var=" .. getVar(VAR_MAUVILLE_GYM_STATE))
  F.check("flip: the route to Wattson is shut on arrival", not routeToWattson(), at())
  local before = blockState()
  local beamsBefore = blockState(true)
  F.L("  block " .. blockTag(before))
  F.shot("flip_arrival")

  if not pressSwitch(2, "flip_s2") then return end
  F.check("flip: the switch at (4,12) is recorded in the state var",
    getVar(VAR_MAUVILLE_GYM_STATE) == 2, "var=" .. getVar(VAR_MAUVILLE_GYM_STATE))
  F.check("flip: the press toggles the barrier state flag", flag(FLAG_MAUVILLE_GYM_BARRIERS_STATE))
  F.check("flip: the press changes the beams, not just the switch tiles",
    blockState(true) ~= beamsBefore, blockTag(beamsBefore) .. " -> " .. blockTag(blockState(true)))
  F.check("flip: the press opens the route to Wattson", routeToWattson(), at())
  F.check("flip: the player is not left standing in a beam", walkableHere(), at())
  F.check("flip: control returns after the press", hasControl(), at())
  F.shot("flip_after_s2")

  -- standing on the same switch again is refused by the script, so nothing may move
  if not stepOff("flip_off") then return end
  local beforeRepeat = blockState()
  if not pressSwitch(2, "flip_s2_again") then return end
  F.check("flip: standing on the same switch again changes nothing",
    blockState() == beforeRepeat and getVar(VAR_MAUVILLE_GYM_STATE) == 2
    and flag(FLAG_MAUVILLE_GYM_BARRIERS_STATE),
    string.format("%s -> %s var=%d", blockTag(beforeRepeat), blockTag(blockState()),
      getVar(VAR_MAUVILLE_GYM_STATE)))

  if not pressSwitch(3, "flip_s3") then return end
  F.check("flip: the switch at (3,9) is recorded in the state var",
    getVar(VAR_MAUVILLE_GYM_STATE) == 3, "var=" .. getVar(VAR_MAUVILLE_GYM_STATE))
  F.check("flip: the second press toggles the barrier state flag back",
    not flag(FLAG_MAUVILLE_GYM_BARRIERS_STATE))
  F.check("flip: the second press shuts the route to Wattson again", not routeToWattson(), at())
  -- the four switch tiles themselves differ, since MauvilleGymPressSwitch leaves the one stood on
  -- pressed and raises the other three; the beams have to be back where they started
  F.check("flip: the beams are back to the layout they started in", blockState(true) == beamsBefore,
    blockTag(beamsBefore) .. " vs " .. blockTag(blockState(true)))
  F.check("flip: the player is still on a walkable tile", walkableHere(), at())
  F.shot("flip_after_s3")
end

cases.rebuild = function()
  reseed("rebuild")
  if not enterGym("rebuild") then return end
  local fresh = blockState(true)
  F.check("rebuild: the route starts shut", not routeToWattson(), blockTag(fresh))
  if not pressSwitch(2, "rebuild_press") then return end
  local pressed = blockState(true)
  F.check("rebuild: the press opened the route", routeToWattson(), blockTag(pressed))

  if not F.check("rebuild: left the gym by its door", leaveByDoor("rebuild_out"), at()) then
    F.shot("rebuild_stuck")
    return
  end
  F.check("rebuild: the door leads back to Mauville City",
    F.grp() == CITY_GROUP and F.mapn() == CITY_MAP, at())
  -- Mauville City's own ON_TRANSITION clears FLAG_MAUVILLE_GYM_BARRIERS_STATE and sets
  -- VAR_MAUVILLE_GYM_STATE back to 0, exactly as pokeemerald's does, so stepping outside is what
  -- resets this puzzle. The gym is then rebuilt from those two numbers on the way back in.
  F.check("rebuild: stepping out into the city resets the puzzle state",
    getVar(VAR_MAUVILLE_GYM_STATE) == 0 and not flag(FLAG_MAUVILLE_GYM_BARRIERS_STATE),
    string.format("var=%d alt=%s", getVar(VAR_MAUVILLE_GYM_STATE),
      tostring(flag(FLAG_MAUVILLE_GYM_BARRIERS_STATE))))
  if not enterGym("rebuild_back") then return end
  F.check("rebuild: ON_LOAD rebuilds the default barriers after the reset",
    blockState(true) == fresh, blockTag(fresh) .. " vs " .. blockTag(blockState(true)))
  F.check("rebuild: the route to Wattson is shut again", not routeToWattson(), at())
  F.check("rebuild: the switches are all raised again on re-entry",
    metatileAt(SWITCHES[2][1], SWITCHES[2][2]) == metatileAt(SWITCHES[3][1], SWITCHES[3][2]),
    string.format("s2=%03X s3=%03X", metatileAt(SWITCHES[2][1], SWITCHES[2][2]),
      metatileAt(SWITCHES[3][1], SWITCHES[3][2])))
  F.check("rebuild: the player walks in onto a walkable tile", walkableHere(), at())
  F.check("rebuild: control returns on re-entry", hasControl(), at())
  F.shot("rebuild_back")

  -- and pressing again after the reset works the same way it did the first time
  if not pressSwitch(2, "rebuild_again") then return end
  F.check("rebuild: the switch still opens the route after a reset",
    routeToWattson() and blockState(true) == pressed,
    blockTag(pressed) .. " vs " .. blockTag(blockState(true)))
end

cases.continuesave = function()
  reseed("continuesave")
  if not enterGym("continuesave") then return end
  if not pressSwitch(2, "continuesave_press") then return end
  local pressed = blockState()
  local sx, sy = F.pos()
  F.check("continuesave: saved on the pressed switch", driveSave() == "done", at())
  softReset(); F.idle(60)
  F.check("continuesave: continued to the field", F.boot(nil, true))
  settle(2000)
  local x, y = F.pos()
  F.check("continuesave: Continue comes back on the same tile",
    inGym() and x == sx and y == sy, string.format("%s, saved at (%d,%d)", at(), sx, sy))
  F.check("continuesave: Continue rebuilds the same barriers", blockState() == pressed,
    blockTag(pressed) .. " vs " .. blockTag(blockState()))
  F.check("continuesave: the route to Wattson is still open after Continue", routeToWattson(), at())
  F.check("continuesave: the player is on a walkable tile", walkableHere(), at())
  F.check("continuesave: control returns after Continue", hasControl(), at())
  F.shot("continuesave_after")
end

cases.defeated = function()
  reseed("defeated")
  if not enterGym("defeated") then return end
  flag(FLAG_DEFEATED_MAUVILLE_GYM, true)
  -- the puzzle is only deactivated by ON_LOAD, which means on the next entry
  if not F.check("defeated: left the gym by its door", leaveByDoor("defeated_out"), at()) then return end
  if not enterGym("defeated_back") then return end
  F.check("defeated: a beaten gym opens the route to Wattson", routeToWattson(), at())
  local down = blockState()
  F.check("defeated: every switch tile is still stood on freely",
    passable(SWITCHES[2][1], SWITCHES[2][2]) and passable(SWITCHES[3][1], SWITCHES[3][2]), at())
  if not pressSwitch(2, "defeated_press") then return end
  F.check("defeated: the switches do nothing once the gym is beaten",
    blockState() == down and getVar(VAR_MAUVILLE_GYM_STATE) == 0,
    string.format("%s vs %s var=%d", blockTag(down), blockTag(blockState()),
      getVar(VAR_MAUVILLE_GYM_STATE)))
  F.check("defeated: control returns", hasControl(), at())
  F.shot("defeated_back")
end

cases.mash = function()
  reseed("mash")
  if not enterGym("mash") then return end
  local sw = SWITCHES[2]
  if not walkTo(sw[1], sw[2] + 1, "mash_approach") then
    F.check("mash: reached the tile below the switch", false, at())
    return
  end
  for _ = 1, 40 do
    joypad.set({ Up = true }); emu.frameadvance()
    local x, y = F.pos()
    if x == sw[1] and y == sw[2] then break end
  end
  joypad.set({})
  mash(420)
  if F.reportCrash("mash") then
    F.check("mash: no crash screen while the switch is pressed", false, at())
    return
  end
  local back = false
  for _ = 1, 20 do
    F.dismiss(10); settle(2000)
    if hasControl() then back = true; break end
    F.press("B", 2); F.idle(20)
  end
  F.check("mash: control returns after a mashed press", back, at())
  F.check("mash: the player is still in the gym", inGym(), at())
  F.check("mash: the player is on a walkable tile", walkableHere(), at())
  F.check("mash: the barriers agree with the state the mash left behind",
    (getVar(VAR_MAUVILLE_GYM_STATE) == 2) == flag(FLAG_MAUVILLE_GYM_BARRIERS_STATE),
    string.format("var=%d alt=%s", getVar(VAR_MAUVILLE_GYM_STATE),
      tostring(flag(FLAG_MAUVILLE_GYM_BARRIERS_STATE))))
  F.check("mash: no crash screen through the mash", not F.crashScreen(), at())
  F.shot("mash_end")
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot", false); F.finish(); return end
  F.w16(F.sb2() + S.SaveBlock2.optionsU16, (F.r16(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | 3)
  for _, name in ipairs({ "flip", "rebuild", "continuesave", "defeated", "mash" }) do
    if not ONLY or ONLY == name then cases[name]() end
  end
  F.finish()
end)

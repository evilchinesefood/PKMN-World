-- `TryStartMatchCall` sits OUTSIDE the forced-movement guard in `TryStartStepCountScript`
-- (src/field_control_avatar.c: the `if (!(gPlayerAvatar.flags & PLAYER_AVATAR_FLAG_FORCED_MOVE)
-- && !MetatileBehavior_IsForcedMovementTile(...))` block closes before it), so on paper a random
-- trainer call can start on a tile the player did not choose to stand on and cannot stop on. It
-- can also start while the player is on a bike, where the avatar runs a different state machine.
-- Neither had been played: every Match Call suite before this one paced a plain walkable row on
-- foot.
--
-- A. Ice Path B2F (94,9). Each pressed direction becomes a slide of several tiles and every slid
--    tile runs the step hook. Measured: 220 slid tiles, zero rings -- and that is the finding, not
--    a gap. Every ice tile in this game is on a cave floor, and the Ice Path is
--    MAP_TYPE_UNDERGROUND, which `Overworld_MapTypeAllowsTeleportAndFly` refuses (it passes only
--    ROUTE, TOWN, OCEAN_ROUTE and CITY), so `MapAllowsMatchCall` turns the roll down on every one
--    of those tiles. The forced-move path is dead for Match Call because the one terrain that uses
--    it is dead for Match Call. The suite plays the slides and asserts both halves: that the map
--    really is a type calls are refused on, and that no call rang.
-- B. Route 110's warp-free row on the MACH BIKE, used out of the Bag by real input. Here calls do
--    ring. Each must play out, hand control back, and leave the player still on the bike: a call
--    that silently dismounted them would be a visible change of state.
--
-- Wild battles are held off in both segments (VAR_REPEL_STEP_COUNT topped up) because the
-- call-versus-battle race is MatchCallRacesBattlesAndDoors' job; this suite isolates the terrain.
-- Only the ten-RTC-minute clock gate is stood down; the 30%/60% roll, MapAllowsMatchCall and the
-- trainer selection run untouched, and a Lightning Rod Rhyhorn lead doubles the roll.
--
-- Oracle: StartMatchCall's own ExecuteMatchCall task live in gTasks, not "the controls are
-- locked", which a slide also reads as.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/MatchCallOnIceAndBike.lua <rom>
--      --out <dir> --timeout 1800 [--env PW_MCIB_SEED=<n>]

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "MatchCallOnIceAndBike"
local F = require("lib").new(S, CASE)
local RUN_ICE = CASE ~= "MatchCallOnBike"
local RUN_BIKE = CASE ~= "MatchCallOnIce"

local HUB = 100
local ICE_PATH_B2F, ICE_WARP = { 94, 9 }, 1           -- a probe measured a ten-tile slide from here
local ROUTE110, ROUTE110_WARP = { 0, 25 }, 1
local ROUTE110_ROW = { 2, 35, 69 }                    -- the warp-free row MatchCallRacesBattlesAndDoors paces
local ITEM_MACH_BIKE = 707
local FLAG_HAS_MATCH_CALL = 0x12F
local FLAG_ADDED_MATCH_CALL_TO_POKENAV = 0x130
local TRAINER_REGISTERED_FLAGS_START = 0x15C
local FLAG_SYS_POKENAV_GET = 0x94A
local FLAG_BADGE01_GET = 0x94F
local FLAG_SYS_POKEMON_GET, FLAG_OPENED_START_MENU = 0x948, 0xDC7
local REGISTERED = { 0, 1, 2, 3, 4 }
local CONTEXT_RUNNING = 0
local USM_ICO_BAG = 2
local VAR_REPEL_STEP_COUNT = 0x4021
local MAP_TYPE_UNDERGROUND = 4
local MAPHEADER_MAPTYPE = 0x18   -- symbols.lua's MapHeader table stops short of it
local PLAYER_AVATAR_FLAG_MACH_BIKE = 1 << 1
local PLAYER_AVATAR_FLAG_ACRO_BIKE = 1 << 2
local PLAYER_AVATAR_FLAG_FORCED_MOVE = 1 << 6
local ICE_STEPS = tonumber(os.getenv("PW_MCIB_ICE_STEPS") or "") or 220
local BIKE_STEPS = tonumber(os.getenv("PW_MCIB_BIKE_STEPS") or "") or 220

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function flagAddr(id) return F.sb1() + S.SaveBlock1.flags + id // 8, id % 8 end
local function flagGet(id) local a, b = flagAddr(id); return (F.r8(a) >> b) & 1 == 1 end
local function flagSet(id) local a, b = flagAddr(id); F.w8(a, F.r8(a) | (1 << b)) end
local function dg(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function warp(m, w, tag)
  local gh, gt, go = dg(m[1]); local mh, mt, mo = dg(m[2]); local wh, wt, wo = dg(w)
  return F.warpTo(gh, gt, go, mh, mt, mo, wh, wt, wo, m[1], m[2], tag)
end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function ringing()
  for i = 0, S.Task.count - 1 do
    local t = S.gTasks + i * S.Task.stride
    if F.r8(t + S.Task.isActive) ~= 0 and (F.r32(t + S.Task.func) & ~1) == (S.ExecuteMatchCall & ~1) then
      return true
    end
  end
  return false
end
local function openClockGate() F.w32(S.sMatchCallState, 0x7FFFFF00) end
local function varAddr(id) return F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2 end
local function topRepel() F.w16(varAddr(VAR_REPEL_STEP_COUNT), 250) end
local function avatarFlags() return F.r8(S.gPlayerAvatar) end
local function onBike()
  return avatarFlags() & (PLAYER_AVATAR_FLAG_MACH_BIKE | PLAYER_AVATAR_FLAG_ACRO_BIKE) ~= 0
end
-- Mid-slide is the avatar's own PLAYER_AVATAR_FLAG_FORCED_MOVE, the very bit the guard above
-- TryStartMatchCall tests; a position drift with nothing pressed is the same thing seen from
-- outside, and is kept as the second reading.
local function forcedMove() return avatarFlags() & PLAYER_AVATAR_FLAG_FORCED_MOVE ~= 0 end
local function drifting()
  if forcedMove() then return true end
  local x0, y0 = F.pos()
  F.idle(2)
  local x1, y1 = F.pos()
  return x0 ~= x1 or y0 ~= y1
end

local rings, slidRings = 0, 0

local function answer(tag, steps, wasSliding)
  rings = rings + 1
  if wasSliding then slidRings = slidRings + 1 end
  F.idle(90)
  F.shot(tag .. "_ring" .. rings)
  F.L(string.format("  %s: RANG after %d steps at %s (mid-slide=%s)", tag, steps, where(), tostring(wasSliding)))
  for _ = 1, 400 do
    if hasControl() then break end
    if F.reportCrash(tag .. "_call") then return false end
    F.press("A", 2); F.idle(20)
  end
  for _ = 1, 60 do
    if hasControl() then break end
    F.press("B", 2); F.idle(16)
  end
  return hasControl()
end

-- Pace a map by pressing a direction and letting whatever happens happen. On ice the press buys
-- several tiles; on a bike it buys one fast one. Either way a tile that moved is a step.
local function pace(tag, maxSteps, dirs, row, rehome)
  local g, m = F.grp(), F.mapn()
  local steps, i, homes, rowDir = 0, 0, 0, "Right"
  for _ = 1, maxSteps * 10 do
    if steps >= maxSteps then return steps, "done" end
    openClockGate()
    topRepel()
    if F.reportCrash(tag) then return steps, "crash" end
    if ringing() then
      if not answer(tag, steps, drifting()) then return steps, "stuck-call" end
    end
    if not F.ow() then
      for _ = 1, 600 do if F.ow() then break end; F.idle(2) end
      if not F.ow() then return steps, "stuck-offield" end
    end
    if F.grp() ~= g or F.mapn() ~= m then
      -- A slide can end on a ladder. That is the Ice Path working, not a fault: go back and keep
      -- sliding rather than ending the segment four tiles in.
      if not rehome then return steps, "left-map" end
      homes = homes + 1
      if homes > 40 or not rehome() then return steps, "left-map" end
      for _ = 1, 40 do if hasControl() then break end; F.press("B", 2); F.idle(16) end
    end
    if not hasControl() then F.press("B", 2); F.idle(20)
    else
      local dir
      if row then
        -- Keep going the same way until an end of the row or a wall turns the ride round. Picking
        -- the direction afresh each step just rocks the player between two tiles.
        local x, y = F.pos()
        if y ~= row[3] then dir = (y > row[3]) and "Up" or "Down"
        else
          if x <= row[1] then rowDir = "Right" elseif x >= row[2] then rowDir = "Left" end
          dir = rowDir
        end
      else
        i = i + 1
        dir = dirs[(i % #dirs) + 1]
      end
      local x0, y0 = F.pos()
      F.step(dir)
      F.idle(4)
      local x1, y1 = F.pos()
      if x0 ~= x1 or y0 ~= y1 then
        steps = steps + 1
      elseif row then
        rowDir = (rowDir == "Left") and "Right" or "Left"
      else
        i = i + 1
      end
    end
  end
  return steps, "ranout"
end

local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  F.idle(20)
end
local function createMon(species, level)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for _ = 1, 4 do le16(b, 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function additem(id, n)
  local b = { 0x44 }; le16(b, id); le16(b, n or 1); b[#b + 1] = 0x02
  runScript(b)
end
local function registrations()
  local t = {}
  for _, i in ipairs(REGISTERED) do t[#t + 1] = flagGet(TRAINER_REGISTERED_FLAGS_START + i) and "1" or "0" end
  return table.concat(t)
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  createMon(111, 50)                               -- Rhyhorn: Lightning Rod doubles the call roll
  for i = 0, 4 do flagSet(FLAG_BADGE01_GET + i) end
  for _, f in ipairs({ FLAG_SYS_POKENAV_GET, FLAG_HAS_MATCH_CALL, FLAG_ADDED_MATCH_CALL_TO_POKENAV,
                       FLAG_SYS_POKEMON_GET, FLAG_OPENED_START_MENU }) do flagSet(f) end
  for _, i in ipairs(REGISTERED) do flagSet(TRAINER_REGISTERED_FLAGS_START + i) end
  F.w8(F.sb2() + S.SaveBlock2.introDoneBits, F.r8(F.sb2() + S.SaveBlock2.introDoneBits) | 7)
  F.dbg(); F.sel(3); F.sel(0); F.idle(20)
  F.spin(7, 1, 2); F.idle(20); F.press("A", 2); F.idle(60)
  F.bOut(5)
  for _ = 1, 10 do if F.ensureFree() then break end F.press("B", 3); F.idle(30) end

  -- A. Ice.
  if RUN_ICE then
    local function rehomeIce() return warp(ICE_PATH_B2F, ICE_WARP, "icepath_again") end
    F.check("ice: warped onto Ice Path B2F", warp(ICE_PATH_B2F, ICE_WARP, "icepath"), where())
    for _ = 1, 40 do if hasControl() then break end; F.press("B", 2); F.idle(16) end
    local regsA = registrations()
    local stepsA, verdictA = pace("ice", ICE_STEPS, { "Left", "Down", "Right", "Up" }, nil, rehomeIce)
    for _ = 1, 60 do if hasControl() then break end; F.press("B", 2); F.idle(20) end
    F.L(string.format("  ice: %d slid tiles, %d rings (%d mid-slide), verdict %s at %s",
      stepsA, rings, slidRings, verdictA, where()))
    F.shot("ice_after")
    F.check("ice: the slide walk was never cut short by a crash or a stuck scene",
      verdictA == "done", verdictA .. " after " .. stepsA .. " tiles at " .. where())
    F.check("ice: the player really slid, many tiles at a time", stepsA >= ICE_STEPS,
      "slid tiles=" .. stepsA)
    F.check("ice: the Ice Path is a map type Match Call refuses",
      F.r8(S.gMapHeader + MAPHEADER_MAPTYPE) == MAP_TYPE_UNDERGROUND,
      "mapType=" .. F.r8(S.gMapHeader + MAPHEADER_MAPTYPE))
    F.check("ice: no call rang on a cave floor, however long the slides", rings == 0,
      "rings=" .. rings .. " mid-slide=" .. slidRings)
    F.check("ice: control is on the field after the slides", hasControl(), where())
    F.check("ice: registrations unchanged", registrations() == regsA, registrations())
  end

  -- B. Bike. Register the MACH BIKE to Select through the Bag and mount it with a real press.
  if RUN_BIKE then
    if F.keyItemSlot(ITEM_MACH_BIKE) < 0 then additem(ITEM_MACH_BIKE, 1) end
    local slot = F.keyItemSlot(ITEM_MACH_BIKE)
    if not F.check("bike: the MACH BIKE is in the Key Items pocket", slot >= 0, "slot " .. slot) then
      F.finish(); return
    end
    F.check("bike: warped onto Route 110", warp(ROUTE110, ROUTE110_WARP, "route110"), where())
    for _ = 1, 40 do if hasControl() then break end; F.press("B", 2); F.idle(16) end
    -- Mount by using the bike out of the Bag, not by registering it to Select: the item submenu's
    -- first entry is USE, so this is one A press fewer and nothing depends on where REGISTER sits.
    F.press("Start", 2); F.idle(60)
    if F.selectStartIcon(USM_ICO_BAG) then
      F.press("A", 2); F.idle(120)
      F.press("Left", 2); F.idle(40)
      for _ = 1, slot do F.press("Down", 2); F.idle(14) end
      F.press("A", 2); F.idle(50)
      F.press("A", 2); F.idle(120)
    end
    for _ = 1, 40 do if hasControl() then break end; F.press("B", 2); F.idle(16) end
    F.check("bike: the player is on the bike", onBike(), string.format("avatar flags=0x%02X", avatarFlags()))
    F.shot("bike_mounted")

    local ringsBefore, regsB = rings, registrations()
    local stepsB, verdictB = pace("bike", BIKE_STEPS, { "Right", "Left" }, ROUTE110_ROW)
    for _ = 1, 60 do if hasControl() then break end; F.press("B", 2); F.idle(20) end
    F.L(string.format("  bike: %d steps, %d rings here, verdict %s at %s, flags=0x%02X",
      stepsB, rings - ringsBefore, verdictB, where(), avatarFlags()))
    F.shot("bike_after")
    F.check("bike: the ride was never cut short by a crash or a stuck scene",
      verdictB == "done", verdictB .. " after " .. stepsB .. " steps at " .. where())
    F.check("bike: calls rang while cycling", rings - ringsBefore > 0, "rings=" .. (rings - ringsBefore))
    F.check("bike: the player is still on the bike after the calls",
      onBike(), string.format("avatar flags=0x%02X", avatarFlags()))
    F.check("bike: control is on the field after the ride", hasControl(), where())
    F.check("bike: registrations unchanged", registrations() == regsB, registrations())
  end
  F.finish()
end)

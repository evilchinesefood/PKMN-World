-- A random Match Call rolls on the player's own tenth step, so the step it lands on can be the
-- step that also starts a wild battle or fires a warp. Both races are real and neither had been
-- played: `PhoneMatchCallRegions` and `MatchCallSafariZonesRefuse` both top `VAR_REPEL_STEP_COUNT`
-- up and pace a row the layout shows is clear of warps, precisely so nothing interrupts the
-- pacing. This suite removes both guards and keeps walking.
--
-- A. Route 110 tall grass with NO Repel. Encounters and calls compete for the same step for 300
--    steps. Every battle is fled on the spot and the walk resumes; a call that rings must still
--    play out and give control back, and no battle may leave the field locked.
-- B. Mossdeep City's Pokemon Center doorstep. The player steps onto the door warp and back out of
--    the Center for 200 steps, with the clock gate held open the whole way. No call may ring, and
--    that is the point: `ProcessPlayerFieldInput` runs `TryStartWarpEventScript` BEFORE
--    `TryStartStepCountScript` (src/field_control_avatar.c:724 and :728), so a step that lands on
--    a warp tile returns on the warp and never reaches the roll -- the counter is not even
--    advanced, so no roll is lost either. The other half of this walk is inside the Center, where
--    MAP_TYPE_INDOOR fails Overworld_MapTypeAllowsTeleportAndFly. The ring-on-the-warp-frame race
--    is therefore not reachable from the field at all, and 199 map loads prove it rather than
--    assume it.
--
-- The trigger is the real one, TryStartMatchCall on the tenth step. Only the ten-RTC-minute clock
-- gate is stood down (sMatchCallState.minutes held above the local time), exactly as
-- MatchCallSafariZonesRefuse does it; the 30%/60% roll, the map test and the trainer selection run
-- untouched, and a Lightning Rod Rhyhorn lead doubles the roll.
--
-- Oracle: StartMatchCall's own ExecuteMatchCall task for a ring (not "the field controls are
-- locked", which a battle and a warp both read as). Plus no crash screen, control back on the
-- field, a walkable field, and money and the five registrations unchanged across each segment.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/MatchCallRacesBattlesAndDoors.lua <rom>
--      --out <dir> --timeout 1800 [--env PW_MCRACE_SEED=<n>]

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(require("symbols"), "MatchCallRacesBattlesAndDoors")

local HUB = 100
local ROUTE110, ROUTE110_WARP = { 0, 25 }, 1          -- (11,66), three rows above the grass row
local ROUTE110_ROW = { 2, 35, 69 }                    -- walkable 0..37, eleven tall-grass cells, no warp
local MOSSDEEP, MOSSDEEP_CENTER_DOOR = { 0, 6 }, 2    -- the door warp is (28,16); arrival is below it
local MOSSDEEP_PC = { 14, 3 }                         -- the Center's two exit warps are (7,8) and (6,8)
local FLAG_HAS_MATCH_CALL = 0x12F
local FLAG_ADDED_MATCH_CALL_TO_POKENAV = 0x130
local TRAINER_REGISTERED_FLAGS_START = 0x15C
local FLAG_SYS_POKENAV_GET = 0x94A
local FLAG_BADGE01_GET = 0x94F
local REGISTERED = { 0, 1, 2, 3, 4 }
local CONTEXT_RUNNING = 0
local GRASS_STEPS = tonumber(os.getenv("PW_MCRACE_GRASS_STEPS") or "") or 300
local DOOR_STEPS = tonumber(os.getenv("PW_MCRACE_DOOR_STEPS") or "") or 200
local seed = tonumber(os.getenv("PW_MCRACE_SEED") or "") or 31771

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function flagAddr(id) return F.sb1() + S.SaveBlock1.flags + id // 8, id % 8 end
local function flagGet(id) local a, b = flagAddr(id); return (F.r8(a) >> b) & 1 == 1 end
local function flagSet(id) local a, b = flagAddr(id); F.w8(a, F.r8(a) | (1 << b)) end
local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function warp(m, w, tag)
  local gh, gt, go = d(m[1]); local mh, mt, mo = d(m[2]); local wh, wt, wo = d(w)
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

local rng = seed
local function rand(n) rng = (rng * 1103515245 + 12345) & 0x7FFFFFFF; return rng % n end

local rings, battles = 0, 0

-- Answer a ring to its end and say whether control came back.
local function answer(tag, steps)
  rings = rings + 1
  F.idle(90)
  F.shot(tag .. "_ring" .. rings)
  F.L(string.format("  %s: RANG after %d steps at %s", tag, steps, where()))
  for _ = 1, 400 do
    if hasControl() then break end
    if F.reportCrash(tag .. "_call") then return false end
    F.press("A", 2); F.idle(20)
  end
  for _ = 1, 60 do
    if hasControl() then break end
    F.press("B", 2); F.idle(16)
  end
  F.L("    control back: " .. tostring(hasControl()))
  return hasControl()
end

-- Run from whatever started. No directional press: a stray one drifts the battle menu and strands
-- CB2 in a submenu (README section 8), which is exactly how the first draft of this suite hung in
-- a Route 110 encounter. Pin gActionSelectionCursor to RUN (action 3) and press A only; a failed
-- escape simply comes round again on the next turn.
local ACTION_RUN = 3
local function fleeBattle(tag)
  battles = battles + 1
  local i = 0
  while i < 4000 do
    i = i + 1
    if F.ow() then break end
    if F.reportCrash(tag .. "_battle") then return false end
    F.w8(S.gActionSelectionCursor, ACTION_RUN)
    F.w8(S.gMoveSelectionCursor, 0)
    if i % 12 == 0 then F.press("A", 2) else F.idle(1) end
  end
  for _ = 1, 80 do
    if hasControl() then break end
    F.press("B", 2); F.idle(16)
  end
  return F.ow()
end

-- A. Pace a row of tall grass with no Repel. Battles are expected; the walk must survive them.
local function paceGrass(tag, maxSteps, row)
  local g, m = F.grp(), F.mapn()
  local x0, x1, ry = row[1], row[2], row[3]
  local dir, steps = "Right", 0
  for _ = 1, maxSteps * 8 do
    if steps >= maxSteps then return steps, "done" end
    openClockGate()
    if F.reportCrash(tag) then return steps, "crash" end
    if ringing() then
      if not answer(tag, steps) then return steps, "stuck-call" end
    end
    if not F.ow() then
      if not fleeBattle(tag) then return steps, "stuck-battle" end
    end
    if F.grp() ~= g or F.mapn() ~= m then return steps, "left-map" end
    if not hasControl() then F.press("B", 2); F.idle(20) end
    local x, y = F.pos()
    if y ~= ry then
      if F.step(y > ry and "Up" or "Down") then steps = steps + 1
      elseif F.step(dir) then steps = steps + 1
      else dir = (dir == "Left") and "Right" or "Left" end
    else
      if x <= x0 then dir = "Right" elseif x >= x1 then dir = "Left" end
      if F.step(dir) then steps = steps + 1 else dir = (dir == "Left") and "Right" or "Left" end
    end
  end
  return steps, "ranout"
end

-- A door step spends most of its frames outside the overworld callback -- the fade out, the map
-- load and the fade in all run under CB2_LoadMap -- so "not F.ow()" here means a warp, not a
-- battle. Mossdeep City and its Center have no wild encounters at all. Just wait the load out.
local function waitLoad(tag)
  for _ = 1, 600 do
    if F.ow() then return true end
    if F.reportCrash(tag .. "_load") then return false end
    F.idle(2)
  end
  return F.ow()
end

-- B. Step on and off a door warp. Outdoors the next step is Up onto the door; inside the Center
-- the next step is Down onto its exit warp.
local function paceDoor(tag, maxSteps)
  local steps, loads = 0, 0
  local lastMap = F.mapn()
  for _ = 1, maxSteps * 8 do
    if steps >= maxSteps then return steps, loads, "done" end
    openClockGate()
    if F.reportCrash(tag) then return steps, loads, "crash" end
    if ringing() then
      if not answer(tag, steps) then return steps, loads, "stuck-call" end
    end
    if not F.ow() then
      if not waitLoad(tag) then return steps, loads, "stuck-load" end
    end
    if F.mapn() ~= lastMap then loads = loads + 1; lastMap = F.mapn(); F.idle(20) end
    if not hasControl() then F.press("B", 2); F.idle(20); goto continue end
    do
      local inside = (F.grp() == MOSSDEEP_PC[1] and F.mapn() == MOSSDEEP_PC[2])
      local outside = (F.grp() == MOSSDEEP[1] and F.mapn() == MOSSDEEP[2])
      if not inside and not outside then return steps, loads, "left-pair" end
      local x, y = F.pos()
      local wantX = inside and 7 or 28
      local dir
      if x ~= wantX then
        dir = (x < wantX) and "Right" or "Left"
      elseif inside then
        -- The player arrives standing ON the exit warp at (7,8); a warp fires when it is STEPPED
        -- onto, so step off to (7,9) and back up onto it.
        dir = (y >= 9) and "Up" or "Down"
      else
        dir = (y >= 17) and "Up" or "Down"      -- the door is (28,16), arrival is (28,17)
      end
      if F.step(dir) then steps = steps + 1
      else
        steps = steps + 1
        F.step(dir == "Up" and "Down" or "Up")
      end
    end
    ::continue::
  end
  return steps, loads, "ranout"
end

-- The step budget can run out on the frame the player steps onto the door, so the segment's last
-- recorded position is a warp tile with a map load already in flight. Let that load finish and
-- walk one tile clear of the warp pair before reading the verdict, or the checks below are asking
-- whether the field is free in the middle of a transition.
local function settleOffWarp()
  for _ = 1, 120 do
    if not hasControl() then F.press("B", 2); F.idle(16)
    else
      local inside = (F.grp() == MOSSDEEP_PC[1] and F.mapn() == MOSSDEEP_PC[2])
      local _, y = F.pos()
      if inside and y >= 9 then return true end
      if not inside and y >= 17 then return true end
      F.step("Down")
    end
  end
  return false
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
local function registrations()
  local t = {}
  for _, i in ipairs(REGISTERED) do t[#t + 1] = flagGet(TRAINER_REGISTERED_FLAGS_START + i) and "1" or "0" end
  return table.concat(t)
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  F.L(string.format("  seed=%d grass=%d door=%d", seed, GRASS_STEPS, DOOR_STEPS))
  createMon(111, 50)                               -- Rhyhorn: Lightning Rod doubles the call roll
  for i = 0, 4 do flagSet(FLAG_BADGE01_GET + i) end
  for _, f in ipairs({ FLAG_SYS_POKENAV_GET, FLAG_HAS_MATCH_CALL, FLAG_ADDED_MATCH_CALL_TO_POKENAV }) do flagSet(f) end
  for _, i in ipairs(REGISTERED) do flagSet(TRAINER_REGISTERED_FLAGS_START + i) end

  -- A. Grass, no Repel.
  F.check("A: warped onto Route 110", warp(ROUTE110, ROUTE110_WARP, "route110"), where())
  for _ = 1, 40 do if hasControl() then break end; F.press("B", 2); F.idle(16) end
  local moneyA, regsA = F.money(), registrations()
  local stepsA, verdictA = paceGrass("grass", GRASS_STEPS, ROUTE110_ROW)
  for _ = 1, 60 do if hasControl() then break end; F.press("B", 2); F.idle(20) end
  F.L(string.format("  grass: %d steps, %d rings, %d battles, verdict %s at %s",
    stepsA, rings, battles, verdictA, where()))
  F.shot("A_after_grass")
  F.check("A: the walk was never cut short by a crash or a stuck scene",
    verdictA == "done" or verdictA == "left-map", verdictA .. " after " .. stepsA .. " steps at " .. where())
  F.check("A: wild battles really did interrupt the pacing", battles > 0, "battles=" .. battles)
  F.check("A: control is on the field after the grass walk", hasControl(), where())
  F.check("A: the field is walkable after the grass walk", F.ensureFree(), where())
  F.check("A: money unchanged", F.money() == moneyA, F.money() .. " vs " .. moneyA)
  F.check("A: registrations unchanged", registrations() == regsA, registrations())

  -- B. On and off a door warp.
  local ringsAfterA = rings
  F.check("B: warped to the Mossdeep Pokemon Center door", warp(MOSSDEEP, MOSSDEEP_CENTER_DOOR, "mossdeep"), where())
  for _ = 1, 40 do if hasControl() then break end; F.press("B", 2); F.idle(16) end
  local moneyB, regsB = F.money(), registrations()
  local stepsB, loadsB, verdictB = paceDoor("door", DOOR_STEPS)
  local settled = settleOffWarp()
  F.L(string.format("  door: %d steps, %d map loads, %d rings here, verdict %s, settled %s at %s",
    stepsB, loadsB, rings - ringsAfterA, verdictB, tostring(settled), where()))
  F.shot("B_after_door")
  F.check("B: the doorstep walk was never cut short by a crash or a stuck scene",
    verdictB == "done", verdictB .. " after " .. stepsB .. " steps at " .. where())
  F.check("B: the door really was crossed", loadsB >= 10, "map loads=" .. loadsB)
  -- Every step of this walk is either a warp step, which returns on TryStartWarpEventScript before
  -- the roll is reached, or an indoor step, which MapAllowsMatchCall refuses. A ring here would
  -- mean one of those two orderings had changed.
  F.check("B: no call rang on a doorstep, where the warp takes the step first",
    rings - ringsAfterA == 0, "rings on the doorstep=" .. (rings - ringsAfterA))
  F.check("B: control is on the field after the doorstep walk", hasControl(), where())
  F.check("B: the field is walkable after the doorstep walk", F.ensureFree(), where())
  F.check("B: money unchanged", F.money() == moneyB, F.money() .. " vs " .. moneyB)
  F.check("B: registrations unchanged", registrations() == regsB, registrations())

  F.L(string.format("  TOTAL rings=%d battles=%d", rings, battles))
  F.check("the pacing lever rang at least one call", rings > 0, "rings=" .. rings)
  F.finish()
end)

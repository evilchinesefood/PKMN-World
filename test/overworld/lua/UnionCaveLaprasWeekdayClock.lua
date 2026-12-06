-- Stress pass 18, timeevents lane. Union Cave B2F is the only map whose ON_TRANSITION asks the
-- game what day of the week it is (data/maps/UnionCave_B2F/scripts.inc: specialvar
-- ScriptGetDayOfWeek -> GetDayOfWeek), so it is the one reachable player path through
-- ConvertTimeToDateTime(). This suite plays that gate three ways:
--
--   1. Thursday: entering B2F leaves FLAG_HIDE_UNION_CAVE_LAPRAS set, so no Lapras.
--   2. Friday:   entering B2F clears it, so the Lapras is there.
--   3. The clock standing BEHIND the date the player set the in-game clock on.
--
-- Case 3 is the attack. gLocalTime is a SIGNED difference (struct Time.days is s16,
-- include/global.h:223) between the console RTC and SaveBlock2.localTimeOffset, which the wall
-- clock wrote. Move the console clock back behind that date -- or let the cartridge's RTC battery
-- die, which makes RtcGetInfo() hand back the 2000-01-01 sRtcDummy -- and gLocalTime.days goes
-- negative. ConvertTimeToDateTime() then passes it to DateTime_AddDays(struct DateTime *, u32),
-- where -1 becomes 4294967295 and the month-at-a-time while loop runs ~1.4e8 times. The player
-- walks downstairs and the game stops responding.
--
-- The clock lever is SaveBlock2.localTimeOffset, the field StartWallClock itself writes
-- (RtcCalcLocalTimeOffset, src/rtc.c:348) and the one every day/night suite here uses:
-- gLocalTime = sRtc - localTimeOffset, so winding the offset FORWARD winds the clock BACK.
-- Setup only moves the clock; every weekday verdict comes from the map's own script running on a
-- real warp into the map.
--
-- Run via
--   test/overworld/mgba-run.sh test/overworld/lua/UnionCaveLaprasWeekdayClock.lua --timeout 1800

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "UnionCaveLaprasWeekdayClock")

local HUB_GROUP = 100
local UC_GROUP, UC_B1F, UC_B2F = 82, 3, 4
local WEEKDAY_THU, WEEKDAY_FRI = 4, 5
local WEEKDAY_SAT = 6                  -- gGen3Epoch.dayOfWeek (src/datetime.c)
local FLAG_HIDE_UNION_CAVE_LAPRAS = 0x6015
local LAPRAS_LOCAL_ID = 6              -- .set in UnionCave_B2F/scripts.inc
local DAY_NAMES = { "SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT" }
local MAIN_VBLANK_COUNTER1 = 0x20     -- struct Main (include/main.h:22)

local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end

local function go(grp, map, warp, tag)
  local gh, gt, go_ = d(grp)
  local mh, mt, mo = d(map)
  local wh, wt, wo = d(warp)
  return F.warpTo(gh, gt, go_, mh, mt, mo, wh, wt, wo, grp, map, tag)
end

local function johtoFlag(id)
  local a = F.sb3() + S.SaveBlock3.johtoFlags + (id - 0x6000) // 8
  return (F.r8(a) & (1 << (id % 8))) ~= 0
end

local function offAddr() return F.sb2() + S.SaveBlock2.localTimeOffset end
local function localDays() return F.rs16(S.gLocalTime + S.Time.days) end
local function offDays() return F.rs16(offAddr() + S.Time.days) end

-- Force the game to recompute gLocalTime from the RTC through its own path (the TOD tick calls
-- RtcCalcLocalTime), so the suite never reads a value only it wrote.
local function refreshClock()
  F.w16(S.gTimeUpdateCounter, 0)
  F.idle(30)
end

-- GetDayOfWeek() == (WEEKDAY_SAT + gLocalTime.days) % 7: ConvertTimeToDateTime starts at the
-- Gen 3 epoch (2000-01-01, a Saturday) and DateTime_AddDays walks gLocalTime.days forward.
local function weekday()
  return (WEEKDAY_SAT + localDays()) % 7
end

local function dayName(w)
  return DAY_NAMES[w + 1] or ("?" .. tostring(w))
end

local function setWeekday(target, tag)
  local delta = (target - weekday()) % 7
  F.w16(offAddr() + S.Time.days, (offDays() - delta) & 0xFFFF)
  refreshClock()
  F.L(string.format("  clock %s: gLocalTime.days=%d offset.days=%d weekday=%s",
    tag, localDays(), offDays(), dayName(weekday())))
  return weekday() == target
end

-- Put the console clock one day behind the day the wall clock was set on.
local function setClockBehindWallClock(tag)
  local rtcDays = localDays() + offDays()
  F.w16(offAddr() + S.Time.days, (rtcDays + 1) & 0xFFFF)
  refreshClock()
  F.L(string.format("  clock %s: rtcDays=%d gLocalTime.days=%d offset.days=%d",
    tag, rtcDays, localDays(), offDays()))
  return localDays() < 0
end

-- The Lapras stands at (15,35) and warp 0 is at (7,3), far outside the ~20x17 spawn window, so
-- gObjectEvents cannot answer this. FLAG_HIDE_UNION_CAVE_LAPRAS is what the ON_TRANSITION script
-- actually writes, and it is what TrySpawnObjectEvents reads, so it is the discriminating read.
local function enterB2F(tag)
  if not go(UC_GROUP, UC_B1F, 0, tag .. "_b1f") then
    F.check(tag .. "_reached_b1f", false, string.format("grp=%d map=%d", F.grp(), F.mapn()))
    return false
  end
  if not go(UC_GROUP, UC_B2F, 0, tag .. "_b2f") then
    F.check(tag .. "_reached_b2f", false, string.format("grp=%d map=%d", F.grp(), F.mapn()))
    return false
  end
  return true
end

local function controlReturns(tag, budget)
  local frames = 0
  while frames < budget do
    if F.ow() and F.r8(S.sLockFieldControls) == 0 then break end
    F.idle(30)
    frames = frames + 30
    if F.reportCrash(tag .. "_wait") then return false, frames end
  end
  -- Control is only proved by a step that lands. Step vertically: ensureFree()'s Left/Right is
  -- unusable in a one-tile corridor.
  local moved = F.step("Down") or F.step("Up")
  F.L(string.format("  %s: waited %d frames ow=%s lock=%d stepped=%s vblank=%d",
    tag, frames, tostring(F.ow()), F.r8(S.sLockFieldControls), tostring(moved),
    F.r32(S.gMain + MAIN_VBLANK_COUNTER1)))
  return F.ow() and moved, frames
end

-- gStringVar1 holds the expanded day name from gDayNameStringsTable. Compare its first two
-- glyphs in the game's own charmap ('A'..'Z' = 0xBB.., 'a'..'z' = 0xD5..): no two day names
-- share them.
local DAY_GLYPHS = {
  [0] = { 0xCD, 0xE9 },  -- Sunday    S u
  [1] = { 0xC7, 0xE3 },  -- Monday    M o
  [2] = { 0xCE, 0xE9 },  -- Tuesday   T u
  [3] = { 0xD1, 0xD9 },  -- Wednesday W e
  [4] = { 0xCE, 0xDC },  -- Thursday  T h
  [5] = { 0xC0, 0xE6 },  -- Friday    F r
  [6] = { 0xCD, 0xD5 },  -- Saturday  S a
}

local function readDayName()
  return F.r8(S.gStringVar1), F.r8(S.gStringVar1 + 1)
end

local function namedDay()
  local a, b = readDayName()
  for w = 0, 6 do
    if DAY_GLYPHS[w][1] == a and DAY_GLYPHS[w][2] == b then return w end
  end
  return -1
end

-- Utilities(0) -> Time Functions(4) -> Get time(0). Done after the Lapras warps, because a
-- Time-Functions detour has broken the next warp before; the attack below re-opens the menu.
local function debugWeekdayReadout(expected)
  F.w8(S.gStringVar1, 0)
  F.w8(S.gStringVar1 + 1, 0)
  F.dbg(); F.sel(0); F.sel(4); F.sel(0)
  F.idle(90)
  local got = namedDay()
  local a, b = readDayName()
  F.L(string.format("  debug Get time: gStringVar1[0,1]=%02X %02X -> %s (want %s)",
    a, b, dayName(got), dayName(expected)))
  F.shot("debug_get_time")
  F.check("debug Get time names the day the scripts see", got == expected,
    string.format("readout=%s scripts=%s", dayName(got), dayName(expected)))
  for _ = 1, 8 do F.press("B", 2); F.idle(30) end
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.check("player is free before the clock work", F.ensureFree())
  refreshClock()
  F.L(string.format("  start: gLocalTime.days=%d offset.days=%d weekday=%s",
    localDays(), offDays(), dayName(weekday())))

  -- 1. Thursday. The gate's negative half.
  F.check("clock set to Thursday", setWeekday(WEEKDAY_THU, "thursday"))
  if enterB2F("thu") then
    F.check("Thursday: on Union Cave B2F", F.grp() == UC_GROUP and F.mapn() == UC_B2F,
      string.format("grp=%d map=%d", F.grp(), F.mapn()))
    F.check("Thursday: Lapras stays hidden", johtoFlag(FLAG_HIDE_UNION_CAVE_LAPRAS),
      "hide flag = " .. tostring(johtoFlag(FLAG_HIDE_UNION_CAVE_LAPRAS)))
    F.shot("thursday_b2f")
  end

  -- 2. Friday. The gate's positive half, from the same warp, so only the clock differs.
  F.check("clock set to Friday", setWeekday(WEEKDAY_FRI, "friday"))
  if enterB2F("fri") then
    F.check("Friday: on Union Cave B2F", F.grp() == UC_GROUP and F.mapn() == UC_B2F,
      string.format("grp=%d map=%d", F.grp(), F.mapn()))
    F.check("Friday: Lapras is released", not johtoFlag(FLAG_HIDE_UNION_CAVE_LAPRAS),
      "hide flag = " .. tostring(johtoFlag(FLAG_HIDE_UNION_CAVE_LAPRAS)))
    F.shot("friday_b2f")
  end

  -- 3. The clock it is Friday on must read Friday everywhere. Utilities -> Time Functions ->
  -- Get time prints the weekday from its own arithmetic, so it is a second opinion on the same
  -- clock the Lapras gate just answered.
  debugWeekdayReadout(WEEKDAY_FRI)

  -- 4. The attack: the console clock behind the wall-clock date.
  F.check("clock wound behind the wall-clock date", setClockBehindWallClock("behind"))
  local ok = go(UC_GROUP, UC_B1F, 0, "behind_b1f")
  F.check("clock behind: reached Union Cave B1F", ok,
    string.format("grp=%d map=%d", F.grp(), F.mapn()))
  if ok then
    -- Do NOT use warpTo here: its own arrival wait would swallow the hang. Drive the warp and
    -- then time how long the map's ON_TRANSITION takes to hand control back.
    local arrived = go(UC_GROUP, UC_B2F, 0, "behind_b2f")
    local free, frames = controlReturns("behind_b2f_control", 1800)
    F.shot("clock_behind_b2f")
    F.check("clock behind: Union Cave B2F still hands control back", arrived and free,
      string.format("arrived=%s free=%s after %d frames at grp=%d map=%d gLocalTime.days=%d",
        tostring(arrived), tostring(free), frames, F.grp(), F.mapn(), localDays()))
    F.check("clock behind: no crash screen", not F.reportCrash("clock_behind"))
    -- The ON_TRANSITION sets the hide flag before it asks for the weekday, so a hide flag that
    -- is set while control never came back places the stall at the specialvar, which is the one
    -- GetDayOfWeek() call on the whole map.
    F.L(string.format("  behind: gLocalTime.days=%d hideFlag=%s lapras localId=%d",
      localDays(), tostring(johtoFlag(FLAG_HIDE_UNION_CAVE_LAPRAS)), LAPRAS_LOCAL_ID))
  end

  F.finish()
end)

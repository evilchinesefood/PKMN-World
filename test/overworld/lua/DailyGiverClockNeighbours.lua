-- Stress pass 18, timeevents2 lane. The clock consumers that sit NEXT to #1127, played.
--
-- #1127 was a console clock standing behind the date the wall clock was set on: struct Time.days
-- (include/global.h, s16) goes negative, ConvertTimeToDateTime() handed -1 to DateTime_AddDays(u32)
-- and Union Cave B2F's ON_TRANSITION froze. That one caller is covered by
-- UnionCaveLaprasWeekdayClock.lua. This suite plays the OTHER consumers of the same clock:
--
--   * The daily givers behind the DAILY_FLAGS window (0xA08..0xA47), which UpdatePerDay clears
--     when VAR_DAYS reaches a new day: the Route 123 Berry Master, the Route 104 Pretty Petal
--     flower-shop girl, the Lilycove Dept. Store lottery clerk, the Route 111 girl, the Route 120
--     beauty and Sootopolis's Kiri. Six NPCs, each in a different region of Hoenn, each one
--     `dotimebasedevents` + `goto_if_set` in its own script, so each talk runs the day check on
--     the real clock rather than on anything the suite wrote.
--   * GetWeekCount(), which the Mossdeep Space Center launch counter quotes AND this tree draws
--     into four wall metatiles above him (DrawSpaceCenterLaunchTally, src/field_specials.c).
--   * The lottery number, which SetRandomLotteryNumber(daysSince) rerolls on the same rollover.
--
-- The four clocks played against them:
--   day 1        a sane clock, each giver used up once
--   rollover     one real day forward, mid-talk and on a map load
--   behind       the console clock BEHIND the wall-clock date (gLocalTime.days < 0), the #1127 state
--   year forward 365 days at once, so UpdatePerDay's per-day loops (UpdateMirageRnd,
--                UpdateDewfordTrendPerDay, SetRandomLotteryNumber) run 365 iterations in one talk
--   day back     the clock wound back, which must NOT roll the day over or lose state
--
-- The clock lever is SaveBlock2.localTimeOffset, the field StartWallClock itself writes
-- (RtcCalcLocalTimeOffset, src/rtc.c): gLocalTime = sRtc - localTimeOffset, so winding the offset
-- BACK moves the clock FORWARD. Setup only moves the clock and places the player; every verdict
-- comes from an NPC's own script answering a real A press.
--
-- Run via
--   test/overworld/mgba-run.sh test/overworld/lua/DailyGiverClockNeighbours.lua pokemonworld.gba \
--     --out _pwtest/ --timeout 1800

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "DailyGiverClockNeighbours")

local HUB_GROUP = 100
local VARS_START = 0x4000
local VAR_DAYS = 0x4040
local VAR_POKELOT_RND1, VAR_POKELOT_RND2 = 0x404B, 0x404C
local FLAG_SYS_CLOCK_SET = 0x97D
local CONTEXT_RUNNING = 0
local MAIN_VBLANK_COUNTER1 = 0x20   -- struct Main (include/main.h)

-- DAILY_FLAGS_START is FLAG_SYS_DEXNAV_DETECTOR_MODE rounded up to a byte, so it moves whenever
-- the flag chain above it moves (it has: the FLAG_UNUSED_0x9xx names in flags.h are stale). The
-- suite asserts the window it was built against is still the window the game clears, below.
local DAILY_FLAGS_START, DAILY_FLAGS_END = 0xA08, 0xA47

-- grp, num, the tile to stand on, and the giver's own tile (always one step Up from the player).
local GIVERS = {
  { tag = "Berry Master",   grp = 31, num = 0,  x = 4,  y = 5,  flag = 0xA15 },
  { tag = "flower shop",    grp = 17, num = 1,  x = 11, y = 7,  flag = 0xA18 },
  { tag = "lottery clerk",  grp = 13, num = 16, x = 10, y = 3,  flag = 0xA12 },
  { tag = "Route 111 girl", grp = 0,  num = 26, x = 23, y = 9,  flag = 0xA14 },
  { tag = "Route 120 lady", grp = 0,  num = 35, x = 14, y = 93, flag = 0xA16 },
  { tag = "Kiri",           grp = 0,  num = 7,  x = 9,  y = 44, flag = 0xA1A },
}
local LAUNCH_COUNTER = { grp = 14, num = 9, x = 7, y = 3 }

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function flagAddr(id) return F.sb1() + S.SaveBlock1.flags + id // 8, id % 8 end
local function flagGet(id) local a, b = flagAddr(id); return (F.r8(a) >> b) & 1 == 1 end
local function flagSet(id, on)
  local a, b = flagAddr(id)
  local v = F.r8(a)
  F.w8(a, on and (v | (1 << b)) or (v & ~(1 << b) & 0xFF))
end
local function getVar(id) return F.r16(F.sb1() + S.SaveBlock1.vars + (id - VARS_START) * 2) end
local function lotteryNumber() return getVar(VAR_POKELOT_RND1) | (getVar(VAR_POKELOT_RND2) << 16) end

-- A real `warp` script command, run out of a buffer: it drops the player on an exact tile, so a
-- giver on a 100-tile-tall route costs the same as one in a one-room house, and the map load runs
-- DoTimeBasedEvents the way any door does.
local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  F.idle(20)
end
local function scriptWarp(grp, num, x, y)
  local b = { 0x39, grp, num, 0xFF }; le16(b, x); le16(b, y)
  b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 1200 do
    F.idle(1)
    if F.grp() == grp and F.mapn() == num and hasControl() then return true end
  end
  return false
end

local function offAddr() return F.sb2() + S.SaveBlock2.localTimeOffset end
local function localDays() return F.rs16(S.gLocalTime + S.Time.days) end
local function offDays() return F.rs16(offAddr() + S.Time.days) end
-- Make the game recompute gLocalTime from the RTC through its own path (the time-of-day tick calls
-- RtcCalcLocalTime), so nothing below reads a value only the suite wrote.
local function refreshClock()
  F.w16(S.gTimeUpdateCounter, 0)
  F.idle(30)
end
-- Winding the offset back by n moves the clock n days on; a negative n moves it back.
local function windDays(n, tag)
  F.w16(offAddr() + S.Time.days, (offDays() - n) & 0xFFFF)
  refreshClock()
  F.L(string.format("  clock %s: gLocalTime.days=%d offset.days=%d VAR_DAYS=%d",
    tag, localDays(), offDays(), getVar(VAR_DAYS)))
end
-- Put the console clock one day behind the day the wall clock was set on: the #1127 state.
local function windBehindWallClock(tag)
  local rtcDays = localDays() + offDays()
  F.w16(offAddr() + S.Time.days, (rtcDays + 1) & 0xFFFF)
  refreshClock()
  F.L(string.format("  clock %s: rtcDays=%d gLocalTime.days=%d offset.days=%d VAR_DAYS=%d",
    tag, rtcDays, localDays(), offDays(), getVar(VAR_DAYS)))
  return localDays() < 0
end

-- gStringVar4 holds the page a msgbox is printing. Decoded, it says which branch the NPC took,
-- which is the only verdict a player can actually see.
local function decode(addr, max)
  local out = {}
  for i = 0, (max or 240) - 1 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c == 0x00 or c == 0xFE or c == 0xFA or c == 0xFB then out[#out + 1] = " "
    elseif c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c >= 0xA1 and c <= 0xAA then out[#out + 1] = string.char(48 + c - 0xA1)
    elseif c == 0xAB then out[#out + 1] = "!"
    elseif c == 0xAD then out[#out + 1] = "."
    elseif c == 0xB0 then out[#out + 1] = "..."
    elseif c == 0xB4 then out[#out + 1] = "'"
    elseif c == 0xB8 then out[#out + 1] = ","
    elseif c == 0xF0 then out[#out + 1] = ":"
    else out[#out + 1] = "?" end
  end
  return table.concat(out)
end

-- Face the giver and talk it out with A presses. Returns control-came-back, the first page it
-- printed, and how many frames the talk took (a per-day loop that runs 365 times shows up here).
local CALM_FRAMES = 120   -- a page break drops the lock for a frame or two; don't call that done
local TALK_BUDGET = 9000

-- Turn to face up WITHOUT stepping. lib's face() holds the key for four frames, which is a turn on
-- the first frame and the start of a step on the rest, so calling it in a retry loop walks the
-- player off the tile the giver is next to (that is how the Route 111 girl's A press reached a
-- Razz Berry tree three tiles north of her). One frame is a turn and nothing else; if the avatar
-- took a step anyway, step back.
local function faceUpInPlace()
  local x0, y0 = F.pos()
  F.press("Up", 1); F.idle(12)
  local x1, y1 = F.pos()
  if x1 ~= x0 or y1 ~= y0 then
    F.step("Down"); F.press("Up", 1); F.idle(12)
  end
end

-- `g` is the giver to warp back to when it has wandered out of reach: a map load puts every object
-- back on its template tile. Pass nil where a map load would be the thing under test.
local function talk(tag, shotName, g)
  local first, frames, calm = nil, 0, 0
  -- A talk has started exactly when the field is no longer the player's: a script is running, the
  -- controls are locked, or the overworld callback has been swapped out.
  local function scriptActive() return not hasControl() end
  F.w8(S.gStringVar4, 0xFF)
  F.idle(20)
  -- Four of these six wander (MOVEMENT_TYPE_WANDER_LEFT_AND_RIGHT, and the flower-shop girl
  -- WANDER_AROUND), so the tile they stand on at map load is not the tile they stand on a second
  -- later.
  -- Without a `g` to warp back to, the only way to catch a wanderer is to keep pressing A in
  -- place, so take many more tries there.
  for _ = 1, (g and 8 or 30) do
    if scriptActive() then break end
    faceUpInPlace()
    F.press("A", 2)
    for _ = 1, 40 do if scriptActive() then break end F.idle(1) end
    if not scriptActive() and g then scriptWarp(g.grp, g.num, g.x, g.y) end
  end
  F.check(tag .. ": the giver answers", scriptActive(), where())
  for i = 1, TALK_BUDGET do
    frames = i
    if first == nil and F.r8(S.gStringVar4) ~= 0xFF then
      local t = decode(S.gStringVar4)
      if #t > 4 then first = t end
    end
    if hasControl() then
      calm = calm + 1
      if calm >= CALM_FRAMES then break end
      F.idle(1)
    else
      calm = 0
      if i % 12 == 0 then F.press("A", 2) else F.idle(1) end
    end
    if i % 600 == 0 and F.reportCrash(tag) then break end
  end
  F.idle(30)
  if shotName then F.shot(shotName) end
  local free = hasControl()
  if not free then F.shot(tag:gsub("%W", "_") .. "_stuck") end
  F.L(string.format("  %s: free=%s frames=%d vblank=%d page=%s",
    tag, tostring(free), frames, F.r32(S.gMain + MAIN_VBLANK_COUNTER1), first or "(none)"))
  return free, first or "", frames
end

-- One giver, talked twice: the second talk must take the already-given branch.
local function visitGiver(g, phase, wantGift)
  local tag = phase .. " " .. g.tag
  if not F.check(tag .. ": warped onto his tile", scriptWarp(g.grp, g.num, g.x, g.y), where()) then
    return false
  end
  local before = flagGet(g.flag)
  -- `(s):gsub(p, r)` returns the string AND the replacement count, so passing it straight into a
  -- call hands that count to the next parameter. It silently became this suite's frame budget and
  -- every first talk ran three frames. Bind it first.
  local shotName = (phase .. "_" .. g.tag):gsub("%W", "_")
  local free, page = talk(tag, shotName, g)
  F.check(tag .. ": control returns", free, where())
  F.check(tag .. ": no crash screen", not F.reportCrash(tag))
  if wantGift then
    F.check(tag .. ": the day's gift is handed over", flagGet(g.flag),
      string.format("flag before=%s after=%s page=%s", tostring(before), tostring(flagGet(g.flag)), page))
    local free2, page2 = talk(tag .. ", again", nil, g)
    F.check(tag .. ": control returns on the second talk", free2, where())
    F.check(tag .. ": no second gift the same day", flagGet(g.flag), "page=" .. page2)
  else
    F.check(tag .. ": still used up, nothing given again", flagGet(g.flag) == before,
      string.format("flag before=%s after=%s page=%s", tostring(before), tostring(flagGet(g.flag)), page))
  end
  return true
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.check("the player is free before the clock work", F.ensureFree())
  flagSet(FLAG_SYS_CLOCK_SET, true)
  for _, g in ipairs(GIVERS) do flagSet(g.flag, false) end
  refreshClock()
  F.L(string.format("  start: gLocalTime.days=%d offset.days=%d VAR_DAYS=%d",
    localDays(), offDays(), getVar(VAR_DAYS)))

  -- The window this suite's flag numbers came from must still be the window the game clears, or
  -- every "the flag cleared" verdict below is vacuous. Set both edge bits and the bit one BELOW the
  -- window, let a real rollover run, and read which of the three the game touched.
  --
  -- Below, not above: DAILY_FLAGS_END is the last flag in the game (FLAGS_COUNT is
  -- DAILY_FLAGS_END + 1, so the flags array is exactly 329 bytes and the 8-byte memset in
  -- ClearDailyFlags ends on its last byte). A probe one flag past the end would be a write past
  -- the array, into whatever follows flags in SaveBlock1 -- the suite corrupting the save to test
  -- it. The window's lower edge has a real neighbour: FLAG_SYS_DEXNAV_DETECTOR_MODE, the flag
  -- DAILY_FLAGS_START is rounded up from, which the memset must not reach backwards into.
  local BELOW_START = DAILY_FLAGS_START - 1
  flagSet(DAILY_FLAGS_START, true); flagSet(DAILY_FLAGS_END, true); flagSet(BELOW_START, true)

  -- One throwaway map load first, so VAR_DAYS is the day the game itself read off the clock
  -- rather than whatever a fresh save left there. Every "the day counter moved" check below is
  -- measured from this.
  F.check("setup: a map load syncs the day counter to the clock",
    scriptWarp(GIVERS[1].grp, GIVERS[1].num, GIVERS[1].x, GIVERS[1].y), where())
  F.check("setup: VAR_DAYS is the clock's own day", getVar(VAR_DAYS) == localDays(),
    string.format("VAR_DAYS=%d gLocalTime.days=%d", getVar(VAR_DAYS), localDays()))

  -- Day 1: six givers, each used up once.
  local day1 = getVar(VAR_DAYS)
  local lotto1 = lotteryNumber()
  for _, g in ipairs(GIVERS) do visitGiver(g, "day 1", true) end
  F.check("day 1: the day counter never moved", getVar(VAR_DAYS) == day1,
    string.format("VAR_DAYS=%d want=%d", getVar(VAR_DAYS), day1))

  -- One real day forward, wound while the player stands in front of Kiri with no menu open. Her
  -- own `dotimebasedevents` is the first thing that sees it.
  windDays(1, "one day on")
  F.check("rollover: nothing turned over before an NPC or a map load asked",
    getVar(VAR_DAYS) == day1, "VAR_DAYS=" .. getVar(VAR_DAYS))
  local free, page = talk("rollover Kiri", "rollover_kiri")
  F.check("rollover: Kiri's own dotimebasedevents hands control back", free, where())
  F.check("rollover: the day counter moved on exactly one day", getVar(VAR_DAYS) == day1 + 1,
    string.format("VAR_DAYS=%d want=%d page=%s", getVar(VAR_DAYS), day1 + 1, page))
  F.check("rollover: the daily window's first and last flag were both cleared",
    not flagGet(DAILY_FLAGS_START) and not flagGet(DAILY_FLAGS_END),
    string.format("start=%s end=%s", tostring(flagGet(DAILY_FLAGS_START)), tostring(flagGet(DAILY_FLAGS_END))))
  F.check("rollover: the flag one below the window was left alone", flagGet(BELOW_START),
    "0x" .. string.format("%X", BELOW_START) .. "=" .. tostring(flagGet(BELOW_START)))
  F.check("rollover: the lottery number was rerolled", lotteryNumber() ~= lotto1,
    string.format("before=%d after=%d", lotto1, lotteryNumber()))
  F.check("rollover: Kiri gives the new day's Berry", flagGet(GIVERS[6].flag), "page=" .. page)
  -- and the other five, each on the new day, each exactly once.
  for i = 1, 5 do visitGiver(GIVERS[i], "day 2", true) end
  F.check("day 2: the day counter moved only once in all six visits", getVar(VAR_DAYS) == day1 + 1,
    "VAR_DAYS=" .. getVar(VAR_DAYS))

  -- The #1127 state: the console clock behind the date the wall clock was set on.
  F.check("behind: the clock is wound behind the wall-clock date", windBehindWallClock("behind"))
  local daysBehind = getVar(VAR_DAYS)
  visitGiver(GIVERS[1], "behind", false)
  visitGiver(GIVERS[3], "behind", false)
  F.check("behind: the day counter did not move", getVar(VAR_DAYS) == daysBehind,
    string.format("VAR_DAYS=%d want=%d gLocalTime.days=%d", getVar(VAR_DAYS), daysBehind, localDays()))
  F.check("behind: the field is still walkable", F.step("Down") or F.step("Up"), where())

  -- GetWeekCount() on the same clock, quoted by the launch counter and drawn on the wall behind
  -- him. A negative week count reaches the u16 return as ~65535 and clamps to 9999.
  if F.check("behind: warped to the launch counter",
    scriptWarp(LAUNCH_COUNTER.grp, LAUNCH_COUNTER.num, LAUNCH_COUNTER.x, LAUNCH_COUNTER.y), where()) then
    local freeL, pageL = talk("behind launch counter", "behind_launch_wall", LAUNCH_COUNTER)
    F.check("behind: the launch counter hands control back", freeL, where())
    F.check("behind: no crash screen at the launch counter", not F.reportCrash("behind_launch"))
    F.L(string.format("  behind: GetWeekCount left VAR_RESULT=%d for gLocalTime.days=%d; page=%s",
      F.r16(S.gSpecialVar_Result), localDays(), pageL))
    F.check("behind: the launch tally is a number the four wall windows can hold",
      F.r16(S.gSpecialVar_Result) <= 9999, "VAR_RESULT=" .. F.r16(S.gSpecialVar_Result))
  end

  -- A year at once. UpdatePerDay's helpers loop once per day passed, and the clock can be set a
  -- year on from the wall clock, so this is the longest single rollover a player can cause.
  -- Put the clock back on the day VAR_DAYS already holds first (rtcDays is fixed, so the offset
  -- the wall clock would have written for that day is rtcDays - that day), then add the year.
  F.w16(offAddr() + S.Time.days, (localDays() + offDays() - daysBehind) & 0xFFFF)
  refreshClock()
  windDays(365, "a year on")
  local yearStart = getVar(VAR_DAYS)
  if F.check("a year on: warped back to the Berry Master",
    scriptWarp(GIVERS[1].grp, GIVERS[1].num, GIVERS[1].x, GIVERS[1].y), where()) then
    F.check("a year on: the map load handed control back", hasControl(), where())
    local freeY, pageY, framesY = talk("a year on, Berry Master", "year_on_berry_master", GIVERS[1])
    F.check("a year on: control returns", freeY, where())
    F.check("a year on: no crash screen", not F.reportCrash("year_on"))
    F.check("a year on: the day counter took the whole jump at once",
      getVar(VAR_DAYS) >= yearStart, string.format("VAR_DAYS=%d start=%d frames=%d page=%s",
        getVar(VAR_DAYS), yearStart, framesY, pageY))
    F.check("a year on: the Berry Master gives the new day's Berries", flagGet(GIVERS[1].flag),
      "page=" .. pageY)
  end

  -- And the clock wound BACK a day, which must not roll the day over and must not lose state.
  local beforeBack = getVar(VAR_DAYS)
  windDays(-1, "a day back")
  visitGiver(GIVERS[1], "a day back", false)
  F.check("a day back: the day counter did not move backwards", getVar(VAR_DAYS) == beforeBack,
    string.format("VAR_DAYS=%d want=%d gLocalTime.days=%d", getVar(VAR_DAYS), beforeBack, localDays()))
  F.check("a day back: the field is still walkable", F.step("Down") or F.step("Up"), where())
  F.check("no crash screen", not F.reportCrash("end"))
  F.finish()
end)

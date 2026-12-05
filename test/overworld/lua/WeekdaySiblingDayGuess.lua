-- Stress pass 18, timeevents lane. The seven Johto weekday siblings each hold a type-boost item
-- and hand it over only to a player who names their day: "If you can guess my favorite day, I'll
-- give you a reward." Six of them (Sunny, Monica, Wesley, Arthur, Frieda, Santos) ask with the
-- MULTI_DAYS_OF_WEEK list and answer a wrong row with Route29_Text_TuscanyNope. This suite plays
-- the question itself: it takes a wrong day first, then the right one, on
--
--   Route 29  Tuscany, Tuesday, Silk Scarf
--   Route 40  Monica,  Monday,  Sharp Beak   (the control: a sibling that already asks)
--
-- The discriminating read is menu.c's sMenu: a drawn 8-row list leaves maxCursorPos == 7. A
-- sibling who hands the item over with no list never gets there, and the wrong-day talk ends with
-- the item already in the Bag. Both are asserted, so neither a silent list nor a free gift passes.
--
-- Traps honoured: sMenu is a static that keeps the LAST menu's fields, so maxCursorPos is zeroed
-- before every wait; F.pick reads the cursor instead of counting blind Downs; the siblings are
-- approached from an adjacent walkable tile (they stand on their own obstacle tile).
--
-- Run via
--   test/overworld/mgba-run.sh test/overworld/lua/WeekdaySiblingDayGuess.lua --timeout 1800

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "WeekdaySiblingDayGuess")

local HUB_GROUP = 100
local ITEM_SILK_SCARF, ITEM_SHARP_BEAK = 425, 434
local DAY_ROWS = 8                     -- SUN..SAT + EXIT (MultichoiceList_DaysOfWeek)

-- MULTI_DAYS_OF_WEEK rows are SUN=0 .. SAT=6, EXIT=7.
local SUN, MON, TUE, WED, THU, FRI, SAT, EXIT = 0, 1, 2, 3, 4, 5, 6, 7

local SIBLINGS = {
  {
    name = "tuscany", grp = 75, map = 2, warp = 0,
    route = { { 34, 14 }, { 25, 14 }, { 25, 13 } }, facing = "Up",
    day = TUE, wrongDay = THU, item = ITEM_SILK_SCARF, flag = 0x6028,
  },
  {
    name = "monica", grp = 87, map = 1, warp = 9,
    route = { { 11, 15 }, { 19, 15 }, { 19, 14 } }, facing = "Up",
    day = MON, wrongDay = FRI, item = ITEM_SHARP_BEAK, flag = 0x612F,
  },
}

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

local function maxRow() return F.rs8(S.sMenu + S.Menu.maxCursorPos) end
local function forgetMenu() F.w8(S.sMenu + S.Menu.maxCursorPos, 0) end

-- Page the NPC's greeting with A and watch for the day list to be DRAWN. maxCursorPos is zeroed
-- first, so a 7 here is this talk's list and not the previous one's.
--
-- The budget is per PRESS, not per page, because a press landing mid-typewriter only finishes the
-- line it is on. Measured on the fixed ROM: Monica's two-page greeting needs 12 presses and
-- Tuscany's three-page one needs 15, so a 14-press budget passed Monica and timed Tuscany out one
-- press short and read her as never asking. 40 leaves room for the longest greeting of the seven.
local function waitForDayList(tries)
  for _ = 1, (tries or 40) do
    if maxRow() == DAY_ROWS - 1 then return true end
    F.press("A", 2); F.idle(35)
  end
  return maxRow() == DAY_ROWS - 1
end

local function talk(spec, tag)
  F.face(spec.facing)
  forgetMenu()
  F.press("A", 2); F.idle(40)
  local asked = waitForDayList()
  F.L(string.format("  %s %s: maxCursorPos=%d after the greeting", spec.name, tag, maxRow()))
  return asked
end

local function clearDialog()
  for _ = 1, 20 do F.press("B", 2); F.idle(30) end
end

local function visit(spec)
  local tag = spec.name
  if F.grp() == spec.grp and F.mapn() == spec.map then
    if not go(HUB_GROUP, 0, 0, tag .. "_via_hub") then
      F.check(tag .. ": left the map before warping in", false)
      return
    end
  end
  if not go(spec.grp, spec.map, spec.warp, tag) then
    F.check(tag .. ": warped to the map", false, string.format("grp=%d map=%d", F.grp(), F.mapn()))
    return
  end
  if not F.route(spec.route, tag) then
    local x, y = F.pos()
    F.check(tag .. ": walked to the sibling", false, string.format("stuck at (%d,%d)", x, y))
    return
  end

  local item0 = F.itemCount(spec.item)
  F.check(tag .. ": starts without the reward", item0 == 0 and not johtoFlag(spec.flag),
    string.format("count=%d flag=%s", item0, tostring(johtoFlag(spec.flag))))

  -- 1. A wrong day. The reward must stay with the sibling.
  local askedWrong = talk(spec, "wrong_day")
  F.check(tag .. ": asks which day is hers", askedWrong, "maxCursorPos=" .. maxRow())
  if askedWrong then
    F.check(tag .. ": the wrong day is selectable",
      F.pick(spec.wrongDay, tag .. "_wrong", 4), "cursor=" .. F.mcur())
  end
  clearDialog()
  F.shot(tag .. "_after_wrong_day")
  F.check(tag .. ": a wrong day hands over nothing",
    F.itemCount(spec.item) == 0 and not johtoFlag(spec.flag),
    string.format("count=%d flag=%s", F.itemCount(spec.item), tostring(johtoFlag(spec.flag))))

  -- 2. Her own day. The reward comes once.
  local askedRight = talk(spec, "right_day")
  F.check(tag .. ": asks again after a wrong guess", askedRight, "maxCursorPos=" .. maxRow())
  if askedRight then
    F.check(tag .. ": her own day is selectable",
      F.pick(spec.day, tag .. "_right", 4), "cursor=" .. F.mcur())
  end
  clearDialog()
  F.shot(tag .. "_after_right_day")
  F.check(tag .. ": her own day hands the reward over once",
    F.itemCount(spec.item) == 1 and johtoFlag(spec.flag),
    string.format("count=%d flag=%s", F.itemCount(spec.item), tostring(johtoFlag(spec.flag))))

  -- 3. Talking again must not repeat the gift.
  F.face(spec.facing)
  forgetMenu()
  for _ = 1, 8 do F.press("A", 2); F.idle(35) end
  clearDialog()
  F.check(tag .. ": a later talk gives no second reward", F.itemCount(spec.item) == 1,
    "count=" .. F.itemCount(spec.item))
  F.check(tag .. ": control returns after the talks", F.ow() and F.ensureFree())
  F.check(tag .. ": no crash screen", not F.reportCrash(tag))
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.check("player is free before the first warp", F.ensureFree())
  for _, spec in ipairs(SIBLINGS) do visit(spec) end
  F.finish()
end)

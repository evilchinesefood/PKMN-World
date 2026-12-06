-- Stress pass 18, timeevents2 lane. The five weekday siblings WeekdaySiblingDayGuess.lua does not
-- play, each given the day before theirs, the day after theirs and then their own day on their own
-- MULTI_DAYS_OF_WEEK list (these siblings do not read the clock: each asks the player to name the
-- day), and then talked to a second time the same day -- which is where the family states its own
-- birth order.
--
--   Route 32        Frieda, Friday,    Poison Barb
--   Route 36        Arthur, Thursday,  Hard Stone
--   Route 37        Sunny,  Sunday,    Magnet
--   Lake of Rage    Wesley, Wednesday, Black Belt
--   Blackthorn City Santos, Saturday,  Spell Tag
--
-- plus Tuscany (Route 29), whose second-talk page is not covered either.
--
-- The family's order is fixed by its own lines, in the game's own text:
--   Sunny   "My sisters and brothers are MONICA, TUSCANY, WESLEY, ARTHUR, FRIEDA and SANTOS.
--            They're all older than me!"            -> Sunday is the YOUNGEST, so Monday is first
--   Tuscany "Have you met MONICA, my older sister? Or my younger brother, WESLEY?"
--                                                   -> Monday < Tuesday < Wednesday
-- so the ranks are Monica 1, Tuscany 2, Wesley 3, Arthur 4, Frieda 5, Santos 6, Sunny 7. Any rank
-- a sibling claims for itself has to be that one. Two of them state a rank out loud, and this
-- suite reads both off the screen: a rank counted from Sunday (the MULTI_DAYS_OF_WEEK row order,
-- SUNDAY first) comes out one too high and contradicts the two lines above.
--
-- Every day guess is a real pick on the NPC's own MULTI_DAYS_OF_WEEK list, read through menu.c's
-- sMenu cursor rather than counted in blind Downs, and every verdict is the item count, the gift
-- flag or the page the NPC printed.
--
-- Run via
--   test/overworld/mgba-run.sh test/overworld/lua/WeekdaySiblingFamilyOrder.lua pokemonworld.gba \
--     --out _pwtest/ --timeout 1800

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "WeekdaySiblingFamilyOrder")

local HUB_GROUP = 100
local DAY_ROWS = 8                      -- SUN..SAT + EXIT (MultichoiceList_DaysOfWeek)
local SUN, MON, TUE, WED, THU, FRI, SAT = 0, 1, 2, 3, 4, 5, 6
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local FLAG_JOHTO_BASE = 0x6000

-- grp/num, the tile to stand on, the way to face, the sibling's day, the gift, and the rank the
-- family's own lines give them (Monday first, Sunday last).
local SIBLINGS = {
  { name = "Tuscany", grp = 75, num = 2,  x = 25, y = 13, face = "Up",    day = TUE, rank = 2,
    item = 425, flag = 0x6028 },
  { name = "Wesley",  grp = 91, num = 4,  x = 55, y = 16, face = "Up",    day = WED, rank = 3,
    item = 431, flag = 0x6161 },
  { name = "Arthur",  grp = 83, num = 2,  x = 47, y = 17, face = "Up",    day = THU, rank = 4,
    item = 437, flag = 0x6036 },
  { name = "Frieda",  grp = 75, num = 5,  x = 26, y = 78, face = "Right", day = FRI, rank = 5,
    item = 432, flag = 0x6037 },
  { name = "Santos",  grp = 93, num = 0,  x = 27, y = 40, face = "Up",    day = SAT, rank = 6,
    item = 438, flag = 0x6166 },
  { name = "Sunny",   grp = 83, num = 3,  x = 20, y = 27, face = "Up",    day = SUN, rank = 7,
    item = 428, flag = 0x60CF },
}

-- The ordinals the siblings' second-talk pages may use, and the rank each one means. An ordered
-- list, longest word first, so one page carrying two of them cannot depend on a hash order.
local ORDINALS = {
  { "seventh", 7 }, { "second", 2 }, { "fourth", 4 }, { "fifth", 5 },
  { "first", 1 }, { "third", 3 }, { "sixth", 6 },
}

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function johtoFlag(id)
  local a = F.sb3() + S.SaveBlock3.johtoFlags + (id - FLAG_JOHTO_BASE) // 8
  return (F.r8(a) & (1 << (id % 8))) ~= 0
end
local function maxRow() return F.rs8(S.sMenu + S.Menu.maxCursorPos) end
-- sMenu is a static that keeps the LAST menu's fields, so a 7 read without this is not proof that
-- THIS talk drew the list.
local function forgetMenu()
  F.w8(S.sMenu + S.Menu.maxCursorPos, 0)
  F.w8(S.sMenu + 2, 0)
end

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
-- A real `warp`: it drops the player on an exact tile, so a sibling 78 tiles down a route costs
-- the same as one beside a door, and nothing has to guess a path across the map.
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

-- The page a msgbox is printing, in the game's own charmap.
local function decode(addr, max)
  local out = {}
  for i = 0, (max or 300) - 1 do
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

-- Page the greeting with A until the day list is DRAWN (maxCursorPos == 7). The budget is per
-- press, not per page: a press landing mid-typewriter only finishes the line it is on, and the
-- longest of these greetings is three pages.
local function waitForDayList(tries)
  for _ = 1, (tries or 40) do
    if maxRow() == DAY_ROWS - 1 then return true end
    F.press("A", 2); F.idle(35)
  end
  return maxRow() == DAY_ROWS - 1
end

local function clearDialog()
  for _ = 1, 20 do
    if hasControl() then break end
    F.press("B", 2); F.idle(30)
  end
  for _ = 1, 10 do if hasControl() then break end F.press("A", 2); F.idle(30) end
end

-- Get the sibling talking. Route 37's Sunny is MOVEMENT_TYPE_WANDER_AROUND, so the tile she stands
-- on at map load is not the tile she stands on a second later: try the declared facing first, then
-- the rest, then re-warp (a map load puts every object back on its template tile) and try again.
local function startTalk(spec)
  -- Settle first. "not hasControl()" is the only signal that a talk started, so entering this
  -- while the PREVIOUS script is still releasing returns true having pressed nothing, and the
  -- caller then reads a page nobody printed (Sunny's second-talk page came back empty that way).
  for _ = 1, 240 do if hasControl() then break end F.idle(1) end
  for attempt = 1, 2 do
    for _, d in ipairs({ spec.face, "Up", "Right", "Down", "Left" }) do
      F.face(d)
      F.press("A", 2); F.idle(40)
      if not hasControl() then return true end
    end
    if attempt == 1 then scriptWarp(spec.grp, spec.num, spec.x, spec.y) end
  end
  return not hasControl()
end

-- One guess on a sibling's own list. Returns whether the list was drawn and the row was selected.
local function guess(spec, row, tag)
  forgetMenu()
  F.check(tag .. ": " .. spec.name .. " answers the A press", startTalk(spec), where())
  local asked = waitForDayList()
  F.check(tag .. ": asks which day is " .. spec.name .. "'s", asked, "maxCursorPos=" .. maxRow())
  local picked = false
  if asked then
    picked = F.pick(row, tag, 4)
    F.check(tag .. ": row " .. row .. " is selectable", picked, "cursor=" .. F.mcur())
  end
  clearDialog()
  return asked and picked
end

-- The second talk the same day: the sibling has nothing left to give, and says so. Returns the
-- longest page it printed, which is the one that carries the family talk.
local function secondTalk(spec, tag)
  local best, page = "", 0
  F.w8(S.gStringVar4, 0xFF)
  F.check(tag .. ": " .. spec.name .. " answers a second A press", startTalk(spec), where())
  -- Let the first page draw and finish typing before anything is shot or paged. Fourteen frames
  -- in, the box still holds the LAST talk's text (Tuscany's "I am certain it will be of use", from
  -- the gift she had just handed over), so a shot that early is a picture of the wrong sentence.
  F.idle(90)
  for i = 1, 4800 do
    local t = decode(S.gStringVar4)
    if #t > #best then best = t end
    if hasControl() and i > 150 then break end
    if i % 30 == 0 then
      -- Shoot BEFORE each A press: the screenshot the run keeps has to be of the claim itself, and
      -- an A press landing mid-typewriter only finishes the line it is on, so the rank sentence is
      -- several presses in (Tuscany's is on her third page). A shot after the box closes is a
      -- picture of a field.
      -- ...and not before the first page has finished typing. An A press landing mid-typewriter
      -- only finishes the line it is on, so the first seven presses are spent on page one's two
      -- lines and a shot before frame 210 is a picture of the greeting, not of a rank.
      local shotName = (spec.name .. "_second_talk_p" .. (page + 1)):gsub("%W", "_")
      if i >= 210 and page < 12 then
        page = page + 1
        F.shot(shotName)
      end
      F.press("A", 2)
    else
      F.idle(1)
    end
    if i % 600 == 0 and F.reportCrash(tag) then break end
  end
  F.idle(30)
  F.L(string.format("  %s second talk: %s", spec.name, best))
  clearDialog()
  F.check(tag .. ": control returns after the second talk", hasControl(), where())
  return best
end

-- Any rank the page claims for the speaker, as a number, or nil if it claims none.
local function claimedRank(page)
  local low = page:lower()
  for _, o in ipairs(ORDINALS) do
    if low:find("the " .. o[1], 1, true) then return o[2], o[1] end
  end
  return nil
end

local function visit(spec)
  local tag = spec.name
  if not F.check(tag .. ": warped onto the approach tile", scriptWarp(spec.grp, spec.num, spec.x, spec.y), where()) then
    return
  end
  F.check(tag .. ": starts without the gift",
    F.itemCount(spec.item) == 0 and not johtoFlag(spec.flag),
    string.format("count=%d flag=%s", F.itemCount(spec.item), tostring(johtoFlag(spec.flag))))

  -- The day BEFORE theirs, then the day AFTER theirs. Neither may hand the gift over.
  local before, after = (spec.day + 6) % 7, (spec.day + 1) % 7
  guess(spec, before, tag .. " the day before")
  F.shot((spec.name .. "_day_before"):gsub("%W", "_"))
  F.check(tag .. ": the day before hands over nothing",
    F.itemCount(spec.item) == 0 and not johtoFlag(spec.flag),
    string.format("count=%d flag=%s", F.itemCount(spec.item), tostring(johtoFlag(spec.flag))))
  guess(spec, after, tag .. " the day after")
  F.check(tag .. ": the day after hands over nothing",
    F.itemCount(spec.item) == 0 and not johtoFlag(spec.flag),
    string.format("count=%d flag=%s", F.itemCount(spec.item), tostring(johtoFlag(spec.flag))))

  -- Their own day.
  guess(spec, spec.day, tag .. " her own day")
  F.shot((spec.name .. "_own_day"):gsub("%W", "_"))
  F.check(tag .. ": " .. spec.name .. "'s own day hands the gift over once",
    F.itemCount(spec.item) == 1 and johtoFlag(spec.flag),
    string.format("count=%d flag=%s", F.itemCount(spec.item), tostring(johtoFlag(spec.flag))))

  -- The second talk the same day: no second gift, and the family talk has to match the family.
  local page = secondTalk(spec, tag)
  F.check(tag .. ": no second gift the same day", F.itemCount(spec.item) == 1,
    "count=" .. F.itemCount(spec.item))
  local rank, word = claimedRank(page)
  if rank then
    F.check(tag .. ": the rank " .. spec.name .. " claims matches the family's own order",
      rank == spec.rank,
      string.format("says %s (%d), the family's order makes %s %d: %s", word, rank, spec.name, spec.rank, page))
  else
    F.L(string.format("  %s claims no rank", spec.name))
  end
  F.check(tag .. ": no crash screen", not F.reportCrash(tag))
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.check("the player is free before the first warp", F.ensureFree())
  for _, spec in ipairs(SIBLINGS) do visit(spec) end
  F.finish()
end)

-- The three Johto contacts (#989, #1015) across a real day change.
--
-- Joey (Route 30) and Liz (Route 32) take one rematch a day and Wade (Route 31) hands over one Berry
-- a day, each behind a daily flag that UpdatePerDay clears when the clock reaches a new day. Pass 12
-- checked the flags by clearing them by hand; this suite lets the clock turn them over.
--
-- Day 1: Joey's and Liz's first battles and number swaps (two contacts registered on one day), and
-- Wade, beaten earlier, registered and handing over his Berry. The Match Call list is opened and the
-- clock is wound a day forward while it is on screen. Closing it, the contacts still count the old
-- day: daily state turns over on the next map load, as every daily flag in the game does (DoTimeBasedEvents
-- runs from the map loaders and Continue). After the next map load all three are waiting on the
-- list and on the phone, and each gives exactly one rematch or Berry on the new day.
--
-- Every talk, answer, battle, list scroll and call is real input; setup gives the lead, the contact
-- menu flags, Wade's defeat flag and the clock.
-- Run: test/overworld/mgba-run.sh test/overworld/lua/JohtoContactRollover.lua pokemonworld.gba

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "JohtoContactRollover")

local ROUTE30, ROUTE31, ROUTE32 = { 75, 3 }, { 75, 4 }, { 75, 5 }
local SPECIES_JOLTEON, MOVE_THUNDERBOLT = 135, 85
local VARS_START, VAR_REPEL_STEP_COUNT = 0x4000, 0x4021
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local FLAG_JOHTO_BASE = 0x6000
local FLAG_HAS_MATCH_CALL, FLAG_ADDED_MATCH_CALL_TO_POKENAV = 0x12F, 0x130
local FLAG_MOM_VISITED, FLAG_HIDE_ROUTE_30_NPCS = 24612, 24587
local FLAG_CONTACT_JOEY, FLAG_CONTACT_WADE, FLAG_CONTACT_LIZ, FLAG_CONTACT_LIZ_PRIZE_WAITING = 25188, 25189, 25190, 25191
local FLAG_DAILY_JOEY, FLAG_DAILY_WADE, FLAG_DAILY_LIZ = 2572, 2573, 2574
local TRAINER_FLAGS_START, TRAINER_JOEY, TRAINER_LIZ = 1280, 1060, 861
local JOHTO_EXT_TRAINER_ID_OFFSET, TRAINER_WADE = 1727, 1732

local TRACE = os.getenv("PW_CR_TRACE") == "1"
local SHOT_FRAME = 110
local CALM_FRAMES = 200 -- a battle transition leaves the field idle for a while before the battle

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function mapIs(m) return F.grp() == m[1] and F.mapn() == m[2] end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function flagAddr(id)
  if id >= FLAG_JOHTO_BASE then return F.sb3() + S.SaveBlock3.johtoFlags + ((id - FLAG_JOHTO_BASE) // 8), id % 8 end
  return F.sb1() + S.SaveBlock1.flags + id // 8, id % 8
end
local function flagGet(id) local a, b = flagAddr(id); return (F.r8(a) >> b) & 1 == 1 end
local function flagSet(id, on)
  local a, b = flagAddr(id)
  local v = F.r8(a)
  F.w8(a, on and (v | (1 << b)) or (v & ~(1 << b) & 0xFF))
end
local function wadeBeaten(on)
  local bit = TRAINER_WADE - JOHTO_EXT_TRAINER_ID_OFFSET
  local a = F.sb3() + S.SaveBlock3.johtoTrainerFlags + bit // 8
  local v = F.r8(a)
  F.w8(a, on and (v | (1 << (bit % 8))) or (v & ~(1 << (bit % 8)) & 0xFF))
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
local function giveMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 3) | (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  le16(b, 0)
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function scriptWarp(map, x, y)
  local b = { 0x39, map[1], map[2], 0xFF }; le16(b, x); le16(b, y)
  b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 900 do
    F.idle(1)
    if mapIs(map) and hasControl() then -- the map load (and DoTimeBasedEvents) has finished
      F.w16(F.sb1() + S.SaveBlock1.vars + (VAR_REPEL_STEP_COUNT - VARS_START) * 2, 250)
      return true
    end
  end
  return false
end

-- Face the trainer and talk; A answers every prompt (Yes) and picks the first move in a battle.
-- Returns whether a battle was fought before control came back.
local function talk(tag, shotName)
  local battled, calm, last = false, 0, ""
  F.idle(30)
  -- Unless the trainer has already spotted the player, start the talk and make sure it started.
  local function scriptActive() return F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_SHUTDOWN or not F.ow() end
  for _ = 1, 8 do
    if scriptActive() then break end
    F.face("Up"); F.idle(10); F.press("A", 2)
    for _ = 1, 30 do if scriptActive() then break end F.idle(1) end
  end
  F.check(tag .. ": the trainer answers", scriptActive(), where())
  for i = 1, 20000 do
    local state = string.format("ow=%s lock=%d ctx=%d", tostring(F.ow()), F.r8(S.sLockFieldControls),
      F.r8(S.sGlobalScriptContextStatus))
    if TRACE and state ~= last then F.L(string.format("    %s frame %d: %s", tag, i, state)); last = state end
    if not F.ow() then battled = true end
    if i == SHOT_FRAME and shotName then F.shot(shotName) end
    if hasControl() then
      calm = calm + 1
      if calm >= CALM_FRAMES then break end
      F.idle(1)
    else
      calm = 0
      -- Let the first page print in full for the screenshot before answering.
      if i % 12 == 0 and (i > SHOT_FRAME or not shotName) then F.press("A", 2) else F.idle(1) end
    end
    if i % 600 == 0 and F.reportCrash(tag) then break end
  end
  F.idle(20)
  if not F.check(tag .. ": control returns", hasControl(), where()) then F.shot(tag:gsub("%W", "_") .. "_stuck") end
  return battled
end


local FLAG_SYS_POKENAV_GET, FLAG_SYS_CLOCK_SET = 0x94A, 0x97D
local VAR_DAYS = 0x4040
local USM_ICO_POKENAV = 3
local SUBSTRUCT_MATCH_CALL_MAIN = 5
local MC = { numRegistered = 10, initFinished = 16, callback = 24, entries = 28 }
local MC_HEADER = { [22] = "JOEY", [23] = "WADE", [24] = "LIZ" }

local function getVar(id) return F.r16(F.sb1() + S.SaveBlock1.vars + (id - VARS_START) * 2) end
local function localDays() return F.rs16(S.gLocalTime) end
-- gLocalTime = RTC - localTimeOffset: winding the offset's days back by one moves the clock a day on.
local function windDay()
  local off = F.sb2() + S.SaveBlock2.localTimeOffset
  F.w16(off, (F.r16(off) - 1) & 0xFFFF)
  F.w16(S.gTimeUpdateCounter, 0)
  F.idle(10)
end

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
    elseif c == 0xB4 then out[#out + 1] = "'"
    elseif c == 0xB8 then out[#out + 1] = ","
    elseif c == 0xF0 then out[#out + 1] = ":"
    else out[#out + 1] = "?" end
  end
  return table.concat(out)
end
local function substruct(i)
  local res = F.r32(S.gPokenavResources)
  if res < 0x02000000 or res >= 0x02040000 then return nil end
  local p = F.r32(res + 16 + i * 4)
  if p < 0x02000000 or p >= 0x02040000 then return nil end
  return p
end
local function listReady()
  local p = substruct(SUBSTRUCT_MATCH_CALL_MAIN)
  return p and F.r32(p + MC.initFinished) ~= 0 and (F.r32(p + MC.callback) & ~1) == (S.CB2_HandleMatchCallInput & ~1)
end
local function selected()
  local l = substruct(SUBSTRUCT_LIST)
  if not l then return -1, -1 end
  return F.r16(l + WS) + F.r16(l + WS + 6), F.r16(l + WS + 2)
end
local function entry(i)
  local p = substruct(SUBSTRUCT_MATCH_CALL_MAIN)
  local a = p + MC.entries + i * 8 -- bool8, u16 mapSec (MAPSEC widening), u16 headerId; apcs-gnu pads to 8
  return F.r8(a) ~= 0, F.r16(a + 4)
end

local function openMatchCall(tag)
  for _ = 1, 10 do if hasControl() then break end F.press("B", 2); F.idle(20) end
  local offered = false
  for _ = 1, 3 do
    F.press("Start", 2); F.idle(60)
    offered = F.selectStartIcon(USM_ICO_POKENAV)
    if offered then break end
    for _ = 1, 4 do F.press("B", 2); F.idle(30) end
  end
  if not F.check(tag .. ": the Start menu offers the PokeGear", offered) then return false end
  F.press("A", 2); F.idle(240)
  F.press("Down", 2); F.idle(20); F.press("Down", 2); F.idle(20)
  F.press("A", 2)
  for _ = 1, 600 do if listReady() then break end F.idle(1) end
  F.idle(60)
  return F.check(tag .. ": the Match Call list opened", listReady(), where())
end
local function hasPokenavControl() return F.ow() and F.r8(S.sLockFieldControls) == 0 end
local function openMatchCall(tag)
  local offered = false
  for _ = 1, 3 do
    F.press("Start", 2); F.idle(60)
    offered = F.selectStartIcon(USM_ICO_POKENAV)
    if offered then break end
    for _ = 1, 4 do F.press("B", 2); F.idle(30) end
  end
  if not F.check(tag .. ": the Start menu offers the PokeGear", offered) then return false end
  F.press("A", 2); F.idle(240)
  F.press("Down", 2); F.idle(20); F.press("Down", 2); F.idle(20)
  F.press("A", 2)
  for _ = 1, 600 do if listReady() then break end F.idle(1) end
  F.idle(60)
  return F.check(tag .. ": the Match Call list opened", listReady(), where())
end
local function closeMatchCall(tag)
  for _ = 1, 20 do if F.ow() then break end F.press("B", 2); F.idle(90) end
  for _ = 1, 10 do if hasControl() then break end F.press("B", 2); F.idle(20) end
  F.check(tag .. ": back on the field", hasControl(), where())
end
-- The list rows of the three contacts, by name.
local function contactRows()
  local p = substruct(SUBSTRUCT_MATCH_CALL_MAIN)
  local rows = {}
  for i = 0, F.r16(p + MC.numRegistered) - 1 do
    local a = p + MC.entries + i * 8
    if F.r8(a) ~= 0 and MC_HEADER[F.r16(a + 4)] then rows[MC_HEADER[F.r16(a + 4)]] = i end
  end
  return rows
end
local function callRow(row, tag)
  for _ = 1, 40 do
    local l = substruct(17)
    local s = l and (F.r16(l + 2184) + F.r16(l + 2184 + 6)) or -1
    if s == row then break end
    F.press(s < row and "Down" or "Up", 1); F.idle(12)
  end
  F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2); F.idle(30)
  F.press("A", 2)
  for t = 1, 900 do
    if F.r8(S.gStringVar4) ~= 0xFF then break end
    if t % 40 == 0 then F.press("A", 2) else F.idle(1) end
  end
  local text = decode(S.gStringVar4)
  F.idle(120)
  F.shot(tag:gsub("%W", "_"))
  for _ = 1, 40 do
    if listReady() then break end
    F.press("A", 2); F.idle(40)
  end
  F.L("  " .. tag .. ": " .. text)
  return text
end
local function callAll(tag, want)
  local rows = contactRows()
  for _, name in ipairs({ "JOEY", "WADE", "LIZ" }) do
    if F.check(tag .. ": " .. name .. " is on the list", rows[name] ~= nil) then
      local text = callRow(rows[name], tag .. " " .. name)
      F.check(tag .. ": " .. name .. " says " .. want[name], text:find(want[name], 1, true) ~= nil, text)
    end
  end
end

local LEMONADE = 0

local DAILY = { JOEY = FLAG_DAILY_JOEY, WADE = FLAG_DAILY_WADE, LIZ = FLAG_DAILY_LIZ }
local function dailies()
  return string.format("joey=%s wade=%s liz=%s", tostring(flagGet(FLAG_DAILY_JOEY)), tostring(flagGet(FLAG_DAILY_WADE)),
    tostring(flagGet(FLAG_DAILY_LIZ)))
end
-- What each contact says on the phone when the day is used up, and when it is not.
local BUSY = { JOEY = "Call me again tomorrow", WADE = "I hope that BERRY helps", LIZ = "Try me tomorrow" }
local READY = { JOEY = "Come battle me on ROUTE 30", WADE = "Come get it on ROUTE 31", LIZ = "Come to ROUTE 32" }

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  giveMon(SPECIES_JOLTEON, 10, { MOVE_THUNDERBOLT })
  F.check("setup: a level 10 Jolteon leads", F.r8(S.gPartiesCount) == 1)
  flagSet(FLAG_HAS_MATCH_CALL, true); flagSet(FLAG_ADDED_MATCH_CALL_TO_POKENAV, true); flagSet(FLAG_SYS_POKENAV_GET, true)
  flagSet(FLAG_MOM_VISITED, true); flagSet(FLAG_HIDE_ROUTE_30_NPCS, false)
  F.L("  clock set flag " .. tostring(flagGet(FLAG_SYS_CLOCK_SET)))
  flagSet(FLAG_SYS_CLOCK_SET, true)
  for _, f in ipairs({ FLAG_CONTACT_JOEY, FLAG_CONTACT_WADE, FLAG_CONTACT_LIZ, FLAG_CONTACT_LIZ_PRIZE_WAITING,
                       FLAG_DAILY_JOEY, FLAG_DAILY_WADE, FLAG_DAILY_LIZ }) do flagSet(f, false) end
  flagSet(TRAINER_FLAGS_START + TRAINER_JOEY, false); flagSet(TRAINER_FLAGS_START + TRAINER_LIZ, false)
  wadeBeaten(true)

  -- Day 1.
  F.check("Joey: warped beside him", scriptWarp(ROUTE30, 20, 29), where())
  local day1 = getVar(VAR_DAYS)
  F.check("day 1: the day counter follows the clock after a map load", day1 == localDays(),
    string.format("VAR_DAYS=%d clock=%d", day1, localDays()))
  F.check("Joey day 1: the first battle", talk("Joey day 1"))
  F.check("Joey day 1: registered, and today's battle is used up", flagGet(FLAG_CONTACT_JOEY) and flagGet(FLAG_DAILY_JOEY))
  F.check("Wade: warped beside him", scriptWarp(ROUTE31, 27, 11), where())
  F.check("Wade day 1: the number swap starts no battle", not talk("Wade day 1") and flagGet(FLAG_CONTACT_WADE))
  F.check("Wade day 1: today's Berry still waits", not flagGet(FLAG_DAILY_WADE))
  talk("Wade day 1, Berry", "Wade_day1_berry")
  F.check("Wade day 1: today's Berry handed over", flagGet(FLAG_DAILY_WADE))
  F.check("Liz: warped beside her", scriptWarp(ROUTE32, 20, 32), where())
  F.check("Liz day 1: the first battle", talk("Liz day 1"))
  F.check("Liz day 1: registered, and today's battle is used up", flagGet(FLAG_CONTACT_LIZ) and flagGet(FLAG_DAILY_LIZ))
  F.check("Joey day 1: the day is still used up after Liz's battle", flagGet(FLAG_DAILY_JOEY), dailies())

  -- The list on day 1, then midnight passes while it is on screen.
  if openMatchCall("day 1 list") then
    F.shot("day1_list")
    callAll("day 1 phone", BUSY)
    windDay()
    for _ = 1, 120 do F.idle(1) end
    F.shot("day2_list_still_open")
    callAll("midnight on the list screen phone", BUSY)
    closeMatchCall("day 1 list")
  end
  F.check("after the list: the day counter has not moved without a map load", getVar(VAR_DAYS) == day1,
    "VAR_DAYS=" .. getVar(VAR_DAYS))
  F.check("after the list: the daily flags still count day 1", flagGet(FLAG_DAILY_JOEY) and flagGet(FLAG_DAILY_WADE)
    and flagGet(FLAG_DAILY_LIZ), dailies())
  F.check("after the list: Liz starts no second battle before the day turns over", not talk("Liz before the map load",
    "Liz_before_map_load"))

  -- The next map load turns the day over.
  F.check("Liz day 2: warped back beside her", scriptWarp(ROUTE32, 20, 32), where())
  F.check("day 2: the day counter moved on once", getVar(VAR_DAYS) == day1 + 1, "VAR_DAYS=" .. getVar(VAR_DAYS))
  F.check("day 2: every daily flag is clear", not flagGet(FLAG_DAILY_JOEY) and not flagGet(FLAG_DAILY_WADE)
    and not flagGet(FLAG_DAILY_LIZ), dailies())
  F.check("day 2: all three stay registered", flagGet(FLAG_CONTACT_JOEY) and flagGet(FLAG_CONTACT_WADE) and flagGet(FLAG_CONTACT_LIZ))
  if openMatchCall("day 2 list") then
    F.shot("day2_list")
    callAll("day 2 phone", READY)
    closeMatchCall("day 2 list")
  end
  F.check("Liz day 2: the rematch is fought", talk("Liz day 2", "Liz_day2_offer"))
  F.check("Liz day 2: the day is used up and the Lemonade handed over", flagGet(FLAG_DAILY_LIZ)
    and not flagGet(FLAG_CONTACT_LIZ_PRIZE_WAITING), dailies())
  F.check("Liz day 2: no second rematch", not talk("Liz day 2, again"))
  F.check("Joey day 2: warped beside him", scriptWarp(ROUTE30, 20, 29), where())
  F.check("Joey day 2: the rematch is fought", talk("Joey day 2", "Joey_day2_offer"))
  F.check("Joey day 2: the day is used up", flagGet(FLAG_DAILY_JOEY))
  F.check("Joey day 2: no second rematch", not talk("Joey day 2, again"))
  F.check("Wade day 2: warped beside him", scriptWarp(ROUTE31, 27, 11), where())
  talk("Wade day 2", "Wade_day2")
  F.check("Wade day 2: one Berry for the new day", flagGet(FLAG_DAILY_WADE))
  F.check("day 2: the day counter moved only once", getVar(VAR_DAYS) == day1 + 1, "VAR_DAYS=" .. getVar(VAR_DAYS))
  if openMatchCall("day 2 list after") then
    callAll("day 2 phone after", BUSY)
    closeMatchCall("day 2 list after")
  end
  F.check("no crash screen", not F.reportCrash("end"))
  F.finish()
end)

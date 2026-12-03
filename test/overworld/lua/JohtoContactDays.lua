-- The three Johto route-trainer contacts (#989) on the day the number is swapped.
--
-- Joey (Route 30) and Liz (Route 32) take one rematch a day and Wade (Route 31) hands over one
-- Berry a day, each behind a daily flag. Swapping numbers used to set that flag as well, on the
-- assumption that the player had just had the first battle. A player who declines the number (or
-- has no contact menu yet) and comes back another day swaps numbers with nothing done that day,
-- and was then told "We already battled today" by a trainer who had not battled, while Wade said
-- "No more BERRIES today" (and "I hope that BERRY helps!" on the phone) without having given one.
--
-- For Joey and Liz the suite plays two days:
--   first day   the real first battle, Yes to the number: today's battle is used up, so talking
--               again starts no battle;
--   later day   the state a declined number leaves the next day (beaten, not registered, no daily
--               flag; set up by clearing the two flags): Yes to the number, and the rematch must
--               still be on offer, start, and use the day up once it is won. Liz hands over her
--               Lemonade.
-- For Wade: beaten on an earlier day, Yes to the number, and talking to him again must hand over
-- today's Berry.
--
-- Every talk, answer and battle is real input. A level 10 Jolteon with Thunderbolt leads: a
-- Pokemon met at a higher level does not obey a player with no Badges, and the battles drag.
-- Run: test/overworld/mgba-run.sh test/overworld/lua/JohtoContactDays.lua pokemonworld.gba

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "JohtoContactDays")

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

local TRACE = os.getenv("PW_CONTACT_TRACE") == "1"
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
    if mapIs(map) and (hasControl() or not F.ow()) then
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

-- Joey and Liz: the first day's real battle, then a later day's number swap.
local function rematchContact(name, map, x, y, trainer, contactFlag, dailyFlag)
  F.L("== " .. name .. " ==")
  flagSet(TRAINER_FLAGS_START + trainer, false)
  flagSet(contactFlag, false); flagSet(dailyFlag, false)
  F.check(name .. ": warped beside the trainer", scriptWarp(map, x, y), where())

  local battled = talk(name .. " first day")
  F.check(name .. " first day: the first battle was fought", battled and flagGet(TRAINER_FLAGS_START + trainer))
  F.check(name .. " first day: the number was swapped", flagGet(contactFlag))
  F.check(name .. " first day: today's battle is used up", flagGet(dailyFlag))
  battled = talk(name .. " first day, again", name .. "_first_day_again")
  F.check(name .. " first day: talking again starts no second battle", not battled)

  -- The next day, had the number been declined: beaten, not registered, a fresh day.
  flagSet(contactFlag, false); flagSet(dailyFlag, false)
  battled = talk(name .. " later day")
  F.check(name .. " later day: the number was swapped without a battle", flagGet(contactFlag) and not battled)
  F.check(name .. " later day: swapping numbers does not use up the day", not flagGet(dailyFlag))
  battled = talk(name .. " later day, again", name .. "_later_day_again")
  F.check(name .. " later day: the rematch is offered and fought", battled)
  F.check(name .. " later day: the rematch uses up the day", flagGet(dailyFlag))
  battled = talk(name .. " later day, third talk")
  F.check(name .. " later day: no second rematch", not battled)
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  giveMon(SPECIES_JOLTEON, 10, { MOVE_THUNDERBOLT })
  F.check("setup: a level 10 Jolteon leads", F.r8(S.gPartiesCount) == 1)
  -- What Mom's Pokegear scene leaves: the contact menu, and Joey standing on Route 30.
  flagSet(FLAG_HAS_MATCH_CALL, true); flagSet(FLAG_ADDED_MATCH_CALL_TO_POKENAV, true)
  flagSet(FLAG_MOM_VISITED, true); flagSet(FLAG_HIDE_ROUTE_30_NPCS, false)

  rematchContact("Joey", ROUTE30, 20, 29, TRAINER_JOEY, FLAG_CONTACT_JOEY, FLAG_DAILY_JOEY)

  rematchContact("Liz", ROUTE32, 20, 32, TRAINER_LIZ, FLAG_CONTACT_LIZ, FLAG_DAILY_LIZ)
  F.check("Liz later day: the Lemonade was handed over, not left waiting", not flagGet(FLAG_CONTACT_LIZ_PRIZE_WAITING))

  F.L("== Wade ==")
  wadeBeaten(true)
  flagSet(FLAG_CONTACT_WADE, false); flagSet(FLAG_DAILY_WADE, false)
  F.check("Wade: warped beside the trainer", scriptWarp(ROUTE31, 27, 11), where())
  local battled = talk("Wade later day")
  F.check("Wade later day: the number was swapped without a battle", flagGet(FLAG_CONTACT_WADE) and not battled)
  F.check("Wade later day: today's Berry is still waiting", not flagGet(FLAG_DAILY_WADE))
  local waiting = not flagGet(FLAG_DAILY_WADE)
  talk("Wade later day, again", "Wade_later_day_again")
  F.check("Wade later day: talking again hands over today's Berry", waiting and flagGet(FLAG_DAILY_WADE))
  talk("Wade later day, third talk", "Wade_third_talk")

  F.check("no crash screen", not F.reportCrash("end"))
  F.finish()
end)

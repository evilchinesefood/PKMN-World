-- What the Bug-Catching Contest ANNOUNCES when it ends for a reason other than the clock.
--
-- Three things end the contest early: the last contest ball (#1084 gave that its own "The contest
-- is over!"), the attendant's "Would you like to end the contest?", and a catch that fills the
-- party (CB2_EndBugContestBattle's partyCount == PARTY_SIZE branch). The last two still ran
-- BugContest_EventScript_TimesUp, so the PA said "Ding-dong! Time's up!" with minutes left on an
-- 8-minute (28,800 frame) limit. Crystal's officer never says that: finishing early answers
-- "OK. Please wait here for the announcement of the winners."
--
-- Scenarios (`PW_BCEND_ONLY=<name>` runs one):
--   retire     - enter the contest, walk onto the exit trigger and answer YES. The announcement
--                must not claim the time is up, and the contest must still end at the gate.
--   full_party - enter the contest and catch five Pokemon for real (the foe weakened to 1 HP and
--                asleep before each throw, so the roll lands). The fifth catch makes the party six
--                and ends the contest; the announcement must name that, not the clock, and it must
--                come while the timer still has frames left.
--
-- The region, the debug team and the warps are setup. Entering, the grass walk, the throws, the
-- retire choice and every message are real input. Each scenario reads the announcement out of
-- gStringVar4 as it prints and records the contest timer's elapsed frames beside it.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/BugContestEndReasonText.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "BugContestEndReasonText")

local REGION_JOHTO = 2
local POCKET_POKE_BALLS = 1
local ITEM_SAFARI_BALL = 23
local GATE_G, GATE_M = 83, 7
local CONTEST_G, CONTEST_M = 83, 5
local FLAG_SYS_POKEMON_GET = 0x948
local FLAG_SYS_BUG_CONTEST_MODE = 0x948 + 0x21
local VAR_BUG_CONTEST_STATE = 0xA080 + 0x0E
local DAILY_CONTEST_BIT = 0xC1
local B_OUTCOME_CAUGHT = 7
local PARTY_SIZE = 6
local TIME_LIMIT = 60 * 60 * 8
local ONLY = os.getenv("PW_BCEND_ONLY")
local CORRIDOR = { { 12, 43 }, { 15, 43 }, { 15, 42 }, { 18, 42 }, { 18, 34 },
                   { 15, 34 }, { 15, 32 }, { 11, 32 }, { 11, 30 }, { 9, 30 }, { 9, 29 } }

local function count() return F.r8(S.gPartiesCount) end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function inContest() return F.grp() == CONTEST_G and F.mapn() == CONTEST_M end
local function atGate() return F.grp() == GATE_G and F.mapn() == GATE_M end
local function state() return F.r16(F.sb3() + S.SaveBlock3.regionVars + (VAR_BUG_CONTEST_STATE - 0xA000) * 2) end
local function sb1Flag(id, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + (id // 8), 1 << (id % 8)
  if on == nil then return (F.r8(a) & m) ~= 0 end
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function setJohto()
  F.w32(S.gCurrentRegion, REGION_JOHTO)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_JOHTO)
end
local function key() return F.r16(F.sb2() + S.SaveBlock2.encryptionKey) end
local function slotAddr(i) return F.r32(S.gBagPockets + POCKET_POKE_BALLS * S.BagPocket.stride) + i * 4 end
local function safariSlot()
  for i = 0, F.pocketCap(POCKET_POKE_BALLS) - 1 do
    if F.r16(slotAddr(i)) == ITEM_SAFARI_BALL then return i end
  end
end
local function safariCount()
  local i = safariSlot()
  if not i then return 0 end
  return F.r16(slotAddr(i) + 2) ~ key()
end
local function inBattle() return (F.cb2() & ~1) == (S.BattleMainCB2 & ~1) end
local function hasControl() return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == 2 end
-- How far the 8-minute wall clock has run. The timer counts gMain.vblankCounter1, which the
-- contest's own start time is sampled from, so the difference is the elapsed frame count.
local MAIN_VBLANK_COUNTER1 = 0x20 -- struct Main.vblankCounter1 (include/main.h)
local function elapsed() return (F.r32(S.gMain + MAIN_VBLANK_COUNTER1) - F.r32(S.sBugContestStartTime)) & 0xFFFFFFFF end

-- gStringVar4 as plain text (letters, digits, common punctuation; line breaks as spaces).
local CH = { [0x00] = " ", [0x1B] = "e", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xAE] = "-", [0xB0] = "...",
             [0xB8] = ",", [0xB4] = "'", [0xFE] = " ", [0xFA] = " ", [0xFB] = " " }
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
local function text()
  local t = {}
  for i = 0, 400 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF then break end
    t[#t + 1] = CH[c] or "#"
  end
  return (table.concat(t):gsub("%s+", " "))
end

local function tapDown(n) for _ = 1, n do F.press("Down", 3); F.idle(16) end end
local function drain(tries)
  for i = 1, tries or 40 do
    F.press("B", 3); F.idle(20)
    if i % 5 == 0 and F.ensureFree() then return true end
  end
  return F.ensureFree()
end
local function debugAction(path, tag)
  F.dbg(); F.idle(60)
  for i, row in ipairs(path) do
    tapDown(row); F.press("A", 3); F.idle(i == #path and 240 or 60)
  end
  if not drain(20) then F.L("  debug action " .. tag .. " did not return to the field") return false end
  return true
end

local function enterContest()
  F.leg(4, 2); F.face("Left"); F.press("A", 3); F.idle(40)
  for _ = 1, 400 do
    F.press("A", 2); F.idle(18)
    if inContest() and F.ow() then break end
  end
  drain(30)
  return inContest() and sb1Flag(FLAG_SYS_BUG_CONTEST_MODE)
end

-- Walk the y=29 grass band until a wild battle starts.
local function findBattle(tag, skipCorridor)
  if not skipCorridor then F.route(CORRIDOR, tag .. "_corridor") end
  local dir = "Right"
  for _ = 1, 400 do
    if inBattle() then return true end
    local x, y = F.pos()
    if y ~= 29 then F.leg(x, 29) end
    if dir == "Right" and x >= 31 then dir = "Left" elseif dir == "Left" and x <= 10 then dir = "Right" end
    if not F.step(dir) then
      for _ = 1, 60 do if inBattle() then return true end; emu.frameadvance() end
      if not inBattle() then dir = (dir == "Right") and "Left" or "Right"; F.press("B", 2); F.idle(20) end
    end
  end
  return inBattle()
end

-- In battle: weaken the foe to 1 HP and asleep, throw contest balls with the R shortcut until it
-- is caught or the balls run out (then flee), and page the text with B, which also declines the
-- nickname screen. Returns the battle outcome.
local function catchOne(tag)
  for _ = 1, 1500 do if F.battlers() >= 2 then break end; emu.frameadvance() end
  local threw, shot, outcome = 0, false, 0
  for i = 1, 9000 do
    if F.outcome() ~= 0 then outcome = F.outcome() end
    if not inBattle() then break end
    local cb = F.r32(S.gBattlerControllerFuncs) & ~1
    local action = false
    for _, fn in ipairs(S.ActionInputFunctions) do if cb == (fn & ~1) then action = true end end
    if action then
      F.idle(20)
      if not shot then F.shot(tag .. "_action"); shot = true end
      F.w16(S.gBattleMons + S.BattlePokemon.size + S.BattlePokemon.hp, 1)
      F.w32(S.gBattleMons + S.BattlePokemon.size + S.BattlePokemon.status1, 3)
      if safariCount() == 0 or threw >= 8 then
        F.w8(S.gActionSelectionCursor, 3); F.press("A", 2); F.idle(20)
      elseif F.r8(S.gLastUsedBallMenuPresent) ~= 0 then
        F.press("R", 2); threw = threw + 1; F.idle(30)
      else
        F.idle(10)
      end
    elseif i % 15 == 0 then
      F.press(threw > 0 and "B" or "A", 2); joypad.set({})
    else
      emu.frameadvance()
    end
    if i % 120 == 0 and F.reportCrash(tag .. "_battle") then break end
  end
  for _ = 1, 900 do
    if F.outcome() ~= 0 then outcome = F.outcome() end
    if F.ow() then break end
    emu.frameadvance()
  end
  return outcome
end

-- Page messages until the contest ends, collecting every distinct gStringVar4 along the way and
-- answering the judging party screen. Returns the list of lines and the elapsed frames at the
-- first line that appeared after `from`.
local function collectUntilGate(tag, seen, ignore)
  local lines, firstElapsed = {}, nil
  local last = seen or ""
  for i = 1, 3000 do
    if F.reportCrash(tag .. "_after") then break end
    local t = text()
    if t ~= last and t ~= "" then
      last = t
      if not (ignore and t:find(ignore)) then lines[#lines + 1] = t end
      if #lines == 1 and not firstElapsed then firstElapsed = elapsed(); F.idle(180); F.shot(tag .. "_announcement") end
      F.L(string.format("  %s text: %s", tag, t))
    end
    if atGate() and not sb1Flag(FLAG_SYS_BUG_CONTEST_MODE) then break end
    if F.cb2() == (S.CB2_UpdatePartyMenu & ~1) then
      F.idle(30); F.press("Down", 2); F.idle(20); F.press("A", 2); F.idle(40)
      if F.cb2() == (S.CB2_UpdatePartyMenu & ~1) then F.press("A", 2); F.idle(40) end
    else
      F.press("A", 2); F.idle(12)
    end
  end
  drain(30)
  return lines, firstElapsed
end

local function saysTimesUp(lines)
  for _, t in ipairs(lines) do if t:find("Time's up") then return t end end
  return nil
end

local function clearDaily()
  local a = F.sb3() + S.SaveBlock3.johtoFlags + (DAILY_CONTEST_BIT // 8)
  F.w8(a, F.r8(a) & ~(1 << (DAILY_CONTEST_BIT % 8)) & 0xFF)
end

-- The attendant's own "Would you like to end the contest?" (the exit trigger at the gate side).
local function retire()
  local tag = "retire"
  if not F.check(tag .. ": the attendant lets the player in", enterContest(), where()) then return end
  F.shot(tag .. "_entered")
  local before = text()
  F.leg(13, 48)
  F.step("Down")
  local lines, at = collectUntilGate(tag, before, "Would you like to end")
  local bad = saysTimesUp(lines)
  F.check(tag .. ": ending the contest early does not announce the time is up",
    bad == nil, string.format("elapsed=%s limit=%d said=%s", tostring(at), TIME_LIMIT, tostring(bad)))
  F.check(tag .. ": the announcement says the contest is over",
    lines[1] ~= nil and lines[1]:find("contest is over") ~= nil, "first=" .. tostring(lines[1]))
  F.check(tag .. ": the clock really had time left", at ~= nil and at < TIME_LIMIT,
    string.format("elapsed=%s limit=%d", tostring(at), TIME_LIMIT))
  F.check(tag .. ": the contest ends back at the gate with contest mode off",
    atGate() and not sb1Flag(FLAG_SYS_BUG_CONTEST_MODE),
    where() .. " state=" .. state())
  clearDaily()
end

-- Five real catches fill the party; the fifth ends the contest from CB2_EndBugContestBattle.
-- A ball that breaks free just costs another ball, so the hunt runs until the party is six.
local function fullParty()
  local tag = "full_party"
  if not F.check(tag .. ": the attendant lets the player in with 30 balls",
    enterContest() and safariCount() == 30, where() .. " balls=" .. safariCount()) then return end
  F.check(tag .. ": the contest party is the lead alone", count() == 1, "count=" .. count())
  local caught, ended, full = 0, false, 0
  local lines, at = {}, nil
  for n = 1, 12 do
    if not F.check(string.format("%s: a wild battle starts in the grass (%d)", tag, n),
      findBattle(tag .. n, n > 1), where()) then return end
    local before = text()
    local outcome = catchOne(tag .. n)
    if outcome == B_OUTCOME_CAUGHT then caught = caught + 1 end
    F.L(string.format("  %s %d: outcome=%d party=%d balls=%d elapsed=%d", tag, n, outcome, count(),
      safariCount(), elapsed()))
    if count() >= PARTY_SIZE then
      ended, full = true, count()
      lines, at = collectUntilGate(tag, before)
      break
    end
    -- the contest goes on: page whatever the battle left and keep hunting
    drain(20)
    if not inContest() then break end
  end
  if not F.check(tag .. ": five catches filled the party", ended and caught >= PARTY_SIZE - 1,
    string.format("caught=%d party=%d", caught, full)) then return end
  local bad = saysTimesUp(lines)
  F.check(tag .. ": a catch that fills the party does not announce the time is up",
    bad == nil, string.format("elapsed=%s limit=%d said=%s", tostring(at), TIME_LIMIT, tostring(bad)))
  F.check(tag .. ": the announcement says the party is the reason",
    lines[1] ~= nil and lines[1]:find("carry any") ~= nil, "first=" .. tostring(lines[1]))
  F.check(tag .. ": the clock really had time left", at ~= nil and at < TIME_LIMIT,
    string.format("elapsed=%s limit=%d", tostring(at), TIME_LIMIT))
  F.check(tag .. ": the contest ends back at the gate with contest mode off",
    atGate() and not sb1Flag(FLAG_SYS_BUG_CONTEST_MODE), where() .. " state=" .. state())
  F.check(tag .. ": the parked team came back", count() >= 1 and count() <= PARTY_SIZE, "count=" .. count())
  clearDaily()
end

local SCENARIOS = { { "retire", retire }, { "full_party", fullParty } }

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  setJohto()
  sb1Flag(FLAG_SYS_POKEMON_GET, true)
  F.check("setup: debug Set Party ran", debugAction({ 2, 9 }, "set_party") and count() >= 1, "count=" .. count())
  local n = 0
  for _, sc in ipairs(SCENARIOS) do
    if not ONLY or ONLY == sc[1] then
      n = n + 1
      if n > 1 then F.warpTo(1, 0, 0, 0, 0, 0, 0, 0, 0, 100, 0, "hub" .. n) end
      local ok = F.warpTo(0, 8, 3, 0, 0, 7, 0, 0, 0, GATE_G, GATE_M, "gate_" .. sc[1])
      setJohto()
      if not F.check("warp to the National Park gate for " .. sc[1], ok, where()) then break end
      sc[2]()
    end
  end
  F.check("no crash", not F.crashScreen())
  F.finish()
end)

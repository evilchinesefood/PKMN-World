-- The Bug-Catching Contest when the 8-minute limit runs out during a battle, with and without the
-- last contest ball.
--
-- The contest has two endings: "Time's up!" (BugContestCheckTimeLimit, on a field step once the
-- wall-clock limit has passed; the clock keeps running in battle) and, since #1084, "The contest is
-- over!" (CB2_EndBugContestBattle, once the battle that used the last ball is over). A battle that
-- outlasts the limit and uses the last ball must end the contest once: one announcement, one
-- judging (or one forfeit), the team back at the gate with contest mode off. A battle that outlasts
-- the limit with balls left must give "Time's up!" on the first step and nothing else.
--
-- Every scene is real input: the attendant's entry, the grass walk, the battle, the R last-ball
-- throw, the wait in battle (the limit really passes, about 28,800 frames), the steps and the
-- judging. Setup gives a debug team; the ball count is cut to one (or two) after the attendant
-- hands out its 30. The announcements are read from gStringVar4 as they are printed.
--
-- Cases: lastball_catch (weakened foe, caught with the last ball as the limit passes mid-throw),
-- lastball_miss (the foe at full HP and fled from after the throw, the limit passed in battle),
-- balls_left (two balls, one thrown, the limit passed in battle, the battle fled).
-- PW_CONTEST_ONLY=<text> runs only the cases whose name contains it.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/BugContestTimeLastBall.lua <rom.gba> --timeout 1800

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "BugContestTimeLastBall")

local REGION_JOHTO = 2
local POCKET_POKE_BALLS = 1
local ITEM_SAFARI_BALL = 23
local GATE_G, GATE_M = 83, 7
local CONTEST_G, CONTEST_M = 83, 5
local FLAG_SYS_POKEMON_GET = 0x948
local FLAG_SYS_BUG_CONTEST_MODE = 0x948 + 0x21
local VAR_BUG_CONTEST_STATE = 0xA080 + 0x0E
local VAR_REPEL_STEP_COUNT = 0x4021
local DAILY_CONTEST_BIT = 0xC1
local B_OUTCOME_CAUGHT = 7
local LIMIT = 60 * 60 * 8
local ONLY = os.getenv("PW_CONTEST_ONLY")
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
local function setVar(v, val) F.w16(F.sb1() + S.SaveBlock1.vars + (v - 0x4000) * 2, val) end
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
local function setSafariCount(n)
  local i = safariSlot()
  if i then F.w16(slotAddr(i) + 2, n ~ key()) end
end
local function inBattle() return (F.cb2() & ~1) == (S.BattleMainCB2 & ~1) end
local function hasControl() return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == 2 end
local function vblank() return F.r32(S.gMain + 0x20) end
local function elapsed() return (vblank() - F.r32(S.sBugContestStartTime)) & 0xFFFFFFFF end
local function timerOn() return F.r8(S.sBugContestTimerActive) ~= 0 end

-- Announcements as printed: "Ding-dong! Time's up!" and "Ding-dong! The contest is over!". The
-- character after "Ding-dong! T" tells them apart (i for Time's, h for The).
local DING = { 0xBE, 0xDD, 0xE2, 0xDB }
local seen = { times = 0, over = 0, judged = 0, forfeit = 0 }
local last = ""
local function poll()
  local b = {}
  for k = 0, 15 do b[#b + 1] = string.char(F.r8(S.gStringVar4 + k)) end
  local s = table.concat(b)
  if s == last then return end
  last = s
  local ding = true
  for k = 1, 4 do if s:byte(k) ~= DING[k] then ding = false end end
  if ding then
    if s:byte(13) == 0xDD then seen.times = seen.times + 1 else seen.over = seen.over + 1 end
    F.L(string.format("  announcement: %s (times=%d over=%d)", s:byte(13) == 0xDD and "Time's up" or "contest is over",
      seen.times, seen.over))
  end
end
local function wait(n) for _ = 1, n do poll(); emu.frameadvance() end end
local function press(b, n) joypad.set({ [b] = true }); wait(n or 2); joypad.set({}) end

local function tapDown(n) for _ = 1, n do F.press("Down", 3); F.idle(16) end end
local function drain(tries)
  for i = 1, tries or 40 do
    press("B", 3); wait(20)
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

local function findBattle(tag)
  F.route(CORRIDOR, tag .. "_corridor")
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

local function atActionMenu()
  local cb = F.r32(S.gBattlerControllerFuncs) & ~1
  for _, fn in ipairs(S.ActionInputFunctions) do if cb == (fn & ~1) then return true end end
  return false
end

-- In battle: wait at the action menu until `throwAt` frames of the contest have passed, throw with
-- R once, then flee whenever the action menu comes back. Returns whether the ball was thrown, the
-- outcome and the elapsed time at the throw.
local function playBattle(tag, weaken, throwAt)
  for _ = 1, 1500 do if F.battlers() >= 2 then break end; emu.frameadvance() end
  local threw, shot, outcome, at = false, false, 0, nil
  for i = 1, 40000 do
    if F.outcome() ~= 0 then outcome = F.outcome() end
    if not inBattle() then break end
    if atActionMenu() and not threw then
      if not shot then F.idle(20); F.shot(tag .. "_action"); shot = true end
      if elapsed() < throwAt then
        F.idle(math.min(600, throwAt - elapsed()))
      else
        if weaken then
          F.w16(S.gBattleMons + S.BattlePokemon.size + S.BattlePokemon.hp, 1)
          F.w32(S.gBattleMons + S.BattlePokemon.size + S.BattlePokemon.status1, 3)
        end
        if F.r8(S.gLastUsedBallMenuPresent) ~= 0 then
          at = elapsed(); press("R", 2); threw = true; wait(30)
        else
          wait(10)
        end
      end
    elseif atActionMenu() then
      F.w8(S.gActionSelectionCursor, 3); press("A", 2); wait(20)
    elseif i % 15 == 0 then
      press(threw and "B" or "A", 2)
    else
      wait(1)
    end
    if i % 120 == 0 and F.reportCrash(tag .. "_battle") then break end
  end
  return threw, outcome, at
end

local function clearDaily()
  local a = F.sb3() + S.SaveBlock3.johtoFlags + (DAILY_CONTEST_BIT // 8)
  F.w8(a, F.r8(a) & ~(1 << (DAILY_CONTEST_BIT % 8)) & 0xFF)
end

-- After the battle: page every message and answer the judging party menu, stepping when the field
-- is free (at most `maxSteps` steps in the park), until the player is at the gate with contest mode
-- off. Then walk four steps at the gate and wait, to catch a second ending.
local function finishContest(tag, maxSteps)
  local ended, steps = false, 0
  local DIRS = { "Left", "Right", "Up", "Down" }
  for i = 1, 3000 do
    poll()
    if F.reportCrash(tag .. "_after") then break end
    if atGate() and not sb1Flag(FLAG_SYS_BUG_CONTEST_MODE) and hasControl() then ended = true; break end
    if inBattle() then
      -- an overworld Pokemon can charge into the player before the first step: flee it
      if atActionMenu() then F.w8(S.gActionSelectionCursor, 3); press("A", 2); wait(20)
      else press("B", 2); wait(10) end
    elseif F.cb2() == (S.CB2_UpdatePartyMenu & ~1) then
      seen.judged = seen.judged + 1
      F.L("  judging: the party menu opens")
      wait(30); press("Down", 2); wait(20); press("A", 2); wait(40)
      if F.cb2() == (S.CB2_UpdatePartyMenu & ~1) then press("A", 2); wait(40) end
    elseif hasControl() and inContest() then
      if steps >= maxSteps then break end
      if steps == 0 then F.shot(tag .. "_field_after_battle") end
      setVar(VAR_REPEL_STEP_COUNT, 200)
      steps = steps + 1
      F.L(string.format("  step %d in the park (elapsed %d, timer %s)", steps, elapsed(), tostring(timerOn())))
      F.step(DIRS[steps % 4 + 1])
    else
      if i % 20 == 1 then F.shot(tag .. "_msg") end
      press("A", 2); wait(18)
    end
  end
  F.shot(tag .. "_gate")
  if ended then
    for _, dir in ipairs({ "Down", "Up", "Down", "Up" }) do F.step(dir); wait(30) end
    wait(300)
  end
  return ended, steps
end

local function contest(name, balls, throwOffset, weaken)
  if ONLY and not name:find(ONLY, 1, true) then return end
  F.L("== " .. name .. " ==")
  seen = { times = 0, over = 0, judged = 0, forfeit = 0 }
  F.warpTo(1, 0, 0, 0, 0, 0, 0, 0, 0, 100, 0, name .. "_hub")
  local ok = F.warpTo(0, 8, 3, 0, 0, 7, 0, 0, 0, GATE_G, GATE_M, name .. "_gate")
  setJohto()
  if not F.check(name .. ": warp to the National Park gate", ok, where()) then return end
  local team = F.r8(F.sb1() + S.SaveBlock1.playerPartyCount)
  F.check(name .. ": the attendant lets the player in with 30 balls", enterContest() and safariCount() == 30,
    where() .. " balls=" .. safariCount())
  F.check(name .. ": the contest timer runs", timerOn() and elapsed() < 6000, "elapsed=" .. elapsed())
  setSafariCount(balls)
  if not F.check(name .. ": a wild battle starts in the grass", findBattle(name), where()) then return end
  local threw, outcome, at = playBattle(name, weaken, LIMIT + throwOffset)
  F.L(string.format("  %s: threw=%s at elapsed %s, balls left %d", name, tostring(threw), tostring(at), safariCount()))
  F.check(name .. ": the ball was thrown", threw and safariCount() == balls - 1, "balls=" .. safariCount())
  for _ = 1, 900 do
    if F.outcome() ~= 0 then outcome = F.outcome() end
    if F.ow() then break end
    wait(1)
  end
  local caught = outcome == B_OUTCOME_CAUGHT
  F.L(string.format("  %s: %s, battle over at elapsed %d, timer %s", name, caught and "caught" or "not caught",
    elapsed(), tostring(timerOn())))
  F.check(name .. ": the limit passed during the battle", elapsed() >= LIMIT, "elapsed=" .. elapsed())
  if weaken then F.check(name .. ": the weakened foe is caught", caught, "outcome=" .. outcome) end
  local ended, steps = finishContest(name, 6)
  F.L(string.format("  %s: ended=%s steps=%d times=%d over=%d judged=%d", name, tostring(ended), steps,
    seen.times, seen.over, seen.judged))
  F.check(name .. ": the contest ends", ended, where() .. string.format(" mode=%s state=%d",
    tostring(sb1Flag(FLAG_SYS_BUG_CONTEST_MODE)), state()))
  if balls == 1 then
    F.check(name .. ": one announcement, \"The contest is over!\"", seen.over == 1 and seen.times == 0,
      string.format("over=%d times=%d", seen.over, seen.times))
    F.check(name .. ": no step was needed", steps == 0, "steps=" .. steps)
  else
    F.check(name .. ": one announcement, \"Time's up!\", on the first step", seen.times == 1 and seen.over == 0
      and steps == 1, string.format("times=%d over=%d steps=%d", seen.times, seen.over, steps))
  end
  if caught then
    F.check(name .. ": the catch is judged once", seen.judged == 1, "judged=" .. seen.judged)
  else
    F.check(name .. ": no judging without a catch", seen.judged == 0, "judged=" .. seen.judged)
  end
  if ended then
    F.check(name .. ": the team is back", F.r8(F.sb1() + S.SaveBlock1.playerPartyCount) >= team and count() >= team,
      string.format("count=%d team=%d", count(), team))
    F.check(name .. ": no contest balls left", safariCount() == 0, "balls=" .. safariCount())
    F.check(name .. ": the timer is off", not timerOn())
    F.check(name .. ": control at the gate after a walk", hasControl() and atGate(), where())
  end
  F.check(name .. ": no crash", not F.crashScreen())
  clearDaily()
end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  setJohto()
  sb1Flag(FLAG_SYS_POKEMON_GET, true)
  F.check("setup: debug Set Party ran", debugAction({ 2, 9 }, "set_party") and count() >= 1, "count=" .. count())
  local v0 = vblank(); F.idle(10)
  F.check("gMain.vblankCounter1 counts frames", vblank() - v0 >= 9 and vblank() - v0 <= 11, tostring(vblank() - v0))
  -- the throw lands about 60 frames before the limit, so the limit passes during the ball's flight
  contest("lastball_catch", 1, -60, true)
  contest("lastball_miss", 1, -60, false)
  contest("balls_left", 2, -200, false)
  F.L("frames used: " .. emu.framecount())
  F.finish()
end)

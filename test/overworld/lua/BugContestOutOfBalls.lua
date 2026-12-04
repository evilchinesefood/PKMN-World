-- The Bug-Catching Contest when the last contest ball is thrown.
--
-- The gate attendant's rules say "If you run out of SAFARI BALLS, you're done." (as in Gold,
-- Silver and Crystal, where the contest ends once the last Park Ball is used). The contest must
-- end once the battle that used the last ball is over: judging with the kept Pokemon if one was
-- caught, the "didn't catch" forfeit otherwise, and in both cases the team back at the gate with
-- contest mode off and no contest balls left.
--
-- Setup: a debug team and the region; the contest ball count is cut to one after the real
-- attendant hands out its 30, so the next throw is the last. The grass walk, the battle, the
-- throw (the R last-ball shortcut), fleeing if the Pokemon broke free, the steps after it and the
-- judging are real input.
--
-- PW_BALLS_TRIES=<n> sets how many contests to play (default 3). The last one sets the foe's HP to 1
-- and puts it to sleep before the throw, so its catch takes the judging branch; the others take
-- whatever the roll gives. After the throw B pages the text and declines the nickname screen.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/BugContestOutOfBalls.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "BugContestOutOfBalls")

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
local TRIES = tonumber(os.getenv("PW_BALLS_TRIES") or "") or 3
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
local function inBattle() return (F.cb2() & ~1) == (S.BattleMainCB2 & ~1) end
local function hasControl() return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == 2 end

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

-- In battle: throw with R once, then flee if the battle goes on. Returns "caught" or "fled".
local function throwLastBall(tag, weaken)
  for _ = 1, 1500 do if F.battlers() >= 2 then break end; emu.frameadvance() end
  local threw, shot = false, false
  local outcome = 0
  for i = 1, 9000 do
    if F.outcome() ~= 0 then outcome = F.outcome() end
    if not inBattle() then break end
    local cb = F.r32(S.gBattlerControllerFuncs) & ~1
    local action = false
    for _, fn in ipairs(S.ActionInputFunctions) do if cb == (fn & ~1) then action = true end end
    if action and not threw then
      F.idle(20)
      if not shot then F.shot(tag .. "_action"); shot = true end
      -- weaken: the foe at 1 HP and asleep, so the catch roll is near certain (the catch branch)
      if weaken then
        F.w16(S.gBattleMons + S.BattlePokemon.size + S.BattlePokemon.hp, 1)
        F.w32(S.gBattleMons + S.BattlePokemon.size + S.BattlePokemon.status1, 3)
      end
      if F.r8(S.gLastUsedBallMenuPresent) ~= 0 then F.press("R", 2); threw = true; F.idle(30)
      else F.idle(10) end
    elseif action then
      F.w8(S.gActionSelectionCursor, 3); F.press("A", 2); F.idle(20)
      action = false
    elseif i % 15 == 0 then
      -- B after the throw: it pages text the same and declines the nickname screen
      F.press(threw and "B" or "A", 2); joypad.set({})
    else
      emu.frameadvance()
    end
    if i % 120 == 0 and F.reportCrash(tag .. "_battle") then break end
  end
  return threw, outcome
end

local function setSafariCount(n)
  local i = safariSlot()
  if i then F.w16(slotAddr(i) + 2, n ~ key()) end
end

local function contest(n, weaken)
  local tag = "contest" .. n
  F.check(tag .. ": the attendant lets the player in with 30 balls", enterContest() and safariCount() == 30,
    where() .. " balls=" .. safariCount())
  local team = F.r8(F.sb1() + S.SaveBlock1.playerPartyCount)
  setSafariCount(1)
  if not F.check(tag .. ": a wild battle starts in the grass", findBattle(tag), where()) then return end
  local threw, outcome = throwLastBall(tag, weaken)
  F.check(tag .. ": the last ball was thrown", threw and safariCount() == 0, "balls=" .. safariCount())
  for _ = 1, 600 do
    if F.outcome() ~= 0 then outcome = F.outcome() end
    if F.ow() then break end
    emu.frameadvance()
  end
  local caught = outcome == B_OUTCOME_CAUGHT
  F.L(string.format("  %s: %s", tag, caught and "caught" or "not caught"))
  if weaken then F.check(tag .. ": the weakened foe is caught with the last ball", caught, "outcome=" .. outcome) end
  -- Back on the field the contest must end within a short walk: the attendant's own rule. Time's
  -- up cannot be the cause: the 8-minute limit is far off (entry to here takes about 3,000 frames).
  local ended, judged, steps = false, false, 0
  local DIRS = { "Left", "Right", "Up", "Down" }
  for i = 1, 2400 do
    if F.reportCrash(tag .. "_after") then break end
    if atGate() and not sb1Flag(FLAG_SYS_BUG_CONTEST_MODE) then ended = true; break end
    if state() == 3 then judged = true end
    if F.cb2() == (S.CB2_UpdatePartyMenu & ~1) then
      judged = true
      F.idle(30); F.press("Down", 2); F.idle(20); F.press("A", 2); F.idle(40)
      if F.cb2() == (S.CB2_UpdatePartyMenu & ~1) then F.press("A", 2); F.idle(40) end
    elseif not hasControl() and inContest() and not judged and i % 40 == 2 then
      F.shot(tag .. "_announcement"); F.press("A", 2); F.idle(18)
    elseif hasControl() and inContest() and not judged then
      if steps >= 12 then break end
      if steps == 0 then F.shot(tag .. "_field_after_battle") end
      setVar(VAR_REPEL_STEP_COUNT, 200)
      steps = steps + 1
      F.step(DIRS[steps % 4 + 1])
    else
      F.press("A", 2); F.idle(18)
    end
  end
  drain(30)
  F.shot(tag .. "_after")
  F.check(tag .. ": running out of balls ends the contest", ended, where() .. string.format(" mode=%s state=%d",
    tostring(sb1Flag(FLAG_SYS_BUG_CONTEST_MODE)), state()))
  if caught then F.check(tag .. ": a catch is judged", judged, "") end
  if ended then
    F.check(tag .. ": the team is back", F.r8(F.sb1() + S.SaveBlock1.playerPartyCount) >= team and count() >= team,
      string.format("count=%d", count()))
    F.check(tag .. ": no contest balls left", safariCount() == 0, "balls=" .. safariCount())
  else
    -- leave by retiring so the next contest can run
    if inContest() and hasControl() then
      F.leg(13, 48); F.step("Down")
      for _ = 1, 900 do
        if atGate() and F.ow() and not sb1Flag(FLAG_SYS_BUG_CONTEST_MODE) then break end
        if F.cb2() == (S.CB2_UpdatePartyMenu & ~1) then F.idle(30); F.press("Down", 2); F.idle(20); F.press("A", 2); F.idle(40)
        else F.press("A", 2); F.idle(18) end
      end
      drain(30)
    end
  end
  -- one contest a day: clear the flag as the day change would
  local a = F.sb3() + S.SaveBlock3.johtoFlags + (DAILY_CONTEST_BIT // 8)
  F.w8(a, F.r8(a) & ~(1 << (DAILY_CONTEST_BIT % 8)) & 0xFF)
end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  setJohto()
  sb1Flag(FLAG_SYS_POKEMON_GET, true)
  F.check("setup: debug Set Party ran", debugAction({ 2, 9 }, "set_party") and count() >= 1, "count=" .. count())
  for n = 1, TRIES do
    if n > 1 then F.warpTo(1, 0, 0, 0, 0, 0, 0, 0, 0, 100, 0, "hub" .. n) end
    local ok = F.warpTo(0, 8, 3, 0, 0, 7, 0, 0, 0, GATE_G, GATE_M, "gate" .. n)
    setJohto()
    if not F.check("warp to the National Park gate " .. n, ok, where()) then break end
    contest(n, n == TRIES)
  end
  F.check("no crash", not F.crashScreen())
  F.finish()
end)

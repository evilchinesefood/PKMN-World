-- The Pokemon chosen with the party menu's Follow must follow again once the Bug-Catching Contest
-- gives the party back.
--
-- The attendant parks the team with SavePlayerParty and takes only the lead in; every end puts the
-- parked team back with LoadPlayerParty. The chosen Pokemon never left the player, so after the
-- contest it walks behind them again, as it did before they went in, and a save keeps that choice.
-- In the contest the lead follows, because it is the only Pokemon there.
--
-- Scenarios (`PW_BCFOLLOW_ONLY=<text>` runs those whose name contains it):
--   retire        - the south attendant, entered facing west; retire at the south exit.
--   retire_north  - the same attendant entered facing north.
--   side_east     - the east attendant, entered facing east; retire with the attendant inside.
--   side_north    - the east attendant entered facing north.
--   time_up       - the 8-minute clock runs out; "Time's up!" on the next step.
--   last_ball     - throw the last ball; run if the Pokemon breaks free, otherwise judge the catch.
--   whiteout      - the lead faints (Self-Destruct) and the player whites out of the contest.
--   soft_reset    - save at the gate, enter, soft reset (the contest has no SAVE) and Continue.
--   retire_save   - retire, then save at the gate and Continue.
--
-- Setup gives a three-Pokemon party through the debug menu, the Johto eighth badge (the debug lead
-- is level 100 and would disobey without it) and warps to the gate. Follow, the attendant, the
-- walk, the battles, the throws, the saves and every message are real input. The last-ball case
-- sets the ball count to one and holds the foe at 1 HP asleep; the whiteout case teaches the lead
-- Self-Destruct.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/BugContestKeepsChosenFollower.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "BugContestKeepsChosenFollower")

local ONLY = os.getenv("PW_BCFOLLOW_ONLY")
local REGION_JOHTO = 2
local GATE_G, GATE_M = 83, 7
local CONTEST_G, CONTEST_M = 83, 5
local FLAG_SYS_POKEMON_GET = 0x948
local FLAG_SYS_BUG_CONTEST_MODE = 0x948 + 0x21
local FLAG_JOHTO_BADGE_8 = 0x63FF
local DAILY_CONTEST_BIT = 0xC1
local FOLLOWER = 0xFE
local OBJ_EVENT_MON = 0x4000
local USM_ICO_PARTY, USM_ICO_SAVE = 1, 7
local MON = S.Pokemon.size
local POCKET_POKE_BALLS, ITEM_SAFARI_BALL = 1, 23
local MOVE_SELF_DESTRUCT = 120
local B_OUTCOME_RAN, B_OUTCOME_CAUGHT = 4, 7
local TIME_LIMIT = 60 * 60 * 8
local MAIN_VBLANK_COUNTER1 = 0x20 -- struct Main.vblankCounter1 (include/main.h)
local SENTINEL = 0xFFFF

local function count() return F.r8(S.gPartiesCount) end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function inContest() return F.grp() == CONTEST_G and F.mapn() == CONTEST_M end
local function atGate() return F.grp() == GATE_G and F.mapn() == GATE_M end
local function sb1Flag(id, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + (id // 8), 1 << (id % 8)
  if on == nil then return (F.r8(a) & m) ~= 0 end
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function contestMode() return sb1Flag(FLAG_SYS_BUG_CONTEST_MODE) end
local function johtoFlag(id, on)
  local a, m = F.sb3() + S.SaveBlock3.johtoFlags + (id - 0x6000) // 8, 1 << (id % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function setJohto()
  F.w32(S.gCurrentRegion, REGION_JOHTO)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_JOHTO)
end
local function followerSlot() return F.r8(F.sb2() + S.SaveBlock2.followerSlot) end
local function elapsed() return (F.r32(S.gMain + MAIN_VBLANK_COUNTER1) - F.r32(S.sBugContestStartTime)) & 0xFFFFFFFF end
local function inBattle() return (F.cb2() & ~1) == (S.BattleMainCB2 & ~1) end

local function species(i)
  local a = S.gParties + i * MON
  local pers = F.r32(a)
  local s0 = F.r8(S.sSubstructOffsets + pers % 24) * 3
  return (F.r32(a + 32 + s0 * 4) ~ pers ~ F.r32(a + 4)) & 0x7FF
end
local function partyList()
  local t = {}
  for i = 0, count() - 1 do t[#t + 1] = tostring(species(i)) end
  return table.concat(t, ",")
end

-- The follower object's species, or -1 when none is out.
local function followerSpecies()
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1 and F.r8(b + S.ObjectEvent.localId) == FOLLOWER then
      local gfx = F.r16(b + S.ObjectEvent.graphicsId)
      if gfx & OBJ_EVENT_MON == 0 then return -1 end
      return gfx & 0x0FFF
    end
  end
  return -1
end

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
local function give(sp)
  F.dbg(); F.idle(60)
  tapDown(3); F.press("A", 3); F.idle(50)
  tapDown(1); F.press("A", 3); F.idle(40)
  F.press("Right", 2); F.idle(10)
  for _ = 1, (sp // 10) % 10 do F.press("Up", 2); F.idle(8) end
  F.press("Left", 2); F.idle(10)
  for _ = 1, sp % 10 - 1 do F.press("Up", 2); F.idle(8) end
  F.press("A", 3); F.idle(30)
  F.press("A", 3); F.idle(80)
  for _ = 1, 10 do F.press("B", 3); F.idle(20) end
  drain(20)
end

local function menuMax() return F.rs8(S.sMenu + S.Menu.maxCursorPos) end
local function openParty()
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_PARTY) then F.L("  party icon not found"); return false end
  F.press("A", 2); F.idle(90)
  if F.cb2() ~= (S.CB2_UpdatePartyMenu & ~1) then F.L("  party menu did not open"); return false end
  return true
end
local function closeParty()
  for _ = 1, 4 do
    F.press("B", 2); F.idle(60)
    if F.ow() then break end
  end
  drain(20)
end
-- The field action list ends Follow, Nickname, Cancel (src/swsh_party_menu.c).
local function partyFollow(slot, tag)
  if not openParty() then return false end
  for _ = 1, slot do F.press("Down", 2); F.idle(12) end
  F.press("A", 2); F.idle(40)
  for _ = 1, menuMax() - 2 do F.press("Down", 2); F.idle(12) end
  F.shot(tag .. "_follow_row")
  F.press("A", 2); F.idle(60)
  F.press("A", 2); F.idle(40)
  closeParty()
  return true
end

local function driveSave()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then
    for _ = 1, 4 do F.press("B", 2); F.idle(30) end
    return "noicon"
  end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == 1 and "done" or "failed"
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout"
end
local function softResetContinue(tag)
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
  F.idle(60)
  local ok = F.boot(GATE_G, true)
  F.check(tag .. ": continued to the field", ok, where())
  drain(10)
  F.idle(40)
  return ok
end

-- entry = { warp = gate warp id, path = waypoints to the attendant, face = direction }.
local SOUTH_WEST = { warp = 0, path = { { 4, 2 } }, face = "Left" }
local SOUTH_NORTH = { warp = 0, path = { { 7, 3 }, { 3, 3 } }, face = "Up" }
local EAST_EAST = { warp = 3, path = { { 37, 7 }, { 37, 2 } }, face = "Right" }
local EAST_NORTH = { warp = 3, path = { { 38, 7 }, { 38, 3 } }, face = "Up" }

local function enterContest(entry)
  F.route(entry.path, "to_attendant"); F.face(entry.face); F.press("A", 3); F.idle(40)
  for _ = 1, 400 do
    F.press("A", 2); F.idle(18)
    if inContest() and F.ow() then break end
  end
  drain(30)
  return inContest() and contestMode()
end

-- Page every message until the contest has handed the team back at the gate, answering the
-- judging party screen with the first catch. Returns every line printed after `before`.
local function pageToGate(tag, before)
  local lines, last = {}, before or text()
  for _ = 1, 3000 do
    if F.reportCrash(tag .. "_after") then break end
    local t = text()
    if t ~= last and t ~= "" then last = t; lines[#lines + 1] = t; F.L("  " .. tag .. " text: " .. t) end
    if atGate() and not contestMode() then break end
    if F.cb2() == (S.CB2_UpdatePartyMenu & ~1) then
      F.idle(30); F.press("Down", 2); F.idle(20); F.press("A", 2); F.idle(40)
      if F.cb2() == (S.CB2_UpdatePartyMenu & ~1) then F.press("A", 2); F.idle(40) end
    else
      F.press("A", 2); F.idle(12)
    end
  end
  drain(30)
  return table.concat(lines, " | ")
end
local function ended(tag, said, needle, what)
  F.check(tag .. ": the contest ended by " .. what, said:find(needle, 1, true) ~= nil, said)
end

local A, B, C

-- Before the contest: C, from the third slot, follows at the gate.
local function chooseThird(tag, warp)
  -- Follow on the Pokemon already following stops it, so choose only when another follows.
  F.check(tag .. ": Follow chosen on the third Pokemon", (followerSlot() == 3 or partyFollow(2, tag))
    and followerSlot() == 3, "slot=" .. followerSlot())
  local ok = F.warpTo(0, 8, 3, 0, 0, 7, 0, 0, warp, GATE_G, GATE_M, "gate_" .. tag)
  setJohto()
  johtoFlag(0x6000 + DAILY_CONTEST_BIT, false)
  drain(10)
  F.check(tag .. ": warped to the National Park gate", ok, where())
  F.shot(tag .. "_gate_before")
  return F.check(tag .. ": the chosen third Pokemon follows at the gate", followerSpecies() == C,
    string.format("follower=%d want=%d party=%s", followerSpecies(), C, partyList()))
end

local function enterWithChoice(tag, entry)
  if not chooseThird(tag, entry.warp) then return false end
  if not F.check(tag .. ": the attendant lets the player in", enterContest(entry), where()) then return false end
  F.shot(tag .. "_in")
  F.check(tag .. ": in the contest the lead follows", followerSpecies() == A,
    string.format("follower=%d want=%d slot=%d", followerSpecies(), A, followerSlot()))
  return true
end

local function afterContest(tag)
  F.check(tag .. ": the contest ended at the gate with the team back",
    atGate() and not contestMode() and count() == 3, where() .. " party=" .. partyList())
  F.idle(60)
  F.shot(tag .. "_gate_after")
  F.check(tag .. ": the chosen Pokemon follows again after the contest", followerSpecies() == C,
    string.format("follower=%d want=%d slot=%d party=%s", followerSpecies(), C, followerSlot(), partyList()))
end

-- Walk the y=29 grass band until a wild battle starts.
local CORRIDOR = { { 12, 43 }, { 15, 43 }, { 15, 42 }, { 18, 42 }, { 18, 34 },
                   { 15, 34 }, { 15, 32 }, { 11, 32 }, { 11, 30 }, { 9, 30 }, { 9, 29 } }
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
local function isAction()
  local cb = F.r32(S.gBattlerControllerFuncs) & ~1
  for _, fn in ipairs(S.ActionInputFunctions) do if cb == (fn & ~1) then return true end end
  return false
end
local function waitBattlers() for _ = 1, 1500 do if F.battlers() >= 2 then break end; emu.frameadvance() end end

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

-- Throw contest balls with the R shortcut at a foe held at 1 HP and asleep until the balls run
-- out or it is caught; page the rest with B (which declines the nickname). Returns the outcome.
local function throwBalls(tag)
  waitBattlers()
  local outcome, threw, ran = 0, false, false
  for i = 1, 9000 do
    if F.outcome() ~= 0 then outcome = F.outcome() end
    if not inBattle() then break end
    local key = threw and safariCount() == 0 and F.wildRunKey()
    if key then
      -- The last ball can fail even at 1 HP asleep. Leave the battle
      -- with Run so the contest can end after the failed throw.
      if key == "A" and not ran then F.shot(tag .. "_run"); ran = true end
      F.press(key, 2); F.idle(key == "A" and 30 or 10)
    elseif isAction() then
      F.idle(20)
      F.w16(S.gBattleMons + S.BattlePokemon.size + S.BattlePokemon.hp, 1)
      F.w32(S.gBattleMons + S.BattlePokemon.size + S.BattlePokemon.status1, 3)
      if F.r8(S.gLastUsedBallMenuPresent) ~= 0 then F.press("R", 2); threw = true; F.idle(30) else F.idle(10) end
    elseif i % 15 == 0 then
      F.press("B", 2); joypad.set({})
    else
      emu.frameadvance()
    end
    if i % 120 == 0 and F.reportCrash(tag .. "_battle") then break end
  end
  F.check(tag .. ": the last ball was spent and the battle ended", threw and safariCount() == 0 and not inBattle()
    and (outcome == B_OUTCOME_CAUGHT or (ran and outcome == B_OUTCOME_RAN)), "outcome=" .. outcome)
  return outcome
end

-- Move 1 of a party slot, through the encrypted substructs.
local OFF_CHECKSUM, OFF_SECURE = 28, 32
local SUB1 = { [0]=1,1,2,3,2,3,0,0,0,0,0,0,2,3,1,1,3,2,2,3,1,1,3,2 }
local function xorSecure(mon)
  local k = F.r32(mon) ~ F.r32(mon + 4)
  for i = 0, 11 do local a = mon + OFF_SECURE + i * 4; F.w32(a, F.r32(a) ~ k) end
end
local function checksum(mon)
  local sum = 0
  for i = 0, 11 do local w = F.r32(mon + OFF_SECURE + i * 4); sum = (sum + w + (w >> 16)) & 0xFFFFFFFF end
  return sum & 0xFFFF
end
local function setMove1(slot, move)
  local mon = S.gParties + slot * MON
  xorSecure(mon)
  local sub = mon + OFF_SECURE + SUB1[F.r32(mon) % 24] * 12
  F.w16(sub, (F.r16(sub) & 0xF800) | move)
  F.w8(sub + 8, (F.r8(sub + 8) & 0x80) | 5)
  F.w16(mon + OFF_CHECKSUM, checksum(mon))
  xorSecure(mon)
end
-- FIGHT with move 1 at the first action prompt; page everything else with B. Returns the outcome.
local function useMove1(tag)
  waitBattlers()
  local used, outcome = false, 0
  for i = 1, 9000 do
    if F.outcome() ~= 0 then outcome = F.outcome() end
    if not inBattle() then break end
    if isAction() and not used then
      F.idle(20)
      F.w8(S.gActionSelectionCursor, 0)
      F.press("A", 2); F.idle(40)
      F.shot(tag .. "_moves")
      F.press("A", 2); F.idle(20)
      used = true
    elseif i % 15 == 0 then
      F.press("B", 2); joypad.set({})
    else
      emu.frameadvance()
    end
    if i % 120 == 0 and F.reportCrash(tag .. "_battle") then break end
  end
  return outcome
end

local function retireSouth(tag)
  F.leg(13, 48)
  local before = text()
  F.step("Down")
  ended(tag, pageToGate(tag, before), "contest is over", "retiring at the attendant")
end

local function scRetire()
  local tag = "retire"
  if not enterWithChoice(tag, SOUTH_WEST) then return end
  retireSouth(tag)
  afterContest(tag)
end

local function scRetireNorth()
  local tag = "retire_north"
  if not enterWithChoice(tag, SOUTH_NORTH) then return end
  retireSouth(tag)
  afterContest(tag)
end

-- The east entry lands beside the side attendant; talking to them ends the contest at the east door.
local function sideEntry(tag, entry)
  if not enterWithChoice(tag, entry) then return end
  F.leg(39, 19); F.face("Right")
  local before = text()
  F.press("A", 3); F.idle(30)
  ended(tag, pageToGate(tag, before), "contest is over", "retiring at the side attendant")
  afterContest(tag)
end
local function scSideEast() sideEntry("side_east", EAST_EAST) end
local function scSideNorth() sideEntry("side_north", EAST_NORTH) end

local function scTimeUp()
  local tag = "time_up"
  if not enterWithChoice(tag, SOUTH_WEST) then return end
  F.leg(13, 46)
  while elapsed() < TIME_LIMIT + 60 do F.idle(60) end
  local before = text()
  F.step("Up")
  ended(tag, pageToGate(tag, before), "Time's up", "the clock")
  afterContest(tag)
end

local function scLastBall()
  local tag = "last_ball"
  if not enterWithChoice(tag, SOUTH_WEST) then return end
  setSafariCount(1)
  if not F.check(tag .. ": a wild battle starts in the grass", findBattle(tag), where()) then return end
  local out = throwBalls(tag)
  F.L(string.format("  %s: outcome=%d party=%d balls=%d", tag, out, count(), safariCount()))
  local said = pageToGate(tag)
  ended(tag, said, "contest is over", "the last ball")
  if out == B_OUTCOME_CAUGHT then
    F.check(tag .. ": a catch was judged", said:find("judge", 1, true) ~= nil, said)
  else
    F.check(tag .. ": no catch forfeits the contest", said:find("forfeit", 1, true) ~= nil, said)
  end
  afterContest(tag)
end

local function scWhiteout()
  local tag = "whiteout"
  if not enterWithChoice(tag, SOUTH_WEST) then return end
  setMove1(0, MOVE_SELF_DESTRUCT)
  if not F.check(tag .. ": a wild battle starts in the grass", findBattle(tag), where()) then return end
  local out = useMove1(tag)
  F.L(string.format("  %s: outcome=%d", tag, out))
  ended(tag, pageToGate(tag), "forfeited the contest", "a whiteout")
  afterContest(tag)
end

-- A soft reset in the contest (which has no SAVE) goes back to the save made at the gate.
local function scSoftReset()
  local tag = "soft_reset"
  if not chooseThird(tag, 0) then return end
  F.check(tag .. ": saved at the gate", driveSave() == "done")
  drain(10)
  if not F.check(tag .. ": the attendant lets the player in", enterContest(SOUTH_WEST), where()) then return end
  F.check(tag .. ": the contest Start menu has no SAVE", driveSave() == "noicon")
  drain(10)
  if not softResetContinue(tag) then return end
  F.check(tag .. ": back at the gate with the team and contest mode off",
    atGate() and not contestMode() and count() == 3, where() .. " party=" .. partyList())
  F.shot(tag .. "_continued")
  F.check(tag .. ": the chosen Pokemon follows after Continue", followerSpecies() == C,
    string.format("follower=%d want=%d slot=%d party=%s", followerSpecies(), C, followerSlot(), partyList()))
end

-- After a contest, a save keeps the chosen follower.
local function scRetireSave()
  local tag = "retire_save"
  if not enterWithChoice(tag, SOUTH_WEST) then return end
  retireSouth(tag)
  afterContest(tag)
  F.check(tag .. ": saved at the gate after the contest", driveSave() == "done")
  drain(10)
  if not softResetContinue(tag) then return end
  F.shot(tag .. "_continued")
  F.check(tag .. ": after a save and Continue the chosen Pokemon follows", followerSpecies() == C,
    string.format("follower=%d want=%d slot=%d party=%s", followerSpecies(), C, followerSlot(), partyList()))
end

local SCENARIOS = {
  { "retire", scRetire }, { "retire_north", scRetireNorth }, { "side_east", scSideEast },
  { "side_north", scSideNorth }, { "time_up", scTimeUp }, { "last_ball", scLastBall },
  { "whiteout", scWhiteout }, { "soft_reset", scSoftReset }, { "retire_save", scRetireSave },
}

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  setJohto()
  sb1Flag(FLAG_SYS_POKEMON_GET, true)
  johtoFlag(FLAG_JOHTO_BADGE_8, true)
  F.check("setup: debug Set Party ran", debugAction({ 2, 9 }, "set_party") and count() >= 1, "count=" .. count())
  for _, sp in ipairs({ 19, 21 }) do give(sp) end
  A, B, C = species(0), species(1), species(2)
  F.check("setup: three different species in the party", count() == 3 and A ~= B and B ~= C and A ~= C,
    "party=" .. partyList())
  local n = 0
  for _, sc in ipairs(SCENARIOS) do
    if not ONLY or sc[1]:find(ONLY, 1, true) then
      n = n + 1
      if n > 1 then F.warpTo(1, 0, 0, 0, 0, 0, 0, 0, 0, 100, 0, "hub" .. n) end
      sc[2]()
    end
  end
  F.L("frames used: " .. emu.framecount())
  F.check("no crash", not F.crashScreen())
  F.finish()
end)

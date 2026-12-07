-- The Bug-Catching Contest judging announcements, read as they print.
--
-- JudgeBugContestMon places the kept Pokemon first, second or third and the script reads three
-- lines: third place, second place, then the winner. Each placement has its own three lines, and
-- the player's name must sit in the line for the place it got, with no place announced twice.
-- The line before the placings must read "Are you ready for this?". Each rival's class must be
-- spelled the way the trainer class table spells it, as the battle screen prints it: the oracle is
-- a real buffertrainerclassname, not a copy of the name (the lines said BUGCATCHER, #1208).
--
-- Setup: a debug team, the region, and a Weedle (level 18, HP IV 0, so 42 max HP: second or third
-- place by the judge's roll) created inside the contest as the catch. Entry through the real
-- attendant, retiring at the exit, choosing the Weedle and judging are real input. The judge's
-- roll is varied by branching a savestate at the "winners" line and paging it a different number
-- of frames later until both placings the Weedle can get have been read; the last branch then
-- finishes the contest, which must end at the gate with the team back and contest mode off.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/BugContestJudgingText.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "BugContestJudgingText")

local REGION_JOHTO = 2
local GATE_G, GATE_M = 83, 7
local CONTEST_G, CONTEST_M = 83, 5
local FLAG_SYS_POKEMON_GET = 0x948
local FLAG_SYS_BUG_CONTEST_MODE = 0x948 + 0x21
local VAR_BUG_CONTEST_STATE = 0xA080 + 0x0E
local CONTEXT_RUNNING = 0
local PARTY_SIZE = 6
local SPECIES_WEEDLE = 13
-- Any trainer of the class: RICK is a BUG CATCHER (Route 102).
local TRAINER_RICK = 615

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
local function playerName()
  local t = {}
  for i = 0, 7 do
    local c = F.r8(F.sb2() + i)
    if c == 0xFF then break end
    t[#t + 1] = CH[c] or "#"
  end
  return table.concat(t)
end

local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
-- createmon with the HP IV fixed at 0 (flag bit 11), every other value random.
local function createWeedle()
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, SPECIES_WEEDLE); le16(b, 18)
  le32(b, 1 << 11); le16(b, 0)
  b[#b + 1] = 0x02
  runScript(b); F.idle(30)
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

-- Retire at the exit, keep party slot 1, and stop on the "winners" line.
local function retireToWinnersLine()
  F.leg(13, 48)
  F.step("Down")
  for _ = 1, 1500 do
    if F.reportCrash("retire") then return false end
    if text():find("winners") then return true end
    if F.cb2() == (S.CB2_UpdatePartyMenu & ~1) then
      F.idle(30); F.press("Down", 2); F.idle(20); F.press("A", 2); F.idle(40)
      if F.cb2() == (S.CB2_UpdatePartyMenu & ~1) then F.press("A", 2); F.idle(40) end
    else
      F.press("A", 2); F.idle(18)
    end
  end
  return false
end

-- From the "winners" line, page on and collect the placing lines. Returns the placement the judge
-- gave and the lines in order.
local function readPlacings(delay)
  F.idle(delay)
  local lines, last, place = {}, "", nil
  for _ = 1, 1200 do
    local t = text()
    if t ~= last then
      last = t
      if t:find("^Placing") or t:find("Winner") then
        lines[#lines + 1] = t
        if not place then place = F.r16(S.gSpecialVar_Result) end
        F.shot("placing_" .. tostring(place) .. "_" .. #lines)
        if #lines == 3 then
          -- The winner's name is on the line's second page.
          F.idle(120); F.press("A", 2); F.idle(90); F.press("A", 2); F.idle(150)
          F.shot("placing_" .. tostring(place) .. "_winner")
          return place, lines
        end
      end
    end
    F.press("A", 2); F.idle(16)
  end
  return place, lines
end

-- The trainer class table's name for a trainer's class, through a real buffertrainerclassname.
local function className(trainer)
  F.w8(S.gStringVar1, 0xFF)
  local b = { 0xDD, 0 }; le16(b, trainer); b[#b + 1] = 0x02
  runScript(b)
  F.idle(30)
  local t = {}
  for i = 0, 15 do
    local c = F.r8(S.gStringVar1 + i)
    if c == 0xFF then break end
    t[#t + 1] = CH[c] or "#"
  end
  return table.concat(t)
end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  local bugCatcher = className(TRAINER_RICK)
  F.check("setup: the class table names the Bug Catcher class", bugCatcher:find("CATCHER", 1, true) ~= nil, bugCatcher)
  setJohto()
  sb1Flag(FLAG_SYS_POKEMON_GET, true)
  F.check("setup: debug Set Party ran", debugAction({ 2, 9 }, "set_party") and count() >= 1, "count=" .. count())
  local team = count()
  local ok = F.warpTo(0, 8, 3, 0, 0, 7, 0, 0, 0, GATE_G, GATE_M, "gate")
  setJohto()
  if not F.check("warp to the National Park gate", ok, where()) then F.finish(); return end
  if not F.check("the attendant lets the player in", enterContest(), where()) then F.finish(); return end
  createWeedle()
  local hp = F.r16(S.gParties + S.Pokemon.size + S.Pokemon.maxHP)
  F.check("setup: the Weedle joins the contest party with 42 max HP", count() == 2 and hp == 42,
    string.format("count=%d maxHP=%d", count(), hp))
  if not F.check("retiring reaches the judge's winners line", retireToWinnersLine(), where()) then F.finish(); return end
  local winners = text()
  F.L("  line: " .. winners)
  F.shot("winners_line")
  F.check("the judge asks \"Are you ready for this?\"", winners:find("Are you ready for this%?") ~= nil, winners)

  local me = playerName()
  local ss = F.out .. "BugContestJudgingText_winners.ss"
  client.savestate(ss)
  local seen = {}
  local WANT = {
    [1] = { "^Placing third is the COOLTRAINER BELINDA", "^Placing second is the " .. bugCatcher .. " SHAUN", "Winner is%.%.%. " .. me },
    [2] = { "^Placing third is the COOLTRAINER BELINDA", "^Placing second is " .. me, "Winner is%.%.%. " .. bugCatcher .. " SHAUN" },
    [3] = { "^Placing third is " .. me, "^Placing second is the COOLTRAINER BELINDA", "Winner is%.%.%. " .. bugCatcher .. " SHAUN" },
  }
  local lastPlace
  for delay = 0, 40 do
    if delay > 0 then client.loadstate(ss) end
    local place, lines = readPlacings(delay * 3)
    lastPlace = place
    F.L(string.format("  branch delay %d: place %s", delay * 3, tostring(place)))
    for i, l in ipairs(lines) do F.L("    " .. i .. ": " .. l) end
    if place and not seen[place] and WANT[place] then
      seen[place] = true
      local w = WANT[place]
      for i = 1, 3 do
        F.check(string.format("place %d: line %d reads %s", place, i, w[i]), lines[i] ~= nil and lines[i]:find(w[i]) ~= nil,
          tostring(lines[i]))
      end
      local named = 0
      for _, l in ipairs(lines) do if l:find(me, 1, true) then named = named + 1 end end
      F.check(string.format("place %d: the player is named once", place), named == 1, tostring(named))
    end
    if seen[2] and seen[3] then break end
  end
  F.check("both placings a 42 HP catch can get were read", seen[2] and seen[3], string.format("2=%s 3=%s", tostring(seen[2]), tostring(seen[3])))

  -- finish the last branch
  for _ = 1, 1500 do
    if atGate() and F.ow() and not sb1Flag(FLAG_SYS_BUG_CONTEST_MODE) then break end
    if F.reportCrash("end") then break end
    F.press("A", 2); F.idle(18)
  end
  drain(30)
  F.check("the contest ends at the gate, mode off", atGate() and not sb1Flag(FLAG_SYS_BUG_CONTEST_MODE) and state() == 0, where())
  F.check("the team is back", count() == team, string.format("%d want %d", count(), team))
  F.check("no crash", not F.crashScreen())
  F.finish()
end)

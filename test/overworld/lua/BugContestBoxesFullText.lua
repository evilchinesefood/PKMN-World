-- The National Park attendant's refusal when every PC box is full must say what is full.
--
-- The attendant refuses entry when CheckFreePokemonStorageSpace finds no box slot, because the
-- Pokemon kept from the contest always goes to the PC (TransferBugContestMon). The refusal reused
-- Crystal's line "Both your party and your PC BOX are full... make room in your party or your PC
-- BOX", which told a player with one Pokemon that the party was full and that making room in the
-- party would help.
--
-- Setup writes the region and fills the boxes through the debug menu; the conversation is real
-- input, once with one Pokemon and once with a full party.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "BugContestBoxesFullText")

local REGION_JOHTO = 2
local GATE_G, GATE_M = 83, 7
local CONTEST_G, CONTEST_M = 83, 5
local FLAG_SYS_POKEMON_GET = 0x948
local FLAG_SYS_BUG_CONTEST_MODE = 0x948 + 0x21
local SPECIES = { 16, 19, 10, 13, 21, 41 }

local function count() return F.r8(S.gPartiesCount) end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function inContest() return F.grp() == CONTEST_G and F.mapn() == CONTEST_M end
local function atGate() return F.grp() == GATE_G and F.mapn() == GATE_M end
local function sb1Flag(id, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + (id // 8), 1 << (id % 8)
  if on == nil then return (F.r8(a) & m) ~= 0 end
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function setJohto()
  F.w32(S.gCurrentRegion, REGION_JOHTO)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_JOHTO)
end
local function hasControl() return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == 2 end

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

-- Talk to the attendant, paging with A, and return every distinct line he says.
local function askAttendant(tag)
  F.leg(4, 2); F.face("Left")
  local seen, last = {}, text()
  F.press("A", 3)
  for i = 1, 300 do
    local t = text()
    if t ~= last and t ~= "" then
      last = t; seen[#seen + 1] = t
      F.L("  " .. tag .. " text: " .. t)
      F.shot(tag .. "_t" .. #seen)
    end
    if inContest() then break end
    if i % 3 == 0 then F.press("A", 2) end
    F.idle(16)
    if i > 40 and hasControl() then break end
  end
  drain(10)
  return seen
end

local function refusal(tag)
  local lines = askAttendant(tag)
  local said
  for _, t in ipairs(lines) do if t:find("full", 1, true) then said = t end end
  F.check(tag .. ": the attendant refuses and the player stays at the gate",
    atGate() and not inContest() and not sb1Flag(FLAG_SYS_BUG_CONTEST_MODE), where())
  F.check(tag .. ": the refusal says the PC boxes are full", said ~= nil and said:find("PC BOX", 1, true) ~= nil,
    tostring(said))
  F.check(tag .. ": the refusal does not ask for room in the party", said ~= nil and not said:lower():find("party", 1, true),
    string.format("party=%d said=%s", count(), tostring(said)))
end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  setJohto()
  sb1Flag(FLAG_SYS_POKEMON_GET, true)
  give(SPECIES[1])
  F.check("setup: debug Fill PC Boxes Fast ran", debugAction({ 1, 1, 0 }, "fill_pc"))
  local ok = F.warpTo(0, 8, 3, 0, 0, 7, 0, 0, 0, GATE_G, GATE_M, "gate")
  setJohto()
  if F.check("warp to the National Park gate", ok, where()) then
    F.check("setup: one Pokemon in the party", count() == 1, "party=" .. count())
    refusal("one_mon")
    for i = 2, #SPECIES do give(SPECIES[i]) end
    F.check("setup: a full party", count() == 6, "party=" .. count())
    refusal("full_party")
  end
  F.check("no crash", not F.crashScreen())
  F.finish()
end)

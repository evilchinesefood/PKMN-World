-- The summary's A Title prompt after the summary has been left and re-entered from inside itself.
--
-- The Info page offers A Title for a Pokemon that owns a titled ribbon, in the party and in a PC box.
-- START Rename and the moves pages' Move Relearner both leave the summary and come back to it. The
-- relearner comes back in the summary's relearner mode, and a boxed Pokemon's rename comes back in
-- the normal mode with the box as its list. The title check accepted only the box mode and the
-- normal mode over the live party, so after either detour the same Pokemon on the same Info page
-- had lost A Title while START Rename was still offered.
--
-- With real input, the suite equips and clears a title before each detour (the control), takes the
-- detour, returns to Info and equips again:
--   party:  Info, the Move Relearner from the battle moves page and back with two Bs, Info.
--   box:    a Johto Pokemon Center PC, Withdraw, Summary; Info, START Rename (one letter, OK), Info.
-- The title must be saved on the record that was shown, the other record must not change, and the
-- renamed Pokemon keeps its new name.
--
-- Setup only: the party, the ribbons, and the boxed copy. Titles are chosen with A, Left/Right, A.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/RibbonTitleAfterDetour.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "RibbonTitleAfterDetour")

local HUB = 100
local REGION_JOHTO = 2
local VIOLET_CENTER = { 78, 4, 11, 2 }
local FLAG_SYS_POKEMON_GET = 0x948
local SPECIES_VENUSAUR, SPECIES_CHARIZARD = 3, 6
local RIBBONS = 0x07FF8000 -- Champion through World: every ribbon with a title
local TITLE_CHAMPION = 1
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local SCRIPT_BUF = S.gStringVar4 + 960

local function tap(key, frames) F.press(key, 2); F.idle(frames or 30) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function startScript(b)
  for i, v in ipairs(b) do F.w8(SCRIPT_BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function createMon(species, level, moves)
  local b = { 0x23 }
  local function le16(v) b[#b + 1] = v & 0xFF; b[#b + 1] = (v >> 8) & 0xFF end
  local function le32(v) le16(v & 0xFFFF); le16((v >> 16) & 0xFFFF) end
  le32(S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(species); le16(level)
  le32((1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(moves[k] or 0) end
  b[#b + 1] = 0x02
  startScript(b)
  for _ = 1, 200 do F.idle(4); if hasControl() then break end end
  F.idle(30)
end
local function warp(group, map, x, y)
  startScript({ 0x39, group, map, 0xFF, x, 0, y, 0, 0x27, 0x02 })
  for _ = 1, 400 do
    F.idle(4)
    if F.grp() == group and F.mapn() == map and F.ow() and F.ensureFree() then return true end
  end
  return false
end

local function key(mon) return F.r32(mon) ~ F.r32(mon + 4) end
local function checksumOk(mon)
  local c = 0
  for off = 32, 76, 4 do local w = F.r32(mon + off) ~ key(mon); c = c + (w & 0xFFFF) + (w >> 16) end
  return (c & 0xFFFF) == F.r16(mon + 28)
end
local function giveRibbons(mon)
  local misc = F.r8(S.sSubstructOffsets + 3 * 24 + F.r32(mon) % 24)
  local word = mon + 32 + misc * 12 + 8
  F.w32(word, ((F.r32(word) ~ key(mon)) | RIBBONS) ~ key(mon))
  local c = 0
  for off = 32, 76, 4 do local w = F.r32(mon + off) ~ key(mon); c = c + (w & 0xFFFF) + (w >> 16) end
  F.w16(mon + 28, c & 0xFFFF)
end
-- MON_DATA_ASSIGNED_TITLE: two bits in the HP-lost halfword, one beside the shiny bit, one in the header.
local function title(mon)
  local h = F.r16(mon + 30)
  return ((h >> 12) & 3) | ((h >> 13) & 4) | ((F.r8(mon + 19) >> 4) & 8)
end
local function nickname(mon)
  local t = {}
  for i = 0, 9 do t[#t + 1] = string.format("%02X", F.r8(mon + 8 + i)) end
  return table.concat(t)
end
local function boxMon() return F.r32(S.gPokemonStoragePtr) + 4 end

-- On the Info page: open the selector, step once, set, close.
local function chooseTitle(dir)
  tap("A"); tap(dir); tap("A"); tap("B")
end
local function waitCb2(want, frames)
  for _ = 1, frames do
    if F.cb2() == want then F.idle(90); return F.cb2() == want end
    F.idle(1)
  end
  return false
end
local function leaveToField()
  for _ = 1, 60 do
    tap("B", 40)
    if hasControl() then return true end
  end
  return false
end
local function noCrash(tag)
  local v = F.r32(S.gMain + 0x20)
  F.idle(4)
  return F.check(tag .. ": no crash screen and the frame counter runs", not F.crashScreen() and F.r32(S.gMain + 0x20) ~= v,
    tostring(F.crashScreen()))
end

local function partySection()
  local lead, second = S.gParties, S.gParties + S.Pokemon.size
  tap("Start", 60)
  if not F.check("party: the Start menu has the party icon", F.selectStartIcon(1)) then return end
  tap("A", 150); tap("A", 30); tap("A", 180)
  local summary = F.cb2()
  F.shot("party_info")
  chooseTitle("Right")
  F.check("party: A on Info equips a title", title(lead) == TITLE_CHAMPION, "title=" .. title(lead))
  chooseTitle("Left")
  F.check("party: and clears it", title(lead) == 0, "title=" .. title(lead))

  tap("Right", 90); tap("Right", 90)
  tap("Start", 30)
  if not F.check("party: the battle moves page opens the Move Relearner", waitCb2(S.CB2_MoveRelearnerMain, 600)) then
    F.shot("party_no_relearner"); return
  end
  -- B asks whether to stop, B again answers; the prompt prints at the save's text speed.
  local presses = 0
  while presses < 8 and F.cb2() == S.CB2_MoveRelearnerMain do
    F.press("B", 2); presses = presses + 1
    for _ = 1, 240 do
      if F.cb2() ~= S.CB2_MoveRelearnerMain then break end
      F.idle(1)
    end
  end
  if not F.check("party: B and B return to the summary", waitCb2(summary, 600), "presses=" .. presses) then F.shot("party_no_return"); return end
  tap("Left", 90); tap("Left", 90)
  F.shot("party_info_after_relearner")
  chooseTitle("Right")
  F.shot("party_after_choose")
  F.check("party: A on Info still equips a title after the Move Relearner", title(lead) == TITLE_CHAMPION, "title=" .. title(lead))
  F.check("party: the second Pokemon is untouched", title(second) == 0 and checksumOk(second))
  F.check("party: the lead's data is valid", checksumOk(lead))
  noCrash("party")
  F.check("party: back to the field", leaveToField())
end

local function openBoxSummary()
  F.face("Up")
  F.w8(S.sMenu + S.Menu.maxCursorPos, 0)
  for _ = 1, 100 do
    tap("A", 15)
    if F.rs8(S.sMenu + S.Menu.maxCursorPos) == 4 and F.mcur() == 0 then
      tap("Down", 24); tap("Down", 24); tap("A", 160) -- Withdraw
      tap("A", 24); tap("Down", 24); tap("A", 150) -- the boxed Pokemon > Summary
      return true
    end
  end
  return false
end

local function boxSection()
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_JOHTO)
  if not F.check("box: warped into the Violet City Pokemon Center", warp(VIOLET_CENTER[1], VIOLET_CENTER[2], VIOLET_CENTER[3], VIOLET_CENTER[4])) then return end
  local partyTitle, partyName = title(S.gParties), nickname(S.gParties)
  if not F.check("box: the PC opened the boxed Pokemon's summary", openBoxSummary()) then F.shot("box_no_pc"); return end
  local summary = F.cb2()
  local pid = F.r32(boxMon())
  F.shot("box_info")
  chooseTitle("Right")
  F.check("box: A on Info equips a title", title(boxMon()) == TITLE_CHAMPION, "title=" .. title(boxMon()))
  chooseTitle("Left")
  F.check("box: and clears it", title(boxMon()) == 0, "title=" .. title(boxMon()))

  local before = nickname(boxMon())
  tap("Start", 200)
  F.shot("box_naming")
  -- One letter (the keyboard then swaps to its lowercase page), START jumps to OK, A confirms.
  tap("A", 90); tap("Start", 40); tap("A", 30)
  if not F.check("box: OK returns to the summary", waitCb2(summary, 900)) then F.shot("box_no_return"); return end
  F.shot("box_info_after_rename")
  F.check("box: the boxed Pokemon was renamed", nickname(boxMon()) ~= before and F.r32(boxMon()) == pid,
    before .. " -> " .. nickname(boxMon()))
  chooseTitle("Right")
  F.shot("box_after_choose")
  F.check("box: A on Info still equips a title after the rename", title(boxMon()) == TITLE_CHAMPION, "title=" .. title(boxMon()))
  F.check("box: the boxed Pokemon's data is valid", checksumOk(boxMon()))
  F.check("box: the party lead is untouched", title(S.gParties) == partyTitle and nickname(S.gParties) == partyName and checksumOk(S.gParties))
  noCrash("box")
  F.check("box: back to the field", leaveToField())
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  local fa = F.sb1() + S.SaveBlock1.flags + FLAG_SYS_POKEMON_GET // 8
  F.w8(fa, F.r8(fa) | (1 << (FLAG_SYS_POKEMON_GET % 8)))
  for off = 0, 6 * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
  createMon(SPECIES_CHARIZARD, 50, { 10, 45, 52, 108 })
  createMon(SPECIES_VENUSAUR, 50, { 33 })
  if not F.check("setup: two Pokemon in the party", F.r8(S.gPartiesCount) == 2) then F.finish(); return end
  giveRibbons(S.gParties)
  for i = 0, S.BoxPokemon.size - 1 do F.w8(boxMon() + i, F.r8(S.gParties + i)) end
  F.check("setup: the lead and its boxed copy are valid", checksumOk(S.gParties) and checksumOk(boxMon()) and title(boxMon()) == 0)

  partySection()
  boxSection()
  F.finish()
end)

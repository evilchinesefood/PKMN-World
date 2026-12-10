-- The Ruins of Alph research lab's lines at each stage and the ruins' signs, read with A.
--
-- In the lab the two scientists give their own lines, the fossil display reads, and the fossil
-- researcher speaks at each stage of his regenerator: idle with no fossil, the hand-in of an Old
-- Amber (YES), and while it works. Outside, the main sign, the research center sign and the
-- Mystery Stone Panel Chamber sign read; in the chambers the Ho-Oh panel and a statue; on B1F the
-- Unown text on the wall. The three outside signs are signposts since #1244, so turning up into one
-- reads it; that box is checked and closed before A. Every line shown must say what the script says
-- and must not repeat a word across a line break (Scientist2's "drawn on / on the walls" did, as
-- pokemonHnS does; the Crystal line it came from reads "drawn on the walls").
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/AlphLabTextsSigns.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "AlphLabTextsSigns")

local CONTEXT_RUNNING = 0
local OPTIONS_TEXT_SPEED_INSTANT = 3
local ITEM_OLD_AMBER = 167
local LAB = { g = 79, m = 3 }
local OUTSIDE = { g = 75, m = 7 }
local CHAMBERS = { g = 79, m = 5 }
local B1F = { g = 79, m = 4 }
local SCIENTIST2, SCIENTIST1, FOSSIL_SCIENTIST = 1, 2, 3
local BUF = S.gStringVar4 + 960

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function awaitControl(tries)
  for _ = 1, tries or 60 do
    if hasControl() then F.idle(10); return true end
    F.press("B", 2); F.idle(20)
  end
  return hasControl()
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function runScript(bytes)
  for i, v in ipairs(bytes) do F.w8(BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function warp(t, x, y)
  runScript({ 0x39, t.g, t.m, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
  for _ = 1, 600 do
    F.idle(4)
    local px, py = F.pos()
    if F.grp() == t.g and F.mapn() == t.m and px == x and py == y and hasControl() then F.idle(30); return true end
  end
  return false
end
local function additem(id) runScript({ 0x44, id & 0xFF, id >> 8, 1, 0, 0x02 }); F.idle(20); awaitControl(20) end

local CH = {}
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
CH[0x00] = " "; CH[0xAD] = "."; CH[0xAB] = "!"; CH[0xAC] = "?"; CH[0xB8] = ","; CH[0xB4] = "'"; CH[0x1B] = "e"
local function shownText()
  local s = {}
  for i = 0, 299 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF then break end
    s[#s + 1] = CH[c] or " "
  end
  return table.concat(s)
end
-- A on what the player faces; every message shown, joined, once control is back. `btn` pages
-- the text (A answers YES to a question, B answers NO).
local function read(btn, shot)
  F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2)
  local seen, last = {}, nil
  for i = 1, 1500 do
    F.idle(1)
    local t = shownText()
    if t ~= "" and t ~= last then
      if last and t:sub(1, #last) == last then seen[#seen] = t else seen[#seen + 1] = t end
      last = t
    end
    if i == 40 and shot then F.shot(shot) end
    if i > 30 and hasControl() then break end
    if i % 45 == 0 then F.press(btn or "B", 2) end
  end
  awaitControl(40)
  return table.concat(seen, " / ")
end
local function doubled(text)
  local prev
  for word in text:gmatch("[%a']+") do
    local w = word:lower()
    if w == prev then return word end
    prev = w
  end
end
local function said(tag, text, want)
  F.check(tag .. ": says its line", text:find(want, 1, true) ~= nil, text)
  local d = doubled(text)
  F.check(tag .. ": no word repeats", d == nil, d and ("'" .. d .. " " .. d .. "' in: " .. text) or "")
end

local function npc(localId)
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1 and F.r8(b + S.ObjectEvent.localId) == localId then
      return F.rs16(b + S.ObjectEvent.x) - 7, F.rs16(b + S.ObjectEvent.y) - 7
    end
  end
end
-- Stand below the person (they may wander), face them and read.
local function talkTo(t, localId, btn, shot)
  for _ = 1, 6 do
    local nx, ny = npc(localId)
    if nx then
      local px, py = F.pos()
      if px == nx and py == ny + 1 then
        F.face("Up")
        local nx2, ny2 = npc(localId)
        if nx2 == nx and ny2 == ny then
          local text = read(btn, shot)
          if text ~= "" then return text end
        end
      else
        warp(t, nx, ny + 1)
      end
    end
    F.idle(10)
  end
  return ""
end
-- Facing a signpost means holding Up into it, which reads it (#1244); `walkIn` checks that the box
-- opened and closes it. The sign is then read with A.
local function sign(tag, t, x, y, want, walkIn)
  if not F.check(tag .. ": stand before it", warp(t, x, y + 1), where()) then return end
  F.face("Up")
  F.idle(10)
  if walkIn then F.check(tag .. ": holding Up into it reads it", not hasControl(), where()) end
  awaitControl()
  local text = read("B", tag)
  said(tag, text, want)
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  -- Instant text, so each screenshot shows a whole page.
  F.w16(F.sb2() + S.SaveBlock2.optionsU16, (F.r16(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | OPTIONS_TEXT_SPEED_INSTANT)

  if F.check("lab: enter", warp(LAB, 8, 6), where()) then
    said("scientist2", talkTo(LAB, SCIENTIST2, "B", "scientist2"), "odd patterns drawn on the walls of the RUINS")
    said("scientist1", talkTo(LAB, SCIENTIST1), "about 1500 years old")
    sign("fossil_display", LAB, 6, 4, "Fossils found within the RUINS")
    said("researcher_idle", talkTo(LAB, FOSSIL_SCIENTIST), "resurrects POK")
    additem(ITEM_OLD_AMBER)
    local hand = talkTo(LAB, FOSSIL_SCIENTIST, "A")
    said("researcher_hand_in", hand, "the RUINS RESEARCHER")
    F.check("researcher_hand_in: he notices the fossil first", hand:find("Is that a POK", 1, true) ~= nil, hand)
    said("researcher_working", talkTo(LAB, FOSSIL_SCIENTIST), "it takes")
  end

  sign("sign_main", OUTSIDE, 31, 24, "RUINS OF ALPH", true)
  sign("sign_research", OUTSIDE, 37, 16, "RESEARCH CENTER", true)
  sign("sign_chamber", OUTSIDE, 30, 11, "MYSTERY STONE PANEL CHAMBER", true)
  sign("panel_hooh", CHAMBERS, 4, 4, "rainbow")
  sign("statue", CHAMBERS, 3, 5, "replica of an ancient")
  sign("unown_text", B1F, 14, 7, "UNOWN text")
  F.check("no crash", not F.reportCrash("end"))
  F.finish()
end)

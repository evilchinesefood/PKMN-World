-- The Pokemon Fan Club letter: four words typed for the Slateport reporter, read back on TV.
--
-- With a lead Pokemon that has no nickname, the reporter in Slateport's Pokemon Fan Club asks for a
-- letter: four words on the Easy Chat screen. The letter airs as the Fan Club's TV show, which reads
-- it out and then quotes one of its words, picked at random, in one of three lines (gTVFanClubText04,
-- 05 or 06). Gen 3 laid those lines out for its widest words, twelve letters (72 px); this game names
-- moves the modern way, so a move word reaches 81 px (SMELLING SALTS). A line wider than the message
-- box loses its last letters, and the bottom row of a page that waits for A loses the 8 px the corner
-- arrow is drawn over (SWSH_MESSAGE_BOX).
--
-- Played by hand: the reporter, YES, SMELLING SALTS picked from the MOVE 1 group into each of the four
-- words, confirmed; then the TV in the Slateport house. The show is read to the end and every message
-- measured as it is printed (gStringVar4, the ROM's own font, window 0's width less the arrow on a
-- waiting bottom row). Which quote line airs is random (sTVShowState 1 and 3 roll Random()), so the
-- TV is watched from one save state, A pressed a frame later each time, until all three quote lines
-- have aired. Move words need the game cleared (FLAG_SYS_GAME_CLEAR, set as setup) to be offered, and
-- the TV needs FLAG_SYS_TV_START.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/FanClubLetterTV.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "FanClubLetterTV")

local HUB_GROUP = 100
local CONTEXT_RUNNING = 0
local OPTIONS_TEXT_SPEED_INSTANT = 3
local FLAG_SYS_POKEMON_GET, FLAG_SYS_GAME_CLEAR, FLAG_SYS_TV_START = 0x948, 0x94C, 0x97A
local FAN_CLUB = { g = 9, m = 6 }     -- MAP_SLATEPORT_CITY_POKEMON_FAN_CLUB; the reporter stands at (11,5)
local TV_HOUSE = { g = 9, m = 10 }    -- MAP_SLATEPORT_CITY_HOUSE; the TV is the metatile at (2,1)
local BULBASAUR = 1
local BUF = S.gStringVar4 + 960
local EOS, NEWLINE, SCROLL, PARAGRAPH, EXT_CTRL = 0xFF, 0xFE, 0xFA, 0xFB, 0xFC
-- src/string_util.c GetExtCtrlCodeLength, code byte included
local EXT_LEN = { [0] = 1, 2, 2, 2, 4, 2, 2, 1, 2, 1, 1, 3, 2, 2, 2, 1, 3, 2, 2, 2, 2, 1, 1, 1, 1, 1, 2, 2, 4 }
local MOVE_1 = 18 << 9 -- EC_GROUP_MOVE_1 << EC_MASK_BITS
local SMELLING_SALTS = MOVE_1 | 265
-- data/text/tv.inc: the three lines that quote a word of the letter.
local QUOTES = { "accentuates emotional impact", "bit!", "great saying" }

local CH = {}
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
CH[0x00] = " "; CH[0xAD] = "."; CH[0xAB] = "!"; CH[0xAC] = "?"; CH[0xB8] = ","; CH[0xB4] = "'"; CH[0xAE] = "-"
CH[0xB1] = '"'; CH[0xB2] = '"'; CH[0xB0] = "..."; CH[0x1B] = "e"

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
local function runScript(bytes)
  for i, v in ipairs(bytes) do F.w8(BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 300 do F.idle(1); if F.r8(S.sGlobalScriptContextStatus) == 2 then break end end
  F.idle(4)
end
local function setflag(id) runScript({ 0x29, id & 0xFF, id >> 8, 0x02 }) end
local function warp(t, x, y)
  runScript({ 0x39, t.g, t.m, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
  for _ = 1, 600 do
    F.idle(4)
    local px, py = F.pos()
    if F.grp() == t.g and F.mapn() == t.m and px == x and py == y and hasControl() then F.idle(30); return true end
  end
  return false
end

-- ---- measuring ---------------------------------------------------------------------------------
local FONT_GLYPHS, FONT_WIDTHS = S.gFontNormalLatinGlyphs, S.gFontNormalLatinGlyphWidths
local inkCache = {}
-- Columns a glyph draws (text or shadow), from its 16x16 2bpp image: TL, TR, BL, BR tiles.
local function glyphInk(c)
  if inkCache[c] then return inkCache[c] end
  local base, adv, ink = FONT_GLYPHS + c * 0x40, F.r8(FONT_WIDTHS + c), 0
  for px = 0, adv - 1 do
    for py = 0, 15 do
      local tile = (py >= 8 and 2 or 0) + (px >= 8 and 1 or 0)
      local code = (F.r16(base + (tile * 8 + py % 8) * 2) >> (14 - 2 * (px % 8))) & 3
      if code == 1 or code == 2 then ink = px + 1; break end
    end
  end
  inkCache[c] = ink
  return ink
end

-- The message in gStringVar4 as lines: { text, ink, row, ends }.
local function lines()
  local out, x, ink, row, txt, i = {}, 0, 0, 0, {}, 0
  local function close(ends)
    out[#out + 1] = { text = table.concat(txt), ink = ink, row = row, ends = ends }
    x, ink, txt = 0, 0, {}
  end
  while i < 900 do
    local c = F.r8(S.gStringVar4 + i)
    if c == EOS then close("$"); break
    elseif c == NEWLINE then close("\\n"); row = 1
    elseif c == SCROLL then close("\\l"); row = 1
    elseif c == PARAGRAPH then close("\\p"); row = 0
    elseif c == EXT_CTRL then i = i + (EXT_LEN[F.r8(S.gStringVar4 + i + 1)] or 1)
    elseif c >= 0xF7 then i = i + 1; x = x + 8; ink = x
    else
      local g = glyphInk(c)
      if g > 0 then ink = math.max(ink, x + g) end
      x = x + F.r8(FONT_WIDTHS + c)
      txt[#txt + 1] = CH[c] or "?"
    end
    i = i + 1
  end
  return out
end
local function joined(ls) local t = {}; for _, l in ipairs(ls) do t[#t + 1] = l.text end; return table.concat(t, " ") end

-- Pixels a line may ink: window 0's width, less the corner arrow on the bottom row of a page that
-- waits (TextPrinterDrawDownArrow, SWSH_MESSAGE_BOX).
local function limit(l, width)
  local waits = (l.ends == "\\p" or l.ends == "\\l") and l.row == 1
  return width - (waits and 8 or 0)
end

local heard = {}
local function measure(tag)
  local width = F.r8(S.gWindows + 3) * 8
  local ls, bad = lines(), {}
  for _, l in ipairs(ls) do
    local lim = limit(l, width)
    F.L(string.format("  %s row %d ink %3d / %3d %-3s %s", tag, l.row, l.ink, lim, l.ends, l.text))
    if l.ink > lim then bad[#bad + 1] = string.format("'%s' %d px > %d", l.text, l.ink, lim) end
  end
  heard[#heard + 1] = { tag = tag, text = joined(ls), bad = bad }
end

-- A on what the player faces (or `press` = false when the talk is already open); each new message
-- in gStringVar4 is measured, each page shot, every question answered with `answer` ("A" or "B").
local function read(tag, answer, press)
  heard = {}
  -- Blank the buffer only before a talk starts; once a script runs, the printer may be reading it.
  if press ~= false then F.w8(S.gStringVar4, EOS); F.press("A", 2) end
  local last, pages = nil, 0
  for i = 1, 3000 do
    F.idle(1)
    local head = {}
    for k = 0, 47 do head[#head + 1] = F.r8(S.gStringVar4 + k) end
    head = table.concat(head, ",")
    if F.r8(S.gStringVar4) ~= EOS and head ~= last then
      last = head
      F.idle(4)
      measure(tag .. "#" .. (#heard + 1))
    end
    if F.cb2() == S.CB2_EasyChatScreen then return "easychat" end
    if i > 30 and hasControl() then break end
    if i % 40 == 0 then
      pages = pages + 1
      F.shot(string.format("%s_p%02d", tag, pages))
      F.press(F.taskLive(S.Task_HandleYesNoInput) and (answer or "B") or "A", 2)
    end
  end
  awaitControl(40)
  return "field"
end
local function verdict(tag, want)
  local all, bad = {}, {}
  for _, h in ipairs(heard) do
    all[#all + 1] = h.text
    for _, b in ipairs(h.bad) do bad[#bad + 1] = b end
  end
  local text = table.concat(all, " / ")
  F.check(tag .. ": says its line", want == nil or text:find(want, 1, true) ~= nil, text)
  F.check(tag .. ": every line fits the message box", #bad == 0, table.concat(bad, "; "))
end

local function sign(t, x, y, tag, want)
  warp(t, x, y + 1)
  F.face("Up")
  read(tag)
  verdict(tag, want)
end

-- ---- the Easy Chat screen ---------------------------------------------------------------------
local function tap(k, n) for _ = 1, n or 1 do F.press(k, 2); F.idle(24) end end
local function le16(b, v) b[#b + 1] = v & 0xFF; b[#b + 1] = (v >> 8) & 0xFF end
local function le32(b, v) for k = 0, 3 do b[#b + 1] = (v >> (8 * k)) & 0xFF end end
-- createmon: a level 5 Pokemon with no nickname in party slot 0.
local function createmon(slot, species, level)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = slot
  le16(b, species); le16(b, level)
  le32(b, 1 << 17); le16(b, 33)
  b[#b + 1] = 0x02
  runScript(b)
end

-- ---- the Easy Chat screen ---------------------------------------------------------------------
local EC_COLUMN, EC_ROW, EC_PHRASE, EC_NUM_COLUMNS = 0x05, 0x06, 0x3C, 0x02 -- struct EasyChatScreen
local function ecScreen() return F.r32(S.sEasyChatScreen) end
-- Move the phrase cursor to word (col, row), open the keyboard (group mode), go down to MOVE 1 and
-- open it, go to SMELLING SALTS (word 120: row 60, left) and take it. The groups are listed two to a
-- row: POKEMON (a Pokemon has been seen), TRAINER to ADJECTIVES, then EVENTS and MOVE 1 once the game
-- is cleared, so MOVE 1 is the 19th, row 9 left.
local function pick(col, row)
  for _ = 1, 4 do
    local r = F.rs8(ecScreen() + EC_ROW)
    if r == row then break end
    tap(r < row and "Down" or "Up")
  end
  for _ = 1, 4 do
    local c = F.r8(ecScreen() + EC_COLUMN)
    if c == col then break end
    tap(c < col and "Right" or "Left")
  end
  tap("A"); F.idle(40)
  tap("Down", 9); tap("A"); F.idle(40)
  tap("Down", 60); tap("A"); F.idle(40)
  return F.r16(ecScreen() + EC_PHRASE + 2 * (row * F.r8(ecScreen() + EC_NUM_COLUMNS) + col))
end

local function interview()
  F.check("reporter: in the Fan Club", warp(FAN_CLUB, 11, 6))
  F.face("Up")
  local r = read("reporter", "A")
  verdict("reporter", "interview")
  F.check("reporter: the Easy Chat screen opens", r == "easychat", string.format("cb2=%08x", F.cb2()))
  if r ~= "easychat" then return false end
  F.idle(90)
  F.shot("letter_empty")
  local got = {}
  for _, at in ipairs({ { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 } }) do got[#got + 1] = pick(at[1], at[2]) end
  F.shot("letter_full")
  local all = true
  for _, w in ipairs(got) do all = all and w == SMELLING_SALTS end
  F.check("reporter: the four words picked by hand", all,
    string.format("%04X %04X %04X %04X, want %04X", got[1], got[2], got[3], got[4], SMELLING_SALTS))
  tap("Start"); F.idle(20)
  F.shot("letter_confirm")
  tap("A")
  for _ = 1, 900 do if F.ow() then break end F.idle(1) end
  read("reporter_after", "A", false)
  verdict("reporter_after", "that's all")
  return true
end

local function watch()
  F.check("tv: in the Slateport house", warp(TV_HOUSE, 2, 2))
  F.face("Up")
  local base = F.out .. "FanClubLetterTV_tv.ss"
  client.savestate(base)
  local seen, bad, all = {}, {}, {}
  for try = 0, 23 do
    if try > 0 then client.loadstate(base); F.idle(10) end
    F.idle(try)
    read("tv" .. try)
    local text, quoted = {}, nil
    for _, h in ipairs(heard) do
      text[#text + 1] = h.text
      for _, b in ipairs(h.bad) do bad[#bad + 1] = b end
    end
    text = table.concat(text, " / ")
    all[#all + 1] = text
    for i, q in ipairs(QUOTES) do if text:find(q, 1, true) then seen[i] = true; quoted = i end end
    F.L(string.format("  watch %d: quote line %s", try, tostring(quoted)))
    if seen[1] and seen[2] and seen[3] then break end
  end
  F.check("tv: the show reads the letter", (all[1] or ""):find("SMELLING SALTS SMELLING SALTS", 1, true) ~= nil, all[1])
  for i, q in ipairs(QUOTES) do F.check("tv: quote line " .. (i + 3) .. " airs", seen[i] == true, q) end
  local uniq, out = {}, {}
  for _, b in ipairs(bad) do if not uniq[b] then uniq[b] = true; out[#out + 1] = b end end
  F.check("tv: every line fits the message box", #out == 0, table.concat(out, "; "))
end

F.run(function()
  F.check("boot", F.boot(HUB_GROUP))
  setflag(FLAG_SYS_POKEMON_GET); setflag(FLAG_SYS_GAME_CLEAR); setflag(FLAG_SYS_TV_START)
  local opt = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(opt, (F.r16(opt) & ~7) | OPTIONS_TEXT_SPEED_INSTANT)
  createmon(0, BULBASAUR, 5)
  F.idle(30)
  if interview() then watch() end
  F.check("no crash", F.ow())
  F.L("frames used: " .. emu.framecount())
  F.finish()
end)

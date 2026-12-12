-- Dewford's trendy phrase, typed on the Easy Chat screen, read back in every line that prints it.
--
-- The trendy boy in Dewford asks for "what's new and in"; the player answers on the Easy Chat screen
-- with two words. He says the phrase back, and every person, book, painting and debate in the
-- Dewford Hall prints the current trend. Gen 3 laid those lines out for its widest words, twelve
-- letters (72 px: SMELLINGSALT, SELFDESTRUCT); this game names moves the modern way, so the move
-- words reach 81 px (SMELLING SALTS) and a two-word phrase 165 px. A line wider than the message
-- box loses its last letters, and the bottom row of a page that waits for A loses the 8 px the
-- corner arrow is drawn over (SWSH_MESSAGE_BOX).
--
-- The boy is played by hand: NO, then SMELLING SALTS twice picked from the MOVE 1 group, confirmed,
-- so the phrase becomes the trend (his reply when it is new); YES on the next talk (his reply to
-- the current trend); NO and SMELLING SALTS SELF-DESTRUCT, written first into the second saved
-- trend, so it is not new (his reply when it is not trendy enough). The Hall is then
-- read with that trend: each person, the bookshelf, and for each value of the painting index
-- ((word1 + word2) & 7, written into the saved trend with the widest pair of long move words that
-- gives it) the painting and the debate.
--
-- Every message is measured as it is printed: the expanded string in gStringVar4, each line's ink
-- from the ROM's own font (advances and glyph pixels), against the width of window 0 less the arrow
-- on a waiting bottom row. Each page is shot. Move words need the game cleared (FLAG_SYS_GAME_CLEAR,
-- set as setup) to be offered.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/TrendyPhraseLines.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "TrendyPhraseLines")

local HUB_GROUP = 100
local CONTEXT_RUNNING = 0
local OPTIONS_TEXT_SPEED_INSTANT = 3
local FLAG_SYS_POKEMON_GET, FLAG_SYS_GAME_CLEAR = 0x948, 0x94C
local DEWFORD = { g = 0, m = 11 }
local HALL = { g = 3, m = 4 }
local TREND_BOY = 5
local DEWFORD_TRENDS = 12908 -- offsetof(struct SaveBlock1, dewfordTrends) (FishingFeebasRoute119)
local BUF = S.gStringVar4 + 960
local EOS, NEWLINE, SCROLL, PARAGRAPH, EXT_CTRL = 0xFF, 0xFE, 0xFA, 0xFB, 0xFC
-- src/string_util.c GetExtCtrlCodeLength, code byte included
local EXT_LEN = { [0] = 1, 2, 2, 2, 4, 2, 2, 1, 2, 1, 1, 3, 2, 2, 2, 1, 3, 2, 2, 2, 2, 1, 1, 1, 1, 1, 2, 2, 4 }
local MOVE_1, MOVE_2 = 18 << 9, 19 << 9 -- EC_GROUP_MOVE_1/2 << EC_MASK_BITS
local SMELLING_SALTS, SELF_DESTRUCT, ANCIENT_POWER = MOVE_1 | 265, MOVE_1 | 120, MOVE_1 | 246
local HIGH_JUMP_KICK, THUNDER_SHOCK, DYNAMIC_PUNCH, POISON_POWDER = MOVE_2 | 136, MOVE_2 | 84, MOVE_2 | 223, MOVE_2 | 77
-- The widest pair of long move words for each painting index (word1 + word2) & 7.
local PAIRS = {
  [0] = { SELF_DESTRUCT, HIGH_JUMP_KICK }, [1] = { SMELLING_SALTS, SELF_DESTRUCT },
  [2] = { SMELLING_SALTS, SMELLING_SALTS }, [3] = { DYNAMIC_PUNCH, THUNDER_SHOCK },
  [4] = { THUNDER_SHOCK, SELF_DESTRUCT }, [5] = { SMELLING_SALTS, THUNDER_SHOCK },
  [6] = { SMELLING_SALTS, POISON_POWDER }, [7] = { SMELLING_SALTS, ANCIENT_POWER },
}
-- DewfordTown_Hall_EventScript_Painting and _DoTrendDebate: what each index prints.
local PAINTING = { [0] = "SCREAM", "SMILE", "THE LAST", "THE BIRTH", "SCREAM", "SCREAM", "THE LAST", "THE LAST" }
local DEBATE = { [0] = "I saw", "I saw", "theme song", "theme song", "organize", "organize", "Wouldn't you agree", "team up" }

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
local function npc(localId)
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1 and F.r8(b + S.ObjectEvent.localId) == localId then
      return F.rs16(b + S.ObjectEvent.x) - 7, F.rs16(b + S.ObjectEvent.y) - 7
    end
  end
end
local function trend(i) return F.sb1() + DEWFORD_TRENDS + 8 * i end
local function trendWords() return F.r16(trend(0) + 4), F.r16(trend(0) + 6) end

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

-- Stand below the person (they may wander), face them and read.
local function talkTo(t, localId, tag, want, answer)
  for _ = 1, 6 do
    local nx, ny = npc(localId)
    if nx then
      local px, py = F.pos()
      if px == nx and py == ny + 1 then
        F.face("Up")
        local nx2, ny2 = npc(localId)
        if nx2 == nx and ny2 == ny then
          read(tag, answer)
          if #heard > 0 then verdict(tag, want); return end
        end
      else
        warp(t, nx, ny + 1)
      end
    end
    F.idle(10)
  end
  F.check(tag .. ": talked", false, "no message")
end
local function sign(t, x, y, tag, want)
  warp(t, x, y + 1)
  F.face("Up")
  read(tag)
  verdict(tag, want)
end

-- ---- the Easy Chat screen ---------------------------------------------------------------------
local function tap(k, n) for _ = 1, n or 1 do F.press(k, 2); F.idle(24) end end
local EC_COLUMN, EC_PHRASE = 0x05, 0x3C -- struct EasyChatScreen
local function ecScreen() return F.r32(S.sEasyChatScreen) end
-- Move the phrase cursor to word `col`, open the keyboard (group mode, on TRAINER), go down to
-- MOVE 1 and open it, go to `word` and take it. MOVE 1 lists its words two to a row: SMELLING SALTS
-- is word 120 (row 60, left), SELF-DESTRUCT word 107 (row 53, right).
local AT = { [SMELLING_SALTS] = { 60, 0 }, [SELF_DESTRUCT] = { 53, 1 } }
local function pick(col, word)
  for _ = 1, 4 do
    if F.r8(ecScreen() + EC_COLUMN) == col then break end
    tap("Right")
  end
  tap("A"); F.idle(40)
  tap("Down", 8); tap("Right"); tap("A"); F.idle(40)
  tap("Down", AT[word][1]); tap("Right", AT[word][2]); tap("A"); F.idle(40)
  return F.r16(ecScreen() + EC_PHRASE + 2 * col)
end
local function typePhrase(tag, second)
  local ok = false
  for _ = 1, 600 do if F.cb2() == S.CB2_EasyChatScreen then ok = true; break end F.idle(1) end
  F.check(tag .. ": the Easy Chat screen opens", ok, string.format("cb2=%08x", F.cb2()))
  if not ok then return false end
  F.idle(90)
  F.shot(tag .. "_easychat")
  local w1, w2 = pick(0, SMELLING_SALTS), pick(1, second)
  F.shot(tag .. "_phrase")
  F.check(tag .. ": the two words picked by hand", w1 == SMELLING_SALTS and w2 == second,
    string.format("%04X %04X, want %04X %04X", w1, w2, SMELLING_SALTS, second))
  tap("Start"); F.idle(20)
  F.shot(tag .. "_confirm")
  tap("A")
  for _ = 1, 900 do if F.ow() then break end F.idle(1) end
  return F.ow()
end

local function boyPart()
  F.check("boy: in Dewford", warp(DEWFORD, 1, 7), "")
  -- 1: NO, a new phrase: it becomes the trend
  F.face("Up")
  local at = read("boy_new", "B")
  F.check("boy_new: NO opens the Easy Chat screen", at == "easychat", at)
  if at == "easychat" and typePhrase("boy_new", SMELLING_SALTS) then
    read("boy_new_reply", "B", false)
    verdict("boy_new_reply", "so five minutes ago")
    local w1, w2 = trendWords()
    F.check("boy_new: the phrase typed is the trend", w1 == SMELLING_SALTS and w2 == SMELLING_SALTS,
      string.format("%04X %04X", w1, w2))
  end
  awaitControl(40)
  -- 2: YES, he names the current trend
  warp(DEWFORD, 1, 7); F.face("Up")
  read("boy_yes", "A")
  verdict("boy_yes", "definition of")
  -- 3: NO and a phrase already among the saved trends (the second one, set here): not trendy enough
  F.w16(trend(1) + 4, SMELLING_SALTS); F.w16(trend(1) + 6, SELF_DESTRUCT)
  warp(DEWFORD, 1, 7); F.face("Up")
  at = read("boy_again", "B")
  verdict("boy_again", "biggest happening")
  if at == "easychat" and typePhrase("boy_again", SELF_DESTRUCT) then
    read("boy_again_reply", "B", false)
    verdict("boy_again_reply", "real in cool")
  else
    F.check("boy_again: NO opens the Easy Chat screen", false, at)
  end
  awaitControl(40)
end

local function hallPart()
  F.check("hall: in the Hall", warp(HALL, 6, 7), "")
  talkTo(HALL, 1, "girl", "What's in vogue")
  talkTo(HALL, 2, "woman", "teaching my")
  talkTo(HALL, 3, "man", "deep link", "B")
  talkTo(HALL, 4, "expert", "TV show")
  talkTo(HALL, 5, "twin", "Across the sea")
  talkTo(HALL, 6, "little_boy", "licensed merchandise")
  sign(HALL, 0, 1, "bookshelf", "IDENTIFYING GOOD")
  for r = 0, 7 do
    if r ~= 5 then -- 5 prints what 4 does (SCREAM, organize)
      local p = PAIRS[r]
      F.w16(trend(0) + 4, p[1]); F.w16(trend(0) + 6, p[2])
      sign(HALL, 7, 1, string.format("painting%d", r), PAINTING[r])
      talkTo(HALL, 7, string.format("debate%d", r), DEBATE[r])
    end
  end
end

F.run(function()
  F.check("boot", F.boot(HUB_GROUP))
  setflag(FLAG_SYS_POKEMON_GET)
  setflag(FLAG_SYS_GAME_CLEAR)
  F.w16(F.sb2() + S.SaveBlock2.optionsU16, (F.r16(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | OPTIONS_TEXT_SPEED_INSTANT)
  boyPart()
  hallPart()
  F.check("no crash", not F.reportCrash("TrendyPhraseLines"), "")
  F.L("frames used: " .. emu.framecount())
  F.finish()
end)

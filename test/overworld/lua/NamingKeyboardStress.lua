-- The naming keyboard under edge input, in three of its modes, each driven by real presses and each
-- result read back from save data and from the screen that shows it.
--
-- Player name (the new-game Oak intro, seven letters): Select cycles UPPER > lower > symbols > UPPER
-- with each page drawn; the cursor parked on the last letter column survives the six-column
-- symbols page; Back at 0 letters deletes nothing; the first letter flips the keyboard to lower case
-- and a later capital does not; a full name moves the cursor to OK, then B deletes one letter and
-- Start returns to OK. Oak must say back exactly the typed name; NO, then a name of seven spaces
-- (kept out: the preset default is used, never a blank name), NO, then a seeded mash, NO, then the
-- final name and YES. The name must be the save's player name and survive a save, reset and
-- Continue.
-- Box name (the PC, eight letters): seven spaces then OK keeps BOX1; the case flip mid-entry; a full
-- name, B, Start and OK saves seven letters, shown in the box title.
-- Nickname (the Slateport Name Rater, twelve letters): Select through every page mid-entry, a full
-- twelve-letter name, B and Start, then OK; twelve spaces keep the name ("no different").
--
-- Setup is the debug party, warps and storage by RAM; every key on the keyboard is a real press.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/NamingKeyboardStress.lua <rom> [--env PW_NK_SEED=<n>]

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "NamingKeyboardStress"
local F = require("lib").new(S, CASE)

local HUB_GROUP = 100
local SEED = tonumber(os.getenv("PW_NK_SEED") or "15") or 15
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local USM_ICO_SAVE = 7
local SENTINEL = 0xFFFF
local EOS, SPACE = 0xFF, 0x00

-- struct NamingScreenData (src/naming_screen.c): three 0x800 tilemaps, textBuffer[16] at 0x1800,
-- tileBuffer[0x600], then state at 0x1E10, windows[5], five u16s, bgToReveal/bgToHide, currentPage.
local NS_TEXT, NS_STATE, NS_PAGE = 0x1800, 0x1E10, 0x1E22
local NS_CURSOR_SPRITE = 0x1E23
local STATE_HANDLE_INPUT = 2
local KBPAGE_SYMBOLS, KBPAGE_UPPER, KBPAGE_LOWER = 0, 1, 2
local PAGE_NAME = { [0] = "symbols", [1] = "UPPER", [2] = "lower" }
local SPRITE_DATA = 0x2E
local BUTTON_COLUMN = 8

local ROWS = {
  [KBPAGE_UPPER] = { "ABCDEF .", "GHIJKL ,", "MNOPQRS ", "TUVWXYZ " },
  [KBPAGE_LOWER] = { "abcdef .", "ghijkl ,", "mnopqrs ", "tuvwxyz " },
  [KBPAGE_SYMBOLS] = { "01234 ", "56789 ", "!?mf/-", "~~~~' " },
}
-- Gen 3 codes for the letters and digits a suite types.
local function code(ch)
  local b = ch:byte()
  if ch == " " then return SPACE end
  if b >= 65 and b <= 90 then return 0xBB + b - 65 end
  if b >= 97 and b <= 122 then return 0xD5 + b - 97 end
  if b >= 48 and b <= 57 then return 0xA1 + b - 48 end
  if ch == "." then return 0xAD end
  if ch == "," then return 0xB8 end
  if ch == "!" then return 0xAB end
  return nil
end
local DECODE = {}
for i = 0, 25 do DECODE[0xBB + i] = string.char(65 + i); DECODE[0xD5 + i] = string.char(97 + i) end
for i = 0, 9 do DECODE[0xA1 + i] = string.char(48 + i) end
DECODE[SPACE] = "_"; DECODE[0xAD] = "."; DECODE[0xB8] = ","; DECODE[0xAB] = "!"; DECODE[0xAC] = "?"
DECODE[0xB5] = "m"; DECODE[0xB6] = "f"; DECODE[0xBA] = "/"; DECODE[0xAE] = "-"; DECODE[0xB0] = "~"
DECODE[0xB1] = "~"; DECODE[0xB2] = "~"; DECODE[0xB3] = "~"; DECODE[0xB4] = "'"
local function str(bytes) local o = {}; for _, c in ipairs(bytes) do o[#o + 1] = DECODE[c] or string.format("<%02X>", c) end; return table.concat(o) end
local function bytesAt(a, n)
  local t = {}
  for i = 0, n - 1 do local c = F.r8(a + i); if c == EOS then break end; t[#t + 1] = c end
  return t
end
local function terminatedWithin(a, n) for i = 0, n do if F.r8(a + i) == EOS then return true end end; return false end
local function validChars(t) for _, c in ipairs(t) do if not DECODE[c] then return false end end; return true end

local cb2 = F.cb2
local function ns() local p = F.r32(S.sNamingScreen); if p >= 0x02000000 and p < 0x02040000 then return p end; return nil end
local function nsUp() return cb2() == S.CB2_NamingScreen and ns() ~= nil end
local function nsState() local p = ns(); return p and F.r8(p + NS_STATE) or -1 end
local function nsPage() local p = ns(); return p and F.r8(p + NS_PAGE) or -1 end
local function nsText() local p = ns(); return p and bytesAt(p + NS_TEXT, 16) or {} end
local function nsCursor()
  local p = ns(); if not p then return -1, -1 end
  local spr = S.gSprites + F.r8(p + NS_CURSOR_SPRITE) * S.Sprite.stride
  return F.rs16(spr + SPRITE_DATA), F.rs16(spr + SPRITE_DATA + 2)
end
local function waitInput(budget)
  for _ = 1, budget or 240 do
    if nsState() == STATE_HANDLE_INPUT then F.idle(4); return nsState() == STATE_HANDLE_INPUT end
    F.idle(1)
  end
  return false
end
local TRACE = os.getenv("PW_NK_TRACE")
local function key(k)
  local ok = waitInput(); F.press(k, 2); F.idle(6); waitInput()
  if TRACE then local x, y = nsCursor(); F.L(string.format("    key %s ready=%s -> x=%d y=%d page=%d state=%d text='%s'", k, tostring(ok), x, y, nsPage(), nsState(), str(nsText()))) end
end
local function cursorTo(x, y)
  for _ = 1, 30 do
    local cx, cy = nsCursor()
    if cx == x and cy == y then return true end
    if cy ~= y and cx ~= BUTTON_COLUMN then key(cy < y and "Down" or "Up")
    elseif cx ~= x then key(cx < x and "Right" or "Left")
    else key(cy < y and "Down" or "Up") end
  end
  local cx, cy = nsCursor()
  return cx == x and cy == y
end
-- Type one character from the current page by moving to it.
local function typeChar(ch)
  local rows = ROWS[nsPage()]
  if not rows then return false end
  for y = 1, 4 do
    local x = rows[y]:find(ch, 1, true)
    if x then cursorTo(x - 1, y - 1); key("A"); return true end
  end
  return false
end
local function waitScreenUp(tag)
  for _ = 1, 900 do if nsUp() and waitInput(1) then F.idle(30); return true end; F.idle(1) end
  F.shot(tag .. "_no_naming")
  return false
end
local function waitScreenGone()
  for _ = 1, 900 do if cb2() ~= S.CB2_NamingScreen then F.idle(20); return true end; F.idle(1) end
  return false
end
local function pressOk() key("Start"); F.idle(10); key("A"); return waitScreenGone() end

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end

-- gStringVar4 as text.
local function text(base)
  base = base or S.gStringVar4
  local s, i = {}, 0
  while i < 300 do
    local c = F.r8(base + i)
    if c == EOS then break end
    if c == 0xFC then i = i + 2
    elseif c >= 0xFA then s[#s + 1] = " "
    else s[#s + 1] = (c == SPACE) and " " or (DECODE[c] or "?") end
    i = i + 1
  end
  return (table.concat(s):gsub("~", "."))
end

local function driveSave()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  F.idle(40)
  F.shot("save_window")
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

-- ---- Player name ------------------------------------------------------------------------------
local function playerName() return bytesAt(F.sb2() + S.SaveBlock2.playerName, 8) end

local function toFirstNaming()
  for _ = 1, 4000 do
    if cb2() == S.MainCB2_WorldTitleScreen then break end
    if cb2() == S.MainCB2_Intro then F.press("Start", 2) end
    F.idle(1)
  end
  F.idle(120)
  F.press("Start", 2)
  for _ = 1, 600 do if cb2() == S.CB2_MainMenu then break end; F.idle(1) end
  F.idle(90)
  F.press("A", 2)
  for i = 1, 12000 do
    if cb2() == S.CB2_NamingScreen then break end
    if i % 40 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return waitScreenUp("first")
end

-- Oak's "So your name is ...?" and his YES/NO. Returns what he said.
local function oakConfirm(answerYes, tag)
  local said = ""
  for _ = 1, 1500 do
    if F.taskLive(S.Task_OakSpeech_HandleConfirmNameInput) then break end
    F.idle(1)
  end
  F.idle(20)
  said = text()
  F.shot(tag .. "_oak")
  if answerYes then F.press("A", 2) else F.press("Down", 2); F.idle(10); F.press("A", 2) end
  F.idle(20)
  return said
end

local function playerPart()
  F.check("player: the intro reaches the naming screen", toFirstNaming(), string.format("cb2=%08X", cb2()))
  F.check("player: the keyboard opens on UPPER with an empty name", nsPage() == KBPAGE_UPPER and #nsText() == 0,
    PAGE_NAME[nsPage()] .. " '" .. str(nsText()) .. "'")
  F.shot("player_upper")
  -- Select cycle with the cursor parked on the last letter column.
  cursorTo(7, 0)
  local seen = {}
  for i = 1, 3 do
    key("Select")
    seen[#seen + 1] = PAGE_NAME[nsPage()] or "?"
    F.shot("player_page" .. i .. "_" .. (PAGE_NAME[nsPage()] or "x"))
    local cx, cy = nsCursor()
    if nsPage() == KBPAGE_SYMBOLS then
      F.check("player: the cursor fits the six-column symbols page", cx >= 0 and cx <= 5, string.format("x=%d y=%d", cx, cy))
    end
  end
  F.check("player: Select cycles lower > symbols > UPPER", table.concat(seen, ">") == "lower>symbols>UPPER", table.concat(seen, ">"))
  -- Back at 0 letters.
  for _ = 1, 4 do key("B") end
  F.check("player: Back at 0 letters leaves the name empty", #nsText() == 0 and nsPage() == KBPAGE_UPPER, "'" .. str(nsText()) .. "'")
  -- First letter flips to lower; a capital later does not.
  typeChar("A")
  F.check("player: the first capital flips the keyboard to lower case", nsPage() == KBPAGE_LOWER, PAGE_NAME[nsPage()])
  typeChar("b")
  key("Select")                                          -- symbols
  typeChar("1")
  key("Select")                                          -- UPPER
  typeChar("C")
  F.check("player: a later capital keeps the keyboard upper case", nsPage() == KBPAGE_UPPER, PAGE_NAME[nsPage()])
  typeChar("D"); typeChar("E")
  F.check("player: six letters typed", str(nsText()) == "Ab1CDE", str(nsText()))
  typeChar("F")
  F.idle(30)
  local cx = nsCursor()
  F.check("player: the seventh letter fills the name and moves the cursor to OK", str(nsText()) == "Ab1CDEF" and cx == BUTTON_COLUMN,
    str(nsText()) .. " x=" .. cx)
  F.shot("player_full")
  key("A")                                               -- A on OK
  F.check("player: A on OK leaves the keyboard", waitScreenGone(), string.format("cb2=%08X", cb2()))
  local said = oakConfirm(false, "player_full_ok")
  F.check("player: Oak says back the full seven-letter name", said:find("name is Ab1CDEF.", 1, true) ~= nil and str(playerName()) == "Ab1CDEF",
    said .. " / save '" .. str(playerName()) .. "'")

  -- Again: a full name, then B and Start, then OK.
  F.check("player: NO reopens the keyboard", waitScreenUp("second"))
  F.check("player: the second keyboard opens empty", #nsText() == 0, str(nsText()))
  typeChar("G"); for _, c in ipairs({ "h", "i", "j", "k", "l", "m" }) do typeChar(c) end
  F.check("player: seven letters again", str(nsText()) == "Ghijklm", str(nsText()))
  key("B")
  F.check("player: B at a full name deletes the last letter", str(nsText()) == "Ghijkl", str(nsText()))
  key("Start")
  local sx = nsCursor()
  F.check("player: Start moves the cursor to OK", sx == BUTTON_COLUMN, "x=" .. sx)
  F.shot("player_b_start")
  key("A"); waitScreenGone()
  said = oakConfirm(false, "player_b_start")
  F.check("player: Oak says back the six letters", said:find("name is Ghijkl.", 1, true) ~= nil and str(playerName()) == "Ghijkl", said .. " / save '" .. str(playerName()) .. "'")

  -- Seven spaces.
  F.check("player: the third keyboard opens", waitScreenUp("third"))
  for _ = 1, 7 do
    if nsPage() == KBPAGE_SYMBOLS then cursorTo(5, 0) else cursorTo(6, 0) end
    key("A")
  end
  F.idle(30)
  F.check("player: seven spaces typed", str(nsText()) == "_______", str(nsText()))
  F.shot("player_spaces")
  key("A"); waitScreenGone()
  local name = playerName()
  said = oakConfirm(false, "player_spaces")
  local blank = true
  for _, c in ipairs(name) do if c ~= SPACE then blank = false end end
  F.check("player: an all-space name is not taken (a preset name is used)", #name > 0 and not blank and validChars(name),
    "save '" .. str(name) .. "' / " .. said)
  F.check("player: Oak names the name the save holds", said:find((str(name):gsub("_", " ")), 1, true) ~= nil, said)

  -- A seeded mash on the keyboard.
  F.check("player: the fourth keyboard opens", waitScreenUp("fourth"))
  math.randomseed(SEED)
  local keys = { "A", "A", "A", "B", "Up", "Down", "Left", "Right", "Select", "L", "R", "Start" }
  for _ = 1, 400 do
    if cb2() ~= S.CB2_NamingScreen then break end
    local k = keys[math.random(#keys)]
    F.press(k, 2); F.idle(math.random(0, 8))
    if F.reportCrash("player_mash") then break end
    local p = ns()
    if p and not terminatedWithin(p + NS_TEXT, 8) then F.check("player: mash: the buffer stays terminated", false); break end
  end
  F.shot("player_mash")
  if cb2() == S.CB2_NamingScreen then pressOk() end
  local mashed = playerName()
  said = oakConfirm(false, "player_mash")
  F.check(string.format("player: mash (seed %d): the name is 1 to 7 valid characters", SEED),
    #mashed >= 1 and #mashed <= 7 and validChars(mashed) and terminatedWithin(F.sb2() + S.SaveBlock2.playerName, 7), "'" .. str(mashed) .. "'")

  -- The final name and YES.
  F.check("player: the fifth keyboard opens", waitScreenUp("fifth"))
  for _, c in ipairs({ "R", "e", "d" }) do typeChar(c) end
  F.check("player: final name typed", str(nsText()) == "Red", str(nsText()))
  pressOk()
  said = oakConfirm(true, "player_final")
  F.check("player: Oak says back Red", said:find("name is Red.", 1, true) ~= nil, said)
end

-- ---- Box name --------------------------------------------------------------------------------
local PC_MENU_ROWS = 5
local BOX_NAMES = 0x8344        -- offsetof(struct PokemonStorage, boxNames)
local BOX_NAME_SIZE = 9
local CURSOR_AREA_BOX_TITLE = 2
local function boxName(b) return bytesAt(F.r32(S.gPokemonStoragePtr) + BOX_NAMES + b * BOX_NAME_SIZE, BOX_NAME_SIZE) end
local function openStorage()
  F.w8(S.sMenu + 2, 0); F.w8(S.sMenu + S.Menu.maxCursorPos, 0)
  F.dbg(); F.idle(60); F.press("Down", 3); F.idle(16); F.press("A", 3); F.idle(60); F.press("A", 3); F.idle(60)
  for _ = 1, 200 do
    if F.ow() and F.rs8(S.sMenu + S.Menu.maxCursorPos) == PC_MENU_ROWS - 1 then break end
    F.press("A", 2); F.idle(18)
  end
  F.press("A", 2)
  for _ = 1, 300 do F.idle(2); if not F.ow() then break end end
  F.idle(120)
  return not F.ow()
end
local function openBoxNaming(tag)
  if F.r8(S.sCursorArea) ~= CURSOR_AREA_BOX_TITLE then F.press("Up", 2); F.idle(30) end
  F.press("A", 2); F.idle(40)
  F.press("Down", 2); F.idle(15); F.press("Down", 2); F.idle(15); F.press("A", 2)
  return waitScreenUp(tag)
end
local function backToStorage() for _ = 1, 600 do if cb2() ~= S.CB2_NamingScreen and not F.ow() then F.idle(120); return true end; F.idle(1) end; return false end
local function leaveToField()
  for _ = 1, 60 do
    if F.ow() and F.ensureFree() then return true end
    F.press("B", 2); F.idle(30)
  end
  return F.ow()
end

local function boxPart()
  local box1 = str(boxName(0))
  F.check("box: the storage screen opens", openStorage())
  if openBoxNaming("box_spaces") then
    for _ = 1, 8 do if nsPage() == KBPAGE_SYMBOLS then cursorTo(5, 0) else cursorTo(6, 0) end; key("A") end
    F.check("box: eight spaces fill the name", str(nsText()) == "________", str(nsText()))
    key("A"); backToStorage()
    F.check("box: an all-space box name keeps the old name", str(boxName(0)) == box1, "'" .. str(boxName(0)) .. "'")
  end
  if openBoxNaming("box_flip") then
    typeChar("P")
    F.check("box: the first capital flips to lower case", nsPage() == KBPAGE_LOWER, PAGE_NAME[nsPage()])
    key("Select"); key("Select")                        -- symbols, UPPER
    typeChar("A"); key("Select"); typeChar("r")          -- UPPER stays; lower
    for _, c in ipairs({ "t", "y", "b", "o", "x" }) do typeChar(c) end
    local cx = nsCursor()
    F.check("box: eight letters fill the name and move to OK", str(nsText()) == "PArtybox" and cx == BUTTON_COLUMN, str(nsText()) .. " x=" .. cx)
    key("B"); key("Start")
    F.check("box: B then Start leaves seven letters on OK", str(nsText()) == "PArtybo" and nsCursor() == BUTTON_COLUMN, str(nsText()))
    key("A"); backToStorage()
    F.shot("box_title")
    F.check("box: the box takes the seven letters", str(boxName(0)) == "PArtybo", "'" .. str(boxName(0)) .. "'")
  end
  F.check("box: back on the field", leaveToField())
end

-- ---- Nickname at the Slateport Name Rater -----------------------------------------------------
local MON = S.Pokemon.size
local function slot(i) return S.gParties + i * MON end
local function order(p)
  local o = {}
  for i = 0, 3 do o[i] = F.r8(S.sSubstructOffsets + i * 24 + p % 24) * 3 end
  return o
end
local function words(a)
  local k = F.r32(a) ~ F.r32(a + 4)
  local w = {}
  for i = 0, 11 do w[i] = F.r32(a + 32 + i * 4) ~ k end
  return w, order(F.r32(a))
end
local function checksumOk(a)
  local w = words(a)
  local sum = 0
  for i = 0, 11 do sum = sum + (w[i] & 0xFFFF) + (w[i] >> 16) end
  return (sum & 0xFFFF) == F.r16(a + 28)
end
local function nickname(a)
  local t = {}
  for i = 0, 9 do t[#t + 1] = F.r8(a + 8 + i) end
  local w, o = words(a)
  t[#t + 1] = (w[o[0] + 1] >> 21) & 0xFF
  t[#t + 1] = (w[o[0] + 2] >> 22) & 0xFF
  local out = {}
  for _, c in ipairs(t) do if c == EOS then break end; out[#out + 1] = c end
  return out
end
local function yesNoUp() return F.taskLive(S.Task_HandleYesNoInput) end
local function scriptLive()
  local p = F.r32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr)
  return F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_SHUTDOWN and p >= 0x08000000 and p < 0x0A000000
end
local function fieldFree() return F.ow() and not scriptLive() and F.r8(S.sLockFieldControls) == 0 end
local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
  for _ = 1, 300 do F.idle(2); if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then break end end
  F.idle(6)
end
local function warpXY(g, m, x, y, tag)
  for _ = 1, 3 do
    runScript({ 0x39, g, m, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
    for _ = 1, 600 do
      F.idle(2)
      local px, py = F.pos()
      if F.ow() and F.grp() == g and F.mapn() == m and px == x and py == y and fieldFree() then F.idle(30); return true end
    end
  end
  F.shot(tag .. "_warpfail")
  return false
end

-- Talk to the Slateport rater, YES twice, pick party slot 0 in the storage picker, then run `keys`
-- on the naming screen. Returns everything said.
local function rater(tag, onKeyboard)
  if not warpXY(9, 5, 7, 6, tag) then return "" end
  F.face("Up"); F.idle(10)
  F.press("A", 2)
  local said, last, yes, picked = {}, nil, 0, false
  for f = 1, 9000 do
    local s = text()
    if s ~= last then last = s; said[#said + 1] = s end
    if F.reportCrash(tag) then break end
    if cb2() == S.CB2_NamingScreen then
      waitScreenUp(tag)
      onKeyboard()
      waitScreenGone()
    elseif not F.ow() and picked then
      F.idle(1)                                        -- the picker closing, the keyboard loading
    elseif not F.ow() then
      -- The storage picker: party slot 0, once; the keyboard loads after it.
      picked = true
      for _ = 1, 240 do F.idle(1); if not F.ow() then break end end
      F.idle(150)
      F.press("Left", 2); F.idle(30)
      for _ = 1, 8 do
        if F.rs8(S.sCursorArea) == 1 and F.rs8(S.sCursorPosition) == 0 then break end
        F.press("Up", 2); F.idle(20)
      end
      F.press("A", 2); F.idle(50); F.press("A", 2)
      for _ = 1, 900 do F.idle(2); if F.ow() or cb2() == S.CB2_NamingScreen then break end end
    elseif yesNoUp() then
      F.idle(10); yes = yes + 1
      for _ = 1, 4 do if F.mcur() == 0 then break end; F.press("Up", 2); F.idle(8) end
      F.press("A", 2)
      for _ = 1, 120 do F.idle(1); if not yesNoUp() then break end end
      F.idle(20)
    elseif fieldFree() and f > 120 then
      F.idle(30); if fieldFree() then break end
    elseif f % 16 == 0 then
      F.press("A", 2)
    else
      F.idle(1)
    end
  end
  return table.concat(said, " | ")
end

local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
-- createmon 0, slot 0, Zigzagoon level 5: the player's own Pokemon, so the rater offers a name.
local function ownLead()
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 0
  le16(b, 263); le16(b, 5)
  le32(b, (1 << 4) | (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  le16(b, 0)
  le16(b, 33); le16(b, 0); le16(b, 0); le16(b, 0)
  b[#b + 1] = 0x02
  runScript(b)
end

local function nicknamePart()
  ownLead()
  local lead = slot(0)
  local pid = F.r32(lead)
  local before = str(nickname(lead))
  local said = rater("nick_spaces", function()
    for _ = 1, 12 do if nsPage() == KBPAGE_SYMBOLS then cursorTo(5, 0) else cursorTo(6, 0) end; key("A") end
    F.check("nickname: twelve spaces fill the nickname", str(nsText()) == "____________", str(nsText()))
    key("A")
  end)
  F.check("nickname: twelve spaces keep the name", F.r32(lead) == pid and str(nickname(lead)) == before and checksumOk(lead),
    "'" .. str(nickname(lead)) .. "'")
  F.check("nickname: the rater says it looks no different", said:find("no different", 1, true) ~= nil, said)

  said = rater("nick_full", function()
    typeChar("Z")
    local pages = {}
    for _ = 1, 3 do key("Select"); pages[#pages + 1] = PAGE_NAME[nsPage()]; F.shot("nick_page_" .. PAGE_NAME[nsPage()]) end
    F.check("nickname: Select mid-entry cycles symbols > UPPER > lower", table.concat(pages, ">") == "symbols>UPPER>lower", table.concat(pages, ">"))
    for _, c in ipairs({ "i", "g", "z", "a", "g", "o", "o", "n" }) do typeChar(c) end
    key("Select"); typeChar("2"); typeChar("0"); key("Select"); typeChar("X")
    local cx = nsCursor()
    F.check("nickname: twelve characters fill the name and move to OK", str(nsText()) == "Zigzagoon20X" and cx == BUTTON_COLUMN, str(nsText()) .. " x=" .. cx)
    F.shot("nick_full")
    key("B"); key("Start")
    F.check("nickname: B then Start leaves eleven on OK", str(nsText()) == "Zigzagoon20" and nsCursor() == BUTTON_COLUMN, str(nsText()))
    F.shot("nick_b_start")
    key("A")
  end)
  F.check("nickname: the eleven characters are the nickname, checksum holds", str(nickname(lead)) == "Zigzagoon20" and checksumOk(lead),
    "'" .. str(nickname(lead)) .. "'")
  F.check("nickname: the rater announces it", said:find("known as Zigzagoon20!", 1, true) ~= nil, said)
end

F.run(function()
  playerPart()
  if not F.boot(HUB_GROUP) then F.check("player: the new game reaches the hub", false); F.finish(); return end
  F.check("player: the save's name is Red", str(playerName()) == "Red", "'" .. str(playerName()) .. "'")
  F.check("player: saved in the hub", driveSave() == "done")
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({}); F.idle(60)
  F.check("player: continued", F.boot(nil, true))
  F.check("player: the name survives save, reset and Continue", str(playerName()) == "Red", "'" .. str(playerName()) .. "'")

  F.dbg(); F.sel(2); F.sel(9); F.idle(120); F.bOut(3)    -- Party > Set Party: the debug team
  local fa = F.sb1() + S.SaveBlock1.flags + 0x948 // 8
  F.w8(fa, F.r8(fa) | (1 << (0x948 % 8)))
  boxPart()
  nicknamePart()
  F.check("no crash", not F.crashScreen())
  F.L(string.format("  frames used: %d", emu.framecount()))
  F.finish()
end)

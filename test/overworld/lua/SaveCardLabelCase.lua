-- The save window and the Trainer Card front label their rows in mixed case (#1192).
--
-- The Continue panel reads "Player", "Badges", "Pokédex" and "Time", but the save window that the
-- graphical and the classic Start menus open printed "PLAYER", "BADGES" and "TIME" beside the same
-- "Pokédex", and the card front printed "NAME:", "MONEY" and "TIME" beside "Pokédex". The labels are
-- gText_SavingPlayer and the rest (src/strings.c), which src/save_dialog.c and src/start_menu.c print
-- in their ShowSaveInfoWindow and src/trainer_card.c in PrintNameOnCardFront, PrintMoneyOnCard,
-- PrintPokedexOnCard and PrintTimeOnCard.
--
-- Every value must stay in its column with the widest content: a seven-W name, 999:59 played, all
-- eight badges, the largest money and the whole Pokedex caught. Setup writes those to the save and
-- puts the player in Pallet Town; every screen is then opened with real input: the graphical Start
-- menu's Save and Trainer icons, and the classic Start menu's Save row. Start on the box of a sign
-- the player walked into used to open the classic menu; since #1246 it opens the graphical one, which
-- is checked, and the classic menu is opened as the link rooms open it (debug side).
--
-- Each label is checked twice: its string as the game stores it, and the pixels the window holds.
-- The window's own pixel buffer (gWindows[].tileData) is read, so the card art behind the text does
-- not matter. On every row the label and the value must be two separate runs of ink with a clear gap,
-- every value must end on the same column inside the window, and the label must be drawn in mixed
-- case: in an all-capitals word nearly every column reaches the cap line, while in "Player" only P
-- and l do. That share is measured on the text colour alone (not its shadow).
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/SaveCardLabelCase.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "SaveCardLabelCase")

local REGION_KANTO = 1
local PALLET_G, PALLET_M = 37, 0
local SYS = 0x948
local FLAG_SYS_POKEMON_GET, FLAG_SYS_POKEDEX_GET = SYS, SYS + 1
local FLAG_BADGE01_GET_FRLG = 0xA4B
local USM_ICO_TRAINER, USM_ICO_SAVE = 5, 7
local MENU_ACTION_SAVE = 5
local TEXT_SPEED_INSTANT = 3
local NAME = "WWWWWWW"
local WINDOW_SIZE = 12          -- struct Window: an 8-byte WindowTemplate, then the tileData pointer
local WHITE, TRANSPARENT, DARK_GRAY = 1, 0, 2
local LINE = 14                 -- rows of one FONT_NORMAL line
local MIN_GAP = 6               -- blank columns between a label and its value
-- The all-capitals labels score 0.76 to 1.00 here and the mixed-case ones 0.14 to 0.38.
local CAP_SHARE_MAX = 0.65

local LABELS = {
  { "gText_SavingPlayer", "Player" }, { "gText_SavingBadges", "Badges" },
  { "gText_SavingPokedex", "Pokédex" }, { "gText_SavingTime", "Time" },
  { "gText_TrainerCardName", "Name: " }, { "gText_TrainerCardMoney", "Money" },
  { "gText_TrainerCardPokedex", "Pokédex" }, { "gText_TrainerCardTime", "Time" },
}
-- The save window's rows below the location (window y = 1 + 16 * row), and the card's rows: the
-- player's own card is the Emerald one (GetSetCardType sets isHoenn), with labels at x 16 and these
-- tops and values ending at x 128.
local SAVE_ROWS = { { "Player", 1 }, { "Badges", 2 }, { "Pokédex", 3 }, { "Time", 4 } }
local CARD_NAME_TOP, CARD_LABEL_X, CARD_VALUE_END = 33, 16, 128
local CARD_ROWS = { { "Money", 57 }, { "Pokédex", 73 }, { "Time", 89 } }

local CH = { [0x00] = " ", [0x1B] = "é", [0xF0] = ":", [0xAD] = "." }
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
local function decode(addr)
  local t = {}
  for i = 0, 40 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    t[#t + 1] = CH[c] or string.format("<%02X>", c)
  end
  return table.concat(t)
end

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == 2
end
local function backToField()
  for _ = 1, 30 do
    if hasControl() then F.idle(20); return true end
    F.press("B", 2); F.idle(40)
  end
  return hasControl()
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function setFlag(n) local a = F.sb1() + S.SaveBlock1.flags + n // 8; F.w8(a, F.r8(a) | (1 << (n % 8))) end
local function setKanto()
  F.w32(S.gCurrentRegion, REGION_KANTO)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_KANTO)
end
local function setName(s)
  for i = 1, 7 do F.w8(F.sb2() + i - 1, 0xBB + s:byte(i) - 65) end
  F.w8(F.sb2() + 7, 0xFF)
end
local function maxOut()
  setName(NAME)
  F.w16(F.sb2() + 0x0E, 999); F.w8(F.sb2() + 0x10, 59); F.w8(F.sb2() + 0x11, 0)
  for i = 0, 7 do setFlag(FLAG_BADGE01_GET_FRLG + i) end
  for i = 0, (1025 + 7) // 8 - 1 do
    F.w8(F.sb1() + S.SaveBlock1.dexSeen + i, 0xFF)
    F.w8(F.sb1() + S.SaveBlock1.dexCaught + i, 0xFF)
  end
  F.w32(F.sb1() + S.SaveBlock1.money, 999999 ~ F.r32(F.sb2() + S.SaveBlock2.encryptionKey))
end

-- The live window with this template, or nil.
local function findWindow(bg, left, top, width)
  for i = 0, 31 do
    local w = S.gWindows + i * WINDOW_SIZE
    if F.r8(w) == bg and F.r8(w + 1) == left and F.r8(w + 2) == top and F.r8(w + 3) == width
      and F.r32(w + 8) ~= 0 then return w end
  end
  return nil
end
local function awaitWindow(bg, left, top, width, frames)
  for _ = 1, frames do
    local w = findWindow(bg, left, top, width)
    if w then return w end
    F.idle(1)
  end
  return nil
end
-- One 4bpp pixel of a window's buffer: tiles run left to right, then down.
local function pix(w, x, y)
  local data = F.r32(w + 8)
  local b = F.r8(data + ((y // 8) * F.r8(w + 3) + (x // 8)) * 32 + (y % 8) * 4 + (x % 8) // 2)
  if x % 2 == 0 then return b & 0xF end
  return b >> 4
end
-- Inked columns of one line from x0 to x1, as runs split by four or more blank columns.
local function runs(w, y0, x0, x1, fill)
  local out, cur, gap = {}, nil, 0
  for x = x0, x1 do
    local ink = false
    for y = y0, y0 + LINE - 1 do if pix(w, x, y) ~= fill then ink = true; break end end
    if ink then
      if cur and gap < 4 then cur[2] = x else cur = { x, x }; out[#out + 1] = cur end
      gap = 0
    else
      gap = gap + 1
    end
  end
  return out
end
-- The share of a run's text-coloured columns that reach its top two text-coloured rows.
local function capShare(w, y0, run)
  local top
  for y = y0, y0 + LINE - 1 do
    for x = run[1], run[2] do if pix(w, x, y) == DARK_GRAY then top = y; break end end
    if top then break end
  end
  if not top then return 1 end
  local cols, cap = 0, 0
  for x = run[1], run[2] do
    local any, high = false, false
    for y = top, y0 + LINE - 1 do
      if pix(w, x, y) == DARK_GRAY then any = true; if y <= top + 1 then high = true end end
    end
    if any then cols = cols + 1 end
    if high then cap = cap + 1 end
  end
  return cols > 0 and cap / cols or 1
end
local function fmtRuns(rs)
  local t = {}
  for _, r in ipairs(rs) do t[#t + 1] = string.format("%d-%d", r[1], r[2]) end
  return table.concat(t, " ")
end

-- Label and value of each row: two runs with a gap, label at labelX, every value ending on one column
-- no further right than lastX, and the label in mixed case.
local function checkRows(tag, w, rows, rowTop, labelX, x1, fill, lastX)
  local ends = {}
  for _, row in ipairs(rows) do
    local label, y0 = row[1], rowTop(row[2])
    local rs = runs(w, y0, 0, x1, fill)
    local share = #rs > 0 and capShare(w, y0, rs[1]) or 1
    F.L(string.format("  %s %-8s runs %s  cap share %.2f", tag, label, fmtRuns(rs), share))
    local two = #rs >= 2
    F.check(string.format("%s: %s and its value are separate", tag, label),
      two and rs[1][1] >= labelX - 1 and rs[1][1] <= labelX + 1 and rs[2][1] - rs[1][2] > MIN_GAP, fmtRuns(rs))
    F.check(string.format("%s: %s is drawn in mixed case", tag, label), share <= CAP_SHARE_MAX,
      string.format("cap share %.2f", share))
    if two then ends[#ends + 1] = rs[#rs][2] end
  end
  local lo, hi = 999, -1
  for _, e in ipairs(ends) do lo = math.min(lo, e); hi = math.max(hi, e) end
  F.check(tag .. ": every value ends on one column inside the window",
    #ends == #rows and hi - lo <= 2 and hi <= lastX, string.format("value ends %d..%d (limit %d)", lo, hi, lastX))
end

local function checkSaveWindow(tag)
  local w = awaitWindow(0, 1, 1, 14, 300)
  if not F.check(tag .. ": the save window opens", w ~= nil) then return false end
  F.idle(30)
  F.shot(tag)
  checkRows(tag, w, SAVE_ROWS, function(r) return 1 + 16 * r end, 0, 111, WHITE, 111)
  return true
end

-- Start, then the icon. The menu is open once sUsmState points at its state.
local function startIcon(tag, icon)
  for _ = 1, 3 do
    F.press("Start", 2)
    for _ = 1, 90 do
      local p = F.r32(S.sUsmState)
      if p >= 0x02000000 and p < 0x02040000 and F.r8(p + 23) > 0 then
        F.idle(30)
        return F.selectStartIcon(icon)
      end
      F.idle(1)
    end
    backToField()
  end
  F.shot(tag .. "_no_start_menu")
  return false
end

local function graphicalSave()
  local tag = "graphical_save"
  if F.check(tag .. ": the Start menu selects Save", startIcon(tag, USM_ICO_SAVE)) then
    F.press("A", 2)
    checkSaveWindow(tag)
  end
  F.check(tag .. ": B gives the field back", backToField(), where())
end

local function cardFront()
  local tag = "card_front"
  if F.check(tag .. ": the Start menu selects Trainer", startIcon(tag, USM_ICO_TRAINER)) then
    F.press("A", 2)
    for _ = 1, 400 do F.idle(1); if not F.ow() then break end end
    local w = awaitWindow(1, 1, 1, 28, 400)
    if F.check(tag .. ": the card opens", w ~= nil) then
      F.idle(200)
      F.shot(tag)
      -- "Name: " and the name are one string, so the label is the 27 columns "Name:" spans.
      local nameRuns = runs(w, CARD_NAME_TOP, 0, 223, TRANSPARENT)
      local labelEnd = CARD_LABEL_X + 26
      local share = capShare(w, CARD_NAME_TOP, { CARD_LABEL_X, labelEnd })
      F.L(string.format("  %s Name     runs %s  cap share %.2f", tag, fmtRuns(nameRuns), share))
      F.check(tag .. ": Name: starts the name row and is drawn in mixed case",
        #nameRuns >= 1 and math.abs(nameRuns[1][1] - CARD_LABEL_X) <= 1 and share <= CAP_SHARE_MAX,
        string.format("%s, cap share %.2f", fmtRuns(nameRuns), share))
      F.check(tag .. ": the name ends before the trainer picture",
        #nameRuns >= 1 and nameRuns[#nameRuns][2] > labelEnd + 30 and nameRuns[#nameRuns][2] < 144, fmtRuns(nameRuns))
      checkRows(tag, w, CARD_ROWS, function(top) return top end, CARD_LABEL_X, 150, TRANSPARENT, CARD_VALUE_END - 1)
    end
  end
  F.check(tag .. ": B gives the field back", backToField(), where())
end

local function classicSave()
  local tag = "classic_save"
  if not F.check(tag .. ": walked below the town sign", F.route({ { 6, 10 }, { 10, 10 }, { 10, 12 }, { 9, 12 } }, tag .. "_walk"), where()) then
    return
  end
  F.press("Up", 6)
  local sign = false
  for _ = 1, 120 do if F.r8(S.gMsgBoxIsCancelable) ~= 0 then sign = true; break end; F.idle(1) end
  if not F.check(tag .. ": walking into the sign opens its box", sign) then F.shot(tag .. "_no_sign"); return end
  F.idle(30)
  -- Start on the sign's box opens the field's graphical menu (#1246); the classic menu is then
  -- opened as the link rooms open it.
  F.press("Start", 2)
  local graphical = false
  for _ = 1, 240 do if F.r32(S.sUsmMemory) ~= 0 then graphical = true; break end; F.idle(1) end
  F.idle(40)
  F.shot(tag .. "_sign_start")
  F.check(tag .. ": Start on the sign's box opens the graphical Start menu, as in the field", graphical)
  F.check(tag .. ": B gives the field back", backToField(), where())
  F.w8(S.sNumStartMenuActions, 0)
  F.check(tag .. ": the classic Start menu opens as in a link room", F.openClassicStartMenu())
  local n = 0
  for _ = 1, 240 do n = F.r8(S.sNumStartMenuActions); if n > 0 then break end; F.idle(1) end
  F.idle(40)
  local saveAt
  for i = 0, n - 1 do if F.r8(S.sCurrentStartMenuActions + i) == MENU_ACTION_SAVE then saveAt = i end end
  if F.check(tag .. ": the classic Start menu lists Save", saveAt ~= nil, "actions=" .. n) then
    for _ = 1, 12 do
      if F.r8(S.sStartMenuCursorPos) == saveAt then break end
      F.press("Down", 2); F.idle(12)
    end
    F.press("A", 2)
    checkSaveWindow(tag)
  end
  F.check(tag .. ": B gives the field back", backToField(), where())
end

F.run(function()
  for _, l in ipairs(LABELS) do
    local got = decode(S[l[1]])
    F.check(string.format("%s reads \"%s\"", l[1], l[2]), got == l[2], "reads \"" .. got .. "\"")
  end

  if not F.boot(100) then F.finish(); return end
  setFlag(FLAG_SYS_POKEMON_GET); setFlag(FLAG_SYS_POKEDEX_GET)
  local o = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(o, (F.r16(o) & ~7) | TEXT_SPEED_INSTANT)
  setKanto()
  if not F.check("warped to Pallet Town", F.warpTo(0, 3, 7, 0, 0, 0, 0, 0, 0, PALLET_G, PALLET_M, "pallet"), where()) then
    F.finish(); return
  end
  setKanto()
  maxOut()
  F.ensureFree()
  F.L(string.format("  at %s, region %d", where(), F.r32(S.gCurrentRegion)))

  graphicalSave()
  cardFront()
  classicSave()
  F.check("no crash", not F.crashScreen())
  F.L(string.format("  %d frames", emu.framecount()))
  F.finish()
end)

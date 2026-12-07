-- The BW move menu's cursor against two-row move names, played on the real ROM (stress pass 21,
-- lane battlehud2, #1218).
--
-- The cursor's four corner brackets pulse over the selected move box: three frames of 16, out, in
-- one pixel, in two (src/data/bw_battle_ui.h). A name too long for one row beside its hint and PP
-- takes two rows (src/bw_battle_ui.c BattleUI_DisplayNormalMoveBox), which reach into the box's
-- corners. The owner's choice for #1218: two-row names, their hint and their PP sit 4 pixels
-- further in, clear of the corners, and the cursor keeps pulsing on every box.
--
-- Each sample is one frame: the cursor's opaque pixels decoded from hardware OAM and OBJ VRAM, and
-- each box's text pixels, the window buffer's differences from the box art in ROM. A sample fails
-- when a cursor pixel lies on a text pixel of any box, or a text pixel lies on or beyond the left or
-- right edge of its box's white frame. A box is sampled for 60 frames, more than one 48-frame pulse,
-- and must show all three cursor frames. The log also counts text pixels on a frame line: the lower
-- boxes' second row ends on their bottom edge, a separate question for the owner (pass 21).
--
-- Two cases (default MoveCursorClearsText, the single battle; MoveCursorClearsTextDouble.lua runs the other):
--   MoveCursorClearsText        A level 50 Weezing knows Thousand Arrows, Revelation Dance,
--                               Parabolic Charge and Stomping Tantrum, four names that take two
--                               rows, against a wild Skarmory that knows only Disable. Every box,
--                               chosen with the D-pad; again after a real Disable lands on Stomping
--                               Tantrum and Parabolic Charge is at 0 PP; after A on each of those
--                               two and their refusal text; and with the move-info view open (L).
--   MoveCursorClearsTextDouble  A wild double battle, Lunatone and Sableye. Every box, then the
--                               target choice for Stomping Tantrum on each target: the hint is
--                               drawn for the target under the target cursor.
--
-- Setup writes the party, the badges, the foe's moveset and the 0 PP, and starts the wild battles
-- by script. Everything after that is real input: A through the intro, FIGHT, the D-pad, A on a
-- move, L for move info, B and A through text, and RUN.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
-- MoveCursorClearsTextDouble.lua sets PW_MCT_CASE, so either case also runs under another case name.
local CASE = PW_MCT_CASE or os.getenv("PW_CASE_NAME") or "MoveCursorClearsText"
local F = require("lib").new(S, CASE)
local BP = S.BattlePokemon

local SPECIES = { WEEZING = 110, SNORLAX = 143, SKARMORY = 227, LUNATONE = 337, SABLEYE = 302 }
local MOVE_DISABLE = 50
-- Thousand Arrows, Revelation Dance, Parabolic Charge, Stomping Tantrum: with full PP and a hint
-- each needs two rows (the fitting walk on #1218). Stomping Tantrum cannot touch either foe's
-- Flying type or Levitate, so using it ends nothing.
local LONG_MOVES = { 614, 649, 570, 661 }
local SLOT_PARABOLIC, SLOT_STOMPING = 2, 3
local HARMLESS = { 150, 45, 39, 43 } -- Splash, Growl, Tail Whip, Leer
local B_WIN_MOVE_NAME_1 = 3 -- include/constants/battle.h; the four boxes are windows 3 to 6
local BOX_W, BOX_H = 112, 24 -- one box: 14 x 3 tiles of graphics/battle_interface/bw/movebox.png
local ART_TILES_WIDE = 28 -- movebox.png is 224 x 48, the four boxes two by two
local OAM, OBJ_TILES = 0x07000000, 0x06010000
local SAMPLE_FRAMES = 60
local SPRITE_CALLBACK, SPRITE_SHEET_TILE = 0x1C, 0x40 -- include/sprite.h struct Sprite

local function decode(addr, max)
  local t = {}
  for i = 0, (max or 300) - 1 do
    local b = F.r8(addr + i)
    if b == 0xFF then break end
    if b >= 0xA1 and b <= 0xAA then t[#t + 1] = string.char(48 + b - 0xA1)
    elseif b >= 0xBB and b <= 0xD4 then t[#t + 1] = string.char(65 + b - 0xBB)
    elseif b >= 0xD5 and b <= 0xEE then t[#t + 1] = string.char(97 + b - 0xD5)
    elseif b == 0xAB then t[#t + 1] = "!" elseif b == 0xAD then t[#t + 1] = "."
    elseif b == 0xB4 then t[#t + 1] = "'"
    elseif b == 0x00 or b == 0xFE or b == 0xFA or b == 0xFB then t[#t + 1] = " "
    else t[#t + 1] = "~" end
  end
  return table.concat(t)
end
local function battleText() return decode(S.gDisplayedStringBattle, 400) end
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function fading() return (F.r32(S.gPaletteFade + S.PaletteFade.activeWord) & 0x80000000) ~= 0 end
local function mon(b) return S.gBattleMons + b * BP.size end
local function controller(b) return F.r32(S.gBattlerControllerFuncs + 4 * b) & ~1 end
local function actionReady()
  for b = 0, 3 do
    for _, p in ipairs(S.ActionInputFunctions) do if controller(b) == p then return b end end
  end
  return nil
end
local function inMoveMenu() return controller(0) == (S.HandleInputChooseMove & ~1) end
local function choosingTarget() return controller(0) == (S.HandleInputChooseTarget & ~1) end
local function waitFor(pred, max)
  for _ = 1, max or 600 do if pred() then return true end F.idle(1) end
  return pred()
end

local function runFieldScript(bytes)
  local addr = S.gStringVar4 + 960
  for i, b in ipairs(bytes) do F.w8(addr + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, addr)
  F.w8(S.sGlobalScriptContextStatus, 0)
end
local function le16(v) return v & 255, (v >> 8) & 255 end
-- createmon through ScrCmd_createmon: side 0, slot 6 (next free), level, abilityNum, four moves.
local function createMon(species, level, moves)
  local fn = S.ScrCmd_createmon | 1
  local b = { 0x23, fn & 255, (fn >> 8) & 255, (fn >> 16) & 255, fn >> 24, 0, 6 }
  local s1, s2 = le16(species); b[#b + 1] = s1; b[#b + 1] = s2
  b[#b + 1] = level; b[#b + 1] = 0
  local flags = 0x001E0000 | 8 -- four moves and the ability slot
  for i = 0, 3 do b[#b + 1] = (flags >> (8 * i)) & 255 end
  b[#b + 1] = 0; b[#b + 1] = 0
  for i = 1, 4 do local m1, m2 = le16(moves[i]); b[#b + 1] = m1; b[#b + 1] = m2 end
  b[#b + 1] = 0x02
  runFieldScript(b); F.idle(45)
end
-- setwildbattle species, level, item[, species2, level2, item2]; dowildbattle.
local function startWild(a, la, b, lb)
  local a1, a2 = le16(a)
  local bytes = { 0xB6, a1, a2, la, 0, 0 }
  local b1, b2 = le16(b or 0)
  for _, v in ipairs({ b1, b2, lb or 0, 0, 0, 0xB7, 0x02 }) do bytes[#bytes + 1] = v end
  runFieldScript(bytes)
end
local function clearParty()
  for off = 0, 6 * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
end
local function flag(n)
  local a = F.sb1() + S.SaveBlock1.flags + n // 8
  F.w8(a, F.r8(a) | (1 << (n % 8)))
end
local function setInstantText()
  local o = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(o, (F.r16(o) & ~0x207) | (1 << 9) | 3)
end

-- The box art per slot, and for each row the frame's left and right edges: the first and last
-- frame-white pixel on the row. The bottom boxes' art sits one pixel higher than the top boxes'.
local art, edges, frameIdx = {}, {}, {}
local function loadArt()
  for slot = 0, 3 do
    local a = {}
    local ox, oy = (slot & 1) * BOX_W, (slot >> 1) * BOX_H
    for y = 0, BOX_H - 1 do
      for x = 0, BOX_W - 1 do
        local sx, sy = ox + x, oy + y
        local byte = F.r8(S.sBWBattleUI_MoveBoxGraphics + ((sy // 8) * ART_TILES_WIDE + sx // 8) * 32
                          + (sy % 8) * 4 + (sx % 8) // 2)
        a[y * BOX_W + x] = (sx % 2 == 0) and (byte & 0xF) or (byte >> 4)
      end
    end
    -- Down the middle column, the first colour after the dark outside is the frame's white.
    local mid, frame = BOX_W // 2, nil
    for y = 1, BOX_H - 1 do
      if a[y * BOX_W + mid] ~= a[mid] then frame = a[y * BOX_W + mid]; break end
    end
    local e = {}
    for y = 0, BOX_H - 1 do
      for x = 0, BOX_W - 1 do
        if a[y * BOX_W + x] == frame then
          e[y] = e[y] or { x, x }
          e[y][2] = x
        end
      end
    end
    art[slot], edges[slot], frameIdx[slot] = a, e, frame
  end
end

-- One box as drawn: screen origin, and its text pixels (keyed y * BOX_W + x, box-local).
local function readBox(slot)
  local w = S.gWindows + (B_WIN_MOVE_NAME_1 + slot) * S.Window.stride
  local tiles, width = F.r32(w + S.Window.tileData), F.r8(w + S.Window.width)
  local ox = (F.r8(w + S.Window.tilemapLeft) * 8 - F.r16(S.gBattle_BG0_X)) % 512
  local oy = (F.r8(w + S.Window.tilemapTop) * 8 - F.r16(S.gBattle_BG0_Y)) % 512
  local text, n, rows = {}, 0, { lo = 99, hi = -1, left = 999, right = -1 }
  local a = art[slot]
  for y = 0, BOX_H - 1 do
    for tx = 0, BOX_W // 8 - 1 do
      local word = F.r32(tiles + ((y // 8) * width + tx) * 32 + (y % 8) * 4)
      for px = 0, 7 do
        local x = tx * 8 + px
        if (word >> (4 * px)) & 0xF ~= a[y * BOX_W + x] then
          text[y * BOX_W + x] = true; n = n + 1
          if y < rows.lo then rows.lo = y end
          if y > rows.hi then rows.hi = y end
          if x < rows.left then rows.left = x end
          if x > rows.right then rows.right = x end
        end
      end
    end
  end
  return { ox = ox, oy = oy, text = text, n = n, bounds = rows }
end

-- PW_DUMP=1: each box's window buffer, art and inside as text, once.
local function dumpBoxes()
  for slot = 0, 3 do
    local w = S.gWindows + (B_WIN_MOVE_NAME_1 + slot) * S.Window.stride
    local tiles, width = F.r32(w + S.Window.tileData), F.r8(w + S.Window.width)
    F.L(string.format("  dump box %d: window left %d top %d width %d", slot, F.r8(w + S.Window.tilemapLeft),
      F.r8(w + S.Window.tilemapTop), width))
    for y = 0, BOX_H - 1 do
      local buf, a, d = {}, {}, {}
      for x = 0, BOX_W - 1 do
        local word = F.r32(tiles + ((y // 8) * width + x // 8) * 32 + (y % 8) * 4)
        local v = (word >> (4 * (x % 8))) & 0xF
        local av = art[slot][y * BOX_W + x]
        buf[#buf + 1] = string.format("%x", v); a[#a + 1] = string.format("%x", av)
        local e = edges[slot][y]
        d[#d + 1] = v ~= av and "#" or ((e and x > e[1] and x < e[2]) and "." or " ")
      end
      F.L(string.format("  %2d %s  %s  %s", y, table.concat(buf), table.concat(a), table.concat(d)))
    end
  end
end

-- The move cursor's opaque pixels on screen this frame, from hardware OAM, and its frame (0 out,
-- 1, 2 in) from the tile its entries show.
local function cursorSprite()
  for i = 0, S.Sprite.count - 1 do
    local s = S.gSprites + i * S.Sprite.stride
    if (F.r16(s + S.Sprite.inUse) & 1) == 1
       and (F.r32(s + SPRITE_CALLBACK) & ~1) == (S.SpriteCB_BattleUICursor & ~1) then return s end
  end
end
local function cursorPixels()
  local s = cursorSprite()
  if not s then return {}, 0, nil end
  local pal, sheet = F.r16(s + 4) >> 12, F.r16(s + SPRITE_SHEET_TILE)
  local px, entries, phase = {}, 0, nil
  for i = 0, 127 do
    local a0, a1, a2 = F.r16(OAM + i * 8), F.r16(OAM + i * 8 + 2), F.r16(OAM + i * 8 + 4)
    local tile = a2 & 0x3FF
    if (a0 & 0x300) ~= 0x200 and (a0 >> 14) == 0 and (a1 >> 14) == 1 and (a2 >> 12) == pal
       and tile >= sheet and tile < sheet + 48 then
      entries = entries + 1
      phase = (tile - sheet) // 16
      local x, y = a1 & 0x1FF, a0 & 0xFF
      if x >= 256 then x = x - 512 end
      if y >= 160 then y = y - 256 end
      local hf, vf = (a1 >> 12) & 1, (a1 >> 13) & 1
      for k = 0, 255 do
        local cx, cy = k % 16, k // 16
        local tx, ty = hf == 1 and 15 - cx or cx, vf == 1 and 15 - cy or cy
        local t = tile + (ty // 8) * 2 + tx // 8
        local byte = F.r8(OBJ_TILES + t * 32 + (ty % 8) * 4 + (tx % 8) // 2)
        if ((tx % 2 == 0) and (byte & 0xF) or (byte >> 4)) ~= 0 then px[#px + 1] = { x + cx, y + cy } end
      end
    end
  end
  return px, entries, phase
end

local totals = { samples = 0, covered = 0, outside = 0 }
local function note(list, s) if #list < 6 then list[#list + 1] = s end end

-- Sample `frames` frames. `slot` is the box the cursor must be on (nil while choosing a target).
local function sample(tag, slot, frames)
  local phases, covered, outside, noCursor, onFrame = {}, {}, {}, 0, {}
  local shotPhase, boxes = {}, {}
  local twoRows = {}
  for f = 1, frames do
    if F.reportCrash(tag) then break end
    for b = 0, 3 do boxes[b] = readBox(b) end
    local px, entries, phase = cursorPixels()
    if entries ~= 4 then noCursor = noCursor + 1 end
    if phase then phases[phase] = (phases[phase] or 0) + 1 end
    for _, p in ipairs(px) do
      for b = 0, 3 do
        local bx, by = p[1] - boxes[b].ox, p[2] - boxes[b].oy
        if bx >= 0 and bx < BOX_W and by >= 0 and by < BOX_H and boxes[b].text[by * BOX_W + bx] then
          note(covered, string.format("frame %d box %d (%d,%d)", phase or -1, b, bx, by))
          covered.n = (covered.n or 0) + 1
        end
      end
    end
    for b = 0, 3 do
      for k in pairs(boxes[b].text) do
        local x, y, e = k % BOX_W, k // BOX_W, edges[b][k // BOX_W]
        if not e or x <= e[1] or x >= e[2] then
          note(outside, string.format("box %d (%d,%d)", b, x, y))
          outside.n = (outside.n or 0) + 1
        end
        if art[b][k] == frameIdx[b] then onFrame[b] = (onFrame[b] or 0) + 1 end
      end
      twoRows[b] = boxes[b].bounds.hi >= 16
    end
    -- One picture per cursor frame, from the middle of the frame's 16.
    if phase and (phases[phase] == 8) and not shotPhase[phase] then
      shotPhase[phase] = true
      F.shot(string.format("%s_frame%d", tag, phase))
    end
    totals.samples = totals.samples + 1
    F.idle(1)
  end
  local seen = {}
  for p = 0, 2 do if phases[p] then seen[#seen + 1] = tostring(p) end end
  local lines = {}
  for b = 0, 3 do
    local r = boxes[b] and boxes[b].bounds
    if r then
      lines[#lines + 1] = string.format("box %d %s, %d text pixels x %d..%d y %d..%d, %d on the frame line",
        b, twoRows[b] and "two rows" or "one row", boxes[b].n, r.left, r.right, r.lo, r.hi, (onFrame[b] or 0) // frames)
    end
  end
  F.L(string.format("  %s: cursor frames seen %s; %s", tag, table.concat(seen, ","), table.concat(lines, "; ")))
  if slot then
    F.check(tag .. ": the cursor is on box " .. slot, F.r8(S.gMoveSelectionCursor) == slot,
      "cursor=" .. F.r8(S.gMoveSelectionCursor))
    F.check(tag .. ": the cursor pulses through all three frames", #seen == 3 and noCursor == 0,
      "frames " .. table.concat(seen, ",") .. ", frames without four corners " .. noCursor)
  end
  F.check(tag .. ": no cursor pixel on a name, hint or PP pixel", (covered.n or 0) == 0,
    string.format("%d covered: %s", covered.n or 0, table.concat(covered, "; ")))
  F.check(tag .. ": every name, hint and PP pixel between its box's left and right edges", (outside.n or 0) == 0,
    string.format("%d outside: %s", outside.n or 0, table.concat(outside, "; ")))
  totals.covered = totals.covered + (covered.n or 0)
  totals.outside = totals.outside + (outside.n or 0)
  return twoRows
end

local function cursorOn(slot)
  waitFor(function() return F.r8(S.gMoveSelectionCursor) == slot end, 60)
  F.idle(6)
end
-- Up and Left reach box 0 from any box (the menu does not wrap), then Right and Down.
local function goTo(slot)
  F.press("Up", 2); F.idle(6); F.press("Left", 2); F.idle(6)
  if slot & 1 == 1 then F.press("Right", 2); F.idle(6) end
  if slot & 2 == 2 then F.press("Down", 2); F.idle(6) end
  cursorOn(slot)
end
-- Every box in turn, each reached with one D-pad press: 0, Right 1, Down 3, Left 2.
local function everyBox(tag)
  goTo(0)
  local rows = {}
  rows[0] = sample(tag .. "_box0", 0, SAMPLE_FRAMES)
  for _, step in ipairs({ { "Right", 1 }, { "Down", 3 }, { "Left", 2 } }) do
    F.press(step[1], 2)
    cursorOn(step[2])
    rows[step[2]] = sample(tag .. "_box" .. step[2], step[2], SAMPLE_FRAMES)
  end
  return rows
end
local function openFight(tag)
  local ok = waitFor(function() return actionReady() ~= nil and not fading() end, 3000)
  F.idle(20)
  F.press("Up", 2); F.idle(8); F.press("Left", 2); F.idle(8)
  F.press("A", 2)
  ok = ok and waitFor(inMoveMenu, 200)
  F.idle(20)
  F.check(tag .. ": FIGHT opened the move menu", ok)
  return ok
end
-- B through battle text until the action menu is back; collects the text.
local function toActionMenu(tag, texts, max)
  local last = ""
  for i = 1, max or 3000 do
    if F.reportCrash(tag) then return false end
    local t = battleText()
    if t ~= last then last = t; texts[#texts + 1] = t end
    if actionReady() and not fading() then return true end
    if not inBattle() then return false end
    if i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return false
end
-- A on box `slot`: the refusal text, then A back to the menu. The text buffer is emptied first so
-- an older message cannot answer for this one.
local function refuse(tag, slot, want)
  goTo(slot)
  F.w8(S.gDisplayedStringBattle, 0xFF)
  F.press("A", 2)
  local said
  for _ = 1, 240 do
    local t = battleText()
    if t:find(want, 1, true) then said = t; break end
    F.idle(1)
  end
  F.idle(20); F.shot(tag .. "_text")
  F.check(tag .. ": A on the box says it cannot be used", said ~= nil, battleText())
  for _ = 1, 5 do
    if inMoveMenu() then break end
    F.press("A", 2)
    waitFor(inMoveMenu, 60)
  end
  F.idle(20)
  F.check(tag .. ": the move menu is back", inMoveMenu())
  return sample(tag .. "_box" .. slot, slot, SAMPLE_FRAMES)
end
local function runAway(tag)
  for i = 1, 4000 do
    if F.reportCrash(tag) then break end
    if F.ow() and not inBattle() and not fading() then break end
    if inMoveMenu() or choosingTarget() then F.press("B", 2); F.idle(20)
    elseif actionReady() and not fading() then
      F.press("Down", 2); F.idle(8); F.press("Right", 2); F.idle(8); F.press("A", 2); F.idle(30)
    elseif i % 30 == 0 then F.press("B", 2)
    else F.idle(1) end
  end
  F.idle(60)
  F.check(tag .. ": the battle ended and the field is back", F.ow() and not inBattle())
end
local function intro(tag)
  waitFor(inBattle, 600)
  for i = 1, 3000 do
    if F.reportCrash(tag) then break end
    if actionReady() and not fading() then break end
    if i % 30 == 0 then F.press("A", 2) else F.idle(1) end
  end
  F.idle(30)
  F.check(tag .. ": the battle reached the action menu", actionReady() ~= nil)
end

local function single()
  createMon(SPECIES.WEEZING, 50, LONG_MOVES)
  F.check("party built", F.r8(S.gPartiesCount) == 1, "count=" .. F.r8(S.gPartiesCount))
  startWild(SPECIES.SKARMORY, 30)
  intro("single")
  -- The foe knows only Disable, so its turn disables the move Weezing used last.
  F.w16(mon(1) + BP.moves, MOVE_DISABLE)
  for k = 1, 3 do F.w16(mon(1) + BP.moves + 2 * k, 0) end
  F.w8(mon(1) + BP.pp, 20)

  if not openFight("single") then return end
  if os.getenv("PW_DUMP") then dumpBoxes() end
  local rows = everyBox("single")
  local all = true
  for b = 0, 3 do all = all and rows[b][b] end
  F.check("single: all four boxes use two rows", all)

  -- Stomping Tantrum each turn until Disable lands on it.
  local disabled = false
  for turn = 1, 3 do
    if turn > 1 and not openFight("single_turn" .. turn) then return end
    goTo(SLOT_STOMPING)
    F.press("A", 2); F.idle(30)
    local texts = {}
    toActionMenu("single_turn" .. turn, texts)
    for _, t in ipairs(texts) do if t:find("disabled", 1, true) then disabled = true end end
    F.L("  turn " .. turn .. ": " .. table.concat(texts, " | "))
    if disabled then break end
  end
  F.check("single: the foe's Disable landed on Stomping Tantrum", disabled)
  F.w8(mon(0) + BP.pp + SLOT_PARABOLIC, 0)

  if not openFight("single_after") then return end
  everyBox("disabled_0pp")
  refuse("no_pp", SLOT_PARABOLIC, "no PP left")
  refuse("disabled", SLOT_STOMPING, "is disabled")
  -- The move-info view (L) over the menu.
  F.press("L", 2); F.idle(40)
  sample("move_info_box" .. SLOT_STOMPING, SLOT_STOMPING, SAMPLE_FRAMES)
  F.press("L", 2); F.idle(40)
  sample("move_info_closed_box" .. SLOT_STOMPING, SLOT_STOMPING, SAMPLE_FRAMES)
  runAway("single")
end

local function double()
  createMon(SPECIES.WEEZING, 50, LONG_MOVES)
  createMon(SPECIES.SNORLAX, 50, HARMLESS)
  F.check("party built", F.r8(S.gPartiesCount) == 2, "count=" .. F.r8(S.gPartiesCount))
  startWild(SPECIES.LUNATONE, 30, SPECIES.SABLEYE, 30)
  intro("double")
  F.check("double: four battlers", F.r8(S.gBattlersCount) == 4, "battlers=" .. F.r8(S.gBattlersCount))
  if not openFight("double") then return end
  everyBox("double")
  goTo(SLOT_STOMPING)
  F.press("A", 2)
  local ok = waitFor(choosingTarget, 120)
  F.idle(20)
  F.check("double: A on Stomping Tantrum opens the target choice", ok)
  local targets = {}
  for _, key in ipairs({ "none", "Left", "Right", "Left" }) do
    if key ~= "none" then F.press(key, 2); F.idle(20) end
    local target = F.r8(S.gMultiUsePlayerCursor)
    targets[#targets + 1] = tostring(target)
    sample("target" .. target .. "_" .. key, nil, SAMPLE_FRAMES)
  end
  F.L("  targets chosen: " .. table.concat(targets, ","))
  local distinct = {}
  for _, t in ipairs(targets) do distinct[t] = true end
  local n = 0
  for _ in pairs(distinct) do n = n + 1 end
  F.check("double: the target cursor reached both foes", n >= 2, table.concat(targets, ","))
  F.press("B", 2); F.idle(20)
  runAway("double")
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  setInstantText()
  -- Every region's badges, so a level 50 Pokemon obeys wherever the save says it is.
  for id = 0x94F, 0x956 do flag(id) end
  for id = 0xA4B, 0xA52 do flag(id) end
  F.w8(S.gSaveblock3 + S.SaveBlock3.johtoFlags + 127, 0xFF)
  loadArt()
  clearParty()
  if CASE == "MoveCursorClearsTextDouble" then double() else single() end
  F.L(string.format("  %d frames sampled, %d covered pixels, %d pixels outside a frame",
    totals.samples, totals.covered, totals.outside))
  F.finish()
end)

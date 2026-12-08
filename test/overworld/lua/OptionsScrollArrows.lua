-- The Options list scrolls 16 rows through a 7-row window, and its scroll arrows must be seen.
--
-- CreateOptionMenuScrollArrows (src/option_menu.c) adds the shared list scroll-arrow pair, a down
-- arrow below the window while rows remain under it and an up arrow above it once the list has
-- scrolled. The screen draws them as sprites, but its window masks (REG_WININ and REG_WINOUT in
-- CB2_InitOptionMenu) enable only BG0, BG1 and BG3, so no sprite reaches the screen anywhere and
-- the first page looks like the whole menu: nothing says that nine more rows wait below Run
-- Shortcut. Every other scrolling list in the game shows these arrows.
--
-- The suite opens Options from the Start menu with real input and watches two small boxes on the
-- plain window fill, one where the down arrow sits and one where the up arrow sits, for a full
-- bob cycle each. On the first page the down box must show the arrow and the up box must not; on
-- the last page, reached with real Down presses, the up box must show it and the down box must
-- not. The sprites' own OAM entries are logged, so a failure can be told apart from an arrow that
-- was never made.
--
-- The arrows must also stay off the text. The down arrow bobs just under the bottom row's
-- right-hand word, so the suite walks back up through every page with real Up presses. On each
-- page it decodes the list window from the BG0 tilemap and checks the decode against the screen,
-- then on every frame of a bob cycle decodes each arrow from OAM and OBJ VRAM and counts arrow
-- pixels that land on a text pixel (an opaque BG0 pixel not in the window fill's colour). Every
-- page must count none, for both arrows, in every frame.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/OptionsScrollArrows.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "OptionsScrollArrows")

local USM_ICO_OPTIONS = 9
local ROWS, VISIBLE = 16, 7
local ROW_NAMES = { "Text Speed", "Battle Style", "Button Mode", "Frame", "Auto Run", "Autosave",
  "Run Shortcut", "Ride Music", "Nicknames", "Exp Rate", "Catch Rate", "Encounter Rate",
  "Money Loss", "Shared Exp", "Foe HP %", "Cancel" }
local BOB_FRAMES = 40   -- the arrows bob on a 32-frame sine cycle
-- Screen boxes on the plain window fill, inside the list window (x 16..223, y 24..135).
-- The down arrow is centred on (216,138) and the up arrow on (216,24); each box keeps clear of
-- the row text (the rightmost choice ends by x 214) and of the frame and background around it.
local DOWN_BOX = { 206, 120, 223, 135 }
local UP_BOX = { 215, 24, 223, 35 }
local FILL_AT = { 220, 60 }   -- right of the Button Mode row's last choice

local function inOptions() return F.taskLive(S.Task_OptionMenuProcessInput) end
local function marked(img, box, fill)
  local n = 0
  for y = box[2], box[4] do
    for x = box[1], box[3] do
      if img:getPixel(x, y) ~= fill then n = n + 1 end
    end
  end
  return n
end
-- The arrows bob, so look over a whole cycle and keep the most marked pixels seen in each box.
local function watch(frames)
  local down, up = 0, 0
  for _ = 1, frames do
    local img = client.screenshotImage()
    local fill = img:getPixel(FILL_AT[1], FILL_AT[2])
    down = math.max(down, marked(img, DOWN_BOX, fill))
    up = math.max(up, marked(img, UP_BOX, fill))
    emu.frameadvance()
  end
  return down, up
end
-- Visible OAM entries near the arrows' column (x 200..231), for the log.
local function arrowOam()
  local out = {}
  for i = 0, 127 do
    local a0, a1 = F.r16(0x07000000 + i * 8), F.r16(0x07000000 + i * 8 + 2)
    local hidden = (a0 & 0x0300) == 0x0200
    local x, y = a1 & 0x1FF, a0 & 0xFF
    if not hidden and x >= 200 and x < 232 then out[#out + 1] = string.format("(%d,%d)", x, y) end
  end
  return table.concat(out, " ")
end

-- BG0 text pixels for the arrows' column (x 184..239), decoded from its tilemap, tiles and
-- palette. A text pixel is opaque (index not 0) and differs in colour from the list window's fill
-- (index 1): the glyph's shadow is the fill's own white, so it is not drawn as text.
local function decodeBg0()
  local cnt = F.r16(0x04000008)
  local charBase = 0x06000000 + ((cnt >> 2) & 3) * 0x4000
  local screenBase = 0x06000000 + ((cnt >> 8) & 0x1F) * 0x800
  local bg = {}
  for y = 0, 159 do
    bg[y] = {}
    for x = 184, 239 do
      local e = F.r16(screenBase + ((y // 8) * 32 + (x // 8)) * 2)
      local px, py = x % 8, y % 8
      if (e & 0x400) ~= 0 then px = 7 - px end
      if (e & 0x800) ~= 0 then py = 7 - py end
      local b = F.r8(charBase + (e & 0x3FF) * 32 + py * 4 + (px // 2))
      local c = (px % 2 == 0) and (b & 0xF) or (b >> 4)
      local pal = 0x05000000 + (e >> 12) * 32
      bg[y][x] = c ~= 0 and F.r16(pal + c * 2) ~= F.r16(pal + 2)
    end
  end
  return bg
end
local function isText(bg, x, y) return bg[y] ~= nil and bg[y][x] == true end
-- Visible 16x16 sprites in the arrows' column, each as its list of opaque screen pixels.
local function arrowSprites()
  local out = {}
  for i = 0, 127 do
    local base = 0x07000000 + i * 8
    local a0, a1, a2 = F.r16(base), F.r16(base + 2), F.r16(base + 4)
    local x, y = a1 & 0x1FF, a0 & 0xFF
    if x >= 256 then x = x - 512 end
    if y >= 160 then y = y - 256 end
    local square16 = (a0 >> 14) == 0 and (a1 >> 14) == 1
    if (a0 & 0x0300) ~= 0x0200 and square16 and x >= 192 and x < 232 then
      local hf, vf, tile = (a1 & 0x1000) ~= 0, (a1 & 0x2000) ~= 0, a2 & 0x3FF
      local pix = {}
      for py = 0, 15 do
        for px = 0, 15 do
          local sx, sy = hf and (15 - px) or px, vf and (15 - py) or py
          local t = tile + (sy // 8) * 2 + (sx // 8)   -- 1D OBJ mapping
          local b = F.r8(0x06010000 + t * 32 + (sy % 8) * 4 + ((sx % 8) // 2))
          if (((sx % 2) == 0) and (b & 0xF) or (b >> 4)) ~= 0 then pix[#pix + 1] = { x + px, y + py } end
        end
      end
      out[#out + 1] = { up = y < 80, y = y, pixels = pix }
    end
  end
  return out
end
-- The decode must agree with the screen inside the list window wherever no arrow is drawn:
-- a text pixel differs from the window fill and a fill pixel matches it.
local function decodeMismatches(bg)
  local img = client.screenshotImage()
  local fill = img:getPixel(FILL_AT[1], FILL_AT[2])
  local covered = {}
  for _, spr in ipairs(arrowSprites()) do
    for _, p in ipairs(spr.pixels) do covered[p[2] * 256 + p[1]] = true end
  end
  local bad, text = 0, 0
  for y = 24, 135 do
    for x = 184, 223 do
      if not covered[y * 256 + x] then
        local t = isText(bg, x, y)
        if t then text = text + 1 end
        if t == (img:getPixel(x, y) == fill) then bad = bad + 1 end
      end
    end
  end
  return bad, text
end
-- Watch one page for a bob cycle; return the most arrow pixels seen on text, per arrow.
local function watchPage(bg)
  local up, down, seenUp, seenDown, where = 0, 0, false, false, ""
  for _ = 1, BOB_FRAMES do
    for _, spr in ipairs(arrowSprites()) do
      local n = 0
      for _, p in ipairs(spr.pixels) do
        if isText(bg, p[1], p[2]) then
          n = n + 1
          if #where < 60 then where = where .. string.format(" (%d,%d)", p[1], p[2]) end
        end
      end
      if spr.up then up = math.max(up, n); seenUp = true else down = math.max(down, n); seenDown = true end
    end
    emu.frameadvance()
  end
  return up, down, seenUp, seenDown, where
end

F.run(function()
  if not F.boot(100) then F.finish(); return end
  F.ensureFree()

  F.press("Start", 2); F.idle(60)
  if not F.check("the Start menu selects Options", F.selectStartIcon(USM_ICO_OPTIONS)) then F.finish(); return end
  F.press("A", 2)
  for _ = 1, 300 do F.idle(1); if inOptions() then break end end
  if not F.check("Options opens", inOptions()) then F.finish(); return end
  F.idle(30)

  local down, up = watch(64)
  F.shot("first_page")
  F.L(string.format("  first page: down box %d marked pixels, up box %d; arrow sprites in OAM: %s",
    down, up, arrowOam()))
  F.L(string.format("  WININ=0x%04X WINOUT=0x%04X", F.r16(0x04000048), F.r16(0x0400004A)))
  F.check("first page: the down arrow shows that more rows are below", down >= 4, "marked=" .. down)
  F.check("first page: no up arrow above the first row", up == 0, "marked=" .. up)

  for _ = 1, ROWS - 1 do F.press("Down", 2); F.idle(6) end   -- onto Cancel, the last row
  F.idle(20)
  down, up = watch(64)
  F.shot("last_page")
  F.L(string.format("  last page: down box %d marked pixels, up box %d; arrow sprites in OAM: %s",
    down, up, arrowOam()))
  F.check("last page: the up arrow shows that rows are above", up >= 4, "marked=" .. up)
  F.check("last page: no down arrow below Cancel", down == 0, "marked=" .. down)

  -- Every page, last to first, with real Up presses from Cancel: the page scrolls whenever the
  -- cursor passes its top row.
  local covered, shot = {}, false
  for sel = ROWS - 1, 0, -1 do
    if sel < ROWS - 1 then F.press("Up", 2); F.idle(6) end
    local top = sel <= ROWS - VISIBLE and sel or nil
    if top then
      F.idle(12)
      local bg = decodeBg0()
      local bad, text = decodeMismatches(bg)
      local cUp, cDown, seenUp, seenDown, where = watchPage(bg)
      F.L(string.format("  page %d (%s .. %s): decode mismatches %d of %d text pixels; arrows %s%s; on text: up %d, down %d%s",
        top, ROW_NAMES[top + 1], ROW_NAMES[top + VISIBLE], bad, text,
        seenUp and "up" or "", seenDown and " down" or "", cUp, cDown, where))
      F.check(string.format("page %d: the BG0 decode matches the screen", top), bad == 0 and text > 0,
        string.format("mismatches=%d text=%d", bad, text))
      F.check(string.format("page %d: the arrows shown are the ones the page needs", top),
        seenUp == (top > 0) and seenDown == (top < ROWS - VISIBLE))
      if cUp + cDown > 0 then
        covered[#covered + 1] = string.format("%d(%s)", top, ROW_NAMES[top + VISIBLE])
        if not shot then F.shot("arrow_on_text_page" .. top); shot = true end
      end
    end
  end
  F.check("no scroll arrow covers a pixel of a label or value on any page, in any frame of its bob",
    #covered == 0, "pages " .. table.concat(covered, " "))

  F.press("B", 2)
  for _ = 1, 300 do F.idle(1); if not inOptions() then break end end
  F.idle(60)
  for _ = 1, 10 do
    if F.ow() and F.r32(S.sUsmMemory) == 0 then break end
    F.press("B", 2); F.idle(60)
  end
  F.idle(30)
  F.check("the field is walkable after Options", F.ensureFree())
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)

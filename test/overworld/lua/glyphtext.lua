-- Renders text the way src/text.c prints it into a window, from the ROM's own font data, so a suite
-- can compare a window on the screen with the exact string it should show.
--
-- A font glyph is 0x20 u16 rows of eight 2-bit pixels (top-left, top-right, bottom-left and
-- bottom-right tiles; the first pixel in the top bits): 0 background, 1 foreground, 2 shadow.
-- Glyph ids are the game's character codes; a glyph advances by its width (letterSpacing is 0 in
-- both fonts). A keypad icon ({A_BUTTON}, {B_BUTTON}, {DPAD_UPDOWN}) is blitted from
-- sKeypadIconTiles, a 128 px wide 4bpp sheet, with colour 0 left out; colour 2 is drawn in the
-- window's ink and colour 4 (the D-pad icons' arrow marks) in the window palette's colour 4.
--
--   local G = require("glyphtext").new(F, S)
--   local ok, why = G.matches(img, ox, oy, w, h, { { font = "normal", x = 12, y = 1, text = "KANTO" } })
-- An item may give `codes` (character codes, as read from RAM) instead of `text`.
-- ox, oy: the window's top-left screen pixel. Every pixel of the w x h box must be the colour its
-- expected code gives: one colour for the background, one for the ink and one for the shadow.
-- skip(x, y), if given, leaves out the screen pixels it is true for (a sprite drawn over the window).
local M = {}

local CHARMAP = { [" "] = 0x00, ["!"] = 0xAB, ["."] = 0xAD, ["-"] = 0xAE, ["/"] = 0xBA, [":"] = 0xF0, ["'"] = 0xB4, [","] = 0xB8 }
for i = 0, 25 do CHARMAP[string.char(65 + i)] = 0xBB + i; CHARMAP[string.char(97 + i)] = 0xD5 + i end
for i = 0, 9 do CHARMAP[string.char(48 + i)] = 0xA1 + i end
-- {A}, {B} and {U} stand for the {A_BUTTON}, {B_BUTTON} and {DPAD_UPDOWN} keypad icons (src/text.c
-- sKeypadIcons): tile offset, width, height.
local ICONS = { A = { 0x00, 8, 12 }, B = { 0x01, 8, 12 }, U = { 0x20, 8, 12 } }
local CODE_BG, CODE_INK, CODE_SHADOW, CODE_ICON4 = 0, 1, 2, 3

function M.new(F, S)
  local G = {}
  local FONTS = {
    normal = { glyphs = S.gFontNormalLatinGlyphs, widths = S.gFontNormalLatinGlyphWidths, height = 15 },
    small = { glyphs = S.gFontSmallLatinGlyphs, widths = S.gFontSmallLatinGlyphWidths, height = 13 },
    narrow = { glyphs = S.gFontNarrowLatinGlyphs, widths = S.gFontNarrowLatinGlyphWidths, height = 15 },
    narrower = { glyphs = S.gFontNarrowerLatinGlyphs, widths = S.gFontNarrowerLatinGlyphWidths, height = 15 },
    short_narrow = { glyphs = S.gFontShortNarrowLatinGlyphs, widths = S.gFontShortNarrowLatinGlyphWidths, height = 14 },
  }

  -- The string as a list of glyph ids and icons.
  local function tokens(text)
    local t, i = {}, 1
    while i <= #text do
      local icon = text:match("^{(%a)}", i)
      if icon then
        t[#t + 1] = { icon = ICONS[icon] }; i = i + 3
      else
        local c = CHARMAP[text:sub(i, i)]
        assert(c, "glyphtext: no character code for " .. text:sub(i, i))
        t[#t + 1] = { char = c }; i = i + 1
      end
    end
    return t
  end

  local function itemTokens(it)
    if not it.codes then return tokens(it.text) end
    local t = {}
    for i, c in ipairs(it.codes) do t[i] = { char = c } end
    return t
  end

  -- `text` may also be a list of character codes.
  function G.width(font, text)
    local f, w = FONTS[font], 0
    local t = type(text) == "table" and itemTokens({ codes = text }) or tokens(text)
    for _, tk in ipairs(t) do w = w + (tk.icon and tk.icon[2] or F.r8(f.widths + tk.char)) end
    return w
  end

  function G.height(font) return FONTS[font].height end

  -- Draws the items into a w x h code buffer, as AddTextPrinterParameterized would into a window
  -- filled with the background colour.
  function G.render(w, h, items)
    local buf = {}
    for i = 0, w * h - 1 do buf[i] = CODE_BG end
    local function put(x, y, code) if x >= 0 and x < w and y >= 0 and y < h then buf[y * w + x] = code end end
    for _, it in ipairs(items) do
      local f, x = FONTS[it.font], it.x
      for _, tk in ipairs(itemTokens(it)) do
        if tk.icon then
          local off, iw, ih = tk.icon[1], tk.icon[2], tk.icon[3]
          for py = 0, ih - 1 do
            for px = 0, iw - 1 do
              local tile = off + (py // 8) * 16 + px // 8
              local b = F.r8(S.sKeypadIconTiles + tile * 32 + (py % 8) * 4 + (px % 8) // 2)
              local v = (px % 2 == 0) and (b & 0xF) or (b >> 4)
              if v ~= 0 then put(x + px, it.y + py, v == 2 and CODE_INK or v == 4 and CODE_ICON4 or CODE_BG) end
            end
          end
          x = x + iw
        else
          local base, gw = f.glyphs + tk.char * 0x40, F.r8(f.widths + tk.char)
          for py = 0, f.height - 1 do
            for px = 0, gw - 1 do
              local tile = (py >= 8 and 2 or 0) + (px >= 8 and 1 or 0)
              local row = F.r16(base + (tile * 8 + py % 8) * 2)
              local code = (row >> (14 - 2 * (px % 8))) & 3
              put(x + px, it.y + py, code == 3 and CODE_BG or code)
            end
          end
          x = x + gw
        end
      end
    end
    return buf
  end

  -- True when the screen box shows exactly the rendered items; otherwise false and the first
  -- pixel that differs.
  function G.matches(img, ox, oy, w, h, items, skip)
    local buf = G.render(w, h, items)
    local colour = {}
    for y = 0, h - 1 do
      for x = 0, w - 1 do
        if not (skip and skip(ox + x, oy + y)) then
          local code, c = buf[y * w + x], img:getPixel(ox + x, oy + y) & 0xFFFFFF
          colour[code] = colour[code] or c
          if colour[code] ~= c then
            return false, string.format("(%d,%d) is %06X, want the %s colour %06X", ox + x, oy + y, c,
              ({ [0] = "background", "ink", "shadow", "icon colour 4" })[code], colour[code])
          end
        end
      end
    end
    if colour[CODE_INK] == nil then return false, "no ink expected" end
    if colour[CODE_INK] == colour[CODE_BG] then return false, "ink and background are one colour" end
    return true
  end

  -- The first top-left screen pixel (ox, oy) in x0..x1, y0..y1 (rows from the top) where the w x h box
  -- shows exactly the rendered items, as G.matches judges it; nil when no position does. For a label
  -- whose place a suite does not pin: the box's blank margins keep "Egg" from matching inside "Eggs".
  -- With `anyBackground` (text printed transparent over a patterned layer), a background pixel may
  -- be any colour but the ink's or the shadow's.
  function G.find(img, x0, y0, x1, y1, w, h, items, anyBackground)
    local buf = G.render(w, h, items)
    for oy = y0, y1 do
      for ox = x0, x1 do
        local colour, ok = {}, true
        for y = 0, h - 1 do
          for x = 0, w - 1 do
            local code = buf[y * w + x]
            if not (anyBackground and code == CODE_BG) then
              local c = img:getPixel(ox + x, oy + y) & 0xFFFFFF
              colour[code] = colour[code] or c
              if colour[code] ~= c then ok = false; break end
            end
          end
          if not ok then break end
        end
        if ok and anyBackground and colour[CODE_INK] then
          for y = 0, h - 1 do
            for x = 0, w - 1 do
              if buf[y * w + x] == CODE_BG then
                local c = img:getPixel(ox + x, oy + y) & 0xFFFFFF
                if c == colour[CODE_INK] or c == colour[CODE_SHADOW] then ok = false; break end
              end
            end
            if not ok then break end
          end
        end
        if ok and colour[CODE_INK] and colour[CODE_INK] ~= colour[CODE_BG] then return ox, oy end
      end
    end
    return nil
  end

  return G
end

return M

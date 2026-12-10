-- The Pokemon Storage System's wallpaper list and its page arrows (#1259, owner's option B), in
-- the Hoenn, Kanto and Johto Pokemon Center PCs.
--
-- Debug setup is a script warp in front of each PC and Instant text. Everything else is real
-- input: A at the PC until the storage screen runs, Up to the box title, A, Down to Wallpaper, A;
-- then on each of the list's four pages the cursor visits every row (Down), and Right turns the
-- page. On every page and row:
--   * the list's cursor is whole on the screen: every ink and shadow pixel of the ROM font's
--     selector arrow (glyphtext.lua) left of the selected item shows its colour, so no sprite
--     covers any of it;
--   * each shown page arrow (the sprites whose callback is SpriteCallback_ScrollIndicatorArrow)
--     sits on the list frame's top border: the middle of what it draws is in the 8-pixel band
--     above the window, inside the frame's width (the arrow is taller than the band, so it
--     straddles it); none of its pixels lands on the list's text or cursor (the window's own
--     pixel buffer, under the sprite) or on the box title bar's own arrows (the sprites created
--     at (98,21) and (198,21)); a sprite's pixels are its OAM tiles' non-zero colours;
--   * the left arrow is hidden on the first page and the right one on the last, as before.
-- Each of these holds on every frame of one whole bounce of the arrows (32 frames), not one shot.
-- B then closes the list back to the storage screen.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/StorageWallpaperPageArrows.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "StorageWallpaperPageArrows")
local G = require("glyphtext").new(F, S)

local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local PAGES, ROWS = 4, 5
local CHAR_SELECTOR = 0xEF -- "▶", gText_SelectorArrow2
local SP = S.Sprite
local PCS = {
  { name = "hoenn", warp = { 2, 2, 10, 2 } },
  { name = "kanto", warp = { 39, 4, 11, 2 } },
  { name = "johto", warp = { 86, 4, 11, 2 } },
}

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function settle()
  for _ = 1, 300 do if hasControl() then return true end F.press("B", 2); F.idle(10) end
  return hasControl()
end
local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function runScript(b)
  for i, v in ipairs(b) do F.w8(SCRIPT_BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function warpTo(p)
  local b = { 0x39, p[1], p[2], 0xFF }
  le16(b, p[3]); le16(b, p[4]); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 400 do
    F.idle(4)
    if F.grp() == p[1] and F.mapn() == p[2] and F.ow() then return settle() end
  end
  return false
end
local function tap(k, n) F.press(k, 2); F.idle(n or 16) end
local function storageMain() return F.taskLive(S.Task_PokeStorageMain) end

-- The screen pixels a sprite draws: its OAM copy (position, shape, size, flips, tile) read with
-- the tiles in OBJ VRAM; a pixel counts where its 4bpp colour index is not 0.
local OBJ_VRAM, REG_DISPCNT, DISPCNT_OBJ_1D = 0x06010000, 0x04000000, 0x40
local OAM_DIMS = { [0] = { { 8, 8 }, { 16, 16 }, { 32, 32 }, { 64, 64 } },
  { { 16, 8 }, { 32, 8 }, { 32, 16 }, { 64, 32 } }, { { 8, 16 }, { 8, 32 }, { 16, 32 }, { 32, 64 } } }
local function footprint(a)
  local a0, a1, a2 = F.r16(a), F.r16(a + 2), F.r16(a + 4)
  local d = OAM_DIMS[(a0 >> 14) & 3][((a1 >> 14) & 3) + 1]
  local ox, oy = a1 & 0x1FF, a0 & 0xFF
  if ox >= 256 then ox = ox - 512 end
  if oy >= 160 then oy = oy - 256 end
  local hflip, vflip, tile0 = (a1 >> 12) & 1 == 1, (a1 >> 13) & 1 == 1, a2 & 0x3FF
  local stride = (F.r16(REG_DISPCNT) & DISPCNT_OBJ_1D) ~= 0 and d[1] // 8 or 32
  local px = {}
  for y = 0, d[2] - 1 do
    for x = 0, d[1] - 1 do
      local tx, ty = hflip and d[1] - 1 - x or x, vflip and d[2] - 1 - y or y
      local b = F.r8(OBJ_VRAM + (tile0 + (ty // 8) * stride + tx // 8) * 32 + (ty % 8) * 4 + (tx % 8) // 2)
      if ((tx % 2 == 0) and (b & 0xF) or (b >> 4)) ~= 0 then px[#px + 1] = { ox + x, oy + y } end
    end
  end
  return px
end
local function bounds(px)
  if #px == 0 then return nil end
  local b = { 999, 999, -999, -999 }
  for _, p in ipairs(px) do
    b[1], b[2] = math.min(b[1], p[1]), math.min(b[2], p[2])
    b[3], b[4] = math.max(b[3], p[1] + 1), math.max(b[4], p[2] + 1)
  end
  return b
end
local function rectText(r) return r and string.format("(%d,%d)-(%d,%d)", r[1], r[2], r[3], r[4]) or "none" end
local function shared(p, q)
  local set, n = {}, 0
  for _, v in ipairs(q) do set[v[1] * 1000 + v[2]] = true end
  for _, v in ipairs(p) do if set[v[1] * 1000 + v[2]] then n = n + 1 end end
  return n
end
local function shown(a) return (F.r16(a + SP.inUse) & 1) == 1 and (F.r16(a + SP.inUse) & 4) == 0 end

-- The list's page arrows, left then right by x; the box title bar's arrows by where they were made.
local function sprites()
  local pages, titles = {}, {}
  for i = 0, SP.count - 1 do
    local a = S.gSprites + i * SP.stride
    if (F.r16(a + SP.inUse) & 1) == 1 then
      if (F.r32(a + SP.callback) & ~1) == (S.SpriteCallback_ScrollIndicatorArrow & ~1) then
        pages[#pages + 1] = a
      elseif F.rs16(a + SP.y) == 21 and (F.rs16(a + SP.x) == 98 or F.rs16(a + SP.x) == 198) then
        titles[#titles + 1] = a
      end
    end
  end
  table.sort(pages, function(p, q) return F.rs16(p + SP.x) < F.rs16(q + SP.x) end)
  return pages, titles
end

-- The wallpaper list's window: the one AddWallpaperMenu adds at tilemapTop 5, 10 tiles high.
-- Returns its screen box in pixels and its gWindows entry.
local function listWindow()
  for i = 0, 31 do
    local w = S.gWindows + i * S.Window.stride
    if F.r8(w + S.Window.bg) ~= 0xFF and F.r8(w + S.Window.tilemapTop) == 5 and F.r8(w + S.Window.height) == 10 then
      return F.r8(w + S.Window.tilemapLeft) * 8, 40, F.r8(w + S.Window.width) * 8, 80, w
    end
  end
end
-- Screen pixels in `px` that land on the window's text: the window's own 4bpp pixel buffer (the
-- list's items and its cursor, under any sprite), where colour 2 is the ink and 3 its shadow.
local function onText(px, wx, wy, ww, wh, w)
  local data, width, n = F.r32(w + S.Window.tileData), F.r8(w + S.Window.width), 0
  for _, p in ipairs(px) do
    local x, y = p[1] - wx, p[2] - wy
    if x >= 0 and x < ww and y >= 0 and y < wh then
      local b = F.r8(data + ((y // 8) * width + x // 8) * 32 + (y % 8) * 4 + (x % 8) // 2)
      if ((x % 2 == 0) and (b & 0xF) or (b >> 4)) >= 2 then n = n + 1 end
    end
  end
  return n
end

-- Every check holds on each frame of one whole bounce of the arrows (BOUNCE frames), so no
-- verdict rests on one animation frame; a failure names its first frame.
local BOUNCE = 32
local function checkView(tag, page, row)
  F.idle(8)
  F.shot(tag)
  local wx, wy, ww, wh, win = listWindow()
  if not F.check(tag .. ": the wallpaper list is open", wx ~= nil) then return false end
  local pages, titles = sprites()
  F.check(tag .. ": two page arrows and the two box title arrows", #pages == 2 and #titles == 2,
    #pages .. " page, " .. #titles .. " title")
  if #pages ~= 2 then return true end
  local cursor = { { font = "normal", x = 0, y = 1, codes = { CHAR_SELECTOR } } }
  local glyph, cy = G.render(8, 16, cursor), wy + row * 16
  local function bare(x, y) return glyph[(y - cy) * 8 + x - wx] == 0 end
  local wantShown = { page > 1, page < PAGES }
  local fails = {}
  local function note(name, why) if not fails[name] then fails[name] = why; fails[#fails + 1] = name end end
  for f = 1, BOUNCE do
    local ok, why = G.matches(client.screenshotImage(), wx, cy, 8, 16, cursor, bare)
    if not ok then note("the cursor is whole on the screen", "frame " .. f .. ": " .. why) end
    for k, side in ipairs({ "left", "right" }) do
      local a = pages[k]
      if shown(a) ~= wantShown[k] then note("the " .. side .. " arrow is " .. (wantShown[k] and "shown" or "hidden"), "frame " .. f) end
      if shown(a) then
        local px = footprint(a)
        local r = bounds(px)
        local mid = r and (r[2] + r[4]) / 2
        if not (r ~= nil and mid >= wy - 8 and mid <= wy and r[1] >= wx - 8 and r[3] <= wx + ww + 8) then
          note("the " .. side .. " arrow sits on the frame's top border",
            "frame " .. f .. ": drawn " .. rectText(r) .. ", window " .. rectText({ wx, wy, wx + ww, wy + wh }))
        end
        local ink = onText(px, wx, wy, ww, wh, win)
        if ink > 0 then
          note("the " .. side .. " arrow touches no text or cursor of the list",
            "frame " .. f .. ": " .. ink .. " pixels on the list's ink; drawn " .. rectText(r))
        end
        local touching = 0
        for _, t in ipairs(titles) do touching = touching + shared(px, footprint(t)) end
        if touching > 0 then
          note("the " .. side .. " arrow touches no box title arrow", "frame " .. f .. ": " .. touching .. " shared pixels")
        end
      end
    end
    F.idle(1)
  end
  local names = { "the cursor is whole on the screen" }
  for k, side in ipairs({ "left", "right" }) do
    names[#names + 1] = "the " .. side .. " arrow is " .. (wantShown[k] and "shown" or "hidden")
    if wantShown[k] then
      names[#names + 1] = "the " .. side .. " arrow sits on the frame's top border"
      names[#names + 1] = "the " .. side .. " arrow touches no text or cursor of the list"
      names[#names + 1] = "the " .. side .. " arrow touches no box title arrow"
    end
  end
  for _, name in ipairs(names) do F.check(tag .. ": " .. name, fails[name] == nil, fails[name] or "") end
  return true
end

local function playPc(pc)
  F.L("== " .. pc.name .. " ==")
  if not F.check(pc.name .. ": in front of the PC", warpTo(pc.warp)) then return end
  F.face("Up"); F.idle(10)
  for _ = 1, 20 do
    if storageMain() then break end
    tap("A", 30)
  end
  for _ = 1, 200 do if storageMain() then break end F.idle(2) end
  if not F.check(pc.name .. ": the storage screen runs", storageMain()) then return end
  F.idle(30)
  tap("Up", 20)
  tap("A", 30); tap("Down", 16); tap("A", 40)
  for page = 1, PAGES do
    for row = 0, ROWS - 1 do
      if not checkView(string.format("%s_page%d_row%d", pc.name, page, row + 1), page, row) then return end
      if row < ROWS - 1 then tap("Down", 16) end
    end
    if page < PAGES then tap("Right", 30) end
  end
  tap("B", 40)
  F.check(pc.name .. ": B closes the list back to the storage screen", storageMain() and listWindow() == nil)
  for _ = 1, 30 do
    if hasControl() then break end
    tap("B", 30)
  end
  F.check(pc.name .. ": control back in the field", settle())
  if F.reportCrash(pc.name) then F.check(pc.name .. ": no crash screen", false) end
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
  for _, pc in ipairs(PCS) do
    local ok, err = pcall(playPc, pc)
    if not ok then F.check(pc.name .. ": ran without a Lua error", false, tostring(err)) end
  end
  F.finish()
end)

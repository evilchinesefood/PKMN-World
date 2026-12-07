-- The DexNav screen's info panel had a SEARCH LEVEL row that read 0 for every species, because this
-- build keeps USE_DEXNAV_SEARCH_LEVELS FALSE. The owner chose to take the row off (#1199): the panel
-- reads SPECIES, TYPE, HIDDEN ABILITY and CURRENT CHAIN, and ends after the chain with the screen's
-- striped background below it.
--
-- Setup warps, grants the Pokedex, the DexNav and its hidden-Pokemon detector, and writes seen and
-- caught flags. The DexNav screen is opened from the Start menu and the cursor is moved with the
-- D-pad onto each kind of slot, in Hoenn (Route 102), Kanto (Route 4) and Johto (Route 30):
--   caught  a land species seen and caught (its hidden ability prints)
--   seen    a land species seen, not caught ("Capture first!")
--   unseen  a land species never seen (dashes)
--   empty   a land slot with no species
--   water   a water species seen and caught
--   hidden  a hidden species seen and caught, with the detector on
-- For each the suite reads what the screen draws:
--   panel art  the BG1 tilemap in VRAM, columns 20-29: no tile of the SEARCH LEVEL header, the
--              HIDDEN ABILITY header on row 10 right under the TYPE value row, the CURRENT CHAIN
--              header on row 13, the panel's bottom edge on row 16 without the screen's black
--              bottom line (no pixel of that colour on rows 16-18), and rows 17-19 the same
--              background tiles as column 19 beside them.
--   panel text the info window's buffer: the hidden ability line at y 53 (a seen species prints
--              more than the one glyph a search level "0" would), the chain at y 77 with the
--              chain's own digits, and no ink from y 96 to the window's end.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/DexNavInfoPanelRows.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "DexNavInfoPanelRows")

local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local SYS = 0x948
local FLAG_SYS_POKEDEX_GET = SYS + 0x1
local FLAG_SYS_DEXNAV_GET = SYS + 0xBE
local FLAG_SYS_DEXNAV_DETECTOR_MODE = SYS + 0xBF
local USM_ICO_DEXNAV = 4
local ROW_WATER, ROW_LAND_TOP, ROW_LAND_BOT, ROW_HIDDEN = 0, 1, 2, 3
local COLS = { [ROW_WATER] = 5, [ROW_LAND_TOP] = 6, [ROW_LAND_BOT] = 6, [ROW_HIDDEN] = 3 }
-- struct DexNavGUI: savedCallback, state, cursorSpriteId, landSpecies[12], waterSpecies[5],
-- hiddenSpecies[3] (u16 each), cursorRow, cursorCol.
local UI_LAND, UI_WATER, UI_HIDDEN, UI_ROW, UI_COL = 6, 30, 40, 46, 47
local WINDOW_STRIDE, WINDOWS_MAX = 12, 32
-- sDexNavGuiWindowTemplates[WINDOW_INFO]: bg 0 at (21,5), 9x15, base block 1. FONT_SMALL text in
-- TEXT_COLOR_DARK_GRAY (2); a line printed at y draws its glyphs on rows y+4 to y+10.
local INFO = { bg = 0, left = 21, top = 5, w = 9, h = 15, base = 1 }
local FG = 2
local HA_Y, CHAIN_Y, BELOW_Y = 53, 77, 96
-- gui_tiles: the SEARCH LEVEL header is 0x5D-0x64 over 0x65-0x6B, the HIDDEN ABILITY header starts
-- with 0x8E, the CURRENT CHAIN header with 0x6C. The panel's bottom edge on the screen's last row is
-- 0xA5, which ends in the screen's bottom line (palette 0 colour 3, near black); above that row the
-- edge is 0xA7, the same tile with the background stripe in place of the line.
local PANEL_C0, PANEL_C1 = 20, 29
local TILE_HA, TILE_CHAIN, TILE_EDGE = 0x8E, 0x6C, 0xA7
local LINE_COLOUR = 3

local REGIONS = {
  { tag = "hoenn", g = 0,  n = 17, x = 11, y = 3,  caught = 261, seen = 265, unseen = 270, water = 183, hidden = 258 },
  { tag = "kanto", g = 37, n = 22, x = 87, y = 3,  caught = 21,  seen = 19,  unseen = 23,  water = 72,  hidden = 35 },
  { tag = "johto", g = 75, n = 3,  x = 7,  y = 10, caught = 16,  seen = 10,  unseen = 13,  water = 60,  hidden = 163 },
}
local KINDS = { "caught", "seen", "unseen", "empty", "water", "hidden" }

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function runScript(bytes)
  local buf = S.gStringVar4 + 960
  for i, b in ipairs(bytes) do F.w8(buf + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0); F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, buf)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function flag(id, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + id // 8, 1 << (id % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function dexBit(base, n, on)
  local a, m = F.sb1() + base + (n - 1) // 8, 1 << ((n - 1) % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function awaitControl()
  for _ = 1, 80 do
    if hasControl() then F.idle(10); return true end
    F.press("B", 2); F.idle(30)
  end
  return false
end
-- warp group num 0xFF x y, waitstate, end
local function warp(r)
  for _ = 1, 3 do
    runScript({ 0x39, r.g, r.n, 0xFF, r.x & 0xFF, r.x >> 8, r.y & 0xFF, r.y >> 8, 0x27, 0x02 })
    for _ = 1, 600 do
      F.idle(4)
      if F.grp() == r.g and F.mapn() == r.n and F.ow() then return awaitControl() end
    end
    awaitControl()
  end
  return false
end

local function ui() return F.r32(S.sDexNavUiDataPtr) end
local function guiLive() return F.taskLive(S.Task_DexNavMain) end
local function openGui()
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_DEXNAV) then return false end
  F.press("A", 2)
  for _ = 1, 600 do
    if guiLive() then F.idle(40); return true end
    F.idle(1)
  end
  return false
end
local function closeGui()
  for _ = 1, 10 do
    if not guiLive() then break end
    F.press("B", 2); F.idle(40)
  end
  return awaitControl()
end
local function slotSpecies(row, col)
  local u = ui()
  if row == ROW_WATER then return F.r16(u + UI_WATER + col * 2) end
  if row == ROW_LAND_TOP then return F.r16(u + UI_LAND + col * 2) end
  if row == ROW_LAND_BOT then return F.r16(u + UI_LAND + (col + 6) * 2) end
  return F.r16(u + UI_HIDDEN + col * 2)
end
-- The first slot of the rows given whose species passes want().
local function findSlot(rows, want)
  for _, row in ipairs(rows) do
    for col = 0, COLS[row] - 1 do
      if want(slotSpecies(row, col)) then return row, col end
    end
  end
end
-- Real D-pad: Down cycles hidden, water, land top, land bottom; Left and Right wrap in a row.
local function cursorTo(row, col)
  for _ = 1, 8 do
    if F.r8(ui() + UI_ROW) == row then break end
    F.press("Down", 2); F.idle(20)
  end
  for _ = 1, 8 do
    local c = F.r8(ui() + UI_COL)
    if c == col then break end
    F.press(c < col and "Right" or "Left", 2); F.idle(20)
  end
  F.idle(30)
  return F.r8(ui() + UI_ROW) == row and F.r8(ui() + UI_COL) == col
end

local function windowData(p)
  for i = 0, WINDOWS_MAX - 1 do
    local w = S.gWindows + i * WINDOW_STRIDE
    if F.r8(w) == p.bg and F.r8(w + 1) == p.left and F.r8(w + 2) == p.top and F.r8(w + 3) == p.w
      and F.r8(w + 4) == p.h and F.r16(w + 6) == p.base then
      local data = F.r32(w + 8)
      if data ~= 0 then return data end
    end
  end
  return nil
end
-- Glyph runs in rows y0..y1 of the info window (columns holding the text colour, split at columns
-- holding none), and whether any pixel there is not transparent.
local function band(data, y0, y1)
  local runs, inRun, ink = 0, false, false
  for x = 0, INFO.w * 8 - 1 do
    local lit = false
    for y = y0, math.min(y1, INFO.h * 8 - 1) do
      local tile = (x // 8) + (y // 8) * INFO.w
      local b = F.r8(data + tile * 32 + (y % 8) * 4 + (x % 8) // 2)
      local px = (x % 2 == 0) and (b & 0xF) or (b >> 4)
      if px ~= 0 then ink = true end
      if px == FG then lit = true end
    end
    if lit and not inRun then runs = runs + 1 end
    inRun = lit
  end
  return runs, ink
end
local function bg1Map()
  local cnt = F.r16(S.sGpuRegBuffer + 0x0A)
  return 0x06000000 + ((cnt >> 8) & 0x1F) * 0x800
end
local function tile(map, row, col) return F.r16(map + (row * 32 + col) * 2) end
-- Whether the tile drawn at (row, col) holds a pixel of colour index c.
local function tileHas(map, row, col, c)
  local chars = 0x06000000 + ((F.r16(S.sGpuRegBuffer + 0x0A) >> 2) & 3) * 0x4000
  local base = chars + (tile(map, row, col) & 0x3FF) * 32
  for i = 0, 31 do
    local b = F.r8(base + i)
    if (b & 0xF) == c or (b >> 4) == c then return true end
  end
  return false
end

local function checkPanel(tag, chainDigits, seen)
  local map = bg1Map()
  local stray = {}
  for row = 4, 19 do
    for col = PANEL_C0, PANEL_C1 do
      local t = tile(map, row, col) & 0x3FF
      if t >= 0x5D and t <= 0x6B then stray[#stray + 1] = string.format("%d,%d=%X", row, col, t) end
    end
  end
  F.check(tag .. ": no SEARCH LEVEL header tile in the panel", #stray == 0, table.concat(stray, " "))
  local function first(row) return tile(map, row, PANEL_C0) & 0x3FF end
  F.check(tag .. ": HIDDEN ABILITY's header is on row 10, under TYPE", first(10) == TILE_HA, string.format("%X", first(10)))
  F.check(tag .. ": CURRENT CHAIN's header is on row 13", first(13) == TILE_CHAIN, string.format("%X", first(13)))
  F.check(tag .. ": the panel's bottom edge is on row 16", first(16) == TILE_EDGE, string.format("%X", first(16)))
  local line = {}
  for row = 16, 18 do
    for col = PANEL_C0, PANEL_C1 do
      if tileHas(map, row, col, LINE_COLOUR) then line[#line + 1] = string.format("%d,%d", row, col) end
    end
  end
  F.check(tag .. ": no black line under the panel (rows 16-18)", #line == 0, table.concat(line, " ", 1, math.min(#line, 6)))
  local band3 = {}
  for row = 17, 19 do
    local bgTile = tile(map, row, PANEL_C0 - 1)
    for col = PANEL_C0, PANEL_C1 do
      if tile(map, row, col) ~= bgTile then band3[#band3 + 1] = string.format("%d,%d=%X/%X", row, col, tile(map, row, col), bgTile) end
    end
  end
  F.check(tag .. ": rows 17-19 under the panel are the background beside it", #band3 == 0, table.concat(band3, " ", 1, math.min(#band3, 6)))
  local data = windowData(INFO)
  if not F.check(tag .. ": the info window is up", data ~= nil) then return end
  local haRuns = band(data, HA_Y + 3, HA_Y + 11)
  local chainRuns = band(data, CHAIN_Y + 3, CHAIN_Y + 11)
  local _, belowInk = band(data, BELOW_Y, INFO.h * 8 - 1)
  F.L(string.format("    %s: glyphs at y%d=%d, y%d=%d, ink below y%d=%s", tag, HA_Y, haRuns, CHAIN_Y, chainRuns, BELOW_Y, tostring(belowInk)))
  if seen then
    F.check(tag .. ": the hidden ability line prints at y 53 (more than one glyph)", haRuns > 1, tostring(haRuns))
  else
    F.check(tag .. ": the dashes print at y 53", haRuns >= 1, tostring(haRuns))
  end
  F.check(tag .. ": the chain prints its " .. chainDigits .. " digit(s) at y 77", chainRuns == chainDigits, tostring(chainRuns))
  F.check(tag .. ": nothing prints below the chain", not belowInk)
end

local function region(r)
  F.L("== " .. r.tag)
  if not F.check(r.tag .. ": warped in", warp(r)) then return end
  if not F.check(r.tag .. ": the DexNav opens", openGui()) then closeGui(); return end
  local chain = F.r8(F.sb3()) -- dexNavChain, SaveBlock3's first field with this ROM's config
  local digits = #tostring(chain)
  local land, water, hidden = { ROW_LAND_TOP, ROW_LAND_BOT }, { ROW_WATER }, { ROW_HIDDEN }
  local finders = {
    caught = { land, function(s) return s == r.caught end, true },
    seen   = { land, function(s) return s == r.seen end, true },
    unseen = { land, function(s) return s == r.unseen end, false },
    empty  = { land, function(s) return s == 0 end, false },
    water  = { water, function(s) return s == r.water end, true },
    hidden = { hidden, function(s) return s == r.hidden end, true },
  }
  for _, kind in ipairs(KINDS) do
    local f = finders[kind]
    local row, col = findSlot(f[1], f[2])
    local tag = r.tag .. "_" .. kind
    if F.check(tag .. ": the slot is on the screen", row ~= nil) then
      if F.check(tag .. ": the cursor reaches it", cursorTo(row, col)) then
        F.L(string.format("  %s: row %d col %d species %d", tag, row, col, slotSpecies(row, col)))
        checkPanel(tag, digits, f[3])
        F.shot(tag)
      end
    end
  end
  F.check(r.tag .. ": control returns", closeGui())
end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  flag(FLAG_SYS_POKEDEX_GET, true); flag(FLAG_SYS_DEXNAV_GET, true); flag(FLAG_SYS_DEXNAV_DETECTOR_MODE, true)
  for _, r in ipairs(REGIONS) do
    for _, n in ipairs({ r.caught, r.water, r.hidden }) do
      dexBit(S.SaveBlock1.dexSeen, n, true); dexBit(S.SaveBlock1.dexCaught, n, true)
    end
    dexBit(S.SaveBlock1.dexSeen, r.seen, true); dexBit(S.SaveBlock1.dexCaught, r.seen, false)
    dexBit(S.SaveBlock1.dexSeen, r.unseen, false); dexBit(S.SaveBlock1.dexCaught, r.unseen, false)
  end
  for _, r in ipairs(REGIONS) do region(r) end
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)

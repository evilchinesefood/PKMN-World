-- FireRed's CANCEL button is gone from the Kanto and Orange Islands map art (#1191). pokefirered
-- draws a CANCEL button in the corner of its region map (graphics/region_map/region_map.png) and A
-- on it closes the map; this game draws its maps with the Emerald screens, which have no such
-- control, so the button the art kept at cell (22,15) did nothing. The owner chose to paint it out
-- of the Kanto page and the three island pages, so those maps match Hoenn and Johto.
--
-- The player stands in Pallet Town, One Island, Four Island and Six Island in turn, and from each
-- opens with real input the TOWN MAP, the Fly map, the PokeNav map (zoomed out, then zoomed in), the
-- Story destination map and the Pokedex area page, which are every screen that draws these maps.
-- Oracle: the pixels where the button was drawn (map pixels x 173..186, y 117..130) are sea. The sea
-- art is horizontal stripes, so each pixel of the box must equal the pixel two cells to its right on
-- the same screen row, where every one of these maps is open sea. A box pixel under the screen's own
-- name or info box is left out (that box covers the button the same way on every build). Each
-- screen is shot.
--
-- RegionMapIslandPlacesClear.lua runs the same screens with its own checks (PW_RMIP_ROW).
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/RegionMapCancelIconGone.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local ROW = PW_RMIP_ROW or "RegionMapCancelIconGone"
local F = require("lib").new(S, ROW)

local SYSTEM_FLAGS, FLAG_JOHTO_BASE, FLAG_KANTO_BASE = 0x948, 0x6000, 0xA40
local FLAG_OPENED_START_MENU, FLAG_SYS_POKEDEX_GET, FLAG_SYS_POKENAV_GET = 0xDC7, 0x949, 0x94A
local ITEM_TOWN_MAP = 713
local USM_ICO_POKEDEX, USM_ICO_PARTY, USM_ICO_BAG, USM_ICO_POKENAV, USM_ICO_QUESTS = 0, 1, 2, 3, 6
-- struct RegionMap (include/region_map.h) and struct Sprite offsets.
local RM_SEC_ID, RM_NAME, RM_CURSOR_SPRITE, RM_PLAYER_SPRITE = 0x00, 0x04, 0x1C, 0x20
local RM_SCROLL_X, RM_SCROLL_Y, RM_CURSOR_X, RM_CURSOR_Y, RM_ZOOMED, RM_MAP_TYPE = 0x5C, 0x5E, 0x54, 0x56, 0x78, 0x84
local SPR_X, SPR_Y, SPR_X2, SPR_Y2 = 0x20, 0x22, 0x24, 0x26
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local SPECIES_MEW, MOVE_FLY = 151, 19
local VAR_CELIO, VAR_ICEFALL_BACK = 0xA000 + 0x4F, 0xA000 + 0x59

-- One stop per map that drew the button. celio/icefall pick the Kanto optional objective whose pin
-- lies on that map (StoryMapIslandTitles.lua); Kanto's own map is reached by its main objective.
local PAGES = {
  { tag = "kanto",    town = { 37, 0 },  type = 1, story = "main" },
  { tag = "orange13", town = { 37, 12 }, type = 2, story = "optional", celio = 4, icefall = 0 },
  { tag = "orange45", town = { 37, 15 }, type = 3, story = "optional", celio = 5, icefall = 0 },
  { tag = "orange67", town = { 37, 18 }, type = 4, story = "optional", celio = 5, icefall = 1 },
}

local function flagAddr(n)
  if n >= FLAG_JOHTO_BASE then return F.sb3() + S.SaveBlock3.johtoFlags + (n - FLAG_JOHTO_BASE) // 8 end
  return F.sb1() + S.SaveBlock1.flags + n // 8
end
local function setFlag(n) local a = flagAddr(n); F.w8(a, F.r8(a) | (1 << (n % 8))) end
local function var(id, value) F.w16(F.sb3() + S.SaveBlock3.regionVars + (id - 0xA000) * 2, value) end

-- Script bytes run from the tail of gStringVar4, which no message reaches.
local SCRIPT_BUF = S.gStringVar4 + 960
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0); F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 300 do F.idle(2); if hasControl() then break end end
  F.idle(10)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end

local function cb2Is(fn) return fn ~= nil and (F.cb2() & ~1) == (fn & ~1) end
local function fading() return (F.r32(S.gPaletteFade + S.PaletteFade.activeWord) & 0x80000000) ~= 0 end
local function settle(pred, n)
  for _ = 1, n or 300 do
    if pred() and not fading() then F.idle(30); return true end
    F.idle(1)
  end
  return false
end
local function rmap()
  local p = F.r32(S.sRegionMap)
  if p < 0x02000000 or p >= 0x02040000 then return nil end
  return p
end
local function cur()
  local p = rmap(); if not p then return -1, -1 end
  return F.r16(p + RM_CURSOR_X), F.r16(p + RM_CURSOR_Y)
end
local function nudge(dir)
  local x0, y0 = cur()
  for _ = 1, 10 do
    F.press(dir, 2); F.idle(8)
    local x, y = cur()
    if x ~= x0 or y ~= y0 then F.idle(8); return true end
  end
  return false
end
local function cursorTo(tx, ty)
  for _ = 1, 80 do
    local x, y = cur()
    if x == tx and y == ty then F.idle(20); return true end
    if x < tx then if not nudge("Right") then return false end
    elseif x > tx then if not nudge("Left") then return false end
    elseif y < ty then if not nudge("Down") then return false end
    else if not nudge("Up") then return false end end
  end
  return false
end
local function backToField(tag)
  for _ = 1, 60 do
    if F.reportCrash(tag) then return false end
    if F.ow() and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN and F.r32(S.sUsmMemory) == 0 then
      F.idle(20)
      if F.ow() then return F.ensureFree() end
    end
    F.press("B", 2); F.idle(30)
  end
  F.shot(tag .. "_nofield")
  return false
end

-- ---- the screens --------------------------------------------------------------------------------
local function openTown()
  F.press("Select", 2)
  for _ = 1, 120 do
    if not F.ow() and rmap() then return settle(function() return rmap() ~= nil end, 200) end
    if F.ow() then F.press("A", 2) end -- Select first lists the registered items
    F.idle(6)
  end
  return false
end
local function inPartyMenu()
  return cb2Is(S.CB2_UpdatePartyMenu) or cb2Is(S.CB2_InitPartyMenu) or cb2Is(S.CB2_PartyMenuFromStartMenu)
end
local function openFly()
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_PARTY) then return false end
  F.press("A", 3)
  for _ = 1, 240 do F.idle(4); if inPartyMenu() then break end end
  F.idle(40)
  F.press("A", 3); F.idle(50)
  F.press("Down", 2); F.idle(12)
  F.press("A", 3)
  for _ = 1, 300 do
    F.idle(4)
    if (cb2Is(S.CB2_FlyMap) or cb2Is(S.CB2_OpenFlyMap)) and rmap() then return settle(function() return rmap() ~= nil end, 200) end
  end
  return false
end
local function openNav()
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_POKENAV) then return false end
  F.press("A", 2); F.idle(240)
  F.press("A", 2); F.idle(200)
  for _ = 1, 20 do
    local p = rmap()
    if p and not F.ow() then
      F.idle(40)
      if F.r8(p + RM_ZOOMED) == 1 then F.press("A", 2); F.idle(120) end
      return F.r8(p + RM_ZOOMED) == 0
    end
    F.idle(20)
  end
  return false
end
local function zoomNav()
  F.press("A", 2)
  for _ = 1, 200 do
    F.idle(2)
    local p = rmap()
    if p and F.r8(p + RM_ZOOMED) == 1 then F.idle(90); return true end
  end
  return false
end
local function openStory(page)
  if page.celio then var(VAR_CELIO, page.celio); var(VAR_ICEFALL_BACK, page.icefall) end
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_QUESTS) then return false end
  F.press("A", 2)
  if not settle(function() return cb2Is(S.CB2_Story) end, 300) then return false end
  for _ = 1, ((page.region or 0) - F.r8(S.sStoryRegion)) % 3 do F.press("Down", 2); F.idle(40) end
  F.press("A", 2); F.idle(40)
  for _ = 1, page.story == "optional" and 3 or 1 do F.press("Right", 2); F.idle(40) end
  F.press("A", 2)
  -- With no pin the map is never built, so only the hub page goes without sRegionMap.
  return settle(function() return cb2Is(S.CB2_StoryDestinationMap) and (page.hub or rmap() ~= nil) end, 300)
end
local function areaPage()
  local p = F.r32(S.sPokedexAreaScreen)
  return p >= 0x02000000 and p < 0x02040000
end
-- Tentacool's area page: it swims on every one of these maps, so no AREA UNKNOWN box covers the
-- corner. The list reopens on the last entry viewed.
local DEX_ENTRY, listAt = 72, 1
local function openDexArea()
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_POKEDEX) then return false end
  F.press("A", 2); F.idle(150)
  for _ = 1, DEX_ENTRY - listAt do F.press("Down", 2); F.idle(8) end
  listAt = DEX_ENTRY
  F.idle(30)
  F.press("A", 2); F.idle(120)   -- the entry's info page
  F.press("Right", 2)
  if not settle(areaPage, 400) then return false end
  F.idle(60) -- the page fades in after its state is built
  return settle(function() return true end, 300)
end

-- ---- the checks ---------------------------------------------------------------------------------
-- The button's box in map pixels, and the map pixel drawn at screen pixel (0,0) on each screen.
local ICON = { x0 = 173, y0 = 117, x1 = 186, y1 = 130 }
local REF_DX = 16 -- two cells right of every box pixel is open sea on all four maps

-- Screen rows a screen's own windows cover; box pixels there are left out.
local COVER = {
  town = function(sx, sy) return sx >= 128 and sy >= 128 end,
  fly = function(sx, sy) return sx >= 128 and sy >= 128 end,
  nav = function(sx, sy) return sx >= 120 and (sy >= 121 or sy < 24) end,
  zoom = function(sx, sy) return sx >= 120 end,
  story = function(sx, sy) return sy >= 140 end,
  dex = function(sx, sy) return sy < 8 end,
}

local stats = { screens = 0, sea = 0, seen = 0 }
-- Reads the button's box through the screen's map-to-screen transform (scale, then offset).
local function iconBox(tag, kind, scale, ox, oy)
  local img = client.screenshotImage()
  local seen, notSea, firstBad = 0, 0, nil
  for my = ICON.y0, ICON.y1 do
    for mx = ICON.x0, ICON.x1 do
      for d = 0, scale * scale - 1 do
        local sx, sy = mx * scale - ox + d % scale, my * scale - oy + d // scale
        if sx >= 0 and sx < 240 and sy >= 0 and sy < 160 and not COVER[kind](sx, sy) then
          seen = seen + 1
          local p, ref = img:getPixel(sx, sy), img:getPixel(sx + REF_DX * scale, sy)
          if p ~= ref then
            notSea = notSea + 1
            firstBad = firstBad or string.format("(%d,%d)=%06X sea %06X", sx, sy, p & 0xFFFFFF, ref & 0xFFFFFF)
          end
        end
      end
    end
  end
  stats.screens = stats.screens + 1
  F.L(string.format("  ICON %s: %d box pixels on screen, %d not sea %s", tag, seen, notSea, firstBad or ""))
  if seen > 0 then stats.seen = stats.seen + 1 end
  if seen > 0 and notSea == 0 then stats.sea = stats.sea + 1 end
  F.check(tag .. ": the button's cell is sea", seen > 0 and notSea == 0,
    string.format("%d of %d box pixels differ from the sea beside them, first %s", notSea, seen, tostring(firstBad)))
end

local function readFull(tag, kind)
  F.shot(tag)
  iconBox(tag, kind, 1, 0, 0)
end
-- Evidence only: the cursor on the button's cell.
local function shootCorner(tag)
  if cursorTo(22, 15) then F.shot(tag .. "_22_15") end
end
local function readZoom(tag)
  local p = rmap()
  F.shot(tag)
  -- Zoomed in, BG2 shows map pixel (scrollX + 0x38 + (sx - 0x38) / 2, ...) at screen pixel (sx, sy).
  local sx0, sy0 = F.rs16(p + RM_SCROLL_X), F.rs16(p + RM_SCROLL_Y)
  iconBox(tag, "zoom", 2, 2 * sx0 + 0x38, 2 * sy0 + 0x48)
end
local function readDex(tag)
  F.shot(tag)
  iconBox(tag, "dex", 1, 0, -8)
end

local function page(pg)
  local w = pg.town
  local function d(n) return n // 100, (n // 10) % 10, n % 10 end
  local gh, gt, go = d(w[1]); local mh, mt, mo = d(w[2])
  if not F.check(pg.tag .. ": warped there", F.warpTo(gh, gt, go, mh, mt, mo, 0, 0, 0, w[1], w[2], pg.tag)) then return end
  backToField(pg.tag .. "_arrive")

  if F.check(pg.tag .. ": TOWN MAP opens", openTown()) then
    F.check(pg.tag .. ": TOWN MAP shows the page", F.r8(rmap() + RM_MAP_TYPE) == pg.type)
    readFull(pg.tag .. "_town", "town")
    shootCorner(pg.tag .. "_town")
  end
  F.check(pg.tag .. ": back from the TOWN MAP", backToField(pg.tag .. "_town_close"))

  if F.check(pg.tag .. ": Fly map opens", openFly()) then
    F.check(pg.tag .. ": Fly map shows the page", F.r8(rmap() + RM_MAP_TYPE) == pg.type)
    readFull(pg.tag .. "_fly", "fly")
    shootCorner(pg.tag .. "_fly")
  end
  F.check(pg.tag .. ": back from the Fly map", backToField(pg.tag .. "_fly_close"))

  if F.check(pg.tag .. ": PokeNav map opens zoomed out", openNav()) then
    F.check(pg.tag .. ": PokeNav map shows the page", F.r8(rmap() + RM_MAP_TYPE) == pg.type)
    readFull(pg.tag .. "_nav", "nav")
    shootCorner(pg.tag .. "_nav")
    if F.check(pg.tag .. ": PokeNav cursor reaches (22,12)", cursorTo(22, 12)) and
       F.check(pg.tag .. ": PokeNav map zooms in", zoomNav()) then
      readZoom(pg.tag .. "_zoom")
    end
  end
  F.check(pg.tag .. ": back from the PokeNav", backToField(pg.tag .. "_nav_close"))

  if F.check(pg.tag .. ": Story map opens", openStory(pg)) then
    F.check(pg.tag .. ": Story map shows the page", F.r8(rmap() + RM_MAP_TYPE) == pg.type,
      "type=" .. F.r8(rmap() + RM_MAP_TYPE))
    readFull(pg.tag .. "_story", "story")
  end
  F.check(pg.tag .. ": back from the Story map", backToField(pg.tag .. "_story_close"))

  if F.check(pg.tag .. ": Pokedex area page opens", openDexArea()) then
    readDex(pg.tag .. "_dex")
  end
  F.check(pg.tag .. ": back from the Pokedex", backToField(pg.tag .. "_dex_close"))
end

-- ---- #1182: every place on the Orange 1-3 and 4-5 pages, row RegionMapIslandPlacesClear ---------
local MAPSEC_NONE = 267
local SEC = {
  ONE = 143, TWO = 144, THREE = 145, FOUR = 146, FIVE = 147,
  KINDLE_ROAD = 150, TREASURE_BEACH = 151, CAPE_BRINK = 152, BOND_BRIDGE = 153, THREE_ISLE_PORT = 154,
  RESORT_GORGEOUS = 155, WATER_LABYRINTH = 156, FIVE_ISLE_MEADOW = 157, MEMORIAL_PILLAR = 158,
  NAVEL_ROCK = 170, MT_EMBER = 171, BERRY_FOREST = 172, ICEFALL_CAVE = 173, ROCKET_WAREHOUSE = 174,
  LOST_CAVE = 177, THREE_ISLE_PATH = 181,
}
local FLAG_GOT_RUBY, FLAG_LEARNED_YES_NAH_CHANSEY = FLAG_KANTO_BASE + 0x2DD, FLAG_KANTO_BASE + 0x2D8
local VAR_LOSTELLE, VAR_THREE_ISLAND, VAR_FOUR_ISLAND = 0xA000 + 0x52, 0xA000 + 0x54, 0xA000 + 0x5F
local ITEM_METEORITE, ITEM_TRI_PASS = 743, 753
local TAG_FLY_ICON, SPR_DATA0, KANTO = 2, 0x2E, 37

-- places: every section the cursor can select on the page. inside: sections drawn inside another
-- place, whose map entry must lie on it. flights: Fly from the arrival town to each in turn, landing
-- on its heal location (src/data/heal_locations.json). pins: the Story state whose optional
-- objective pins each section on the page (src/data/story_progress/kanto.inc, ResolveKantoOptional).
local ISLANDS = {
  { tag = "orange13", type = 2, warp = { 37, 12 }, home = SEC.ONE,
    places = { SEC.KINDLE_ROAD, SEC.ONE, SEC.TREASURE_BEACH, SEC.CAPE_BRINK, SEC.TWO, SEC.BOND_BRIDGE, SEC.THREE, SEC.THREE_ISLE_PORT },
    inside = { { SEC.MT_EMBER, SEC.KINDLE_ROAD }, { SEC.BERRY_FOREST, SEC.BOND_BRIDGE }, { SEC.THREE_ISLE_PATH, SEC.THREE_ISLE_PORT } },
    flights = { { sec = SEC.TWO, map = 13, x = 21, y = 8 }, { sec = SEC.THREE, map = 14, x = 14, y = 28 }, { sec = SEC.ONE, map = 12, x = 14, y = 6 } },
    pins = {
      { sec = SEC.KINDLE_ROAD, celio = 4 },
      { sec = SEC.ONE, celio = 4, flag = FLAG_GOT_RUBY },
      { sec = SEC.TWO, celio = 1, lostelle = 2 },
      { sec = SEC.THREE, celio = 1, lostelle = 1, three = 2, items = true },
      { sec = SEC.BOND_BRIDGE, celio = 1, lostelle = 1, three = 4, items = true },
    } },
  { tag = "orange45", type = 3, warp = { 37, 15 }, home = SEC.FOUR,
    places = { SEC.FOUR, SEC.NAVEL_ROCK, SEC.RESORT_GORGEOUS, SEC.WATER_LABYRINTH, SEC.FIVE, SEC.FIVE_ISLE_MEADOW, SEC.MEMORIAL_PILLAR },
    inside = { { SEC.ICEFALL_CAVE, SEC.FOUR }, { SEC.ROCKET_WAREHOUSE, SEC.FIVE_ISLE_MEADOW }, { SEC.LOST_CAVE, SEC.RESORT_GORGEOUS } },
    flights = { { sec = SEC.FIVE, map = 16, x = 18, y = 7 }, { sec = SEC.FOUR, map = 15, x = 18, y = 21 } },
    pins = {
      { sec = SEC.FOUR, celio = 5 },
      { sec = SEC.FIVE_ISLE_MEADOW, celio = 5, flag = FLAG_LEARNED_YES_NAH_CHANSEY },
    } },
}

-- Each screen's own windows over the map on the island pages, in screen pixels (x0, y0, x1, y1,
-- inclusive), measured on the frozen ROM's screenshots. The TOWN MAP's title box there is 10 tiles
-- wide since #1223 (it was 7, from x 169).
local BOXES = {
  town = { { "title box", 145, 1, 238, 30 }, { "name box", 129, 129, 238, 158 } },
  fly = { { "frame", 0, 0, 239, 5 }, { "frame", 0, 0, 5, 159 }, { "frame", 234, 0, 239, 159 },
          { "bottom frame", 0, 138, 239, 159 }, { "name box", 129, 129, 238, 158 } },
  nav = { { "header", 128, 0, 239, 23 }, { "info box", 129, 121, 238, 143 }, { "button bar", 0, 144, 239, 159 } },
  story = { { "title bar", 8, 0, 231, 15 }, { "hint bar", 8, 144, 231, 159 } },
}
local function boxAt(kind, x0, y0, x1, y1)
  for _, b in ipairs(BOXES[kind]) do
    if x0 <= b[4] and x1 >= b[2] and y0 <= b[5] and y1 >= b[3] then return b[1] end
  end
end
local function underBox(kind, cx, cy) return boxAt(kind, 8 * cx, 8 * cy, 8 * cx + 7, 8 * cy + 7) end

local CHARS = {}
for i = 0, 25 do CHARS[0xBB + i] = string.char(65 + i); CHARS[0xD5 + i] = string.char(97 + i) end
for i = 0, 9 do CHARS[0xA1 + i] = string.char(48 + i) end
CHARS[0x00] = " "; CHARS[0xAE] = "-"; CHARS[0xAD] = "."; CHARS[0x1B] = "e"; CHARS[0xB4] = "'"; CHARS[0xB8] = ","
local function gstr(addr)
  local t = {}
  for i = 0, 19 do
    local b = F.r8(addr + i)
    if b == 0xFF then break end
    t[#t + 1] = CHARS[b] or string.format("{%02X}", b)
  end
  return (table.concat(t):gsub(" +$", "")) -- GetMapName pads the name with spaces
end
local function entry(sec) return S.gRegionMapEntries + sec * S.RegionMapLoc.stride end
local function entryName(sec) return gstr(F.r32(entry(sec) + S.RegionMapLoc.name)) end

-- The sea is one tile of single-colour rows that alternate by screen row. Cell (12,2) is open sea on
-- both pages, on every build and every screen, so screen pixels (100,16) and (100,17) give the two.
local SEA = {}
local function readSea(img) SEA[0], SEA[1] = img:getPixel(100, 16) & 0xFFFFFF, img:getPixel(100, 17) & 0xFFFFFF end
local function isSea(img, sx, sy) return (img:getPixel(sx, sy) & 0xFFFFFF) == SEA[sy % 2] end
-- Something is drawn on a cell when a pixel of its middle 6x6, which the cursor leaves open, is not sea.
local function drawnAt(img, cx, cy)
  for y = 1, 6 do
    for x = 1, 6 do if not isSea(img, 8 * cx + x, 8 * cy + y) then return true end end
  end
  return false
end
local function spritePos(spr)
  if spr == 0 then return -1, -1 end
  return F.rs16(spr + SPR_X), F.rs16(spr + SPR_Y)
end
local function onCell(x, y) return (x - 4) // 8, (y - 4) // 8 end
local function secAt(pg, cx, cy) local c = pg.map and pg.map[cy * 32 + cx]; return c and c.sec end
local function cellsOf(pg, sec)
  local t = {}
  for y = 2, 16 do for x = 1, 28 do if secAt(pg, x, y) == sec then t[#t + 1] = { x = x, y = y } end end end
  return t
end
local function cellText(list)
  local t = {}
  for _, c in ipairs(list) do t[#t + 1] = string.format("(%d,%d)", c.x, c.y) end
  return table.concat(t, " ")
end

-- Moves the cursor over every cell, row by row, and reads what the screen shows on each.
local function sweep()
  local p = rmap()
  if not p or not cursorTo(1, 2) then return nil end
  readSea(client.screenshotImage())
  local cells = {}
  local function read()
    local x, y = cur()
    local c = { x = x, y = y, sec = F.r16(p + RM_SEC_ID) }
    if c.sec ~= MAPSEC_NONE then
      c.name = gstr(p + RM_NAME)
      c.sx, c.sy = spritePos(F.r32(p + RM_CURSOR_SPRITE))
      c.drawn = drawnAt(client.screenshotImage(), x, y)
    end
    cells[y * 32 + x] = c
  end
  read()
  for cy = 2, 16 do
    if cy > 2 then
      if not nudge("Down") then return nil end
      read()
    end
    for _ = 1, 27 do
      if not nudge(cy % 2 == 0 and "Right" or "Left") then return nil end
      read()
    end
  end
  return cells
end

-- Every place of the page is selected on its own cells, under its own name, with the cursor drawn
-- there and the place's art under it, and no cell of it lies under one of the screen's boxes.
local function placeChecks(pg, kind, cells)
  local tag = pg.tag .. " " .. kind
  if not F.check(tag .. ": the cursor reaches every cell", cells ~= nil) then return end
  local by, want = {}, {}
  for _, sec in ipairs(pg.places) do want[sec] = true end
  for y = 2, 16 do
    for x = 1, 28 do
      local c = cells[y * 32 + x]
      if c.sec ~= MAPSEC_NONE then by[c.sec] = by[c.sec] or {}; table.insert(by[c.sec], c) end
    end
  end
  for _, sec in ipairs(pg.places) do
    local list, name = by[sec], entryName(sec)
    local t = tag .. ": " .. name
    if F.check(t .. " can be selected", list ~= nil) then
      local wrong, bare, under
      for _, c in ipairs(list) do
        local at = string.format("(%d,%d)", c.x, c.y)
        if c.name ~= name or c.sx ~= 8 * c.x + 4 or c.sy ~= 8 * c.y + 4 then
          wrong = wrong or string.format("%s shows %q with the cursor at (%d,%d)", at, c.name, c.sx, c.sy)
        end
        if not c.drawn then bare = bare or (at .. " is open sea") end
        local box = underBox(kind, c.x, c.y)
        if box then under = under or (at .. " is under the " .. box) end
      end
      F.L(string.format("  PLACE %s: %s", t, cellText(list)))
      F.check(t .. " shows its name with the cursor on it", wrong == nil, wrong)
      F.check(t .. " is drawn where it is selected", bare == nil, bare)
      F.check(t .. " is clear of the screen's boxes", under == nil, under)
    end
  end
  local extra
  for y = 2, 16 do
    for x = 1, 28 do
      local c = cells[y * 32 + x]
      if c.sec ~= MAPSEC_NONE and not want[c.sec] then extra = extra or string.format("%s at (%d,%d)", entryName(c.sec), x, y) end
    end
  end
  F.check(tag .. ": no other place on the page", extra == nil, extra)
end

-- The section boxes that place the player icon, the Fly icons and the Pokedex area markers
-- (gRegionMapEntries) lie on the cells their place is selected on.
local function entryChecks(pg)
  local list = {}
  for _, sec in ipairs(pg.places) do list[#list + 1] = { sec, sec } end
  for _, e in ipairs(pg.inside) do list[#list + 1] = e end
  for _, e in ipairs(list) do
    local a = entry(e[1])
    local x, y = F.r8(a + S.RegionMapLoc.x), F.r8(a + S.RegionMapLoc.y)
    local w, h = F.r8(a + S.RegionMapLoc.width), F.r8(a + S.RegionMapLoc.height)
    local hit = false
    for j = 0, h - 1 do
      for i = 0, w - 1 do if secAt(pg, x + 1 + i, y + 2 + j) == e[2] then hit = true end end
    end
    F.check(string.format("%s: %s's map entry lies on %s", pg.tag, entryName(e[1]), entryName(e[2])), hit,
      string.format("entry (%d,%d) %dx%d, cells (%d,%d)..(%d,%d)", x, y, w, h, x + 1, y + 2, x + w, y + h + 1))
  end
end

-- Where the TOWN MAP opens: the cursor's cell and section, and the player icon's cell.
local function openState()
  local p = rmap()
  local cx, cy = cur()
  local px, py = spritePos(F.r32(p + RM_PLAYER_SPRITE))
  return { sec = F.r16(p + RM_SEC_ID), cx = cx, cy = cy, px = px, py = py }
end
local function iconChecks(pg, sec, tag, st)
  local icx, icy = onCell(st.px, st.py)
  F.L(string.format("  ICON %s: cursor (%d,%d) sec %d, player icon at (%d,%d)", tag, st.cx, st.cy, st.sec, st.px, st.py))
  F.check(tag .. ": the cursor opens on " .. entryName(sec), st.sec == sec and secAt(pg, st.cx, st.cy) == sec,
    string.format("cursor (%d,%d) sec %d", st.cx, st.cy, st.sec))
  F.check(tag .. ": the player icon stands on " .. entryName(sec),
    st.px >= 0 and (st.px - 4) % 8 == 0 and (st.py - 4) % 8 == 0 and secAt(pg, icx, icy) == sec,
    string.format("icon at (%d,%d), cell (%d,%d)", st.px, st.py, icx, icy))
end
local function townIcon(pg, sec, tag)
  if not F.check(tag .. ": TOWN MAP opens", openTown()) then return end
  iconChecks(pg, sec, tag, openState())
  F.shot((tag:gsub(" ", "_")) .. "_town")
end

-- The Fly map's town icons stand on their towns.
local function flyIcons(pg)
  local n, bad = 0, nil
  for i = 0, S.Sprite.count - 1 do
    local s = S.gSprites + i * S.Sprite.stride
    local tmpl = F.r32(s + S.Sprite.template)
    if (F.r8(s + S.Sprite.inUse) & 1) == 1 and tmpl >= 0x08000000 and tmpl < 0x0A000000 and F.r16(tmpl) == TAG_FLY_ICON then
      local sec = F.r16(s + SPR_DATA0)
      local cx, cy = onCell(spritePos(s))
      n = n + 1
      F.L(string.format("  FLYICON %s at (%d,%d)", entryName(sec), cx, cy))
      if secAt(pg, cx, cy) ~= sec then bad = bad or string.format("%s's icon on (%d,%d)", entryName(sec), cx, cy) end
    end
  end
  F.check(pg.tag .. " fly: each town's Fly icon stands on the town", n == #pg.flights and bad == nil,
    string.format("%d icons %s", n, bad or ""))
end

local function lowestCell(pg)
  for y = 16, 2, -1 do
    for x = 1, 28 do
      local s = secAt(pg, x, y)
      if s and s ~= MAPSEC_NONE then return x, y end
    end
  end
end
local function shootLowest(pg, tag)
  local x, y = lowestCell(pg)
  if x and cursorTo(x, y) then F.shot(tag .. "_lowest") end
end

local function fly(pg, f, tag)
  local c = cellsOf(pg, f.sec)[1]
  if not F.check(tag .. ": the Fly cursor reaches " .. entryName(f.sec), c ~= nil and cursorTo(c.x, c.y)) then return false end
  F.press("A", 2)
  local landed = false
  for _ = 1, 900 do
    F.idle(2)
    if F.grp() == KANTO and F.mapn() == f.map and hasControl() then landed = true; break end
    if F.reportCrash(tag) then break end
  end
  F.idle(30)
  local x, y = F.pos()
  F.check(tag .. ": Fly lands on " .. entryName(f.sec) .. " where it did", landed and x == f.x and y == f.y,
    string.format("at %d/%d (%d,%d), want %d/%d (%d,%d)", F.grp(), F.mapn(), x, y, KANTO, f.map, f.x, f.y))
  F.shot((tag:gsub(" ", "_")) .. "_landed")
  return landed
end

local itemsGiven = false
local function giveItem(item)
  local b = { 0x44 }; le16(b, item); le16(b, 1); b[#b + 1] = 0x02
  runScript(b)
end
local function pinState(p)
  var(VAR_CELIO, p.celio); var(VAR_ICEFALL_BACK, 0); var(VAR_LOSTELLE, p.lostelle or 0); var(VAR_THREE_ISLAND, p.three or 0)
  if p.flag then setFlag(p.flag) end
  if p.items and not itemsGiven then giveItem(ITEM_METEORITE); giveItem(ITEM_TRI_PASS); itemsGiven = true end
end

-- A Story pin on the page stands on a drawn cell of its place, clear of the Story map's bars. On the
-- first, every place of the page is drawn and clear of those bars, and the player icon stands on
-- the town the player is in.
local function storyChecks(pg, p, first)
  local rm = rmap()
  local img = client.screenshotImage()
  readSea(img)
  local cx, cy = cur()
  local sec = F.r16(rm + RM_SEC_ID)
  local sx, sy = spritePos(F.r32(rm + RM_CURSOR_SPRITE))
  local t = pg.tag .. " story: the " .. entryName(p.sec) .. " pin"
  F.L(string.format("  PIN %s: cell (%d,%d) sec %d sprite (%d,%d)", t, cx, cy, sec, sx, sy))
  F.check(t .. " is on this page", F.r8(rm + RM_MAP_TYPE) == pg.type, "type=" .. F.r8(rm + RM_MAP_TYPE))
  F.check(t .. " stands on its place", sec == p.sec and secAt(pg, cx, cy) == p.sec and sx == 8 * cx + 4 and sy == 8 * cy + 4,
    string.format("cell (%d,%d) sec %d, sprite (%d,%d)", cx, cy, sec, sx, sy))
  F.check(t .. " stands on drawn land", drawnAt(img, cx, cy), string.format("(%d,%d) is open sea", cx, cy))
  F.check(t .. " is clear of the title and hint bars", underBox("story", cx, cy) == nil, underBox("story", cx, cy))
  if not first then return end
  for _, s in ipairs(pg.places) do
    local bare, under
    for _, c in ipairs(cellsOf(pg, s)) do
      if not drawnAt(img, c.x, c.y) then bare = bare or string.format("(%d,%d) is open sea", c.x, c.y) end
      local box = underBox("story", c.x, c.y)
      if box then under = under or string.format("(%d,%d) is under the %s", c.x, c.y, box) end
    end
    F.check(pg.tag .. " story: " .. entryName(s) .. " is drawn and clear of the bars", bare == nil and under == nil, bare or under)
  end
  local px, py = spritePos(F.r32(rm + RM_PLAYER_SPRITE))
  local icx, icy = onCell(px, py)
  F.check(pg.tag .. " story: the player icon stands on " .. entryName(pg.home), px >= 0 and secAt(pg, icx, icy) == pg.home,
    string.format("icon at (%d,%d), cell (%d,%d)", px, py, icx, icy))
end

-- The TOWN MAP's art as sea or not, outside the player icon, the cursor and the boxes; the Pokedex
-- area map draws the same page 8 pixels lower, so it may show sea on no pixel the TOWN MAP draws
-- land on (its glows and markers only ever cover sea, never uncover it).
local function captureTown(pg, st)
  local img = client.screenshotImage()
  readSea(img)
  local cx, cy = cur()
  local cap, land = {}, 0
  for sy = 16, 143 do
    for sx = 0, 175 do
      local nearIcon = math.abs(sx - st.px) <= 8 and math.abs(sy - st.py) <= 8
      local nearCursor = math.abs(sx - (8 * cx + 4)) <= 8 and math.abs(sy - (8 * cy + 4)) <= 8
      if not nearIcon and not nearCursor and not boxAt("town", sx, sy, sx, sy) and not isSea(img, sx, sy) then
        cap[#cap + 1] = sy * 256 + sx; land = land + 1
      end
    end
  end
  pg.townLand = cap
  F.L(string.format("  TOWNART %s: %d land pixels", pg.tag, land))
end
local function dexChecks(pg)
  local img = client.screenshotImage()
  readSea(img)
  local n, first = 0, nil
  for _, k in ipairs(pg.townLand or {}) do
    local sx, sy = k % 256, k // 256
    if isSea(img, sx, sy + 8) then n = n + 1; first = first or string.format("map (%d,%d)", sx, sy) end
  end
  F.check(pg.tag .. " dex: the Pokedex area map draws the page where the TOWN MAP does",
    pg.townLand ~= nil and #pg.townLand > 500 and n == 0,
    string.format("%d of %d land pixels are sea %s", n, pg.townLand and #pg.townLand or 0, first or ""))
end

local function islandPage(pg)
  local w = pg.warp
  local function d(n) return n // 100, (n // 10) % 10, n % 10 end
  local gh, gt, go = d(w[1]); local mh, mt, mo = d(w[2])
  if not F.check(pg.tag .. ": warped there", F.warpTo(gh, gt, go, mh, mt, mo, 0, 0, 0, w[1], w[2], pg.tag)) then return end
  backToField(pg.tag .. "_arrive")

  if F.check(pg.tag .. " town: TOWN MAP opens", openTown()) then
    F.check(pg.tag .. " town: TOWN MAP shows the page", F.r8(rmap() + RM_MAP_TYPE) == pg.type)
    local st = openState()
    F.shot(pg.tag .. "_town")
    pg.map = sweep()
    placeChecks(pg, "town", pg.map)
    if pg.map then
      iconChecks(pg, pg.home, pg.tag .. " town", st)
      entryChecks(pg)
      captureTown(pg, st)
      shootLowest(pg, pg.tag .. "_town")
    end
  end
  F.check(pg.tag .. ": back from the TOWN MAP", backToField(pg.tag .. "_town_close"))
  if not pg.map then return end

  for i, f in ipairs(pg.flights) do
    local tag = string.format("%s fly%d", pg.tag, i)
    if not F.check(tag .. ": the Fly map opens", openFly()) then break end
    F.check(tag .. ": the Fly map shows the page", F.r8(rmap() + RM_MAP_TYPE) == pg.type)
    if i == 1 then
      F.shot(pg.tag .. "_fly")
      flyIcons(pg)
      placeChecks(pg, "fly", sweep())
      shootLowest(pg, pg.tag .. "_fly")
    end
    if not fly(pg, f, tag) then backToField(tag .. "_nofly"); break end
    townIcon(pg, f.sec, tag)
    F.check(tag .. ": back from the TOWN MAP", backToField(tag .. "_town_close"))
  end

  if F.check(pg.tag .. " nav: PokeNav map opens zoomed out", openNav()) then
    F.check(pg.tag .. " nav: PokeNav map shows the page", F.r8(rmap() + RM_MAP_TYPE) == pg.type)
    F.shot(pg.tag .. "_nav")
    placeChecks(pg, "nav", sweep())
    shootLowest(pg, pg.tag .. "_nav")
    if zoomNav() then F.shot(pg.tag .. "_zoom_lowest") end
  end
  F.check(pg.tag .. ": back from the PokeNav", backToField(pg.tag .. "_nav_close"))

  for i, p in ipairs(pg.pins) do
    pinState(p)
    local tag = pg.tag .. " story " .. entryName(p.sec)
    if F.check(tag .. ": Story map opens", openStory({ story = "optional" })) then
      F.shot(string.format("%s_story%d", pg.tag, i))
      storyChecks(pg, p, i == 1)
    end
    F.check(tag .. ": back from the Story map", backToField(string.format("%s_story%d_close", pg.tag, i)))
  end

  if F.check(pg.tag .. " dex: Pokedex area page opens", openDexArea()) then
    F.shot(pg.tag .. "_dex")
    dexChecks(pg)
  end
  F.check(pg.tag .. ": back from the Pokedex", backToField(pg.tag .. "_dex_close"))
end

-- ---- Map page titles, rows RegionMapPageTitles, StoryMapTitleCaps and StoryMapHintButtons --------
-- The owner's choices from the map title sheet: the island pages are titled with the islands' own
-- name on the TOWN MAP (in a box grown from 7 to 10 tiles on those pages only) and in the PokeNav
-- header (a new ORANGE IS. plate); the Story map's titles are in capitals; its hint line draws the
-- A and B button pictures instead of "A:" and "B:".
local G = require("glyphtext").new(F, S)
local TITLE_PAGES = {
  { tag = "hoenn",    town = { 0, 9 },   type = 0, title = "HOENN", plate = "HOENN MAP", region = 2 },
  { tag = "kanto",    town = { 37, 0 },  type = 1, title = "KANTO", plate = "KANTO MAP", region = 0 },
  -- With all eight badges Johto's objective has no pin until the League's gate opens (league state 1).
  { tag = "johto",    town = { 75, 0 },  type = 5, title = "JOHTO", plate = "JOHTO MAP", region = 1,
    storyVar = { 0xA080 + 0x3B, 1 } },
  { tag = "orange13", town = { 37, 12 }, type = 2, title = "ORANGE IS. 1-3", plate = "ORANGE IS.", wide = true,
    region = 0, story = "optional", celio = 4, icefall = 0 },
  { tag = "orange45", town = { 37, 15 }, type = 3, title = "ORANGE IS. 4-5", plate = "ORANGE IS.", wide = true,
    region = 0, story = "optional", celio = 5, icefall = 0 },
  { tag = "orange67", town = { 37, 18 }, type = 4, title = "ORANGE IS. 6-7", plate = "ORANGE IS.", wide = true,
    region = 0, story = "optional", celio = 5, icefall = 1 },
}
local SPR_CCV_X, SPR_CCV_Y = 0x28, 0x29
local WIN_TOWN_TITLE = 1                            -- src/field_region_map.c
local WIN_STORY_TITLE, WIN_STORY_CONTROLS = 0, 2    -- src/story_destination_map.c
local VIEW_INFO, VIEW_PINNED = 0x88C, 0x88D         -- struct StoryDestinationMap after its RegionMap

local function window(id)
  local w = S.gWindows + id * S.Window.stride
  return { left = F.r8(w + S.Window.tilemapLeft), top = F.r8(w + S.Window.tilemapTop),
           width = F.r8(w + S.Window.width), height = F.r8(w + S.Window.height) }
end
-- A sprite's drawn box on the screen, from its position, offset and OAM shape and size.
local OBJ_DIMS = { [0] = { { 8, 8 }, { 16, 16 }, { 32, 32 }, { 64, 64 } },
                   { { 16, 8 }, { 32, 8 }, { 32, 16 }, { 64, 32 } },
                   { { 8, 16 }, { 8, 32 }, { 16, 32 }, { 32, 64 } } }
local function spriteBox(spr)
  if spr == 0 then return nil end
  local d = OBJ_DIMS[F.r16(spr) >> 14][(F.r16(spr + 2) >> 14) + 1]
  local x = F.rs16(spr + SPR_X) + F.rs16(spr + SPR_X2) + F.rs8(spr + SPR_CCV_X)
  local y = F.rs16(spr + SPR_Y) + F.rs16(spr + SPR_Y2) + F.rs8(spr + SPR_CCV_Y)
  return { x, y, x + d[1] - 1, y + d[2] - 1 }
end
local function overlaps(a, b) return a[1] <= b[3] and a[3] >= b[1] and a[2] <= b[4] and a[4] >= b[2] end
local function boxText(b) return string.format("(%d,%d)-(%d,%d)", b[1], b[2], b[3], b[4]) end

-- The TOWN MAP's title box: the window is 10 tiles on the island pages and 7 on the regions', its
-- right edge where it always was; the screen shows exactly the page's title, centred in it. On an
-- island page the frame's left column is drawn and the column left of it is the sea.
local function townTitle(pg)
  local w, tiles = window(WIN_TOWN_TITLE), pg.wide and 10 or 7
  local t = pg.tag .. " town"
  F.check(string.format("%s: the title box is %d tiles wide, ending at column 28", t, tiles),
    w.width == tiles and w.left + w.width == 29 and w.top == 1 and w.height == 2,
    string.format("window at column %d row %d, %dx%d tiles", w.left, w.top, w.width, w.height))
  local img = client.screenshotImage()
  local px = w.width * 8
  local x = math.max(0, (px - G.width("normal", pg.title)) // 2)
  local ok, why = G.matches(img, w.left * 8, w.top * 8, px, w.height * 8, { { font = "normal", x = x, y = 1, text = pg.title } })
  F.check(t .. ": the title box reads " .. pg.title, ok, why)
  local box = { (w.left - 1) * 8, 0, (w.left + w.width + 1) * 8 - 1, (w.top + w.height + 1) * 8 - 1 }
  if pg.wide then
    -- Along the window's rows, from the tile column left of the frame (the 6-7 page's Outcast
    -- Island is drawn in the column before that), the first pixel that is not sea lies in the
    -- frame's left tile.
    readSea(img)
    local lo, hi = 240, -1
    for sy = 8, 23 do
      local x = box[1] - 8
      while x < 240 and isSea(img, x, sy) do x = x + 1 end
      lo, hi = math.min(lo, x), math.max(hi, x)
    end
    F.check(string.format("%s: the box's frame is drawn in its left tile, x %d..%d", t, box[1], box[1] + 7),
      lo >= box[1] and hi <= box[1] + 7, string.format("the sea ends at x %d..%d on the window's rows", lo, hi))
  end
  return box
end

-- Every place on the page, the cursor drawn on each of its cells and the player icon are clear of
-- the title box. The cursor visits every cell with real input (sweep).
local function townClear(pg, box)
  local t = pg.tag .. " town"
  local icon = spriteBox(F.r32(rmap() + RM_PLAYER_SPRITE))
  F.check(t .. ": the player icon is clear of the title box", icon ~= nil and not overlaps(icon, box),
    icon and ("icon " .. boxText(icon) .. ", box " .. boxText(box)) or "no icon")
  local cells = sweep()
  if not F.check(t .. ": the cursor reaches every cell", cells ~= nil) then return end
  -- The cursor's drawn box relative to its position, read from its sprite once.
  local spr = F.r32(rmap() + RM_CURSOR_SPRITE)
  local sx0, sy0 = spritePos(spr)
  local b0 = spriteBox(spr)
  local n, under, nearest = 0, nil, nil
  for y = 2, 16 do
    for x = 1, 28 do
      local c = cells[y * 32 + x]
      if c.sec ~= MAPSEC_NONE then
        n = n + 1
        local cell = { 8 * x, 8 * y, 8 * x + 7, 8 * y + 7 }
        local cur = { c.sx + b0[1] - sx0, c.sy + b0[2] - sy0, c.sx + b0[3] - sx0, c.sy + b0[4] - sy0 }
        local gap = math.max(box[1] - cur[3], cur[2] - box[4])
        if not nearest or gap < nearest.gap then nearest = { gap = gap, x = x, y = y, box = cur } end
        if overlaps(cell, box) or overlaps(cur, box) then
          under = under or string.format("%s at (%d,%d), cursor %s", entryName(c.sec), x, y, boxText(cur))
        end
      end
    end
  end
  F.L(string.format("  TITLEBOX %s: box %s, %d place cells, nearest (%d,%d) cursor %s, %d px clear", t, boxText(box), n,
    nearest and nearest.x or -1, nearest and nearest.y or -1, nearest and boxText(nearest.box) or "-", nearest and nearest.gap - 1 or -1))
  F.check(t .. ": every place and the cursor on it are clear of the title box", n > 0 and under == nil,
    under or string.format("%d place cells", n))
end

-- The PokeNav header's first plate: the white letter body (colour 1) of the page's name, 52 x 9
-- pixels from the plate's text origin (graphics/pokenav/left_headers/*_map.png, x 4..55, y 7..15).
local PLATES = {
  ["KANTO MAP"] = {
    "#...#..###..#...#.#####..###.....#...#..###..####...",
    "#...#.#...#.##..#...#...#...#....##.##.#...#.#...#..",
    "#..#..#...#.##..#...#...#...#....##.##.#...#.#...#..",
    "#.#...#...#.#.#.#...#...#...#....#.#.#.#...#.#...#..",
    "##....#...#.#.#.#...#...#...#....#.#.#.#...#.#...#..",
    "#.#...#####.#..##...#...#...#....#...#.#####.####...",
    "#..#..#...#.#..##...#...#...#....#...#.#...#.#......",
    "#...#.#...#.#...#...#...#...#....#...#.#...#.#......",
    "#...#.#...#.#...#...#....###.....#...#.#...#.#......",
  },
  ["JOHTO MAP"] = {
    "....#..###..#...#.#####..###.....#...#..###..####...",
    "....#.#...#.#...#...#...#...#....##.##.#...#.#...#..",
    "....#.#...#.#...#...#...#...#....##.##.#...#.#...#..",
    "....#.#...#.#...#...#...#...#....#.#.#.#...#.#...#..",
    "....#.#...#.#####...#...#...#....#.#.#.#...#.#...#..",
    "....#.#...#.#...#...#...#...#....#...#.#####.####...",
    "#...#.#...#.#...#...#...#...#....#...#.#...#.#......",
    "#...#.#...#.#...#...#...#...#....#...#.#...#.#......",
    ".###...###..#...#...#....###.....#...#.#...#.#......",
  },
  ["HOENN MAP"] = {
    "#...#..###..#####.#...#.#...#....#...#..###..####...",
    "#...#.#...#.#.....##..#.##..#....##.##.#...#.#...#..",
    "#...#.#...#.#.....##..#.##..#....##.##.#...#.#...#..",
    "#...#.#...#.#.....#.#.#.#.#.#....#.#.#.#...#.#...#..",
    "#####.#...#.####..#.#.#.#.#.#....#.#.#.#...#.#...#..",
    "#...#.#...#.#.....#..##.#..##....#...#.#####.####...",
    "#...#.#...#.#.....#..##.#..##....#...#.#...#.#......",
    "#...#.#...#.#.....#...#.#...#....#...#.#...#.#......",
    "#...#..###..#####.#...#.#...#....#...#.#...#.#......",
  },
  ["ORANGE IS."] = {
    ".###..####...###..#...#..###..#####...#####..###....",
    "#...#.#...#.#...#.##..#.#...#.#.........#...#...#...",
    "#...#.#...#.#...#.##..#.#.....#.........#...#.......",
    "#...#.#...#.#...#.#.#.#.#.....#.........#...#.......",
    "#...#.#...#.#...#.#.#.#.#.....####......#....###....",
    "#...#.####..#####.#..##.#..##.#.........#.......#...",
    "#...#.#.#...#...#.#..##.#...#.#.........#.......#...",
    "#...#.#..#..#...#.#...#.#...#.#.........#...#...#...",
    ".###..#...#.#...#.#...#..###..#####...#####..###..#.",
  },
}
-- The header slides in from the right and stops with its text origin in this box of screen pixels.
local PLATE_SEARCH = { x0 = 100, x1 = 150, y0 = 0, y1 = 16 }
local function plateAt(img, mask, ox, oy)
  local white = img:getPixel(ox + mask.first[1], oy + mask.first[2]) & 0xFFFFFF
  for r = 1, 9 do
    local row = mask[r]
    for c = 1, #row do
      local isWhite = (img:getPixel(ox + c - 1, oy + r - 1) & 0xFFFFFF) == white
      if isWhite ~= (row:sub(c, c) == "#") then return false end
    end
  end
  return true
end
local function findPlate(img, name)
  local mask = PLATES[name]
  if not mask.first then
    for r = 1, 9 do
      local c = mask[r]:find("#", 1, true)
      if c then mask.first = { c - 1, r - 1 }; break end
    end
  end
  for oy = PLATE_SEARCH.y0, PLATE_SEARCH.y1 do
    for ox = PLATE_SEARCH.x0, PLATE_SEARCH.x1 do
      if plateAt(img, mask, ox, oy) then return ox, oy end
    end
  end
end
local function navPlate(pg, view)
  local img = client.screenshotImage()
  local ox, oy = findPlate(img, pg.plate)
  local seen
  for name in pairs(PLATES) do
    if name ~= pg.plate and findPlate(img, name) then seen = name end
  end
  F.L(string.format("  PLATE %s %s: %s at %s, other plate %s", pg.tag, view, pg.plate, ox and (ox .. "," .. oy) or "none", seen or "none"))
  F.check(string.format("%s nav: the %s header reads %s", pg.tag, view, pg.plate), ox ~= nil and seen == nil,
    seen and ("it reads " .. seen) or (ox and string.format("letters at (%d,%d)", ox, oy)) or "the letters are not on the screen")
end

local function townPage(pg)
  if F.check(pg.tag .. " town: TOWN MAP opens", openTown()) then
    F.check(pg.tag .. " town: TOWN MAP shows the page", F.r8(rmap() + RM_MAP_TYPE) == pg.type)
    F.shot(pg.tag .. "_town")
    local box = townTitle(pg)
    if pg.wide then
      townClear(pg, box)
    elseif pg.tag == "johto" then
      -- The reason the box stays 7 tiles: 10 would cover Ice Path and Dragon's Den.
      for _, c in ipairs({ { 18, 3, "Ice Path" }, { 19, 3, "Dragon's Den" } }) do
        if F.check(string.format("johto town: the cursor reaches %s (%d,%d)", c[3], c[1], c[2]), cursorTo(c[1], c[2])) then
          local cur = spriteBox(F.r32(rmap() + RM_CURSOR_SPRITE))
          F.check("johto town: the cursor on " .. c[3] .. " is clear of the title box", cur ~= nil and not overlaps(cur, box),
            cur and ("cursor " .. boxText(cur) .. ", box " .. boxText(box)) or "no cursor")
          F.shot(string.format("johto_town_%d_%d", c[1], c[2]))
        end
      end
    end
  end
  F.check(pg.tag .. ": back from the TOWN MAP", backToField(pg.tag .. "_town_close"))
end

local function navPage(pg)
  if F.check(pg.tag .. " nav: PokeNav map opens zoomed out", openNav()) then
    F.check(pg.tag .. " nav: PokeNav map shows the page", F.r8(rmap() + RM_MAP_TYPE) == pg.type)
    F.shot(pg.tag .. "_nav")
    navPlate(pg, "full view")
    if F.check(pg.tag .. " nav: PokeNav map zooms in", zoomNav()) then
      F.shot(pg.tag .. "_zoom")
      navPlate(pg, "zoom view")
    end
  end
  F.check(pg.tag .. ": back from the PokeNav", backToField(pg.tag .. "_nav_close"))
end

local function titlePage(pg)
  local w = pg.town
  local function d(n) return n // 100, (n // 10) % 10, n % 10 end
  local gh, gt, go = d(w[1]); local mh, mt, mo = d(w[2])
  if not F.check(pg.tag .. ": warped there", F.warpTo(gh, gt, go, mh, mt, mo, 0, 0, 0, w[1], w[2], pg.tag)) then return end
  backToField(pg.tag .. "_arrive")
  townPage(pg)
  -- Evidence only: the Fly map draws no title box on any page.
  if openFly() then F.shot(pg.tag .. "_fly") end
  backToField(pg.tag .. "_fly_close")
  navPage(pg)
end

-- The Story destination map: its title bar shows the page's title (as the TOWN MAP names the page)
-- and the pinned section's name at x 96; with no pin it shows the details at once under WHERE / WHO.
-- Its hint line names each button with the button's picture.
local STORY_ROW = ROW == "StoryMapTitleCaps" or ROW == "StoryMapHintButtons"
local STORY_HUB = { tag = "hub", title = "WHERE / WHO", region = 0, hub = true }
local HINT_MAP, HINT_INFO, HINT_BACK = "{A} location details   {B} Story", "{A} map   {B} Story", "{B} Story"
local function nameCodes()
  local t, a = {}, rmap() + RM_NAME
  for i = 0, 19 do
    local b = F.r8(a + i)
    if b == 0xFF then break end
    t[#t + 1] = b
  end
  return t
end
-- With the map shown, the cursor and the player icon are drawn over the bars where a pin or the
-- player stands on a top or bottom cell (the Hoenn page's Route 119 cursor reaches the title bar's
-- last three rows); their pixels are left out.
local function storyWindow(id, tag, what, items, widest)
  local w, boxes, notes = window(id), {}, {}
  local view = F.r32(S.sStoryDestinationMap)
  if F.r8(view + VIEW_INFO) == 0 and rmap() then
    for _, s in ipairs({ { RM_CURSOR_SPRITE, "cursor" }, { RM_PLAYER_SPRITE, "player icon" } }) do
      local b = spriteBox(F.r32(rmap() + s[1]))
      if b and overlaps(b, { w.left * 8, w.top * 8, (w.left + w.width) * 8 - 1, (w.top + w.height) * 8 - 1 }) then
        boxes[#boxes + 1] = b; notes[#notes + 1] = s[2] .. " " .. boxText(b) .. " left out"
      end
    end
  end
  local function skip(x, y)
    for _, b in ipairs(boxes) do if x >= b[1] and x <= b[3] and y >= b[2] and y <= b[4] then return true end end
    return false
  end
  local ok, why = G.matches(client.screenshotImage(), w.left * 8, w.top * 8, w.width * 8, w.height * 8, items, skip)
  if ok and #notes > 0 then why = table.concat(notes, ", ") end
  F.check(string.format("%s: the %s reads %s", tag, what, items[1].text), ok, why)
  if widest then
    local right = items[1].x + G.width("small", items[1].text) - 1
    F.check(string.format("%s: the %s ends at x %d, before %d", tag, what, right, widest), right < widest)
  end
end
local function storyTitle(tag, pg, pinned)
  local items = { { font = "small", x = 4, y = 0, text = pg.title } }
  if pinned then items[2] = { font = "small", x = 96, y = 0, codes = nameCodes() } end
  storyWindow(WIN_STORY_TITLE, tag, "title", items, pinned and 96 or nil)
end
local function storyHint(tag, text, widest)
  storyWindow(WIN_STORY_CONTROLS, tag, "hint line", { { font = "small", x = 4, y = 0, text = text } }, widest)
end
local function storyPage(pg)
  local tag = pg.tag .. " story"
  if pg.storyVar then
    local id, value = pg.storyVar[1], pg.storyVar[2]
    local was = F.r16(F.sb3() + S.SaveBlock3.regionVars + (id - 0xA000) * 2)
    var(id, value)
    storyPage({ tag = pg.tag, title = pg.title, type = pg.type, region = pg.region })
    var(id, was)
    return
  end
  if not F.check(tag .. ": Story map opens", openStory(pg)) then backToField(tag .. "_noopen"); return end
  local view = F.r32(S.sStoryDestinationMap)
  local pinned = F.r8(view + VIEW_PINNED) == 1
  F.check(tag .. (pg.hub and ": no pin, the details are shown" or ": the pin is on the page"),
    pg.hub and not pinned and F.r8(view + VIEW_INFO) == 1 or (not pg.hub and pinned and F.r8(rmap() + RM_MAP_TYPE) == pg.type),
    string.format("pinned %s info %d", tostring(pinned), F.r8(view + VIEW_INFO)))
  F.shot(pg.tag .. "_story")
  if ROW == "StoryMapTitleCaps" then storyTitle(tag, pg, pinned) end
  if ROW == "StoryMapHintButtons" then storyHint(tag, pinned and HINT_MAP or HINT_BACK, pinned and 224 - 4 or nil) end
  if pinned then
    F.press("A", 2)
    settle(function() return F.r8(view + VIEW_INFO) == 1 end, 120)
    F.check(tag .. ": A shows the details", F.r8(view + VIEW_INFO) == 1)
    F.shot(pg.tag .. "_story_details")
    if ROW == "StoryMapTitleCaps" then storyTitle(tag .. " details", pg, true) end
    if ROW == "StoryMapHintButtons" then storyHint(tag .. " details", HINT_INFO) end
  end
  F.check(tag .. ": back to the field", backToField(pg.tag .. "_story_close"))
end

F.run(function()
  if not F.check("boots to the hub", F.boot(100)) then F.finish(); return end
  setFlag(FLAG_OPENED_START_MENU); setFlag(SYSTEM_FLAGS); setFlag(FLAG_SYS_POKEDEX_GET); setFlag(FLAG_SYS_POKENAV_GET)
  local opt = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(opt, (F.r16(opt) & ~7) | 3)
  -- Before any intro or badge, no region has started: Story's Kanto objective has no pin (World
  -- Transit).
  if STORY_ROW then backToField("hub_ready"); storyPage(STORY_HUB) end
  F.w8(F.sb2() + S.SaveBlock2.introDoneBits, F.r8(F.sb2() + S.SaveBlock2.introDoneBits) | 7)
  for i = 0, 7 do setFlag(SYSTEM_FLAGS + 0x7 + i); setFlag(FLAG_KANTO_BASE + 0x0B + i); setFlag(FLAG_JOHTO_BASE + 0x3F8 + i) end
  for i = 0x0F, 0x1E do setFlag(SYSTEM_FLAGS + i) end
  for i = 0, 0x13 do setFlag(0xD40 + i) end
  for _ = 1, 10 do if F.ensureFree() then break end F.press("B", 3); F.idle(30) end
  createMon(SPECIES_MEW, 50, { MOVE_FLY })
  F.dbg(); F.sel(7); F.sel(2); F.idle(60); F.bOut(4) -- Flags & Vars > Pokedex Flags All
  for _ = 1, 10 do if F.ensureFree() then break end F.press("B", 3); F.idle(30) end
  F.check("setup: a Mew with Fly leads", F.r8(S.gPartiesCount) >= 1)
  -- The TOWN MAP from the debug menu's give-item spinner, registered to Select from the Bag.
  F.dbg(); F.sel(3); F.sel(0); F.idle(20)
  F.spin(7, 1, 2); F.idle(20); F.press("A", 2); F.idle(60)
  F.bOut(5)
  for _ = 1, 10 do if F.ensureFree() then break end F.press("B", 3); F.idle(30) end
  local slot = F.keyItemSlot(ITEM_TOWN_MAP)
  F.check("setup: the TOWN MAP is in the Bag", slot ~= nil)
  F.press("Start", 2); F.idle(60)
  if F.selectStartIcon(USM_ICO_BAG) then
    F.press("A", 2); F.idle(120)
    F.press("Left", 2); F.idle(40)
    for _ = 1, slot or 0 do F.press("Down", 2); F.idle(14) end
    F.press("A", 2); F.idle(50)
    F.press("Right", 2); F.idle(20)
    F.press("A", 2); F.idle(60)
  end
  backToField("register")

  if STORY_ROW then
    for _, pg in ipairs(TITLE_PAGES) do
      storyPage(pg)
      if F.reportCrash(pg.tag) then break end
    end
    F.finish()
    return
  end
  if ROW == "RegionMapPageTitles" then
    for _, pg in ipairs(TITLE_PAGES) do
      titlePage(pg)
      if F.reportCrash(pg.tag) then break end
    end
    F.finish()
    return
  end
  if ROW == "RegionMapIslandPlacesClear" then
    var(VAR_FOUR_ISLAND, 1) -- past the rival's first scene on Four Island
    for _, pg in ipairs(ISLANDS) do
      islandPage(pg)
      if F.reportCrash(pg.tag) then break end
    end
    F.finish()
    return
  end
  for _, pg in ipairs(PAGES) do
    page(pg)
    if F.reportCrash(pg.tag) then break end
  end
  if ROW == "RegionMapCancelIconGone" then
    F.check(string.format("%d screens read, the button's cell seen on %d and sea on %d", stats.screens, stats.seen, stats.sea),
      stats.screens == 24 and stats.seen == 24 and stats.sea == 24)
  end
  F.finish()
end)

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
  for _ = 1, (0 - F.r8(S.sStoryRegion)) % 3 do F.press("Down", 2); F.idle(40) end
  F.press("A", 2); F.idle(40)
  for _ = 1, page.story == "optional" and 3 or 1 do F.press("Right", 2); F.idle(40) end
  F.press("A", 2)
  return settle(function() return cb2Is(S.CB2_StoryDestinationMap) and rmap() ~= nil end, 300)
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

F.run(function()
  if not F.check("boots to the hub", F.boot(100)) then F.finish(); return end
  setFlag(FLAG_OPENED_START_MENU); setFlag(SYSTEM_FLAGS); setFlag(FLAG_SYS_POKEDEX_GET); setFlag(FLAG_SYS_POKENAV_GET)
  F.w8(F.sb2() + S.SaveBlock2.introDoneBits, F.r8(F.sb2() + S.SaveBlock2.introDoneBits) | 7)
  local opt = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(opt, (F.r16(opt) & ~7) | 3)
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

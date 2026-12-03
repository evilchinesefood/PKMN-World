-- The PokeNav/PokeGear map's zoomed city panel in all three regions and the Sevii Islands.
--
-- Zoom the region map (A on the full view) with the cursor on a city you can fly to and the
-- right-hand panel draws that city's little map, with an animated key naming what the coloured
-- squares are (POKeMON CENTER, MART, GYM...). src/data/region_map/city_map_entries.h only holds
-- the 16 Hoenn towns and cities, so outside Hoenn there is no picture to key.
--
-- Oracle, read from the machine rather than the screen: BG1's 10x10 panel rect either holds a
-- city picture or the blank tile, and the three key sprites are either visible or not. The key
-- must be shown exactly when a picture is shown.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/PokenavCityZoomKey.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "PokenavCityZoomKey")

local FLAG_SYS_POKEMON_GET, FLAG_SYS_POKENAV_GET, FLAG_OPENED_START_MENU = 0x948, 0x94A, 0xDC7
local USM_ICO_POKENAV = 3
-- struct RegionMap offsets
local RM_SEC_NAME, RM_SEC_TYPE, RM_CURSOR_X, RM_CURSOR_Y, RM_ZOOMED = 0x04, 0x02, 0x54, 0x56, 0x78
local MAPSECTYPE_CITY_CANFLY = 2
-- BG1 of sRegionMapBgTemplates: mapBaseIndex 0x1F. DrawCityMap puts the 10x10 picture at (18,6)
-- over a rect filled with tile 0x041.
local BG1_MAP = 0x06000000 + 0x1F * 0x800
local PANEL_X, PANEL_Y, PANEL_W, PANEL_H, BLANK_TILE = 18, 6, 10, 10, 0x041
-- CreateCityZoomTextSprites places the three key sprites at x = 152 + i * 32.
local KEY_X = { 152, 184, 216 }
local SPR_X, SPR_INVISIBLE = 0x20, 0x04

local STOPS = {
  { tag = "hoenn",  warp = { 0,0,0, 0,0,1, 0, 1 } },
  { tag = "johto",  warp = { 0,8,3, 0,0,0, 83, 0 } },
  { tag = "kanto",  warp = { 0,3,7, 0,0,0, 37, 0 } },
  { tag = "sevii",  warp = { 0,3,7, 0,1,2, 37, 12 } },
}

local function flag(id)
  local a = F.sb1() + S.SaveBlock1.flags + id // 8
  F.w8(a, F.r8(a) | (1 << (id % 8)))
end

local function rmap()
  local p = F.r32(S.sRegionMap)
  if p < 0x02000000 or p >= 0x02040000 then return nil end
  return p
end

local function secName()
  local p = rmap(); if not p then return "?" end
  local out = {}
  for i = 0, 19 do
    local c = F.r8(p + RM_SEC_NAME + i)
    if c == 0xFF then break end
    out[#out + 1] = (c >= 0xBB and c <= 0xD4) and string.char(65 + c - 0xBB) or (c == 0 and " ") or "."
  end
  return (table.concat(out):gsub("%s+$", ""))
end

-- LoadCityZoomViewGfx puts the city art at the bottom of BG1's char block, so a drawn city
-- picture is the only thing that can put a tile below the panel's blank tile into the rect.
-- DrawCityMap's own fill is BLANK_TILE and the info window's tiles sit above it. The Hoenn
-- control below fails if that stops being true, so the oracle cannot go quietly stale.
local function panelHasPicture()
  local lowest = 0x3FF
  for y = 0, PANEL_H - 1 do
    for x = 0, PANEL_W - 1 do
      local v = F.r16(BG1_MAP + ((PANEL_Y + y) * 32 + PANEL_X + x) * 2) & 0x3FF
      if v < lowest then lowest = v end
    end
  end
  return lowest < BLANK_TILE, lowest
end

-- The three key sprites, found by the x they are created at. Returns visible count and total.
local function keySprites()
  local shown, found = 0, 0
  for i = 0, S.Sprite.count - 1 do
    local a = S.gSprites + i * S.Sprite.stride
    local fl = F.r8(a + S.Sprite.inUse)
    if (fl & 1) ~= 0 then
      local x = F.rs16(a + SPR_X)
      for _, kx in ipairs(KEY_X) do
        if x == kx then
          found = found + 1
          if (fl & SPR_INVISIBLE) == 0 then shown = shown + 1 end
        end
      end
    end
  end
  return shown, found
end

local function backToField(tag)
  for _ = 1, 40 do
    if F.reportCrash(tag) then return false end
    if F.ow() and F.r8(S.sGlobalScriptContextStatus) == 2 and F.r32(S.sUsmMemory) == 0 then
      F.idle(20)
      if F.ow() then return true end
    end
    F.press("B", 2); F.idle(30)
  end
  F.shot(tag .. "_nofield")
  return false
end

local function openZoomedMap(tag)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_POKENAV) then F.L("  " .. tag .. ": no PokeNav icon"); return false end
  F.press("A", 2); F.idle(240)
  F.press("A", 2); F.idle(180)              -- MAP option -> full view
  for _ = 1, 14 do
    local p = rmap()
    if p and F.r8(p + RM_ZOOMED) == 1 then F.idle(90); return true end
    if F.reportCrash(tag .. "_zoom") then return false end
    F.press("A", 2); F.idle(90)
  end
  return false
end

local function checkPanel(tag)
  local p = rmap()
  if not p then F.check(tag .. ": the region map is live", false); return end
  local city = F.r8(p + RM_SEC_TYPE) == MAPSECTYPE_CITY_CANFLY
  local picture, lowest = panelHasPicture()
  local shown, found = keySprites()
  F.L(string.format("  %s: cursor on %s canfly=%s picture=%s (lowest tile %03X) key=%d/%d",
    tag, secName(), tostring(city), tostring(picture), lowest, shown, found))
  F.shot(tag)
  if not city then
    F.L("  " .. tag .. ": cursor is not on a flyable city, panel not judged")
    return picture
  end
  F.check(tag .. ": the city zoom key is shown only when a city picture is drawn",
    (shown > 0) == picture,
    string.format("key %d/%d visible, picture %s (lowest tile %03X)", shown, found,
      tostring(picture), lowest))
  return picture
end

F.run(function()
  assert(F.boot(100), "Fresh game did not boot")
  flag(FLAG_OPENED_START_MENU); flag(FLAG_SYS_POKEMON_GET); flag(FLAG_SYS_POKENAV_GET)
  F.w8(F.sb2() + S.SaveBlock2.introDoneBits, F.r8(F.sb2() + S.SaveBlock2.introDoneBits) | 7)
  for _ = 1, 10 do if F.ensureFree() then break end F.press("B", 3); F.idle(30) end

  for _, stop in ipairs(STOPS) do
    local w = stop.warp
    if not F.warpTo(w[1], w[2], w[3], w[4], w[5], w[6], 0, 0, 0, w[7], w[8], stop.tag) then
      F.L("  SKIP " .. stop.tag .. ": warp did not land")
    else
      backToField(stop.tag .. "_arrive")
      F.ensureFree()
      if not F.check(stop.tag .. ": the PokeNav map opens zoomed", openZoomedMap(stop.tag)) then
        backToField(stop.tag .. "_open")
      else
        local drew = checkPanel(stop.tag .. "_city")
        if stop.tag == "hoenn" then
          -- Control for the oracle: Hoenn has city art, so the panel must read as drawn.
          F.check("hoenn: the zoomed panel does draw a city picture", drew)
        end
        -- leave the city for a route and come back; the panel must not keep stale art either
        for _ = 1, 3 do F.press("Down", 3); F.idle(16) end
        F.idle(60)
        checkPanel(stop.tag .. "_off")
        for _ = 1, 3 do F.press("Up", 3); F.idle(16) end
        F.idle(60)
        checkPanel(stop.tag .. "_back")
        F.check(stop.tag .. ": the map closes back to the field", backToField(stop.tag .. "_close"))
      end
    end
  end
  F.finish()
end)

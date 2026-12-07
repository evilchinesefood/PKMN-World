-- The wall-mounted Town Map (the TOWN MAP key item's screen, src/field_region_map.c) in every
-- region the merge draws a map for: Hoenn, Johto, Kanto, the Sevii Islands and the Region Hub.
-- No suite had opened this screen at all; RegionMapAnywhereStress covers the Story, Fly and
-- PokeNav maps only.
--
-- At each stop the suite opens the map with real input (the registered key item, or the Bag's
-- Key Items pocket), then:
--   * checks the region map drawn is the one that region uses;
--   * reads the cursor off the screen against its OAM frame and palette: drawn whole, and every
--     pixel of its white bracket touching its dark outline (#1177);
--   * sweeps the cursor over every one of the 28x15 cells and reads the map section the screen
--     reports, so a cell that names a location from another region is caught wherever it hides;
--   * checks the cursor stops at all four corners;
--   * captures the title window's tiles out of VRAM, so Hoenn, Johto and Kanto must each draw a
--     different word;
--   * mashes every button that does not close the screen, then closes with B;
--   * checks the field comes back settled with no crash and the heap as it found it.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/TownMapScreenStress.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "TownMapScreenStress")

local ITEM_TOWN_MAP = 713
local FLAG_SYS_POKEMON_GET, FLAG_OPENED_START_MENU = 0x948, 0xDC7
local USM_ICO_BAG = 2
local MAPCURSOR_X_MIN, MAPCURSOR_X_MAX = 1, 28
local MAPCURSOR_Y_MIN, MAPCURSOR_Y_MAX = 2, 16
-- enum RegionMapType
local RM_HOENN, RM_KANTO, RM_SEVII123, RM_JOHTO = 0, 1, 2, 5
-- struct RegionMap offsets (include/region_map.h)
local RM_SEC_ID, RM_SEC_NAME, RM_CURSOR_SPRITE = 0x00, 0x04, 0x1C
local RM_CURSOR_X, RM_CURSOR_Y, RM_MAP_TYPE = 0x54, 0x56, 0x84
-- MAPSEC id blocks (include/constants/region_map_sections.h)
local KANTO_FIRST, KANTO_LAST = 88, 191      -- MAPSEC_PALLET_TOWN .. below MAPSEC_SPECIAL_AREA
local JOHTO_FIRST, JOHTO_LAST = 209, 265     -- MAPSEC_NEW_BARK_TOWN .. MAPSEC_JOHTO_INDIGO_PLATEAU
local MAPSEC_NONE = 267       -- MAPSEC_WORLD_TRANSIT was appended ahead of it
-- WIN_TITLE is window 1 on BG0 (charBaseIndex 0) at baseBlock 25, 7x2 tiles.
local TITLE_TILE, TITLE_TILES = 25, 14
local VRAM_BG0 = 0x06000000
local OAM, OBJ_TILES, OBJ_PLTT = 0x07000000, 0x06010000, 0x05000200

local STOPS = {
  { tag = "hub",        warp = nil,                      mapType = RM_HOENN,    region = "hoenn" },
  { tag = "oldale",     warp = { 0,0,0, 0,0,1, 0, 1 },   mapType = RM_HOENN,    region = "hoenn" },
  { tag = "goldenrod",  warp = { 0,8,3, 0,0,0, 83, 0 },  mapType = RM_JOHTO,    region = "johto" },
  { tag = "pallet",     warp = { 0,3,7, 0,0,0, 37, 0 },  mapType = RM_KANTO,    region = "kanto" },
  { tag = "one_island", warp = { 0,3,7, 0,1,2, 37, 12 }, mapType = RM_SEVII123, region = "kanto" },
}

local function regionOf(id)
  if id >= KANTO_FIRST and id <= KANTO_LAST then return "kanto" end
  if id >= JOHTO_FIRST and id <= JOHTO_LAST then return "johto" end
  return "hoenn"
end

local function flag(id)
  local a = F.sb1() + S.SaveBlock1.flags + id // 8
  F.w8(a, F.r8(a) | (1 << (id % 8)))
end

-- Free bytes in the malloc arena, walked the same way RegionMapAnywhereStress walks it.
local function heap()
  local p, total = S.gHeap, 0
  for _ = 1, 1024 do
    assert(p >= S.gHeap and p < S.gHeap + 0x1c500, "heap link outside arena")
    assert(F.r16(p + 2) == 0xa3a3, "heap guard corrupted")
    if F.r16(p) & 1 ~= 0 then total = total + (F.r32(p + 4) & 0x3ffff) end
    p = F.r32(p + 12); if p == S.gHeap then return total end
  end
  error("heap chain does not terminate")
end

local seed = 1407
local function mash(frames, keys)
  for i = 1, frames do
    seed = (seed * 1103515245 + 12345) % 2147483648
    if i % 2 == 0 then joypad.set({ [keys[seed % #keys + 1]] = true }) else joypad.set({}) end
    emu.frameadvance()
  end
end
-- Everything except A and B, which close the screen.
local HOLD_KEYS = { "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }

local function rmap()
  local p = F.r32(S.sRegionMap)
  if p < 0x02000000 or p >= 0x02040000 then return nil end
  return p
end

-- The screen is live when the overworld callback is gone and the region map struct reads sane.
local function mapLive()
  if F.ow() then return nil end
  local p = rmap()
  if not p then return nil end
  if F.r8(p + RM_MAP_TYPE) > RM_JOHTO then return nil end
  local x, y = F.r16(p + RM_CURSOR_X), F.r16(p + RM_CURSOR_Y)
  if x < MAPCURSOR_X_MIN or x > MAPCURSOR_X_MAX then return nil end
  if y < MAPCURSOR_Y_MIN or y > MAPCURSOR_Y_MAX then return nil end
  return p
end

local function secName()
  local p = rmap(); if not p then return "?" end
  local out = {}
  for i = 0, 19 do
    local c = F.r8(p + RM_SEC_NAME + i)
    if c == 0xFF then break end
    out[#out + 1] = (c >= 0xBB and c <= 0xD4) and string.char(65 + c - 0xBB)
      or (c == 0x00 and " ")
      or (c >= 0xA1 and c <= 0xAA) and string.char(48 + c - 0xA1)
      or "."
  end
  return (table.concat(out):gsub("%s+$", ""))
end

-- The cursor as drawn (#1177): its hardware OAM entry (found by the sprite's 16x16 corner and
-- palette), every opaque pixel of that frame decoded from OBJ VRAM and palette RAM, and the same
-- pixel on screen. Counts the opaque pixels, those drawn in their own colour, the white bracket
-- pixels, and the white pixels that touch a dark one (every channel under half) in the frame.
local function cursorAsDrawn()
  local s = F.r32(rmap() + RM_CURSOR_SPRITE)
  local x0, y0, pal = F.rs16(s + 0x20) - 8, F.rs16(s + 0x22) - 8, F.r16(s + 4) >> 12
  local entry
  for i = 0, 127 do
    local a0, a1, a2 = F.r16(OAM + i * 8), F.r16(OAM + i * 8 + 2), F.r16(OAM + i * 8 + 4)
    if (a0 & 0x300) ~= 0x200 and (a0 & 0xFF) == (y0 & 0xFF) and (a1 & 0x1FF) == (x0 & 0x1FF) and (a2 >> 12) == pal then
      entry = a2
      break
    end
  end
  if not entry then return nil end
  local img, colour = client.screenshotImage(), {}
  local n = { opaque = 0, drawn = 0, white = 0, outlined = 0 }
  for k = 0, 255 do
    local px, py = k % 16, k // 16
    local tile = (entry & 0x3FF) + (py // 8) * 2 + px // 8
    local byte = F.r8(OBJ_TILES + tile * 32 + (py % 8) * 4 + (px % 8) // 2)
    local idx = px % 2 == 0 and (byte & 0xF) or (byte >> 4)
    if idx ~= 0 then
      local c, p = F.r16(OBJ_PLTT + pal * 32 + idx * 2), img:getPixel(x0 + px, y0 + py)
      colour[k] = c
      n.opaque = n.opaque + 1
      if (c & 31) == ((p >> 19) & 31) and ((c >> 5) & 31) == ((p >> 11) & 31) and ((c >> 10) & 31) == ((p >> 3) & 31) then
        n.drawn = n.drawn + 1
      end
    end
  end
  local function dark(c) return c and (c & 31) < 16 and ((c >> 5) & 31) < 16 and ((c >> 10) & 31) < 16 end
  for k, c in pairs(colour) do
    if c & 0x7FFF == 0x7FFF then
      n.white = n.white + 1
      local touches = false
      for j = 0, 8 do
        local x, y = k % 16 + j % 3 - 1, k // 16 + j // 3 - 1
        if x >= 0 and x < 16 and y >= 0 and y < 16 and dark(colour[y * 16 + x]) then touches = true end
      end
      n.outlined = n.outlined + (touches and 1 or 0)
    end
  end
  return n
end

-- Fingerprint of the title window's drawn tiles. Two stops whose headers read the same word
-- hash the same; two that read different words do not.
local function titleHash()
  local h = 5381
  for i = 0, TITLE_TILES * 32 - 1 do
    h = (h * 33 + F.r8(VRAM_BG0 + TITLE_TILE * 32 + i)) % 0x100000000
  end
  return h
end

local function backToField(tag)
  for _ = 1, 50 do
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

-- EventScript_RegionMap prints "{PLAYER} took a closer look at the {REGION} region map." first,
-- so the field still owns the screen until that message is answered. A is safe while it does:
-- the script holds the player with lockall.
local function waitForMap(tag, tries)
  for _ = 1, tries do
    if mapLive() then return true end
    if F.reportCrash(tag) then return false end
    if F.ow() then F.press("A", 2) end
    F.idle(4)
  end
  return false
end

-- Open the TOWN MAP. Preferred path is the registered key item (Select on the field); the Bag's
-- Key Items pocket is the fallback so a profile with no registration still plays the screen.
local function openTownMap(tag)
  F.press("Select", 2)
  if waitForMap(tag .. "_select", 60) then return true end
  backToField(tag .. "_select_reset")
  local slot = F.keyItemSlot(ITEM_TOWN_MAP)
  if slot < 0 then F.L("  " .. tag .. ": no TOWN MAP in the Key Items pocket"); return false end
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_BAG) then F.L("  " .. tag .. ": no Bag icon"); return false end
  F.press("A", 2); F.idle(120)
  F.press("Left", 2); F.idle(40)            -- Items -> Key Items (pockets wrap)
  for _ = 1, slot do F.press("Down", 2); F.idle(14) end
  F.press("A", 2); F.idle(50)               -- Use | Register / Cancel, "Use" is the open cursor
  F.press("A", 2)
  return waitForMap(tag .. "_bag", 160)
end

local function cursor()
  local p = rmap()
  return F.r16(p + RM_CURSOR_X), F.r16(p + RM_CURSOR_Y)
end

local function nudge(dir)
  F.press(dir, 3); F.idle(9)
end

-- Walk every cell of the map and report the ones whose MAPSEC belongs to another region.
local function sweep(tag, wantRegion)
  for _ = 1, 20 do nudge("Up") end
  for _ = 1, 32 do nudge("Left") end
  F.idle(20)
  local foreign, seen, cells = {}, {}, 0
  for row = 0, MAPCURSOR_Y_MAX - MAPCURSOR_Y_MIN do
    local dir = (row % 2 == 0) and "Right" or "Left"
    for col = 0, MAPCURSOR_X_MAX - MAPCURSOR_X_MIN do
      local p = rmap()
      if not p then return nil end
      local id = F.r16(p + RM_SEC_ID)
      local x, y = cursor()
      cells = cells + 1
      if id ~= MAPSEC_NONE and regionOf(id) ~= wantRegion and not seen[id] then
        seen[id] = true
        foreign[#foreign + 1] = string.format("(%d,%d) id=%d %s [%s]", x, y, id, regionOf(id), secName())
      end
      if col < MAPCURSOR_X_MAX - MAPCURSOR_X_MIN then nudge(dir) end
    end
    if row < MAPCURSOR_Y_MAX - MAPCURSOR_Y_MIN then nudge("Down") end
  end
  F.L(string.format("  %s: swept %d cells", tag, cells))
  return foreign
end

local CORNERS = {
  { "topleft",     { "Up", "Left" },    MAPCURSOR_X_MIN, MAPCURSOR_Y_MIN },
  { "topright",    { "Up", "Right" },   MAPCURSOR_X_MAX, MAPCURSOR_Y_MIN },
  { "bottomright", { "Down", "Right" }, MAPCURSOR_X_MAX, MAPCURSOR_Y_MAX },
  { "bottomleft",  { "Down", "Left" },  MAPCURSOR_X_MIN, MAPCURSOR_Y_MAX },
}

local titles = {}

local function playStop(stop)
  local tag = stop.tag
  local before = heap()
  if not F.check(tag .. ": the TOWN MAP screen opens", openTownMap(tag)) then
    backToField(tag .. "_open"); return
  end
  F.idle(60)
  local p = rmap()
  F.check(string.format("%s: the map drawn is region map type %d", tag, stop.mapType),
    F.r8(p + RM_MAP_TYPE) == stop.mapType, string.format("got %d", F.r8(p + RM_MAP_TYPE)))
  F.shot(tag .. "_open")
  -- The frame can change on an animation step between the OAM read and the screen, so read again.
  local drawn
  for _ = 1, 3 do
    drawn = cursorAsDrawn()
    if drawn and drawn.drawn == drawn.opaque then break end
    F.idle(1)
  end
  F.check(tag .. ": the cursor is drawn whole, its white bracket outlined in a dark colour",
    drawn and drawn.white > 0 and drawn.drawn == drawn.opaque and drawn.outlined == drawn.white,
    drawn and string.format("%d/%d pixels drawn, %d of %d white pixels touch a dark one", drawn.drawn,
      drawn.opaque, drawn.outlined, drawn.white) or "no OAM entry")
  titles[tag] = titleHash()
  F.L(string.format("  %s: title hash %08X, cursor on %s", tag, titles[tag], secName()))

  local foreign = sweep(tag, stop.region)
  if foreign == nil then
    F.check(tag .. ": the screen stayed up for the cell sweep", false)
  else
    for _, line in ipairs(foreign) do F.L("  FOREIGN " .. tag .. " " .. line) end
    F.check(string.format("%s: every cell of the %s map names a %s location",
      tag, stop.region, stop.region), #foreign == 0, table.concat(foreign, "; "))
  end

  for _, c in ipairs(CORNERS) do
    local name, keys, wantX, wantY = c[1], c[2], c[3], c[4]
    for _ = 1, 20 do nudge(keys[1]) end
    for _ = 1, 32 do nudge(keys[2]) end
    F.idle(20)
    local x, y = cursor()
    F.check(string.format("%s: the cursor stops at the %s corner", tag, name),
      x == wantX and y == wantY, string.format("(%d,%d) want (%d,%d)", x, y, wantX, wantY))
    F.shot(tag .. "_" .. name)
    if F.reportCrash(tag .. "_" .. name) then return end
  end

  mash(300, HOLD_KEYS)
  local live = mapLive()
  F.check(tag .. ": the screen survives a button mash", live ~= nil)
  if live then F.shot(tag .. "_mashed") end
  F.press("B", 2)
  F.check(tag .. ": B returns to the field", backToField(tag .. "_close"))
  local after = heap()
  F.check(tag .. ": the screen leaves the heap as it found it", after == before,
    string.format("%d -> %d", before, after))

  -- Reopen and mash straight through the fade in and out.
  if openTownMap(tag .. "_re") then
    mash(90, { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" })
    F.check(tag .. ": a mashed open and close returns to the field", backToField(tag .. "_remash"))
    F.check(tag .. ": the mashed round leaves the heap as it found it", heap() == before,
      string.format("%d -> %d", before, heap()))
  end
end

F.run(function()
  assert(F.boot(100), "Fresh game did not boot")
  flag(FLAG_OPENED_START_MENU)
  flag(FLAG_SYS_POKEMON_GET)
  F.w8(F.sb2() + S.SaveBlock2.introDoneBits, F.r8(F.sb2() + S.SaveBlock2.introDoneBits) | 7)
  -- Give X -> Give item XYZ -> item 713 (the spinner starts at 1, so 7/1/2 yields 713).
  F.dbg(); F.sel(3); F.sel(0); F.idle(20)
  F.spin(7, 1, 2); F.idle(20); F.press("A", 2); F.idle(60)
  F.bOut(5)
  for _ = 1, 10 do if F.ensureFree() then break end F.press("B", 3); F.idle(30) end
  local slot = F.keyItemSlot(ITEM_TOWN_MAP)
  if not F.check("the TOWN MAP is in the Key Items pocket", slot >= 0, "slot " .. slot) then
    F.finish(); return
  end

  -- Register it once so every stop can open the screen with one Select press.
  F.press("Start", 2); F.idle(60)
  if F.selectStartIcon(USM_ICO_BAG) then
    F.press("A", 2); F.idle(120)
    F.press("Left", 2); F.idle(40)
    for _ = 1, slot do F.press("Down", 2); F.idle(14) end
    F.press("A", 2); F.idle(50)
    F.shot("register_menu")
    F.press("Right", 2); F.idle(20)         -- Use | Register sit side by side
    F.press("A", 2); F.idle(60)
  end
  for _ = 1, 10 do if F.ensureFree() then break end F.press("B", 3); F.idle(30) end

  for _, stop in ipairs(STOPS) do
    local arrived = true
    if stop.warp then
      local w = stop.warp
      arrived = F.warpTo(w[1], w[2], w[3], w[4], w[5], w[6], 0, 0, 0, w[7], w[8], stop.tag)
      if arrived then backToField(stop.tag .. "_arrive") end
    end
    if not arrived then
      F.L("  SKIP " .. stop.tag .. ": warp did not land")
    else
      F.ensureFree()
      playStop(stop)
    end
  end

  -- Each region's map names itself in the title window.
  if titles.oldale and titles.goldenrod and titles.pallet then
    F.check("the Hoenn, Johto and Kanto maps draw three different headers",
      titles.oldale ~= titles.goldenrod and titles.goldenrod ~= titles.pallet
        and titles.oldale ~= titles.pallet,
      string.format("hoenn %08X johto %08X kanto %08X", titles.oldale, titles.goldenrod, titles.pallet))
  end
  F.finish()
end)

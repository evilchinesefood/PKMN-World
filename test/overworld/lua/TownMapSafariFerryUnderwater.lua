-- The TOWN MAP key item's screen opened from the places a player cannot simply walk out of:
-- afloat on the S.S. AQUA, inside the Magnet Train's Goldenrod station, underwater off Route 124,
-- in the Battle Frontier, and inside all three Safari Zones (Hoenn's, Kanto's FRLG zone and
-- Johto's HGSS zone). TownMapScreenStress plays the same screen in the Hub, Hoenn, Johto, Kanto
-- and the Sevii Islands; RegionMapAnywhereStress plays the Story, Fly and PokeNav maps from odd
-- places but never this screen, and leaves every vessel out. Nothing had opened the TOWN MAP in a
-- step-limited zone or on a moving one.
--
-- At each stop, with the TOWN MAP registered to Select, the suite opens the screen with real
-- input and checks four things a player would see:
--   * the screen opens at all, and the map drawn is the one that place's region uses;
--   * the cursor opens on the map section the map the player is standing on declares, so the
--     screen says where the player is rather than where it was last left;
--   * the cursor still reaches all four corners and survives a button mash;
--   * B returns a settled field with no crash screen and the heap exactly as it was.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/TownMapSafariFerryUnderwater.lua <rom>
--      --out <dir> --timeout 1800

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "TownMapSafariFerryUnderwater")

local ITEM_TOWN_MAP = 713
local FLAG_SYS_POKEMON_GET, FLAG_OPENED_START_MENU = 0x948, 0xDC7
local USM_ICO_BAG = 2
local MAPCURSOR_X_MIN, MAPCURSOR_X_MAX = 1, 28
local MAPCURSOR_Y_MIN, MAPCURSOR_Y_MAX = 2, 16
-- enum RegionMapType
local RM_HOENN, RM_KANTO, RM_JOHTO = 0, 1, 5
-- struct RegionMap offsets (include/region_map.h)
local RM_SEC_ID, RM_SEC_NAME = 0x00, 0x04
local RM_CURSOR_X, RM_CURSOR_Y, RM_MAP_TYPE = 0x54, 0x56, 0x84
local MAPSEC_NONE = 266

-- group, num, warp, the region map the place belongs to, and the MAPSEC its own map.json declares.
local STOPS = {
  { tag = "ss_aqua",      warp = { 95,  0, 0 }, mapType = RM_JOHTO, sec = 257, secName = "S.S. AQUA" },
  { tag = "train_statn",  warp = { 84, 23, 0 }, mapType = RM_JOHTO, sec = 225, secName = "GOLDENROD CITY" },
  -- Underwater is deliberately NOT its own cell: CorrectSpecialMapSecId maps every
  -- MAPSEC_UNDERWATER_* onto the surface route above it, so the screen must say ROUTE 124.
  { tag = "underwater",   warp = {  0, 50, 0 }, mapType = RM_HOENN, sec = 39,  secName = "ROUTE 124" },
  { tag = "frontier",     warp = { 26,  4, 0 }, mapType = RM_HOENN, sec = 58,  secName = "BATTLE FRONTIER" },
  { tag = "safari_hoenn", warp = { 26,  3, 0 }, mapType = RM_HOENN, sec = 57,  secName = "SAFARI ZONE" },
  { tag = "safari_kanto", warp = { 35, 63, 0 }, mapType = RM_KANTO, sec = 136, secName = "SAFARI ZONE" },
  { tag = "safari_johto", warp = { 96,  6, 0 }, mapType = RM_JOHTO, sec = 258, secName = "SAFARI ZONE GATE" },
}

local function flag(id)
  local a = F.sb1() + S.SaveBlock1.flags + id // 8
  F.w8(a, F.r8(a) | (1 << (id % 8)))
end
local function dg(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end

local function heap()
  local p, total = S.gHeap, 0
  for _ = 1, 1024 do
    if p < S.gHeap or p >= S.gHeap + 0x1c500 then return -1 end
    if F.r16(p + 2) ~= 0xa3a3 then return -2 end
    if F.r16(p) & 1 ~= 0 then total = total + (F.r32(p + 4) & 0x3ffff) end
    p = F.r32(p + 12); if p == S.gHeap then return total end
  end
  return -3
end

local seed = tonumber(os.getenv("PW_TMSFU_SEED") or "") or 90413
local function mash(frames, keys)
  for i = 1, frames do
    seed = (seed * 1103515245 + 12345) % 2147483648
    if i % 2 == 0 then joypad.set({ [keys[seed % #keys + 1]] = true }) else joypad.set({}) end
    emu.frameadvance()
  end
end
local HOLD_KEYS = { "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }

local function rmap()
  local p = F.r32(S.sRegionMap)
  if p < 0x02000000 or p >= 0x02040000 then return nil end
  return p
end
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
      or (c == 0xAD and ".")
      or "~"
  end
  return (table.concat(out):gsub("%s+$", ""))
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

local function waitForMap(tag, tries)
  for _ = 1, tries do
    if mapLive() then return true end
    if F.reportCrash(tag) then return false end
    if F.ow() then F.press("A", 2) end
    F.idle(4)
  end
  return false
end

local function openTownMap(tag)
  F.press("Select", 2)
  if waitForMap(tag .. "_select", 60) then return true end
  backToField(tag .. "_select_reset")
  local slot = F.keyItemSlot(ITEM_TOWN_MAP)
  if slot < 0 then F.L("  " .. tag .. ": no TOWN MAP in the Key Items pocket"); return false end
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_BAG) then F.L("  " .. tag .. ": no Bag icon"); return false end
  F.press("A", 2); F.idle(120)
  F.press("Left", 2); F.idle(40)
  for _ = 1, slot do F.press("Down", 2); F.idle(14) end
  F.press("A", 2); F.idle(50)
  F.press("A", 2)
  return waitForMap(tag .. "_bag", 160)
end

local function cursor()
  local p = rmap()
  return F.r16(p + RM_CURSOR_X), F.r16(p + RM_CURSOR_Y)
end
local function nudge(dir) F.press(dir, 3); F.idle(9) end

local CORNERS = {
  { "topleft",     { "Up", "Left" },    MAPCURSOR_X_MIN, MAPCURSOR_Y_MIN },
  { "topright",    { "Up", "Right" },   MAPCURSOR_X_MAX, MAPCURSOR_Y_MIN },
  { "bottomright", { "Down", "Right" }, MAPCURSOR_X_MAX, MAPCURSOR_Y_MAX },
  { "bottomleft",  { "Down", "Left" },  MAPCURSOR_X_MIN, MAPCURSOR_Y_MAX },
}

local function playStop(stop)
  local tag = stop.tag
  local before = heap()
  if not F.check(tag .. ": the TOWN MAP screen opens", openTownMap(tag), where()) then
    backToField(tag .. "_open"); return
  end
  F.idle(60)
  local p = rmap()
  local drawn, id, name = F.r8(p + RM_MAP_TYPE), F.r16(p + RM_SEC_ID), secName()
  local cx, cy = cursor()
  F.shot(tag .. "_open")
  F.L(string.format("  %s: region map %d, cursor (%d,%d) on id=%d %q", tag, drawn, cx, cy, id, name))
  F.check(string.format("%s: the map drawn is region map type %d", tag, stop.mapType),
    drawn == stop.mapType, "got " .. drawn)
  F.check(string.format("%s: the screen opens on the section this map declares (%s)", tag, stop.secName),
    id == stop.sec, string.format("got id=%d %q, want id=%d", id, name, stop.sec))
  F.check(tag .. ": the section under the cursor is named", id == MAPSEC_NONE or #name > 0,
    string.format("id=%d name=%q", id, name))

  for _, c in ipairs(CORNERS) do
    local cname, keys, wantX, wantY = c[1], c[2], c[3], c[4]
    for _ = 1, 20 do nudge(keys[1]) end
    for _ = 1, 32 do nudge(keys[2]) end
    F.idle(20)
    local x, y = cursor()
    F.check(string.format("%s: the cursor stops at the %s corner", tag, cname),
      x == wantX and y == wantY, string.format("(%d,%d) want (%d,%d)", x, y, wantX, wantY))
    if F.reportCrash(tag .. "_" .. cname) then return end
  end
  F.shot(tag .. "_corners")

  mash(300, HOLD_KEYS)
  local live = mapLive()
  F.check(tag .. ": the screen survives a button mash", live ~= nil)
  if live then F.shot(tag .. "_mashed") end
  F.press("B", 2)
  F.check(tag .. ": B returns to the field", backToField(tag .. "_close"), where())
  local after = heap()
  F.check(tag .. ": the screen leaves the heap as it found it", after == before,
    string.format("%d -> %d", before, after))
  -- Not ensureFree: it proves control with a Left/Right step, which reports "stuck" in a
  -- one-tile corridor and on the walled tile a debug warp lands on underwater
  -- (test/overworld/README.md section 5). Read the lock instead.
  F.check(tag .. ": the field has control back on the same map",
    F.ow() and F.r8(S.sLockFieldControls) == 0 and F.grp() == stop.warp[1] and F.mapn() == stop.warp[2],
    where() .. " lock=" .. F.r8(S.sLockFieldControls))
end

F.run(function()
  assert(F.boot(100), "Fresh game did not boot")
  flag(FLAG_OPENED_START_MENU)
  flag(FLAG_SYS_POKEMON_GET)
  F.w8(F.sb2() + S.SaveBlock2.introDoneBits, F.r8(F.sb2() + S.SaveBlock2.introDoneBits) | 7)
  F.dbg(); F.sel(3); F.sel(0); F.idle(20)
  F.spin(7, 1, 2); F.idle(20); F.press("A", 2); F.idle(60)
  F.bOut(5)
  for _ = 1, 10 do if F.ensureFree() then break end F.press("B", 3); F.idle(30) end
  local slot = F.keyItemSlot(ITEM_TOWN_MAP)
  if not F.check("the TOWN MAP is in the Key Items pocket", slot >= 0, "slot " .. slot) then
    F.finish(); return
  end
  F.press("Start", 2); F.idle(60)
  if F.selectStartIcon(USM_ICO_BAG) then
    F.press("A", 2); F.idle(120)
    F.press("Left", 2); F.idle(40)
    for _ = 1, slot do F.press("Down", 2); F.idle(14) end
    F.press("A", 2); F.idle(50)
    F.press("Right", 2); F.idle(20)
    F.press("A", 2); F.idle(60)
  end
  for _ = 1, 10 do if F.ensureFree() then break end F.press("B", 3); F.idle(30) end

  for _, stop in ipairs(STOPS) do
    local w = stop.warp
    local gh, gt, go = dg(w[1]); local mh, mt, mo = dg(w[2]); local wh, wt, wo = dg(w[3])
    if F.warpTo(gh, gt, go, mh, mt, mo, wh, wt, wo, w[1], w[2], stop.tag) then
      backToField(stop.tag .. "_arrive")
      F.shot(stop.tag .. "_arrived")
      playStop(stop)
    else
      F.check(stop.tag .. ": the warp landed", false, where())
    end
  end
  F.finish()
end)

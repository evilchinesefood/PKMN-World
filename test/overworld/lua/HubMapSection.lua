-- The World Transit hub's first floor must read as the off-map special area its second floor
-- already is, not as the S.S. Tidal.
--
-- RegionHub is tagged MAPSEC_DYNAMIC, the section Emerald gives the ferry and the link rooms: places
-- reached through a dynamic warp, which name themselves FERRY and locate the player by the warp
-- they were entered from. The hub is entered by script warps and has no place on any region map
-- (RegionHub_2F was MAPSEC_SPECIAL_AREA, the section for region-agnostic rooms; pass 18 moved both
-- floors to MAPSEC_WORLD_TRANSIT, see SaveWindowHubLocation.lua). On 1F that shows as:
--
--   * the save window (Start > SAVE) names the location FERRY;
--   * the TOWN MAP draws Hoenn's map (every hub section reads as Hoenn) and then places the player
--     by SaveBlock1.dynamicWarp (InitMapBasedOnPlayerLocation, src/region_map.c), which only an
--     elevator ride writes. A Kanto or Johto player who rode the Celadon store's elevator is drawn
--     at Celadon's Kanto coordinates on Hoenn's map, under "CELADON CITY".
--
-- On both floors the TOWN MAP also draws the player's icon in the frame's top-left corner, the
-- cursor cell an off-map section falls back to. The event islands, which are off the map the same
-- way, draw no icon (IsEventIslandMapSecId).
--
-- Each case crosses into a region through its hub attendant (real input), walks into the city's
-- department store from the street, rides into its elevator and back out on foot where the store's
-- elevator is a warp tile (Celadon, Lilycove; Goldenrod's is a script trigger), opens the TOWN MAP
-- there as the control, then returns to the hub with the script `warp` the train and the Hub Pass
-- use and opens it again on 1F and on 2F through the registered key item. In the hub the section
-- under the player's cursor must belong to the map drawn (or be none) and no player icon may be
-- drawn. The save window's location line must read the same on 1F as on 2F.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/HubMapSection.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "HubMapSection"
local F = require("lib").new(S, CASE)

local HUB = 100
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local FLAG_SYS_POKEMON_GET = 0x948
local USM_ICO_SAVE = 7
local ITEM_TOWN_MAP = 713
local SPECIES_ZIGZAGOON, MOVE_TACKLE = 288, 33
-- enum RegionMapType and struct RegionMap offsets (include/region_map.h), as TownMapScreenStress.
local RM_HOENN, RM_KANTO, RM_SEVII123, RM_SEVII45, RM_SEVII67, RM_JOHTO = 0, 1, 2, 3, 4, 5
local RM_SEC_ID, RM_SEC_NAME, RM_PLAYER_ICON = 0x00, 0x04, 0x20
local RM_CURSOR_X, RM_CURSOR_Y, RM_MAP_TYPE = 0x54, 0x56, 0x84
local KANTO_FIRST, KANTO_LAST = 88, 191
local JOHTO_FIRST, JOHTO_LAST = 209, 265
local MAPSEC_NONE = 267       -- MAPSEC_WORLD_TRANSIT was appended ahead of it

-- Each region's department store: the city tile below its front door, the store's 1F, and where
-- the elevator is a warp tile, the tile below its door and the elevator.
local REGIONS = {
  { tag = "kanto", id = 1, x = 11, mapType = RM_KANTO, city = { 37, 6, 11, 15 }, store = { 44, 0 }, below = { 6, 2 }, elevator = { 44, 6 } },
  { tag = "johto", id = 2, x = 16, mapType = RM_JOHTO, city = { 83, 0, 39, 37 }, store = { 84, 4 } },
  { tag = "hoenn", id = 3, x = 21, mapType = RM_HOENN, city = { 0, 5, 27, 7 },   store = { 13, 16 }, below = { 2, 2 }, elevator = { 13, 7 } },
}

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0
    and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function runScript(bytes)
  local buf = S.gStringVar4 + 960
  for i, b in ipairs(bytes) do F.w8(buf + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, buf)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 200 do F.idle(4); if hasControl() then break end end
  F.idle(20)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function setFlags(first, n)
  local b = {}
  for i = 0, n - 1 do b[#b + 1] = 0x29; le16(b, first + i) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function addItem(item, qty)
  local b = { 0x44 }; le16(b, item); le16(b, qty); b[#b + 1] = 0x02
  runScript(b)
end
local function createMon(species, level)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  le16(b, MOVE_TACKLE); le16(b, 0); le16(b, 0); le16(b, 0)
  b[#b + 1] = 0x02
  runScript(b)
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function campaign() return F.r8(F.sb2() + S.SaveBlock2.currentRegion) end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function mapIs(m) return F.grp() == m[1] and F.mapn() == m[2] end
local function warpsLine()
  local d, e = F.sb1() + S.SaveBlock1.dynamicWarp, F.sb1() + 0x24 -- escapeWarp follows lastHealLocation
  return string.format("dynamicWarp=%d/%d (%d,%d) escapeWarp=%d/%d (%d,%d)",
    F.rs8(d), F.rs8(d + 1), F.rs16(d + 4), F.rs16(d + 6), F.rs8(e), F.rs8(e + 1), F.rs16(e + 4), F.rs16(e + 6))
end

local function awaitControl(tag, budget)
  local calm = 0
  for i = 1, budget or 3000 do
    calm = hasControl() and calm + 1 or 0
    if calm >= 20 then return true end
    if calm == 0 and i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  F.shot(tag .. "_nocontrol")
  return hasControl()
end

local function warpScript(g, n, x, y)
  local b = { 0x39, g, n, 0xFF }
  le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 400 do
    F.idle(4)
    if F.reportCrash("warp") then return false end
    if F.grp() == g and F.mapn() == n and F.ow() then return true end
  end
  F.L(string.format("  warp to %d.%d failed: at %s cb2=%08X", g, n, where(), F.cb2()))
  return false
end

local function regionOf(id)
  if id >= KANTO_FIRST and id <= KANTO_LAST then return RM_KANTO end
  if id >= JOHTO_FIRST and id <= JOHTO_LAST then return RM_JOHTO end
  return RM_HOENN
end
local function mapRegion(t)
  if t == RM_SEVII123 or t == RM_SEVII45 or t == RM_SEVII67 then return RM_KANTO end
  return t
end

local function rmap()
  local p = F.r32(S.sRegionMap)
  if p < 0x02000000 or p >= 0x02040000 then return nil end
  return p
end
local function secName(p)
  local out = {}
  for i = 0, 19 do
    local c = F.r8(p + RM_SEC_NAME + i)
    if c == 0xFF then break end
    out[#out + 1] = (c >= 0xBB and c <= 0xD4) and string.char(65 + c - 0xBB)
      or (c == 0x00 and " ") or (c >= 0xA1 and c <= 0xAA) and string.char(48 + c - 0xA1) or "."
  end
  return (table.concat(out):gsub("%s+$", ""))
end

-- Open the TOWN MAP on SELECT, read where it puts the player, close it with B. The item first
-- prints "... took a closer look at the <region> region map." on the field; A pages it.
local function mapLive()
  if F.ow() then return nil end
  local p = rmap()
  if not p or F.r8(p + RM_MAP_TYPE) > RM_JOHTO then return nil end
  local x, y = F.r16(p + RM_CURSOR_X), F.r16(p + RM_CURSOR_Y)
  if x < 1 or x > 28 or y < 2 or y > 16 then return nil end
  return p
end
local function townMap(tag)
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_TOWN_MAP)
  F.press("Select", 2)
  local p
  for _ = 1, 200 do
    p = mapLive()
    if p then break end
    if F.reportCrash(tag) then break end
    if F.ow() then F.press("A", 2) end
    F.idle(4)
  end
  if not F.check(tag .. ": the TOWN MAP opens", p ~= nil, where()) then awaitControl(tag .. "_nomap"); return nil end
  F.idle(90)
  p = rmap()
  local r = { type = F.r8(p + RM_MAP_TYPE), sec = F.r16(p + RM_SEC_ID), x = F.r16(p + RM_CURSOR_X),
              y = F.r16(p + RM_CURSOR_Y), name = secName(p), icon = F.r32(p + RM_PLAYER_ICON) ~= 0 }
  F.shot(tag .. "_townmap")
  F.L(string.format("  %s: map type %d, player section %d '%s' at cursor (%d,%d), player icon %s", tag, r.type,
    r.sec, r.name, r.x, r.y, tostring(r.icon)))
  for _ = 1, 20 do
    if F.ow() then break end
    F.press("B", 2); F.idle(30)
  end
  F.check(tag .. ": control returns after the TOWN MAP", awaitControl(tag .. "_map"))
  return r
end

-- In a region the TOWN MAP places the player in that region and draws the icon there.
local function inRegion(tag, r, want)
  if not r then return end
  F.check(tag .. ": the TOWN MAP draws this region's map", mapRegion(r.type) == want, "map type " .. r.type)
  F.check(tag .. ": the player is placed in this region", r.sec ~= MAPSEC_NONE and regionOf(r.sec) == want,
    string.format("section %d '%s'", r.sec, r.name))
  F.check(tag .. ": the player's icon is drawn", r.icon)
end
-- In the hub the player is on no map: no section from another map, and no icon in the corner.
local function inHub(tag, r)
  if not r then return end
  F.check(tag .. ": the player's section is on the map drawn, or none",
    r.sec == MAPSEC_NONE or regionOf(r.sec) == mapRegion(r.type),
    string.format("section %d '%s' on map type %d", r.sec, r.name, r.type))
  F.check(tag .. ": no player icon is drawn for a place off the map", not r.icon,
    string.format("icon at cursor (%d,%d)", r.x, r.y))
end

-- The save window (src/save_dialog.c ShowSaveInfoWindow) is a 14x10 window at (1,1) on BG0; its
-- first 16-pixel line is the location. Read that line's pixels out of the window's tile buffer.
local function saveLocationLine(tag)
  F.press("Start", 2); F.idle(60)
  if not F.check(tag .. ": the SAVE icon is on the Start menu", F.selectStartIcon(USM_ICO_SAVE)) then
    awaitControl(tag .. "_nosave"); return nil
  end
  F.press("A", 2)
  local data
  for _ = 1, 240 do
    F.idle(1)
    for i = 0, 31 do
      local w = S.gWindows + i * 12
      if F.r8(w) == 0 and F.r8(w + 1) == 1 and F.r8(w + 2) == 1 and F.r8(w + 3) == 14 and F.r8(w + 4) >= 8 then
        local d = F.r32(w + 8)
        if d >= 0x02000000 and d < 0x02040000 then data = d end
      end
    end
    if data and F.taskLive(S.Task_HandleYesNoInput) then break end
  end
  local line
  if F.check(tag .. ": the save window opens", data ~= nil) then
    F.idle(20)
    F.shot(tag .. "_savewindow")
    local parts = {}
    for y = 1, 14 do
      for tx = 0, 13 do parts[#parts + 1] = string.format("%08X", F.r32(data + ((y // 8) * 14 + tx) * 32 + (y % 8) * 4)) end
    end
    line = table.concat(parts)
  end
  F.press("B", 2)
  F.check(tag .. ": control returns after the save window", awaitControl(tag .. "_save"))
  return line
end

local function cross(r)
  if not F.check(r.tag .. ": on the hub crest", warpScript(HUB, 0, 16, 4)) then return false end
  awaitControl(r.tag .. "_hub")
  if not F.check(r.tag .. ": walked to the attendant", F.leg(r.x, 3)) then return false end
  F.face("Up")
  F.press("A", 2)
  local asked = false
  for i = 1, 1200 do
    if F.grp() ~= HUB then break end
    if not asked and F.taskLive(S.Task_HandleYesNoInput) then
      asked = true; F.idle(10); F.press("A", 2)
    elseif i % 30 == 0 then F.press("A", 2) else F.idle(1) end
  end
  for _ = 1, 600 do if F.grp() ~= HUB then break end; F.idle(5) end
  if not F.check(r.tag .. ": the attendant sent the player across", F.grp() ~= HUB, where()) then return false end
  F.check(r.tag .. ": control after the crossing", awaitControl(r.tag .. "_arrive", 6000))
  return F.check(r.tag .. ": the crossing set the campaign region", campaign() == r.id, "currentRegion=" .. campaign())
end

local function playRegion(r)
  F.L("== " .. r.tag)
  if not cross(r) then return end
  -- In through the store's front door from the street, then where the elevator is a warp tile,
  -- into it and back out onto 1F (SetDynamicWarp records the store).
  local c = r.city
  if F.check(r.tag .. ": below the store's front door", warpScript(c[1], c[2], c[3], c[4])) then
    awaitControl(r.tag .. "_street")
    for _ = 1, 3 do
      if mapIs(r.store) then break end
      F.step("Up")
      for _ = 1, 100 do if mapIs(r.store) and hasControl() then break end; F.idle(2) end
    end
    F.check(r.tag .. ": walked into the store", mapIs(r.store), where())
    awaitControl(r.tag .. "_store")
  end
  if r.below and F.check(r.tag .. ": below the store's elevator", warpScript(r.store[1], r.store[2], r.below[1], r.below[2])) then
    awaitControl(r.tag .. "_below")
    for _ = 1, 3 do
      if mapIs(r.elevator) then break end
      F.step("Up")
      for _ = 1, 100 do if mapIs(r.elevator) and hasControl() then break end; F.idle(2) end
    end
    F.check(r.tag .. ": walked into the elevator", mapIs(r.elevator), where())
    awaitControl(r.tag .. "_elevator")
    F.step("Down")
    for _ = 1, 200 do if mapIs(r.store) and hasControl() then break end; F.idle(2) end
    F.check(r.tag .. ": walked back out to the store floor", mapIs(r.store), where())
    awaitControl(r.tag .. "_floor")
  end
  F.L("  " .. r.tag .. ": " .. warpsLine())
  inRegion(r.tag .. "_store", townMap(r.tag .. "_store"), r.mapType)

  F.check(r.tag .. ": back on the hub crest", warpScript(HUB, 0, 16, 4))
  awaitControl(r.tag .. "_hub_arrive")
  F.L("  " .. r.tag .. " hub: " .. warpsLine())
  inHub(r.tag .. "_hub", townMap(r.tag .. "_hub"))
  local first = saveLocationLine(r.tag .. "_hub")
  if F.check(r.tag .. ": on the hub's 2F", warpScript(HUB, 1, 9, 9)) then
    awaitControl(r.tag .. "_2f")
    inHub(r.tag .. "_hub2f", townMap(r.tag .. "_hub2f"))
    local second = saveLocationLine(r.tag .. "_hub2f")
    if first and second then
      F.check(r.tag .. ": the save window names the hub's 1F as it names its 2F", first == second)
    end
  end
end

F.run(function()
  if not F.check("boots to the hub", F.boot(HUB)) then F.finish(); return end
  instantText()
  setFlags(FLAG_SYS_POKEMON_GET, 1)
  createMon(SPECIES_ZIGZAGOON, 30)
  addItem(ITEM_TOWN_MAP, 1)
  awaitControl("setup")

  for _, r in ipairs(REGIONS) do playRegion(r) end

  F.check("control at the end", awaitControl("end"))
  F.check("no crash screen", not F.crashScreen())
  F.L("frames " .. emu.framecount())
  F.finish()
end)

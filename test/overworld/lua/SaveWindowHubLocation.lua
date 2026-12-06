-- The place the save window names when the player saves in the World Transit hub.
--
-- Start > SAVE draws a five-line window (src/start_menu.c ShowSaveInfoWindow, and the USM save
-- dialog's src/save_dialog.c), and its first line is where the player is:
--
--   BufferSaveMenuText(SAVE_MENU_LOCATION, gStringVar4, ...)   -- src/menu.c
--     -> GetMapNameGeneric(string, gMapHeader.regionMapSectionId)
--     -> gRegionMapEntries[gMapHeader.regionMapSectionId].name  -- src/region_map.c
--
-- Both hub floors are MAPSEC_SPECIAL_AREA, which pass 15 (#1093, HubMapSection.lua) gave them so
-- the PokeNav map would drop the player icon and refuse to zoom there. That section arrived from
-- pokefirered with its own name, "SPECIAL AREA", and it is ALSO this project's stand-in for every
-- map section a u8 met location cannot hold (include/gametypes.h, CreateBoxMon in src/pokemon.c,
-- HatchMetLocation.lua, open issue #1120). One string is doing two jobs, and the hub is the job it
-- is wrong for: nothing else in the game calls the place a special area. The Hub Pass refusal says
-- "the WORLD TRANSIT hub" (src/item_use.c), the outfit picker says "Change later at World
-- Transit." (src/player_outfit_picker.c), the story destination map says "World Transit is outside
-- the regional maps." (src/story_destination_map.c) and every hub row in src/data/story_progress/
-- reads "World Transit ...". Both hub maps set show_map_name false, so the arrival popup never
-- prints it and no map-crawl check could see it.
--
-- The oracle. The five lines all build into gStringVar4 inside one frame (the play time is written
-- last), so the drawn location string cannot be read back out of RAM. This suite instead reads the
-- gRegionMapEntries row that the LIVE gMapHeader.regionMapSectionId selects while the real save
-- window is on screen, and proves that read three ways:
--   * Slateport City is a named control: the same read there must say SLATEPORT CITY,
--   * the save window's own location-line pixels, taken out of the window's tile buffer, must
--     DIFFER between the hub and Slateport and must be IDENTICAL on hub 1F and hub 2F -- which is
--     what ties the pixels to this one string,
--   * every window read is gated on the save window actually being up with its YES/NO live.
-- The screenshots are the direct evidence: _pwtest/SaveWindowHubLocation_*_savewindow.png.
--
-- The invariant the last two cases assert is fix-agnostic: the hub's place name must be the game's
-- own name for the hub, and the u8 met-location sentinel must not share that name. Renaming
-- MAPSEC_SPECIAL_AREA alone would satisfy the first and break the second, since every Pokemon met
-- on a late Johto map (#1120) would then claim it was met in World Transit.
--
-- Saves lane: the hub save is driven to completion, soft reset, Continued, and the location line
-- must come back pixel-identical.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/SaveWindowHubLocation.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "SaveWindowHubLocation")

local HUB_GROUP, HUB_1F, HUB_2F = 100, 0, 1
local SLATEPORT_G, SLATEPORT_M = 9, 0
local MAPSEC_SPECIAL_AREA = 0xC0
local MAPSEC_SLATEPORT_CITY = 8
local USM_ICO_SAVE = 7
local FLAG_SYS_POKEMON_GET, FLAG_SYS_POKEDEX_GET = 0x948, 0x949
local SENTINEL, SAVE_OK = 0xFFFF, 1
local HUB_NAME = "WORLD TRANSIT"
local PLACEHOLDER = "SPECIAL AREA"

local function sb1Flag(id, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + (id // 8), 1 << (id % 8)
  if on == nil then return (F.r8(a) & m) ~= 0 end
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end

local function mapSec() return F.r16(S.gMapHeader + S.MapHeader.regionMapSectionId) end
local function where()
  local x, y = F.pos()
  return string.format("%d/%d (%d,%d) sec=%d", F.grp(), F.mapn(), x, y, mapSec())
end

-- The game's text encoding, as HubCampaignRegionText and HubMapSection decode it.
local function decode(addr, max)
  local out = {}
  for i = 0, (max or 20) - 1 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c == 0x00 then out[#out + 1] = " "
    elseif c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c >= 0xA1 and c <= 0xAA then out[#out + 1] = string.char(48 + c - 0xA1)
    elseif c == 0xAD then out[#out + 1] = "."
    elseif c == 0xB4 then out[#out + 1] = "'"
    elseif c == 0xB8 then out[#out + 1] = ","
    else out[#out + 1] = "?" end
  end
  return (table.concat(out):gsub("^%s+", ""):gsub("%s+$", ""))
end

-- The name GetMapNameGeneric would copy for a section: gRegionMapEntries[id].name.
local function sectionName(id)
  local row = S.gRegionMapEntries + id * S.RegionMapLoc.stride
  local p = F.r32(row + S.RegionMapLoc.name)
  if p < 0x08000000 or p >= 0x0A000000 then return nil end
  return decode(p, 20)
end

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0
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

-- The save window: 14 wide at (1,1) on BG0, 10 tall (8 with no Pokedex). Each line is 16 pixels
-- tall from y = 1. A line's pixels come out of the window's own tile buffer, so two lines compare
-- equal only if they drew the same glyphs.
local function saveWindowTiles()
  for i = 0, 31 do
    local w = S.gWindows + i * S.Window.stride
    local h = F.r8(w + S.Window.height)
    if F.r8(w + S.Window.bg) == 0 and F.r8(w + S.Window.tilemapLeft) == 1
      and F.r8(w + S.Window.tilemapTop) == 1 and F.r8(w + S.Window.width) == 14
      and (h == 10 or h == 8) then
      local data = F.r32(w + S.Window.tileData)
      if data >= 0x02000000 and data < 0x02040000 then return data end
    end
  end
  return nil
end
local function windowLine(data, y0)
  local parts = {}
  for y = y0, y0 + 13 do
    local tr, ty = y // 8, y % 8
    for tx = 0, 13 do
      parts[#parts + 1] = string.format("%08X", F.r32(data + ((tr * 14) + tx) * 32 + ty * 4))
    end
  end
  return table.concat(parts)
end
local function digest(s)
  local h = 0
  for i = 1, #s do h = (h * 31 + s:byte(i)) % 4294967296 end
  return string.format("%08X", h)
end

-- Open Start > SAVE up to its YES/NO, shoot it, and take both the location line's pixels and the
-- place name the live map header selects. Then answer NO.
local function saveWindow(tag)
  F.press("Start", 2); F.idle(60)
  if not F.check(tag .. ": the SAVE icon is on the Start wheel", F.selectStartIcon(USM_ICO_SAVE)) then
    awaitControl(tag .. "_nosave"); return nil
  end
  F.press("A", 2)
  local data
  for _ = 1, 300 do
    F.idle(1)
    data = saveWindowTiles()
    if data and F.taskLive(S.Task_HandleYesNoInput) then break end
  end
  if not data then
    F.check(tag .. ": the save window opens", false)
    awaitControl(tag .. "_nowin"); return nil
  end
  F.idle(30)
  F.shot(tag .. "_savewindow")
  local r = { sec = mapSec(), line = windowLine(data, 1) }
  r.name = sectionName(r.sec)
  F.L(string.format("  %s: save window sec=%d location=\"%s\" line=%s",
    tag, r.sec, tostring(r.name), digest(r.line)))
  for _ = 1, 4 do F.press("B", 2); F.idle(30) end
  F.check(tag .. ": control returns after the save window", awaitControl(tag .. "_closesave"))
  return r
end

local function softReset()
  for _ = 1, 8 do
    joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance()
  end
  joypad.set({})
end

-- Drive Start > SAVE all the way through, answering YES.
local function saveForReal(tag)
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == SAVE_OK and "done" or "failed"
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  F.shot(tag .. "_savetimeout")
  return "timeout"
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.L("booted " .. where())
  -- Instant text: the save dialog's pacing is shortest here.
  F.w8(F.sb2() + 0x14, (F.r8(F.sb2() + 0x14) & ~7) | 3)
  -- The save window only prints its POKEDEX line, and is 10 rows tall, once the dex exists.
  sb1Flag(FLAG_SYS_POKEMON_GET, true)
  sb1Flag(FLAG_SYS_POKEDEX_GET, true)

  -- Hub 1F.
  local hub1 = saveWindow("hub1f")
  if hub1 then
    F.check("hub 1F: the save window names a place at all", hub1.name ~= nil and hub1.name ~= "",
      tostring(hub1.name))
    F.check("hub 1F: the save window does not call the hub a special area",
      hub1.name ~= PLACEHOLDER, tostring(hub1.name))
    F.check("hub 1F: the save window names the hub the way the rest of the game does",
      hub1.name == HUB_NAME, tostring(hub1.name))
  end

  -- Control: a named Hoenn city, read exactly the same way.
  local ctl
  if F.warpTo(0, 0, 9, 0, 0, 0, 0, 0, 0, SLATEPORT_G, SLATEPORT_M, "slateport") then
    F.L("control " .. where())
    F.check("control: Slateport City carries its own section", mapSec() == MAPSEC_SLATEPORT_CITY,
      "sec=" .. mapSec())
    ctl = saveWindow("slateport")
    if ctl then
      F.check("control: the same read names SLATEPORT CITY", ctl.name == "SLATEPORT CITY",
        tostring(ctl.name))
    end
  else
    F.check("warp to the control map", false)
  end
  if hub1 and ctl then
    F.check("control: the two maps draw different location lines", hub1.line ~= ctl.line,
      digest(hub1.line) .. " vs " .. digest(ctl.line))
  end

  -- Hub 2F: the other floor of the same place.
  if F.warpTo(1, 0, 0, 0, 0, 1, 0, 0, 0, HUB_GROUP, HUB_2F, "hub2f") then
    F.L("hub 2F " .. where())
    local hub2 = saveWindow("hub2f")
    if hub2 then
      F.check("hub 2F: the save window does not call the hub a special area",
        hub2.name ~= PLACEHOLDER, tostring(hub2.name))
      F.check("hub 2F: the save window names the hub the way the rest of the game does",
        hub2.name == HUB_NAME, tostring(hub2.name))
      if hub1 then
        F.check("the hub's two floors draw the same location line", hub1.line == hub2.line,
          digest(hub1.line) .. " vs " .. digest(hub2.line))
      end
    end
  else
    F.check("warp to hub 2F", false)
  end

  -- The u8 met-location sentinel must keep a name of its own. Every Pokemon met on a map section a
  -- u8 cannot hold is stored as MAPSEC_SPECIAL_AREA (#1120), and its summary memo prints this same
  -- table row, so the hub and the sentinel cannot share one string.
  local sentinelName = sectionName(MAPSEC_SPECIAL_AREA)
  F.L(string.format("  met-location sentinel MAPSEC_SPECIAL_AREA names \"%s\"", tostring(sentinelName)))
  F.check("the u8 met-location sentinel does not claim to be the hub", sentinelName ~= HUB_NAME,
    tostring(sentinelName))

  -- Saves lane: save in the hub for real, soft reset, Continue, read the line again.
  if F.warpTo(1, 0, 0, 0, 0, 0, 0, 0, 0, HUB_GROUP, HUB_1F, "hub1f_back") then
    local st = saveForReal("hubsave")
    F.check("the hub save completes", st == "done", st)
    local before = saveWindow("hub_presave")
    softReset()
    F.idle(60)
    local ok = F.boot(nil, true)
    F.check("Continue lands back in the hub",
      ok and F.grp() == HUB_GROUP and F.mapn() == HUB_1F, where())
    if ok and not F.reportCrash("continue") then
      F.w8(F.sb2() + 0x14, (F.r8(F.sb2() + 0x14) & ~7) | 3)
      local after = saveWindow("hub_continue")
      if before and after then
        F.check("Continue: the save window's location line is unchanged", before.line == after.line,
          digest(before.line) .. " vs " .. digest(after.line))
        F.check("Continue: the hub still names itself the same", after.name == before.name,
          tostring(before.name) .. " vs " .. tostring(after.name))
      end
      F.check("Continue: the field is walkable", awaitControl("continue_walk"))
    end
  else
    F.check("warp back to hub 1F", false)
  end

  F.finish()
end)

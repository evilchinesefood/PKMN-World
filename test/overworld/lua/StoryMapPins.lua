-- Every Story objective's "Show destination on map" page, main and optional, opened with real input.
--
-- Each objective's state comes from test/overworld/story-progress/stages.lua (the first host-test
-- case that reaches it), set through the game's own setflag/setvar/additem commands, the way
-- StoryTrackerScreens.lua sets it. Story is opened from the Start menu, the region is picked with
-- Down, A opens the details, Right turns to the optional page for an optional objective, and A
-- opens the map. A toggles the location details and B returns to Story.
-- Oracles, for a pinned objective: the map opened is that region's map (Kanto and the Orange
-- Islands for Kanto, Johto for Johto, Hoenn for Hoenn); the marker is created, visible, and stands
-- on a cell of the pinned section; the map title names that section; no player icon is drawn (the
-- player stands in World Transit); the whole marker is drawn, read off the screen against its OAM
-- frame and palette, and on the top map row its arms on the title bar must be seen (each pixel
-- differs from the frame with the marker hidden, or touches a marker pixel of another colour that
-- does, as the dark outline around a white arm). A then opens the details, and in no frame from
-- the press on may the marker be drawn above them (it stands above the title bar, so it must
-- leave with the map). For an objective with no pin: no marker, and the details are shown at once.
-- For both: B returns to the same Story region and page, and control returns to the field. Each
-- map and details view is screenshot.
-- Then the player icon: the player stands in a town of Kanto, the Orange Islands, Johto and Hoenn,
-- and four probe objectives' maps are opened from each. The icon must sit on the player's own town
-- on the player's own map only.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/StoryMapPins.lua <rom.gba>
-- PW_PIN_ONLY=kanto|johto|hoenn|player runs only that part (default: everything).

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. here .. "../story-progress/?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "StoryMapPins")
local STAGES = require("stages")

local USM_ICO_QUESTS = 6
local OP_END, OP_SETVAR, OP_SETFLAG, OP_CLEARFLAG, OP_ADDITEM, OP_REMOVEITEM = 0x02, 0x16, 0x29, 0x2A, 0x44, 0x45
-- struct RegionMap (include/region_map.h) and struct Sprite offsets.
local RM_MAPSEC, RM_NAME, RM_CURSOR, RM_PLAYER, RM_CX, RM_CY, RM_TYPE = 0x00, 0x04, 0x1C, 0x20, 0x54, 0x56, 0x84
local SPR_X, SPR_Y, SPR_FLAGS = 0x20, 0x22, 0x3E
-- struct StoryObjective: destination {u16 kind, u16 mapSecId} after six pointers.
local OBJ_KIND, OBJ_MAPSEC = 0x18, 0x1A
-- enum RegionMapType: HOENN 0, KANTO 1, SEVII123..67 2-4, JOHTO 5. Stage regions: 1 Kanto, 2 Johto, 3 Hoenn.
local MAP_TYPES = { [1] = { [1] = true, [2] = true, [3] = true, [4] = true }, [2] = { [5] = true }, [3] = { [0] = true } }
-- struct StoryDestinationMap (src/story_destination_map.c): the RegionMap (0x884 bytes), then
-- objective, returnCallback, info, pinned.
local VIEW_INFO, VIEW_PINNED = 0x88C, 0x88D
local OAM, OBJ_TILES, OBJ_PLTT, TITLE_BAR_H = 0x07000000, 0x06010000, 0x05000200, 16
local DISPCNT, BG0CNT = 0x04000000, 0x04000008

local CHARS = {}
for i = 0, 25 do CHARS[0xBB + i] = string.char(65 + i); CHARS[0xD5 + i] = string.char(97 + i) end
for i = 0, 9 do CHARS[0xA1 + i] = string.char(48 + i) end
CHARS[0x00] = " "; CHARS[0xAE] = "-"; CHARS[0xAD] = "."; CHARS[0x1B] = "e"; CHARS[0xB4] = "'"; CHARS[0xB8] = ","
local function gstr(addr, n)
  local t = {}
  for i = 0, (n or 20) - 1 do
    local b = F.r8(addr + i)
    if b == 0xFF then break end
    t[#t + 1] = CHARS[b] or string.format("{%02X}", b)
  end
  return table.concat(t)
end
local function ascii(p)
  local t = {}
  for i = 0, 63 do local c = F.r8(p + i); if c == 0 then break end; t[#t + 1] = string.char(c) end
  return table.concat(t)
end
-- The place name the game itself prints for a section (gRegionMapEntries[mapsec].name).
local function entryName(mapsec)
  return gstr(F.r32(S.gRegionMapEntries + mapsec * S.RegionMapLoc.stride + S.RegionMapLoc.name), 20)
end

local function cb2Is(fn) return (F.cb2() & ~1) == (fn & ~1) end
local function inStory() return cb2Is(S.CB2_Story) end
local function onMap() return cb2Is(S.CB2_StoryDestinationMap) end
local function fading() return (F.r32(S.gPaletteFade + S.PaletteFade.activeWord) & 0x80000000) ~= 0 end
local function tap(k) F.press(k, 2); F.idle(40) end
local function settle(pred, n)
  for _ = 1, n or 300 do
    if pred() and not fading() then F.idle(20); return true end
    F.idle(1)
  end
  return false
end
local function objectiveAt(row, optional)
  return F.r32(S.sStoryProgress + row * 16 + (optional and 4 or 0))
end

-- Run a byte script on the global context and wait for its end (StoryTrackerScreens.lua).
local function runScript(bytes)
  local buf = S.gStringVar4
  for i, v in ipairs(bytes) do F.w8(buf + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, buf)
  F.w8(S.sGlobalScriptContextStatus, 0)
  for _ = 1, 120 do
    F.idle(1)
    if F.r8(S.sGlobalScriptContextStatus) == 2 then return true end
  end
  return false
end
local function u16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = v >> 8 end
local function cmd(t, op, ...) t[#t + 1] = op; for _, v in ipairs({ ... }) do u16(t, v) end end

local current = { flags = {}, vars = {}, items = {} }
local function setState(stage)
  local chunks, t = {}, {}
  local function flush() if #t > 0 then t[#t + 1] = OP_END; chunks[#chunks + 1] = t; t = {} end end
  local function room() if #t > 900 then flush() end end
  local want = { flags = {}, vars = {}, items = {} }
  for _, f in ipairs(stage.flags) do want.flags[f] = true end
  for _, kv in ipairs(stage.vars) do want.vars[kv[1]] = kv[2] end
  for _, i in ipairs(stage.items) do want.items[i] = true end
  for f in pairs(current.flags) do if not want.flags[f] then cmd(t, OP_CLEARFLAG, f); room() end end
  for f in pairs(want.flags) do cmd(t, OP_SETFLAG, f); room() end
  for v in pairs(current.vars) do if want.vars[v] == nil then cmd(t, OP_SETVAR, v, 0); room() end end
  for v, n in pairs(want.vars) do cmd(t, OP_SETVAR, v, n); room() end
  for i in pairs(current.items) do if not want.items[i] then cmd(t, OP_REMOVEITEM, i, 1); room() end end
  for i in pairs(want.items) do if not current.items[i] then cmd(t, OP_ADDITEM, i, 1); room() end end
  flush()
  for _, c in ipairs(chunks) do if not runScript(c) then return false end end
  current = want
  local bits = (stage.intro[1] ~= 0 and 1 or 0) | (stage.intro[2] ~= 0 and 2 or 0) | (stage.intro[3] ~= 0 and 4 or 0)
  local a = F.sb2() + S.SaveBlock2.introDoneBits
  F.w8(a, (F.r8(a) & ~7) | bits)
  return true
end

local function openStory()
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_QUESTS) then F.press("B", 2); F.idle(60); return false end
  F.press("A", 2)
  return settle(inStory, 200)
end
local function closeStory()
  for _ = 1, 3 do F.press("B", 2); F.idle(50) end
  for _ = 1, 60 do if F.ow() and not inStory() then break end; F.idle(5) end
  return F.dismiss(20)
end

-- What the screen shows of the marker: its entry in hardware OAM (found by its 16x16 corner and its
-- palette), every opaque pixel of that frame decoded from OBJ VRAM and palette RAM, and the same
-- pixel of the frame on screen. Returns the opaque and drawn counts, overall and on the title bar.
-- A marker that reaches the title bar is also shot hidden, and a marker pixel is seen when it
-- differs from that frame. A pixel on the bar counts as seen when it is, or when it touches a seen
-- marker pixel of another colour: a white arm on the white bar is seen by its dark outline.
local function oamEntry(cursor)
  local x0, y0, pal = F.rs16(cursor + SPR_X) - 8, F.rs16(cursor + SPR_Y) - 8, F.r16(cursor + 4) >> 12
  for i = 0, 127 do
    local a0, a1, a2 = F.r16(OAM + i * 8), F.r16(OAM + i * 8 + 2), F.r16(OAM + i * 8 + 4)
    if (a0 & 0x300) ~= 0x200 and (a0 & 0xFF) == (y0 & 0xFF) and (a1 & 0x1FF) == (x0 & 0x1FF) and (a2 >> 12) == pal then
      return a2, x0, y0, pal
    end
  end
end
local function markerPixels(cursor)
  local entry, x0, y0, pal = oamEntry(cursor)
  if not entry then return nil end
  local function grab()
    local img, t = client.screenshotImage(), {}
    for k = 0, 255 do t[k] = img:getPixel(x0 + k % 16, y0 + k // 16) end
    return t
  end
  local shown, hidden = grab(), nil
  if y0 < TITLE_BAR_H then
    local flags = F.r8(cursor + SPR_FLAGS)
    F.w8(cursor + SPR_FLAGS, flags | 4); F.idle(3)
    hidden = grab()
    F.w8(cursor + SPR_FLAGS, flags); F.idle(3)
  end
  local n = { opaque = 0, drawn = 0, barOpaque = 0, barDrawn = 0, barSeen = 0, prio = (entry >> 10) & 3 }
  local colour, seen, bar = {}, {}, {}
  for k = 0, 255 do
    local px, py = k % 16, k // 16
    local tile = (entry & 0x3FF) + (py // 8) * 2 + px // 8
    local byte = F.r8(OBJ_TILES + tile * 32 + (py % 8) * 4 + (px % 8) // 2)
    local idx = px % 2 == 0 and (byte & 0xF) or (byte >> 4)
    if idx ~= 0 then
      local c, p = F.r16(OBJ_PLTT + pal * 32 + idx * 2), shown[k]
      local same = (c & 31) == ((p >> 19) & 31) and ((c >> 5) & 31) == ((p >> 11) & 31) and ((c >> 10) & 31) == ((p >> 3) & 31)
      colour[k], seen[k] = c, hidden ~= nil and p ~= hidden[k]
      n.opaque, n.drawn = n.opaque + 1, n.drawn + (same and 1 or 0)
      if y0 + py < TITLE_BAR_H then
        n.barOpaque, n.barDrawn = n.barOpaque + 1, n.barDrawn + (same and 1 or 0)
        bar[#bar + 1] = k
      end
    end
  end
  for _, k in ipairs(bar) do
    local ok = seen[k]
    for dy = -1, 1 do
      for dx = -1, 1 do
        local x, y = k % 16 + dx, k // 16 + dy
        local j = y * 16 + x
        if x >= 0 and x < 16 and y >= 0 and y < 16 and seen[j] and colour[j] ~= colour[k] then ok = true end
      end
    end
    n.barSeen = n.barSeen + (ok and 1 or 0)
  end
  return n
end

-- With the map hidden for the details, is the marker drawn above them? Read off the hardware: BG2
-- off, BG0 and the OBJ layer on, and the marker's OAM entry live at a priority that wins over BG0.
local function markerOverDetails()
  local dispcnt, rm = F.r16(DISPCNT), F.r32(S.sRegionMap)
  if (dispcnt & 0x1500) ~= 0x1100 or rm == 0 or F.r32(rm + RM_CURSOR) == 0 then return false end
  local entry = oamEntry(F.r32(rm + RM_CURSOR))
  return entry ~= nil and ((entry >> 10) & 3) <= (F.r16(BG0CNT) & 3)
end

local stats = { maps = 0, pins = 0, bad = 0, bar = 0, details = 0, over = 0 }
local function readMap(tag, stage, objective, iconHere)
  local kind, pin = F.r16(objective + OBJ_KIND), F.r16(objective + OBJ_MAPSEC)
  local rm = F.r32(S.sRegionMap)
  local view = F.r32(S.sStoryDestinationMap)
  F.shot(tag .. "_map")
  local info, pinned = F.r8(view + VIEW_INFO), F.r8(view + VIEW_PINNED)
  if kind ~= 0 then
    -- No pin: the details open at once, with no marker over a stale map.
    F.L(string.format("  MAP %s kind=%d (no pin) info=%d pinned=%d", stage.id, kind, info, pinned))
    if info == 1 and pinned == 0 then return true end
    F.check(tag .. ": no marker, details shown", false, string.format("info=%d pinned=%d", info, pinned))
    return false
  end
  stats.pins = stats.pins + 1
  local ok = true
  local function want(name, cond, detail)
    if not cond then ok = false; F.check(tag .. ": " .. name, false, detail) end
  end
  want("the map's RegionMap is the Story view's", rm == view, string.format("sRegionMap=%08X view=%08X", rm, view))
  local mapType = F.r8(rm + RM_TYPE)
  local cx, cy = F.r16(rm + RM_CX), F.r16(rm + RM_CY)
  local secAt = F.r16(rm + RM_MAPSEC)
  local name = gstr(rm + RM_NAME, 20):gsub(" +$", "") -- GetMapName pads the name with spaces
  local cursor, player = F.r32(rm + RM_CURSOR), F.r32(rm + RM_PLAYER)
  local sx, sy, sflags = -1, -1, 0
  if cursor ~= 0 then sx, sy, sflags = F.rs16(cursor + SPR_X), F.rs16(cursor + SPR_Y), F.r8(cursor + SPR_FLAGS) end
  F.L(string.format("  MAP %s pin=%d type=%d cell=(%d,%d) sec=%d title=%s sprite=(%d,%d) flags=%02X player=%08X",
    stage.id, pin, mapType, cx, cy, secAt, name, sx, sy, sflags, player))
  want("the region's own map", MAP_TYPES[stage.region][mapType], "type=" .. mapType)
  want("the marker is created", cursor ~= 0 and pinned == 1 and info == 0, string.format("pinned=%d info=%d", pinned, info))
  want("the marker's section is the pin", secAt == pin, string.format("sec=%d pin=%d", secAt, pin))
  want("the title names the pin", name == entryName(pin), string.format("title=%s entry=%s", name, entryName(pin)))
  if cursor ~= 0 then
    want("the marker is visible and in use", (sflags & 1) == 1 and (sflags & 4) == 0, string.format("flags=%02X", sflags))
    want("the marker stands on its cell", sx == cx * 8 + 4 and sy == cy * 8 + 4, string.format("sprite=(%d,%d) cell=(%d,%d)", sx, sy, cx, cy))
    -- The frame can change on an animation step between the OAM read and the screen, so read again.
    local px
    for _ = 1, 3 do
      px = markerPixels(cursor)
      if px and px.drawn == px.opaque and px.barSeen == px.barOpaque then break end
      F.idle(1)
    end
    if px and px.barOpaque > 0 then
      stats.bar = stats.bar + 1
      F.L(string.format("  BAR %s oam prio=%d %d/%d bar pixels drawn, %d seen DISPCNT=%04X BG0CNT=%04X BG2CNT=%04X WININ=%04X WINOUT=%04X BLDCNT=%04X",
        stage.id, px.prio, px.barDrawn, px.barOpaque, px.barSeen, F.r16(0x04000000), F.r16(0x04000008), F.r16(0x0400000C), F.r16(0x04000048), F.r16(0x0400004A), F.r16(0x04000050)))
    end
    want("the whole marker is drawn and seen", px and px.opaque > 0 and px.drawn == px.opaque and px.barSeen == px.barOpaque,
      px and string.format("%d/%d pixels drawn; on the title bar %d/%d drawn, %d seen", px.drawn, px.opaque,
        px.barDrawn, px.barOpaque, px.barSeen) or "no OAM entry")
  end
  if iconHere == nil then
    want("no player icon from World Transit", player == 0, string.format("player=%08X", player))
  elseif iconHere then
    local px, py = player ~= 0 and F.rs16(player + SPR_X) or -1, player ~= 0 and F.rs16(player + SPR_Y) or -1
    want("the player icon is on the player's town", player ~= 0 and px == cx * 8 + 4 and py == cy * 8 + 4
      and (F.r8(player + SPR_FLAGS) & 5) == 1, string.format("player=%08X at (%d,%d), marker cell (%d,%d)", player, px, py, cx, cy))
  else
    want("no player icon on another region's map", player == 0, string.format("player=%08X", player))
  end
  return ok
end

local function readStage(stage, iconHere, where)
  local optional = stage.optional == 1
  local tag = (where and (where .. "_") or "") .. stage.id .. (optional and "_opt" or "")
  if not setState(stage) then F.check(tag .. ": state script ran", false); return end
  if not F.check(tag .. ": Story opens", openStory()) then return end
  local row = stage.region - 1
  for _ = 1, (row - F.r8(S.sStoryRegion)) % 3 do tap("Down") end
  local objective = objectiveAt(row, optional)
  if objective == 0 or ascii(F.r32(objective)) ~= stage.id then
    F.check(tag .. ": resolver shows it", false, objective == 0 and "none" or ascii(F.r32(objective)))
    closeStory(); return
  end
  tap("A")
  local page = optional and 3 or 1
  for _ = 1, page do tap("Right") end
  F.press("A", 2)
  if not F.check(tag .. ": the map opens", settle(onMap, 300)) then closeStory(); return end
  stats.maps = stats.maps + 1
  if not readMap(tag, stage, objective, iconHere) then stats.bad = stats.bad + 1 end
  if F.r16(objective + OBJ_KIND) == 0 then
    -- A opens the details, every frame read: the marker must leave with the map.
    local over = 0
    for i = 1, 32 do
      joypad.set(i <= 2 and { A = true } or {})
      emu.frameadvance()
      if markerOverDetails() then over = over + 1 end
    end
    stats.details = stats.details + 1
    if over > 0 then
      stats.over = stats.over + 1
      F.check(tag .. ": no marker over the details", false, over .. " frames with the marker drawn over them")
    end
    F.shot(tag .. "_details")
  end
  F.press("B", 2)
  local back = settle(inStory, 300)
  local region, pg, detail = F.r8(S.sStoryRegion), F.r8(S.sStoryPage), F.r8(S.sStoryDetail)
  if not (back and region == row and pg == page and detail == 1) then
    F.check(tag .. ": B returns to the same Story page", false,
      string.format("story=%s region=%d page=%d detail=%d", tostring(back), region, pg, detail))
  end
  F.check(tag .. ": back on the field", closeStory())
end

-- Case "player": the player stands in a town of each regional map, and each probe objective pins a
-- town on one map. The player icon must be drawn on the player's own town only on the player's own
-- map (the probe pinned to that town puts the marker on the same cell), and never on another map.
local PLACES = {
  { "cerulean", { 0, 3, 7, 0, 0, 3 }, 37, 3, "kanto.misty", false },
  { "one_island", { 0, 3, 7, 0, 1, 2 }, 37, 12, "kanto.sevii_gifts", true },
  { "violet", { 0, 7, 5, 0, 0, 6 }, 75, 6, "johto.falkner", false },
  { "rustboro", { 0, 0, 0, 0, 0, 3 }, 0, 3, "hoenn.roxanne", false },
}
local function stageById(id, optional)
  for _, st in ipairs(STAGES) do if st.id == id and (st.optional == 1) == optional then return st end end
end
local function playerCase()
  for _, place in ipairs(PLACES) do
    local d = place[2]
    if not F.check(place[1] .. ": warped there", F.warpTo(d[1], d[2], d[3], d[4], d[5], d[6], 0, 0, 0, place[3], place[4], place[1])
      and F.dismiss(20)) then return end
    for _, probe in ipairs(PLACES) do
      readStage(stageById(probe[5], probe[6]), probe == place, place[1])
      if F.reportCrash(place[1] .. "_" .. probe[5]) then return end
    end
  end
end

F.run(function()
  if not F.check("boots to the hub", F.boot(100)) then F.finish(); return end
  local only = os.getenv("PW_PIN_ONLY")
  local region = ({ kanto = 1, johto = 2, hoenn = 3 })[only or ""]
  if only ~= "player" then
    for _, stage in ipairs(STAGES) do
      if not region or stage.region == region then readStage(stage) end
      if F.reportCrash(stage.id) then break end
    end
    F.check(string.format("%d maps opened from World Transit, %d pinned, every pin on its region's map and section",
      stats.maps, stats.pins), stats.bad == 0, "bad=" .. stats.bad)
    -- Kanto and the Orange Islands pin nothing on the top map row; Johto and Hoenn do.
    if region ~= 1 then
      F.check(string.format("%d markers on the top map row reach into the title bar", stats.bar), stats.bar > 0)
    end
  end
  if not only or only == "player" then
    stats.maps, stats.bad = 0, 0
    playerCase()
    F.check(string.format("%d maps opened from four towns, the player icon only on the player's own map", stats.maps),
      stats.bad == 0 and stats.maps == #PLACES * #PLACES, "bad=" .. stats.bad)
  end
  F.check(string.format("%d details views opened from a pinned map, the marker drawn over none of them in any frame",
    stats.details), stats.details > 0 and stats.over == 0, "over=" .. stats.over)
  F.finish()
end)

-- The PokeNav / PokeGear MAP page opened inside the World Transit hub.
--
-- Stress pass 15 (#1091, #1092) gave Hub 1F the same off-map section as 2F and added it to
-- region_map.c's sMapSecIdsOffMap (both floors are MAPSEC_WORLD_TRANSIT since pass 18). That list does two things: CreateRegionMapPlayerIcon draws no
-- player icon, and PokenavCallback_Init_RegionMap swaps the map's input handler for
-- HandleRegionMapInputZoomDisabled, which answers B and nothing else. Pass 15 played the TOWN MAP
-- key item in the hub (HubMapSection) but recorded the PokeNav's own map there as read, not
-- played, so the zoom-disabled handler has never run on a real ROM.
--
-- Each case opens the PokeNav from the Start menu with real input, picks MAP (row 0), mashes every
-- direction plus A, L, R, Select and Start, and leaves with B. Oracle, read from struct RegionMap
-- at sRegionMap: in the hub (1F and 2F) nothing may move the cursor and nothing may zoom, no
-- player icon is drawn, and B must still reach the main menu and the field with the heap and the
-- live sprite count as they were. Slateport is the control: the same keys zoom in and move the
-- cursor there, so a suite that passed the hub by accident fails the control.
--
-- The help bar is read as pixels out of its own window's tile buffer (bg 0, 16x2 at (1,22)). A bar
-- that offers {A}Zoom where A does nothing is wrong text, so the hub's bar must not be the bar a
-- map that really zooms draws, and it must not change when A is pressed.
--
-- PW_PNM_SEED=<n> reseeds the mash (default 4242).
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/PokenavMapHubZoom.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "PokenavMapHubZoom")

local HUB_G, HUB_1F, HUB_2F = 100, 0, 1
local CONTEXT_SHUTDOWN = 2
local FLAG_SYS_POKEMON_GET, FLAG_SYS_POKENAV_GET, FLAG_OPENED_START_MENU = 0x948, 0x94A, 0xDC7
local USM_ICO_POKENAV, USM_ICO_SAVE = 3, 7
local IDX_REGION_MAP = 6
local MAIN = { [0] = true, [1] = true, [4] = true, [5] = true }
-- struct RegionMap offsets (include/region_map.h, as HubMapSection reads them)
local RM_SEC_ID, RM_SEC_NAME, RM_PLAYER_ICON = 0x00, 0x04, 0x20
local RM_CURSOR_X, RM_CURSOR_Y, RM_ZOOMED, RM_MAP_TYPE = 0x54, 0x56, 0x78, 0x84
local RM_HOENN = 0

local seed = tonumber(os.getenv("PW_PNM_SEED") or "") or 4242
local function rnd(n)
  seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF
  return (seed >> 8) % n
end

local function setFlag(id)
  local a = F.sb1() + S.SaveBlock1.flags + id // 8
  F.w8(a, F.r8(a) | (1 << (id % 8)))
end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0
    and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function onField()
  return F.ow() and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN and F.r32(S.sUsmMemory) == 0
end
local function backToField(tag)
  for _ = 1, 60 do
    if F.reportCrash(tag) then return false end
    if onField() and hasControl() then F.idle(20); if onField() then return true end end
    F.press("B", 2); F.idle(30)
  end
  F.shot(tag .. "_nofield")
  return false
end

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
local SPRITE_CALLBACK = 0x1C
local function liveSprites()
  local n = 0
  for i = 0, S.Sprite.count - 1 do
    local b = S.gSprites + i * S.Sprite.stride
    if F.r8(b + S.Sprite.inUse) & 1 ~= 0 and (F.r32(b + SPRITE_CALLBACK) & ~1) ~= (S.UpdateShadowFieldEffect & ~1) then
      n = n + 1
    end
  end
  return n - #F.objdump()
end

local function nav() return F.r32(S.gPokenavResources) end
local function menuIdx()
  local p = nav()
  if p < 0x02000000 or p >= 0x02040000 then return -1 end
  return F.r32(p + 4)
end
local function waitIdx(pred, frames)
  for _ = 1, (frames or 400) // 5 do
    if pred(menuIdx()) then F.idle(20); return true end
    F.idle(5)
  end
  return pred(menuIdx())
end

local function rm()
  local p = F.r32(S.sRegionMap)
  if p < 0x02000000 or p >= 0x02040000 then return nil end
  local name = {}
  for i = 0, 19 do
    local c = F.r8(p + RM_SEC_NAME + i)
    if c == 0xFF then break end
    name[#name + 1] = string.format("%02X", c)
  end
  return { sec = F.r16(p + RM_SEC_ID), x = F.r16(p + RM_CURSOR_X), y = F.r16(p + RM_CURSOR_Y),
           zoomed = F.r8(p + RM_ZOOMED), icon = F.r32(p + RM_PLAYER_ICON) ~= 0,
           mapType = F.r8(p + RM_MAP_TYPE), name = table.concat(name, " ") }
end
local function rmStr(r)
  if not r then return "no region map" end
  return string.format("sec=%d type=%d cur=(%d,%d) zoom=%d icon=%s", r.sec, r.mapType, r.x, r.y,
    r.zoomed, tostring(r.icon))
end

-- The PokeNav help bar (src/pokenav_main_menu.c sHelpBarWindowTemplate): bg 0, 16x2 at (1,22).
-- Its pixels are read out of the window's own tile buffer, so two bars compare equal only if they
-- drew the same string.
local WIN_STRIDE = 12
local function helpBarDigest()
  for i = 0, 31 do
    local w = S.gWindows + i * WIN_STRIDE
    if F.r8(w + S.Window.bg) == 0 and F.r8(w + S.Window.tilemapLeft) == 1
       and F.r8(w + S.Window.tilemapTop) == 22 and F.r8(w + S.Window.width) == 16
       and F.r8(w + S.Window.height) == 2 then
      local data = F.r32(w + S.Window.tileData)
      if data >= 0x02000000 and data < 0x02040000 then
        local h = 0
        for off = 0, 16 * 2 * 32 - 4, 4 do
          h = (h * 31 + F.r32(data + off)) % 4294967296
        end
        return string.format("%08X", h)
      end
    end
  end
  return nil
end

local function openPokenav(tag)
  for try = 1, 3 do
    F.press("B", 2); F.idle(30)
    F.press("Start", 2); F.idle(90)
    if F.selectStartIcon(USM_ICO_POKENAV) then
      F.press("A", 2)
      if waitIdx(function(i) return MAIN[i] end, 600) then F.idle(90); return true end
    else
      F.L("  " .. tag .. ": no PokeNav icon on the Start menu (try " .. try .. ")")
    end
    F.press("B", 2); F.idle(60)
  end
  return false
end
-- B must leave the region map: either back on the PokeNav's main menu, or out of the PokeNav
-- altogether when the mash already pressed B twice.
local function leftTheMap(tag)
  for _ = 1, 12 do
    local i = menuIdx()
    if MAIN[i] or i == -1 then F.idle(30); return true end
    F.press("B", 2); F.idle(70)
  end
  F.shot(tag .. "_stuckonmap")
  return false
end

-- Every key the map page could answer, pressed one at a time with the page settled between.
local PROBE = { "Right", "Down", "Left", "Up", "A", "R", "L", "Select", "Start",
                "Down", "Down", "Right", "Right", "A" }

-- The help bar a map that really zooms draws while it is zoomed out, filled in by the control case.
local sZoomBar = nil

local function mapCase(tag, frozen)
  local heap0, spr0 = heap(), liveSprites()
  if not F.check(tag .. ": the PokeNav opens", openPokenav(tag)) then backToField(tag); return end
  F.press("A", 2)   -- row 0 is MAP
  if not F.check(tag .. ": MAP opens the region map", waitIdx(function(i) return i == IDX_REGION_MAP end, 600),
      "menu " .. menuIdx()) then
    leftTheMap(tag); F.press("B", 2); backToField(tag); return
  end
  F.idle(120)
  local before = rm()
  F.check(tag .. ": the region map struct is live", before ~= nil, rmStr(before))
  F.shot(tag .. "_map_open")
  F.L("  " .. tag .. " on open: " .. rmStr(before) .. " name=" .. (before and before.name or "-"))
  if before then
    F.check(tag .. ": the map drawn is Hoenn's", before.mapType == RM_HOENN, "type " .. before.mapType)
    if frozen then
      F.check(tag .. ": no player icon on an off-map section", not before.icon, rmStr(before))
      F.check(tag .. ": the map opens unzoomed", before.zoomed == 0, rmStr(before))
    end
  end

  local bar0 = helpBarDigest()
  F.check(tag .. ": the help bar is drawn", bar0 ~= nil, tostring(bar0))
  F.L("  " .. tag .. " help bar on open: " .. tostring(bar0))
  F.press("A", 3); F.idle(90)
  local barAfterA = helpBarDigest()
  F.L("  " .. tag .. " help bar after A: " .. tostring(barAfterA))
  if frozen then
    F.check(tag .. ": A leaves the help bar alone where it cannot zoom", bar0 == barAfterA,
      string.format("%s -> %s", tostring(bar0), tostring(barAfterA)))
    F.check(tag .. ": the help bar does not offer the zoom a frozen map cannot do",
      sZoomBar ~= nil and bar0 ~= sZoomBar, string.format("hub %s, zoomable map %s",
      tostring(bar0), tostring(sZoomBar)))
  else
    sZoomBar = bar0
    F.check(tag .. ": control: A changes the help bar when it really zooms", bar0 ~= barAfterA,
      string.format("%s -> %s", tostring(bar0), tostring(barAfterA)))
    F.press("A", 3); F.idle(90)   -- back to the full view, so the control bar is the zoomed-out one
  end

  local moved, zoomed = false, false
  for i, k in ipairs(PROBE) do
    F.press(k, 3); F.idle(45)
    local r = rm()
    if r then
      if before and (r.x ~= before.x or r.y ~= before.y) then moved = true end
      if r.zoomed ~= 0 then zoomed = true end
    end
    if i == #PROBE then F.shot(tag .. "_map_probed") end
    if F.reportCrash(tag .. "_probe" .. i) then break end
  end
  -- a seeded mash on top of the single presses
  for _ = 1, 240 do
    if rnd(3) == 0 then
      local keys = { "A", "B", "Up", "Down", "Left", "Right", "L", "R", "Select", "Start" }
      joypad.set({ [keys[rnd(#keys) + 1]] = true })
    else
      joypad.set({})
    end
    emu.frameadvance()
  end
  joypad.set({}); F.idle(60)
  local after = rm()
  F.L("  " .. tag .. " after the mash: " .. rmStr(after))
  F.shot(tag .. "_map_mashed")

  if frozen then
    F.check(tag .. ": the cursor cannot be moved on an off-map section", not moved,
      string.format("%s -> %s", rmStr(before), rmStr(after)))
    F.check(tag .. ": the map cannot be zoomed on an off-map section", not zoomed,
      string.format("%s -> %s", rmStr(before), rmStr(after)))
  else
    F.check(tag .. ": control: the cursor moves", moved, string.format("%s -> %s", rmStr(before), rmStr(after)))
    F.check(tag .. ": control: A zooms in", zoomed, string.format("%s -> %s", rmStr(before), rmStr(after)))
  end

  F.check(tag .. ": B leaves the region map", leftTheMap(tag), "menu " .. menuIdx())
  F.press("B", 2)
  F.check(tag .. ": the field comes back with control", backToField(tag))
  F.check(tag .. ": the PokeNav's resources are freed", nav() == 0, string.format("%08X", nav()))
  F.check(tag .. ": the heap is as before the PokeNav opened", heap() == heap0,
    string.format("%d -> %d", heap0, heap()))
  F.check(tag .. ": the live sprite count is as before", liveSprites() == spr0,
    string.format("%d -> %d", spr0, liveSprites()))
  -- ensureFree() steps Left/Right, which is "stuck" in the hub 2F stairwell: a vertical step
  -- proves control just as well there.
  F.check(tag .. ": the field is walkable", F.ensureFree() or F.step("Down") or F.step("Up"))
  F.check(tag .. ": no crash screen", not F.crashScreen())
  F.shot(tag .. "_field")
end

F.run(function()
  if not F.check("boots to the hub", F.boot(HUB_G)) then F.finish(); return end
  for _, id in ipairs({ FLAG_OPENED_START_MENU, FLAG_SYS_POKEMON_GET, FLAG_SYS_POKENAV_GET }) do setFlag(id) end
  F.w8(F.sb2() + S.SaveBlock2.introDoneBits, F.r8(F.sb2() + S.SaveBlock2.introDoneBits) | 7)
  for _ = 1, 10 do if F.ensureFree() then break end F.press("B", 3); F.idle(30) end

  -- The control runs first so the hub cases have a real zoomable map's help bar to compare with.
  if F.check("warp to Slateport City", F.warpTo(0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, "slateport")) then
    backToField("slateport_arrive"); F.ensureFree()
    mapCase("slateport", false)
  end

  if F.check("warp back to hub 1F", F.warpTo(1, 0, 0, 0, 0, 0, 0, 0, 0, HUB_G, HUB_1F, "hub1f")) then
    backToField("hub1f_arrive"); F.ensureFree()
    mapCase("hub1f", true)
  end

  if F.check("warp to hub 2F", F.warpTo(1, 0, 0, 0, 0, 1, 0, 0, 0, HUB_G, HUB_2F, "hub2f")) then
    backToField("hub2f_arrive"); F.ensureFree()
    mapCase("hub2f", true)
  end

  -- A soft reset held while the frozen map is up. The zoom-disabled page allocates the same
  -- substructs as the live one, so Continue must still come back to the map the game was saved on.
  if F.check("warp back to hub 1F for the reset", F.warpTo(1, 0, 0, 0, 0, 0, 0, 0, 0, HUB_G, HUB_1F, "hubreset")) then
    backToField("reset_arrive"); F.ensureFree()
    F.w16(S.gSaveAttemptStatus, 0xFFFF)
    F.press("Start", 2); F.idle(60)
    if F.check("reset: the Start menu offers SAVE", F.selectStartIcon(USM_ICO_SAVE)) then
      for i = 1, 3000 do
        if F.r16(S.gSaveAttemptStatus) ~= 0xFFFF then break end
        if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
        emu.frameadvance()
      end
      joypad.set({})
    end
    F.check("reset: the game saved", F.r16(S.gSaveAttemptStatus) == 1, tostring(F.r16(S.gSaveAttemptStatus)))
    backToField("reset_saved")
    local savedGrp, savedMap = F.grp(), F.mapn()
    if F.check("reset: the PokeNav opens", openPokenav("reset")) then
      F.press("A", 2)   -- MAP
      waitIdx(function(i) return i == IDX_REGION_MAP end, 600)
      F.idle(60 + rnd(60))
      local before = F.cb2()
      for held = 1, 600 do
        joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance()
        if held >= 10 and F.cb2() ~= before then break end
      end
      joypad.set({})
      F.idle(120)
      F.check("reset: Continue after a reset on the frozen map", F.boot(nil, true))
      F.check("reset: Continue lands where the game was saved", F.grp() == savedGrp and F.mapn() == savedMap,
        string.format("%d/%d, saved on %d/%d", F.grp(), F.mapn(), savedGrp, savedMap))
      F.check("reset: the field is walkable after Continue", F.ensureFree())
      F.shot("reset_field")
    end
  end

  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)

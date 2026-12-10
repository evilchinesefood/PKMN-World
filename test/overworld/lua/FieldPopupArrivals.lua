-- The map-name pop-up on the arrivals MapPopupStress does not walk: surfing across a seam, riding
-- the Mach Bike across one, diving and emerging, and landing from FLY, in each region that has
-- them. Debug setup places the player (a warp to a tile, a Mew that knows FLY, SURF and DIVE, the
-- tools, badges and visited towns, a registered Mach Bike); every crossing is real input: the
-- D-pad on the water or the bike, A and YES to dive, B and YES to emerge, the party menu's FLY and
-- a town picked on the fly map.
--
-- For each arrival the pop-up task must start, the banner must come fully on screen (BG0HOFS 0)
-- and be shot there, the task must end by itself, and the field's window registers must come back
-- (WINOUT 0x0101, WIN0H 0x00FF, BG0HOFS 0). The pop-up shows the arrival map's own section: the
-- name the region map and the fly map give that place, read from gRegionMapEntries.
--
-- Knobs (runner --env): PW_FPA_ONLY=<text> runs the cases whose tag contains it.
-- Run via test/overworld/mgba-run.sh test/overworld/lua/FieldPopupArrivals.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "FieldPopupArrivals")

local HUB_GROUP = 100
local CONTEXT_RUNNING = 0
local PARTY_SIZE = 6
local SPECIES_MEW = 151
local MOVE_FLY, MOVE_SURF, MOVE_DIVE = 19, 57, 291
local ITEM_MACH_BIKE, ITEM_SURF_TOOL, ITEM_DIVE_TOOL = 707, 876, 880
local AVATAR_MACH_BIKE, AVATAR_SURFING, AVATAR_UNDERWATER = 1 << 1, 1 << 3, 1 << 4
local USM_ICO_PARTY = 1
local REG_WINOUT = 0x0400004A
local WINOUT_FIELD = 0x0101
local GPU_WIN0H, GPU_BG0HOFS = 0x40, 0x10
local SYSTEM_FLAGS = 0x948
local FLAG_JOHTO_BASE = 0x6000
local ONLY = os.getenv("PW_FPA_ONLY")

local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  F.idle(20)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
  return F.r8(S.gPartiesCount)
end
local function addItem(id, qty) runScript({ 0x44, id & 0xFF, id >> 8, qty & 0xFF, qty >> 8, 0x02 }) end
local function flagAddr(n)
  if n >= FLAG_JOHTO_BASE then return F.sb3() + S.SaveBlock3.johtoFlags + (n - FLAG_JOHTO_BASE) // 8 end
  return F.sb1() + S.SaveBlock1.flags + n // 8
end
local function flag(n) local a = flagAddr(n); F.w8(a, F.r8(a) | (1 << (n % 8))) end
local function setRegion(r) F.w32(S.gCurrentRegion, r); F.w8(F.sb2() + S.SaveBlock2.currentRegion, r) end

local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function avatar() return F.r8(S.gPlayerAvatar) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function awaitControl(budget)
  local calm = 0
  for i = 1, budget or 900 do
    calm = hasControl() and calm + 1 or 0
    if calm >= 10 then return true end
    if calm == 0 and i % 40 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return hasControl()
end

local function popupActive() return F.taskLive(S.Task_MapNamePopUpWindow) end
local function regs()
  return F.r16(REG_WINOUT), F.r16(S.sGpuRegBuffer + GPU_WIN0H), F.r16(S.sGpuRegBuffer + GPU_BG0HOFS)
end
local function mapsecName()
  -- gMapHeader.regionMapSectionId is the u16 at +0x14 (struct MapHeader); the region map entry's
  -- name pointer is its first field (struct RegionMapLocation, stride from symbols).
  local sec = F.r16(S.gMapHeader + S.MapHeader.regionMapSectionId)
  return sec
end

-- From the moment of the trigger: the pop-up starts, slides fully on screen (shot there), ends by
-- itself and gives the field's registers back.
local function watchPopup(tag, budget)
  local started, onAt = nil, nil
  for i = 1, budget or 600 do
    if not started and popupActive() then started = i end
    if started and not onAt and select(3, regs()) == 0 and i > started + 30 then
      onAt = i
      F.idle(6); F.shot(tag)
    end
    if onAt then break end
    if i % 60 == 0 and F.reportCrash(tag) then break end
    F.idle(1)
  end
  F.check(tag .. ": a pop-up starts", started ~= nil, string.format("%d/%d", F.grp(), F.mapn()))
  F.check(tag .. ": the banner comes fully on screen", onAt ~= nil, started and ("started at frame " .. started) or "")
  local frames = 0
  while popupActive() and frames < 900 do F.idle(1); frames = frames + 1 end
  F.idle(10)
  local winout, win0h, hofs = regs()
  F.check(tag .. ": the pop-up ends by itself", not popupActive(), frames .. " frames")
  F.check(tag .. ": the field's window registers are back",
    winout == WINOUT_FIELD and win0h == 0x00FF and hofs == 0,
    string.format("WINOUT=%04X WIN0H=%04X BG0HOFS=%04X", winout, win0h, hofs))
  if F.reportCrash(tag) then F.check(tag .. ": no crash screen", false) end
  return started ~= nil
end

local function warpToCoords(g, m, x, y, tag)
  for _ = 1, 4 do
    awaitControl(600)
    F.dbg(); F.sel(0); F.sel(1); F.idle(20)
    F.spin(d(g)); F.spin(d(m))
    F.press("A", 2)
    for _ = 1, 400 do
      F.w8(S.sWarpDestination + 2, 0xFF)
      F.w16(S.sWarpDestination + 4, x)
      F.w16(S.sWarpDestination + 6, y)
      F.idle(1)
      local px, py = F.pos()
      if F.ow() and F.grp() == g and F.mapn() == m and px == x and py == y then
        F.idle(60)
        while popupActive() do F.idle(1) end
        awaitControl(900)
        F.L(string.format("  WARP %s ok (%d,%d) avatar=%02X", tag, px, py, avatar()))
        return true
      end
    end
    F.bOut(5)
  end
  F.shot(tag .. "_warpfail")
  return false
end

-- Hold a direction until the map changes (at most `tiles` tiles), then let go.
local function crossTo(dir, g, m, tiles)
  for _ = 1, (tiles or 8) * 20 do
    joypad.set({ [dir] = true }); emu.frameadvance()
    if F.grp() == g and F.mapn() == m then joypad.set({}); return true end
  end
  joypad.set({})
  return F.grp() == g and F.mapn() == m
end

local function case(tag, body)
  if ONLY and not tag:find(ONLY, 1, true) then return end
  F.L("== " .. tag .. " ==")
  local ok, err = pcall(body)
  if not ok then F.check(tag .. ": ran without a Lua error", false, tostring(err)) end
  if F.reportCrash(tag) then F.check(tag .. ": no crash screen", false) end
  awaitControl(600)
end

-- ---------------------------------------------------------------- surf across a seam
local SURF_SEAMS = {
  { tag = "kanto_surf_pallet_route21", region = 1, g = 37, m = 0, x = 8, y = 17, dir = "Down", back = "Up", to = { 37, 39 } },
  { tag = "johto_surf_newbark_route27", region = 2, g = 75, m = 0, x = 26, y = 12, dir = "Right", back = "Left", to = { 98, 4 } },
  { tag = "hoenn_surf_route124_route126", region = 3, g = 0, m = 39, x = 25, y = 77, dir = "Down", back = "Up", to = { 0, 41 } },
}

local function surfSeam(c)
  if not F.check(c.tag .. ": warped onto the water", warpToCoords(c.g, c.m, c.x, c.y, c.tag)) then return end
  setRegion(c.region)
  F.check(c.tag .. ": surfing", (avatar() & AVATAR_SURFING) ~= 0, string.format("avatar %02X", avatar()))
  local crossed = crossTo(c.dir, c.to[1], c.to[2], 6)
  F.check(c.tag .. ": surfed across the seam", crossed, string.format("%d/%d", F.grp(), F.mapn()))
  if not crossed then F.shot(c.tag .. "_stuck"); return end
  watchPopup(c.tag .. "_there")
  awaitControl(300)
  local back = crossTo(c.back, c.g, c.m, 6)
  F.check(c.tag .. ": surfed back", back, string.format("%d/%d", F.grp(), F.mapn()))
  if back then watchPopup(c.tag .. "_back") end
end

-- ---------------------------------------------------------------- bike across a seam
local function bikeSeam()
  local tag = "johto_bike_newbark_route29"
  if not F.check(tag .. ": warped to New Bark", warpToCoords(75, 0, 4, 12, tag)) then return end
  setRegion(2)
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_MACH_BIKE)
  F.press("Select", 2)
  for _ = 1, 120 do if (avatar() & AVATAR_MACH_BIKE) ~= 0 and hasControl() then break end; F.idle(1) end
  F.check(tag .. ": on the Mach Bike after SELECT", (avatar() & AVATAR_MACH_BIKE) ~= 0, string.format("avatar %02X", avatar()))
  local crossed = crossTo("Left", 75, 2, 10)
  F.check(tag .. ": rode across into Route 29", crossed, string.format("%d/%d", F.grp(), F.mapn()))
  if not crossed then F.shot(tag .. "_stuck"); return end
  watchPopup(tag .. "_route29")
  -- Back and forth at bike speed, one tile each way, so each pop-up arrives while the last slides.
  local onRoute = true
  for _ = 1, 8 do
    local ok = onRoute and crossTo("Right", 75, 0, 2) or (not onRoute and crossTo("Left", 75, 2, 2))
    if not ok then break end
    onRoute = not onRoute
  end
  F.shot(tag .. "_thrash")
  local frames = 0
  while popupActive() and frames < 1200 do F.idle(1); frames = frames + 1 end
  F.idle(10)
  local winout, win0h, hofs = regs()
  F.check(tag .. ": the thrash's last pop-up ends by itself", not popupActive(), frames .. " frames")
  F.check(tag .. ": window registers back after the thrash", winout == WINOUT_FIELD and win0h == 0x00FF and hofs == 0,
    string.format("WINOUT=%04X WIN0H=%04X BG0HOFS=%04X", winout, win0h, hofs))
end

-- ---------------------------------------------------------------- dive and emerge
local function diveCase()
  local tag = "hoenn_dive_route124"
  if not F.check(tag .. ": warped onto deep water", warpToCoords(0, 39, 10, 5, tag)) then return end
  setRegion(3)
  F.press("A", 2)
  local dived = false
  for i = 1, 1500 do
    if F.grp() == 0 and F.mapn() == 50 then dived = true; break end
    if i % 20 == 0 then F.press("A", 2) else F.idle(1) end
  end
  F.check(tag .. ": dived to Underwater Route 124", dived, string.format("%d/%d avatar %02X", F.grp(), F.mapn(), avatar()))
  if not dived then return end
  watchPopup(tag .. "_underwater")
  awaitControl(600)
  F.press("B", 2)
  local up = false
  for i = 1, 1500 do
    if F.grp() == 0 and F.mapn() == 39 then up = true; break end
    if i % 20 == 0 then F.press("A", 2) else F.idle(1) end
  end
  F.check(tag .. ": emerged on Route 124", up, string.format("%d/%d", F.grp(), F.mapn()))
  if up then watchPopup(tag .. "_emerged") end
end

-- ---------------------------------------------------------------- FLY
local function inPartyMenu()
  local c = F.cb2()
  return c == S.CB2_UpdatePartyMenu or c == S.CB2_InitPartyMenu or c == S.CB2_PartyMenuFromStartMenu
end
local function inFlyMap() local c = F.cb2(); return c == S.CB2_FlyMap or c == S.CB2_OpenFlyMap end
local function openFlyMap(tag)
  for _ = 1, 3 do
    awaitControl(600)
    F.press("Start", 2); F.idle(70)
    if F.selectStartIcon(USM_ICO_PARTY) then
      F.press("A", 3)
      for _ = 1, 240 do F.idle(4); if inPartyMenu() then break end end
      if inPartyMenu() then
        F.idle(40)
        F.press("A", 3); F.idle(50)
        F.press("Down", 2); F.idle(12)
        F.press("A", 3)
        for _ = 1, 300 do F.idle(4); if inFlyMap() then F.idle(60); return true end end
      end
    end
    for _ = 1, 8 do F.press("B", 3); F.idle(20) end
  end
  F.shot(tag .. "_noflymap")
  return false
end
local function rm() local p = F.r32(S.sRegionMap); if p < 0x02000000 or p >= 0x02040000 then return nil end return p end
local function cursor()
  local p = rm(); if not p then return -1, -1 end
  return F.r16(p + 0x00), F.r8(p + 0x02)
end
local MAPSECTYPE_CITY_CANFLY = 2
-- Sweep the fly map row by row from the top left until the cursor rests on a town FLY can reach
-- other than the one it opened on.
local function pickOtherTown()
  local start = cursor()
  for _ = 1, 20 do F.press("Up", 2); F.idle(6) end
  for _ = 1, 32 do F.press("Left", 2); F.idle(6) end
  for row = 1, 20 do
    local dir = row % 2 == 1 and "Right" or "Left"
    for _ = 1, 32 do
      F.press(dir, 2); F.idle(10)
      local sec, typ = cursor()
      if typ == MAPSECTYPE_CITY_CANFLY and sec ~= start then return sec end
    end
    F.press("Down", 2); F.idle(10)
    local sec, typ = cursor()
    if typ == MAPSECTYPE_CITY_CANFLY and sec ~= start then return sec end
  end
  return nil
end

local FLY = {
  { tag = "hoenn_fly", g = 0, m = 0, w = 3, region = 3, badge = SYSTEM_FLAGS + 0x7 + 5,
    towns = { 0x957, 0x958, 0x959, 0x95A, 0x95B, 0x95C, 0x95D, 0x95E, 0x95F, 0x960, 0x961, 0x962, 0x963, 0x964 } },
  { tag = "johto_fly", g = 75, m = 1, w = 0, region = 2, badge = FLAG_JOHTO_BASE + 0x3F8 + 4,
    towns = { 0x6025, 0x6026, 0x602E, 0x6088, 0x60EA, 0x6104, 0x6143, 0x615A, 0x6189, 0x61B5 } },
  { tag = "kanto_fly", g = 37, m = 1, w = 0, region = 1, badge = 0xA40 + 0x0B + 2,
    towns = { 0xD40, 0xD41, 0xD42, 0xD43, 0xD44, 0xD45, 0xD46, 0xD47, 0xD48, 0xD4A } },
}

local function flyCase(r)
  flag(r.badge)
  for _, f in ipairs(r.towns) do flag(f) end
  local gh, gt, go = d(r.g); local mh, mt, mo = d(r.m); local wh, wt, wo = d(r.w)
  if not F.check(r.tag .. ": warped to the start town", F.warpTo(gh, gt, go, mh, mt, mo, wh, wt, wo, r.g, r.m, r.tag)) then return end
  setRegion(r.region)
  while popupActive() do F.idle(1) end
  awaitControl(900)
  F.step("Down")
  if not F.check(r.tag .. ": the fly map opens from the party menu", openFlyMap(r.tag)) then return end
  local picked = pickOtherTown()
  F.check(r.tag .. ": another town is picked", picked ~= nil, tostring(picked))
  if not picked then return end
  F.shot(r.tag .. "_flymap")
  local g0, m0 = F.grp(), F.mapn()
  F.press("A", 2)
  local landed = false
  for i = 1, 1500 do
    if F.ow() and (F.grp() ~= g0 or F.mapn() ~= m0) then landed = true; break end
    if i % 60 == 0 and F.reportCrash(r.tag) then break end
    F.idle(1)
  end
  F.check(r.tag .. ": the flight lands on another map", landed, string.format("%d/%d", F.grp(), F.mapn()))
  if not landed then return end
  watchPopup(r.tag .. "_landed")
  local sec = mapsecName()
  F.check(r.tag .. ": landed in the section picked on the fly map", sec == picked,
    string.format("map section %d, picked %d", sec, picked))
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.check("a Mew leads", createMon(SPECIES_MEW, 60, { MOVE_FLY, MOVE_SURF, MOVE_DIVE }) == 1)
  addItem(ITEM_SURF_TOOL, 1); addItem(ITEM_DIVE_TOOL, 1); addItem(ITEM_MACH_BIKE, 1)
  flag(SYSTEM_FLAGS) -- FLAG_SYS_POKEMON_GET: the wheel's POKeMON icon
  -- Every region's badges, so every water move is allowed.
  for i = 0, 7 do flag(SYSTEM_FLAGS + 0x7 + i); flag(0xA40 + 0x0B + i); flag(FLAG_JOHTO_BASE + 0x3F8 + i) end
  F.w16(F.sb1() + S.SaveBlock1.vars + (0x4021 - 0x4000) * 2, 9999) -- VAR_REPEL_STEP_COUNT

  for _, c in ipairs(SURF_SEAMS) do case(c.tag, function() surfSeam(c) end) end
  case("johto_bike", bikeSeam)
  case("hoenn_dive", diveCase)
  for _, r in ipairs(FLY) do case(r.tag, function() flyCase(r) end) end
  F.finish()
end)

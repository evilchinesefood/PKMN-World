-- The DexNav search HUD's own frame and palette against the field's windows (5fac7e7f4d).
--
-- The HUD draws a nine-tile frame at STD_WINDOW_BASE_TILE_NUM + 9 with BG palette 13, beside the
-- message box (DLG_WINDOW_BASE_TILE_NUM) and the selected Options frame (STD_WINDOW_BASE_TILE_NUM,
-- palette 14). Before the change it borrowed palette 14 and the standard frame's tiles. On a route
-- in each region (Hoenn Route 101, Kanto Route 1, Johto Route 29), with several Options frame types
-- and weathers, R starts a search with real input and the suite reads VRAM and palette RAM:
-- the HUD's tilemap uses tiles 0x223..0x22B with palette 13; those tiles and palette 13 hold the
-- ROM's DexNav frame art and palette; the message box and selected-frame tiles and palettes 14 and
-- 15 are byte-for-byte what they were before the search, and the selected frame still matches the
-- ROM art for that frame type. The search then meets a sign read a few frames after R (the sign's
-- message box must open over a cleanly erased HUD with intact frame tiles), a walk (the HUD holds)
-- and the Start menu (the search ends and BG0 is back to its pre-search tilemap). Run once by day
-- and once with --rtc at night.
--
-- PW_DNH_ONLY=<text> runs matching routes.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "DexNavHudFrames")

local ONLY = os.getenv("PW_DNH_ONLY")
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local SYS = 0x948
local FLAG_SYS_POKEMON_GET, FLAG_SYS_POKEDEX_GET = SYS, SYS + 1
local FLAG_SYS_DEXNAV_GET, FLAG_SYS_DEXNAV_SEARCHING = SYS + 0xBE, SYS + 0xBD
local VARS_START, VAR_DEXNAV_SPECIES, VAR_REPEL_STEP_COUNT = 0x4000, 0x40FE, 0x4021
local STD, DEX, DLG = 0x21A, 0x223, 0x200
local PAL_DEX, PAL_STD, PAL_DLG = 13, 14, 15
local SCRIPT_BUF = S.gStringVar4 + 960

local ROUTES = {
  { tag = "hoenn_route101", g = 0, n = 16, x = 5, y = 10, species = 263 },
  { tag = "kanto_route1", g = 37, n = 19, x = 9, y = 32, species = 16 },
  { tag = "johto_route29", g = 75, n = 2, x = 2, y = 14, species = 16 },
}
-- frame type, weather (0 none, 3 rain, 4 snow, 6 fog, 8 sandstorm), frames between R and the sign
local PASSES = {
  { frame = 0, weather = 0, signAfter = 2 },
  { frame = 1, weather = 3, signAfter = 8 },
  { frame = 7, weather = 6, signAfter = 30 },
  { frame = 13, weather = 8, signAfter = 1 },
  { frame = 19, weather = 4, signAfter = 90 },
}

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function flag(id, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + (id // 8), 1 << (id % 8)
  if on == nil then return (F.r8(a) & m) ~= 0 end
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function setVar(id, v) F.w16(F.sb1() + S.SaveBlock1.vars + (id - VARS_START) * 2, v) end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function runScript(b)
  for i, v in ipairs(b) do F.w8(SCRIPT_BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function settle()
  for _ = 1, 600 do
    if hasControl() then F.idle(30); if hasControl() then return true end end
    F.press("B", 2); F.idle(10)
  end
  return false
end
local function warp(r)
  local b = { 0x39, r.g, r.n, 0xFF }; le16(b, r.x); le16(b, r.y)
  b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 400 do
    F.idle(4)
    if F.reportCrash("warp") then return false end
    if F.grp() == r.g and F.mapn() == r.n and F.ow() then return settle() end
  end
  return false
end
local function setWeather(w)
  local b = { 0xA4 }; le16(b, w); b[#b + 1] = 0xA5; b[#b + 1] = 0x02
  runScript(b)
  F.idle(240)
  settle()
end
local function setFrameType(t)
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~(31 << 3)) | (t << 3))
end

-- ---- VRAM views -------------------------------------------------------------------------------
local function bg0cnt() return F.r16(S.sGpuRegBuffer + 8) end
local function tileAddr(t) return 0x06000000 + ((bg0cnt() >> 2) & 3) * 0x4000 + t * 32 end
local function mapAddr() return 0x06000000 + ((bg0cnt() >> 8) & 31) * 0x800 end
local function bytes(addr, n)
  local t = {}
  for i = 0, n - 1, 4 do t[#t + 1] = string.format("%08X", F.r32(addr + i)) end
  return table.concat(t)
end
local function tiles(first, count) return bytes(tileAddr(first), count * 32) end
local function pal(n) return bytes(0x05000000 + n * 32, 32) end
local function romFrame(ptrTable, index)
  local entry = ptrTable + index * 8
  return F.r32(entry), F.r32(entry + 4)
end
-- Tile 0 is the transparent tile whatever its palette: ClearWindowTilemap leaves the window's
-- palette on it, so those entries compare as empty.
local function tilemapRows(r0, r1)
  local t = {}
  for row = r0, r1 do
    local cells = {}
    for col = 0, 31 do
      local e = F.r16(mapAddr() + row * 64 + col * 2)
      if (e & 0x3FF) == 0 then e = 0 end
      cells[#cells + 1] = string.format("%04X", e)
    end
    t[#t + 1] = table.concat(cells)
  end
  return t
end
local function hudRow()
  for _, row in ipairs({ 0, 15 }) do
    local a = mapAddr() + row * 64
    if F.r16(a) == 0xD000 + DEX and F.r16(a + 29 * 2) == 0xD000 + DEX + 2 then return row end
  end
end
local function searching() return flag(FLAG_SYS_DEXNAV_SEARCHING) and F.r32(S.sDexNavSearchDataPtr) ~= 0 end
local function ended() return not flag(FLAG_SYS_DEXNAV_SEARCHING) and F.r32(S.sDexNavSearchDataPtr) == 0 end

local function snapshot()
  return { msg = tiles(DLG, STD - DLG), std = tiles(STD, 9), p14 = pal(PAL_STD), p15 = pal(PAL_DLG),
    map = tilemapRows(0, 19) }
end
local function sameFieldWindows(tag, before)
  local now = snapshot()
  F.check(tag .. ": message box tiles untouched", now.msg == before.msg)
  F.check(tag .. ": selected frame tiles untouched", now.std == before.std)
  F.check(tag .. ": palettes 14 and 15 untouched", now.p14 == before.p14 and now.p15 == before.p15,
    "p14 " .. before.p14:sub(1, 24) .. " -> " .. now.p14:sub(1, 24) .. " p15 " .. before.p15:sub(1, 24) .. " -> " .. now.p15:sub(1, 24))
end
local function checkHud(tag, dexTiles, dexPal)
  local row = hudRow()
  F.check(tag .. ": HUD frame drawn with tiles 0x223.. and palette 13", row ~= nil)
  F.check(tag .. ": HUD frame tiles hold the DexNav frame art", tiles(DEX, 9) == dexTiles)
  F.check(tag .. ": palette 13 holds the DexNav palette", pal(PAL_DEX) == dexPal, pal(PAL_DEX):sub(1, 32))
  return row
end
-- A search can bail with "It couldn't be found nearby" when no grass tile rolls; retry.
-- A bail prints a message box, which reloads the message box tiles and palette 15, so the caller
-- skips the untouched-windows comparison after a retry.
local retried = false
-- A search picks its tile at random and bails ("not found nearby") when the pick fails, which near
-- Route 29's west edge happens on most tries. Each try holds the SFC32 state (include/random.h) to a
-- fixed seed, so the tries are the same on every ROM whatever the frames before them consumed.
local function seedRng(i)
  for k, v in ipairs({ 0x1234ABCD + i, 0x0BADF00D, 0x5EED5EED, 7 + i }) do F.w32(S.gRngValue + (k - 1) * 4, v) end
end
local function startSearch(tag)
  retried = false
  for i = 1, 6 do
    seedRng(i)
    F.press("R", 2)
    for _ = 1, 60 do if searching() then return true end; F.idle(1) end
    retried = true
    settle()
  end
  return searching()
end
-- The sign is the tile above the start tile; walking into it from below reads it.
local function readSign()
  F.press("Up", 3)
  for _ = 1, 20 do
    if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_RUNNING then return end
    F.idle(1)
  end
  F.press("A", 2)
end
local function diffRows(a, b)
  local out = {}
  for i = 1, #a do
    if a[i] ~= b[i] then
      out[#out + 1] = tostring(i - 1)
      if #out == 1 then F.L("    row " .. (i - 1) .. " was " .. b[i]:sub(1, 64) .. "\n    now " .. a[i]:sub(1, 64)) end
    end
  end
  return table.concat(out, ",")
end

local function runPass(r, p, dexTiles, dexPal)
  local tag = string.format("%s_f%d_w%d", r.tag, p.frame, p.weather)
  setFrameType(p.frame)
  if not F.check(tag .. ": warp", warp(r)) then return end
  if p.weather ~= 0 then setWeather(p.weather) end
  F.idle(30)
  -- The Start menu leaves its own colours in palettes 14 and 15 and the sign's message box reloads
  -- them, so each comparison below is made against a snapshot taken after the same last window.
  F.press("Start", 2); F.idle(90); for _ = 1, 6 do F.press("B", 2); F.idle(30) end; settle()
  readSign(); F.idle(60); settle()
  local stdTiles = romFrame(S.sWindowFrames, p.frame)
  F.check(tag .. ": selected frame type is loaded at the standard frame tiles", tiles(STD, 9) == bytes(stdTiles, 288))
  local before = snapshot()

  -- 1. R, then the sign above a few frames later.
  setVar(VAR_DEXNAV_SPECIES, r.species)
  if not F.check(tag .. ": R starts a search", startSearch(tag)) then F.shot(tag .. "_no_search"); settle(); return end
  F.idle(20)
  checkHud(tag .. " search", dexTiles, dexPal)
  if retried then F.L("  " .. tag .. ": search retried after a bail message") else sameFieldWindows(tag .. " search", before) end
  F.shot(tag .. "_hud")
  F.idle(math.max(0, p.signAfter - 20))
  readSign()
  local opened = false
  for _ = 1, 120 do
    if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_RUNNING or F.r8(S.sLockFieldControls) ~= 0 then opened = true end
    F.idle(1)
  end
  F.check(tag .. ": the sign opened", opened)
  F.check(tag .. ": the sign ended the search", ended())
  F.check(tag .. ": the HUD is gone under the sign", hudRow() == nil)
  sameFieldWindows(tag .. " sign", before)
  F.shot(tag .. "_sign")
  F.check(tag .. ": control returns after the sign", settle())
  local after = tilemapRows(0, 19)
  local d1 = diffRows(after, before.map)
  F.check(tag .. ": BG0 tilemap back to its pre-search state", d1 == "", "rows " .. d1)

  -- 2. A walk with the HUD up, then the Start menu.
  F.press("Start", 2); F.idle(90); for _ = 1, 6 do F.press("B", 2); F.idle(30) end; settle()
  before = snapshot()
  if not F.check(tag .. ": R starts a second search", startSearch(tag)) then settle(); return end
  F.idle(20)
  local stepped = F.step("Down") and F.step("Down")
  F.check(tag .. ": walked with the HUD up", stepped)
  if searching() then
    checkHud(tag .. " walk", dexTiles, dexPal)
    if not retried then sameFieldWindows(tag .. " walk", before) end
    F.shot(tag .. "_walk")
  end
  F.press("Start", 2); F.idle(90)
  F.shot(tag .. "_start_menu")
  for _ = 1, 6 do F.press("B", 2); F.idle(30) end
  F.check(tag .. ": control returns after the Start menu", settle())
  F.check(tag .. ": the Start menu ended the search", ended())
  local rows = tilemapRows(0, 19)
  local d2 = diffRows(rows, before.map)
  F.check(tag .. ": BG0 tilemap clean after the Start menu", d2 == "", "rows " .. d2)
  sameFieldWindows(tag .. " end", before)
  F.check(tag .. ": no crash", not F.crashScreen())
  if p.weather ~= 0 then setWeather(0) end
end

F.run(function()
  if not F.boot(100) then F.finish(); return end
  F.dbg(); F.idle(40); F.sel(2); F.idle(40)
  for _ = 1, 9 do F.press("Down", 2); F.idle(12) end
  F.press("A", 2); F.idle(180); F.bOut(6); F.idle(60)
  flag(FLAG_SYS_POKEMON_GET, true); flag(FLAG_SYS_POKEDEX_GET, true); flag(FLAG_SYS_DEXNAV_GET, true)
  setVar(VAR_REPEL_STEP_COUNT, 250)
  F.ensureFree()
  local dexTilesPtr, dexPalPtr = S.gTextWindowFrame1_Gfx, S.sTextWindowDexNavFrame
  local dexTiles, dexPal = bytes(dexTilesPtr, 288), bytes(dexPalPtr, 32)
  for _, r in ipairs(ROUTES) do
    if not ONLY or r.tag:find(ONLY, 1, true) then
      for _, p in ipairs(PASSES) do runPass(r, p, dexTiles, dexPal) end
    end
  end
  F.finish()
end)

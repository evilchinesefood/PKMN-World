-- The map-name pop-up meets a wild battle, a DexNav search and the Start menu.
--
-- In each region the player crosses an outdoor seam onto a route (Oldale Town to Route 103, New Bark
-- Town to Route 29, Lavender Town to Route 10) and, while the pop-up that crossing starts is still up:
--   1. paces in grass until a wild battle starts (a Lure doubles the odds), then runs from it;
--   2. presses R for a DexNav search once the pop-up is fully on screen;
-- For those two the player is warped from the town straight onto the route's nearest grass, which
-- starts the pop-up on arrival (a new map section) with the player already in the grass. Kanto's
-- grass is Route 1's, as Route 10 has none near Lavender.
--   3. presses Start once the pop-up is fully on screen (the menu's clock row was stripped from this
--      game, so the menu's top right is blank).
-- The pop-up must be gone when the battle screen, the DexNav HUD or the menu is up; BG0 outside the
-- HUD rows must be the field's tilemap from before the crossing (no banner tiles left behind); and
-- once the field has control again the pop-up task is gone and WINOUT 0x0101, WIN0H 0x00FF and
-- BG0HOFS 0 are the field's.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "MapPopupBattleDexNavStart")

local CONTEXT_RUNNING = 0
local SYS = 0x948
local FLAG_SYS_POKEDEX_GET, FLAG_SYS_DEXNAV_GET, FLAG_SYS_DEXNAV_SEARCHING = SYS + 1, SYS + 0xBE, SYS + 0xBD
local VARS_START, VAR_DEXNAV_SPECIES, VAR_REPEL_STEP_COUNT = 0x4000, 0x40FE, 0x4021
local LURE = 0x8000
local REG_WINOUT, GPU_WIN0H, GPU_BG0HOFS = 0x0400004A, 0x40, 0x10
local MB_TALL_GRASS, MB_LONG_GRASS = 2, 3
local DEX = 0x223

local SEAMS = {
  { tag = "h", g = 0, n = 10, x = 9, y = 0, dir = "Up", species = 263 },             -- Oldale -> Route 103
  { tag = "j", g = 75, n = 0, x = 1, y = 12, dir = "Left", pre = 1, species = 16 },  -- New Bark -> Route 29
  -- Route 10 has no grass near Lavender: the Kanto grass is Route 1's, by the Pallet Town sign.
  { tag = "k", g = 37, n = 4, x = 10, y = 0, dir = "Up", species = 16,               -- Lavender -> Route 10
    grassFrom = { 37, 19, 9, 32 } },
}

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function flag(id, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + (id // 8), 1 << (id % 8)
  if on == nil then return (F.r8(a) & m) ~= 0 end
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function setVar(id, v) F.w16(F.sb1() + S.SaveBlock1.vars + (id - VARS_START) * 2, v) end
local function popupLive() return F.taskLive(S.Task_MapNamePopUpWindow) end
local function hofs() return F.r16(S.sGpuRegBuffer + GPU_BG0HOFS) end
local function regs() return F.r16(REG_WINOUT), F.r16(S.sGpuRegBuffer + GPU_WIN0H), hofs() end
local function inBattle() return (F.cb2() & ~1) == (S.BattleMainCB2 & ~1) end

-- ---- setup only: a warp through an EWRAM script ------------------------------------------------
local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function settle()
  for _ = 1, 600 do
    if hasControl() then F.idle(30); if hasControl() then return true end end
    F.press("B", 2); F.idle(10)
  end
  return false
end
local function warpXY(g, n, x, y)
  settle()
  local b = { 0x39, g, n, 0xFF }
  le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  for i, v in ipairs(b) do F.w8(SCRIPT_BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 900 do
    F.idle(2)
    local px, py = F.pos()
    if F.grp() == g and F.mapn() == n and px == x and py == y and hasControl() then return true end
  end
  -- A first arrival in a region can page a message of its own.
  local px, py = F.pos()
  return settle() and F.grp() == g and F.mapn() == n and px == x and py == y
end

-- ---- the field: BG0's tilemap and the grass ----------------------------------------------------
local function bg0cnt() return F.r16(S.sGpuRegBuffer + 8) end
local function mapAddr() return 0x06000000 + ((bg0cnt() >> 8) & 31) * 0x800 end
-- Tile 0 is the transparent tile whatever its palette, so those entries compare as empty.
local function bg0Rows()
  local t = {}
  for row = 0, 19 do
    local cells = {}
    for col = 0, 29 do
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
-- Rows of BG0 that differ from `before`, leaving out the HUD's five rows from `skip`.
local function changedRows(before, skip)
  local now, out = bg0Rows(), {}
  for i = 1, #now do
    local row = i - 1
    if not (skip and row >= skip and row < skip + 5) and now[i] ~= before[i] then out[#out + 1] = tostring(row) end
  end
  return table.concat(out, ",")
end

local function behavior(x, y)
  local w = F.r32(S.gBackupMapLayout + S.BackupMapLayout.width)
  local map = F.r32(S.gBackupMapLayout + S.BackupMapLayout.map)
  if map < 0x02000000 then return 0 end
  local id = F.r16(map + ((x + 7) + (y + 7) * w) * 2) & S.Metatiles.idMask
  local layout = F.r32(S.gMapHeader + S.MapHeader.mapLayout)
  local small = F.r8(layout + S.MapLayout.isFrlg) ~= 0 or F.r8(layout + S.MapLayout.isJohto) ~= 0
  local nPrimary = small and S.Metatiles.inPrimaryFrlg or S.Metatiles.inPrimary
  local ts, localId
  if id < nPrimary then ts, localId = F.r32(layout + S.MapLayout.primaryTileset), id
  else ts, localId = F.r32(layout + S.MapLayout.secondaryTileset), id - nPrimary end
  if ts < 0x08000000 then return 0 end
  local attrs = F.r32(ts + S.Tileset.metatileAttributes)
  if (F.r8(ts + S.Tileset.flags1) & S.Tileset.hasFrlgAttributesBit) ~= 0 then
    return F.r32(attrs + localId * 4) & S.Metatiles.behaviorMaskFrlg
  end
  return F.r16(attrs + localId * 2) & S.Metatiles.behaviorMask
end
local function isGrass(x, y) local b = behavior(x, y); return b == MB_TALL_GRASS or b == MB_LONG_GRASS end
local function blocked(x, y)
  local w = F.r32(S.gBackupMapLayout + S.BackupMapLayout.width)
  local h = F.r32(S.gBackupMapLayout + S.BackupMapLayout.height)
  local map = F.r32(S.gBackupMapLayout + S.BackupMapLayout.map)
  if x < 0 or y < 0 or x + 14 >= w or y + 14 >= h then return true end
  return (F.r16(map + ((x + 7) + (y + 7) * w) * 2) & 0x0C00) ~= 0
end
-- Shortest walkable path to the nearest grass tile, as a list of directions.
local function pathToGrass()
  local sx, sy = F.pos()
  local q, head, prev = { { sx, sy } }, 1, { [sx .. "," .. sy] = false }
  while head <= #q and head < 600 do
    local x, y = q[head][1], q[head][2]; head = head + 1
    if isGrass(x, y) then
      local dirs, k = {}, x .. "," .. y
      while prev[k] do
        local p = prev[k]
        table.insert(dirs, 1, (x > p[1] and "Right") or (x < p[1] and "Left") or (y > p[2] and "Down") or "Up")
        x, y = p[1], p[2]; k = x .. "," .. y
      end
      return dirs
    end
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
      local nx, ny = x + d[1], y + d[2]
      local k = nx .. "," .. ny
      if prev[k] == nil and not blocked(nx, ny) then prev[k] = { x, y }; q[#q + 1] = { nx, ny } end
    end
  end
end

-- Warp beside the seam, let the arrival pop-up end, then take the step that starts a new one.
local function cross(tag, s)
  if not F.check(tag .. ": reach the seam", warpXY(s.g, s.n, s.x, s.y), where()) then return false end
  for _ = 1, 600 do if not popupLive() then break end F.idle(1) end
  F.idle(30)
  for _ = 1, (s.pre or 0) do F.step(s.dir) end
  F.step(s.dir)
  for _ = 1, 60 do if popupLive() then return true end F.idle(1) end
  return false
end
local function fullyOnScreen()
  for _ = 1, 120 do if popupLive() and hofs() == 0 then return true end F.idle(1) end
  return false
end

-- Once control is back: the pop-up task is gone and the field's window registers are restored.
local function fieldRestored(tag)
  local ok = settle()
  for _ = 1, 600 do if not popupLive() then break end F.idle(1) end
  local winout, win0h, h = regs()
  F.check(tag .. ": control returns", ok, where())
  F.check(tag .. ": no pop-up task left", not popupLive())
  F.check(tag .. ": window registers are the field's", winout == 0x0101 and win0h == 0x00FF and h == 0,
    string.format("WINOUT=%04X WIN0H=%04X BG0HOFS=%04X", winout, win0h, h))
  F.check(tag .. ": no crash screen", not F.reportCrash(tag))
end

-- The nearest grass on the route past the seam (or from `grassFrom`), found once per region.
local function grassSpot(s)
  if s.spot then return s.spot end
  if s.grassFrom then
    if not warpXY(table.unpack(s.grassFrom)) then return nil end
  elseif not cross(s.tag .. "_grass", s) then
    return nil
  end
  local path = pathToGrass()
  if not path then return nil end
  local x, y = F.pos()
  local dx = { Right = 1, Left = -1, Up = 0, Down = 0 }
  local dy = { Down = 1, Up = -1, Right = 0, Left = 0 }
  for _, d in ipairs(path) do x, y = x + dx[d], y + dy[d] end
  local pace
  -- Sideways first: a step held up or down can walk on into a sign (Route 1's is above the spot).
  for _, d in ipairs({ "Left", "Right", "Up", "Down" }) do
    if not pace and isGrass(x + dx[d], y + dy[d]) and not blocked(x + dx[d], y + dy[d]) then pace = d end
  end
  s.spot = { g = F.grp(), n = F.mapn(), x = x, y = y, pace = pace or "Up" }
  F.L(string.format("  %s grass at %d/%d (%d,%d), %d steps away, pacing %s", s.tag, s.spot.g, s.spot.n, x, y, #path, s.spot.pace))
  return s.spot
end
-- Warp from the town straight onto that grass: a new map section, so a pop-up starts on arrival.
local function arriveInGrass(s)
  local spot = grassSpot(s)
  if not spot or not warpXY(s.g, s.n, s.x, s.y) then return nil end
  for _ = 1, 600 do if not popupLive() then break end F.idle(1) end
  local ok = warpXY(spot.g, spot.n, spot.x, spot.y)
  return ok and popupLive() and spot or nil
end

-- 1. A wild battle that starts while the pop-up is up: pace in the grass with a Lure on.
local function battle(s)
  local tag = s.tag .. "_battle"
  setVar(VAR_REPEL_STEP_COUNT, LURE | 250)
  local back = { Up = "Down", Down = "Up", Left = "Right", Right = "Left" }
  local liveAtStart, arrived = false, false
  -- About one grass step in five meets a Pokemon with the Lure, and the pop-up lasts about seven
  -- steps, so the arrival repeats until an encounter begins while it is up.
  for try = 1, 8 do
    local spot = arriveInGrass(s)
    if not spot then break end
    arrived = true
    local steps, d = 0, spot.pace
    while popupLive() and not inBattle() and steps < 30 do
      local live = popupLive()
      F.step(d); steps = steps + 1; d = back[d]
      if not hasControl() or inBattle() then liveAtStart = live; break end
    end
    for _ = 1, 240 do if inBattle() then break end F.idle(1) end
    F.L(string.format("  %s try %d: %d steps, battle=%s, pop-up up when it began=%s", tag, try, steps,
      tostring(inBattle()), tostring(liveAtStart)))
    if inBattle() then break end
  end
  setVar(VAR_REPEL_STEP_COUNT, 250)
  F.check(tag .. ": a pop-up is up on arrival in the grass", arrived, where())
  if not F.check(tag .. ": a wild battle starts with the pop-up up", inBattle() and liveAtStart) then settle(); return end
  F.check(tag .. ": the pop-up task is gone once the battle screen is up", not popupLive())
  F.idle(150); F.shot(tag .. "_intro")
  -- A pages the intro. Once "What will <mon> do?" prints the cursor is on FIGHT, so Down and
  -- Right reach RUN; A then pages "Got away safely!".
  local function battleLine()
    local t = {}
    for i = 0, 60 do
      local c = F.r8(S.gDisplayedStringBattle + i)
      if c == 0xFF then break end
      t[#t + 1] = (c >= 0xD5 and c <= 0xEE) and string.char(97 + c - 0xD5) or (c == 0) and " " or ""
    end
    return table.concat(t)
  end
  local runs = 0
  for _ = 1, 200 do
    if F.ow() then break end
    local line = battleLine()
    if runs < 3 and line:find("will", 1, true) and line:find("do", 1, true) then
      F.idle(30)
      if runs == 0 then F.shot(tag .. "_menu") end
      F.press("Down", 2); F.idle(10); F.press("Right", 2); F.idle(10); F.press("A", 2)
      runs = runs + 1
    else
      F.press("A", 2)
    end
    F.idle(30)
  end
  F.check(tag .. ": the run ends the battle", F.ow(), string.format("cb2=%08X", F.cb2()))
  fieldRestored(tag)
  F.shot(tag .. "_after")
end

-- 2. R for a DexNav search with the pop-up fully on screen, standing in the grass.
local function dexnav(s)
  local tag = s.tag .. "_dexnav"
  setVar(VAR_DEXNAV_SPECIES, s.species)
  local searching = false
  for try = 1, 4 do
    if not warpXY(s.g, s.n, s.x, s.y) then break end
    for _ = 1, 600 do if not popupLive() then break end F.idle(1) end
    local field = bg0Rows()
    local spot = arriveInGrass(s)
    if not F.check(tag .. ": a pop-up is up on arrival in the grass", spot ~= nil, where()) then break end
    s.field = field
    F.check(tag .. ": the pop-up is fully on screen", fullyOnScreen())
    if try == 1 then F.shot(tag .. "_popup") end
    F.press("R", 2)
    for _ = 1, 60 do if flag(FLAG_SYS_DEXNAV_SEARCHING) and F.r32(S.sDexNavSearchDataPtr) ~= 0 then searching = true; break end F.idle(1) end
    F.L(string.format("  %s try %d: search=%s", tag, try, tostring(searching)))
    if searching then break end
    settle()
  end
  if not F.check(tag .. ": R starts a search with the pop-up up", searching, where()) then settle(); return end
  F.idle(20)
  local row = hudRow()
  F.check(tag .. ": the pop-up task is gone under the HUD", not popupLive())
  F.check(tag .. ": the HUD frame is drawn", row ~= nil)
  local d = changedRows(s.field, row)
  F.check(tag .. ": BG0 outside the HUD is the field's (no banner tiles left)", d == "", "rows " .. d)
  F.check(tag .. ": BG0 is not scrolled", hofs() == 0, string.format("BG0HOFS=%04X", hofs()))
  F.shot(tag .. "_hud")
  F.press("Start", 2); F.idle(90); for _ = 1, 6 do F.press("B", 2); F.idle(30) end
  fieldRestored(tag)
  local d2 = changedRows(s.field)
  F.check(tag .. ": BG0 is the field's after the search ends", d2 == "", "rows " .. d2)
end

-- 3. Start with the pop-up fully on screen.
local function start(s)
  local tag = s.tag .. "_start"
  if not F.check(tag .. ": reach the seam", warpXY(s.g, s.n, s.x, s.y), where()) then return end
  for _ = 1, 600 do if not popupLive() then break end F.idle(1) end
  local field = bg0Rows()
  if not F.check(tag .. ": a pop-up starts across the seam", cross(tag, s), where()) then return end
  F.check(tag .. ": the pop-up is fully on screen", fullyOnScreen())
  F.press("Start", 2)
  local opened = false
  for _ = 1, 60 do if not hasControl() and not popupLive() then opened = true; break end F.idle(1) end
  F.check(tag .. ": Start opens the menu and ends the pop-up", opened, "popup=" .. tostring(popupLive()))
  F.idle(40); F.shot(tag .. "_menu")
  for _ = 1, 6 do F.press("B", 2); F.idle(30) end
  fieldRestored(tag)
  local d = changedRows(field)
  F.check(tag .. ": BG0 is the field's after the menu closes", d == "", "rows " .. d)
  F.shot(tag .. "_after")
end

F.run(function()
  if not F.boot(100) then F.finish(); return end
  F.dbg(); F.idle(40); F.sel(2); F.idle(40)
  for _ = 1, 9 do F.press("Down", 2); F.idle(12) end
  F.press("A", 2); F.idle(180); F.bOut(6); F.idle(60)
  flag(FLAG_SYS_POKEDEX_GET, true); flag(FLAG_SYS_DEXNAV_GET, true)
  setVar(VAR_REPEL_STEP_COUNT, 250)
  F.ensureFree()
  local only = (os.getenv("PW_CASE_NAME") or ""):lower():match("_(%a)%a*$")
  for _, s in ipairs(SEAMS) do
    if not only or only == s.tag then
      start(s)
      battle(s)
      dexnav(s)
    end
  end
  F.L(string.format("frames=%d", emu.framecount()))
  F.finish()
end)

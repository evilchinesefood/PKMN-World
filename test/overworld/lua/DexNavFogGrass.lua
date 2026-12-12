-- DexNav's shaking grass looks like the fogged grass it stands on (#739).
--
-- A DexNav search shakes one grass tile with FLDEFF_SHAKING_GRASS, an opaque 16x16 grass sprite. Fog
-- is drawn by full-screen semi-transparent sprites that blend with the background, and field sprites
-- draw in front of them, so a sprite never passes through the hardware fog.
--
-- On Route 101's grass, for clear weather, horizontal fog and diagonal fog, by day and by night,
-- R starts a search and the suite waits for the shaking grass to be on screen. It reads the drawn
-- 16x16 cell from the framebuffer, hides the sprite for a few frames and reads the fogged grass
-- around it. The mean colour with the sprite drawn must stay within TOLERANCE of that grass, per
-- channel; clear weather is the control (the shaking art against the grass tile with no fog at all).
--
-- The fog is not even: horizontal fog lays streaks 16 pixels tall that repeat every 64, so one tile
-- row of grass reads up to 35 per channel lighter than another. The shaking grass has one palette
-- and can only match the fog's average, and the search picks its tile at random, so the reference is
-- that average: the grass of the target's own metatile on four consecutive tile rows (one fog
-- period, clear of the HUD at the top or the bottom), each row averaged and the rows weighted alike.
--
-- The last cases run the effect out of room (#1035). In fog the grass takes a palette of its own
-- before it asks for a sprite. With every sprite slot taken the search fails, and that palette
-- must be given back; with every palette slot taken the grass must settle for the ordinary grass
-- palette and leave the slot a wild Pokemon gives up to the search icon. The full pools are staged (free slots are
-- marked used for the length of one R press); the search itself is the real one.
--
-- PW_DFG_ONLY=<text> runs matching cases.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "DexNavFogGrass")

local ONLY = os.getenv("PW_DFG_ONLY")
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local SYS = 0x948
local FLAG_SYS_POKEMON_GET, FLAG_SYS_POKEDEX_GET = SYS, SYS + 1
local FLAG_SYS_DEXNAV_GET = SYS + 0xBE
local VAR_DEXNAV_SPECIES, VAR_REPEL_STEP_COUNT = 0x40FE, 0x4021
local SPECIES_ZIGZAGOON = 263
local SCRIPT_BUF = S.gStringVar4 + 960
local SP = S.Sprite
local OE = S.ObjectEvent
local TOLERANCE = 20 -- 8-bit channel units of the cell's mean colour
local PLAYER_CELL_X, PLAYER_CELL_Y = 112, 72 -- the camera keeps the player's tile here

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function flag(id, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + (id // 8), 1 << (id % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function setVar(id, v) F.w16(F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2, v) end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function runScript(b)
  for i, v in ipairs(b) do F.w8(SCRIPT_BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
-- B ends messages and menus; a wild battle (the no_palettes case walks the grass without a Repel)
-- only ends through RUN, which the level-100 lead always wins.
local function settle()
  local fled = false
  for _ = 1, 600 do
    if hasControl() then F.idle(30); if hasControl() then return true end end
    if inBattle() then
      if not fled then F.L("  running from a wild battle"); fled = true end
      F.press("B", 2); F.idle(6); F.press("Right", 2); F.idle(4); F.press("Down", 2); F.idle(4); F.press("A", 2); F.idle(10)
    else
      F.press("B", 2); F.idle(10)
    end
  end
  return false
end
local function warp(g, n, x, y)
  local b = { 0x39, g, n, 0xFF }; le16(b, x); le16(b, y)
  b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 400 do
    F.idle(4)
    if F.reportCrash("warp") then return false end
    if F.grp() == g and F.mapn() == n and F.ow() then return settle() end
  end
  return false
end
local function setWeather(w)
  local b = { 0xA4 }; le16(b, w); b[#b + 1] = 0xA5; b[#b + 1] = 0x02
  runScript(b)
  F.idle(240)
  settle()
end
local function localTime() return F.rs8(S.gLocalTime + S.Time.hours), F.rs8(S.gLocalTime + S.Time.minutes) end
local function setClock(targetHour)
  local off = F.sb2() + S.SaveBlock2.localTimeOffset
  local h, m = localTime()
  local deltaMin = ((h * 60 + m) - (targetHour * 60 + 30)) % (24 * 60)
  local newMin = F.rs8(off + S.Time.minutes) + (deltaMin % 60)
  local carry = 0
  if newMin >= 60 then newMin, carry = newMin - 60, 1 end
  F.w8(off + S.Time.minutes, newMin % 60)
  F.w8(off + S.Time.hours, (F.rs8(off + S.Time.hours) + (deltaMin // 60) + carry) % 24)
  F.w8(S.sHoursOverride, 0)
end

local function shakingGrass()
  for i = 0, SP.count - 1 do
    local s = S.gSprites + i * SP.stride
    if (F.r16(s + SP.inUse) & 1) == 1 and F.r32(s + SP.template) == S.gFieldEffectObjectTemplate_UnusedGrass then return s end
  end
end
-- The sprite's top-left corner on screen, or nil while it is hidden or not fully clear of the
-- search HUD (top and bottom five tile rows) and the player (the middle column).
local function onScreen(s)
  if (F.r16(s + SP.inUse) & 4) ~= 0 then return nil end
  local x = F.rs16(s + 0x20) + F.rs16(s + 0x24) + F.rs8(s + 0x28) + F.rs16(S.gSpriteCoordOffsetX)
  local y = F.rs16(s + 0x22) + F.rs16(s + 0x26) + F.rs8(s + 0x29) + F.rs16(S.gSpriteCoordOffsetY)
  if x < 0 or x > 224 or y < 40 or y > 104 or (x > 96 and x < 128) then return nil end
  return x, y
end
local function cellMean(img, x0, y0)
  local r, g, b = 0, 0, 0
  for y = y0, y0 + 15 do
    for x = x0, x0 + 15 do
      local p = img:getPixel(x, y)
      r, g, b = r + ((p >> 16) & 0xFF), g + ((p >> 8) & 0xFF), b + (p & 0xFF)
    end
  end
  return { r // 256, g // 256, b // 256 }
end
local function metatileAt(x, y)
  local width = F.r32(S.gBackupMapLayout + S.BackupMapLayout.width)
  local map = F.r32(S.gBackupMapLayout + S.BackupMapLayout.map)
  local o = S.BackupMapLayout.mapOffset
  return (F.r16(map + ((x + o) + (y + o) * width) * 2) >> S.Metatiles.idShift) & S.Metatiles.idMask
end
-- An object's sprite (up to 32x32, standing on its tile) may cover the tiles beside it and above it.
local function nearObject(x, y)
  for i = 0, 15 do
    local a = S.gObjectEvents + i * OE.stride
    if (F.r8(a) & 1) == 1 then
      for k = 0, 4, 4 do -- current and previous coordinates
        local ox, oy = F.rs16(a + OE.x + k) - 7, F.rs16(a + OE.y + k) - 7
        if math.abs(x - ox) <= 1 and (y == oy or y == oy - 1) then return true end
      end
    end
  end
  return false
end
-- The fogged grass the shaking grass at cell (x, y) should match, read from img with the sprite hidden,
-- and the per-row means behind it; nil and the reason when it cannot be read.
local function foggedGrass(img, x, y)
  if (x - PLAYER_CELL_X) % 16 ~= 0 or (y - PLAYER_CELL_Y) % 16 ~= 0 then return nil, "the cell is off the tile grid" end
  local px, py = F.pos()
  local tx, ty = px + (x - PLAYER_CELL_X) // 16, py + (y - PLAYER_CELL_Y) // 16
  local grass = metatileAt(tx, ty)
  local top = math.min(y, 56) -- four rows from 40 or 56 end above the bottom HUD at 120
  local sum, rows = { 0, 0, 0 }, {}
  for cy = top, top + 48, 16 do
    local row, n = { 0, 0, 0 }, 0
    for cx = 0, 224, 16 do
      local mx, my = tx + (cx - x) // 16, ty + (cy - y) // 16
      if metatileAt(mx, my) == grass and not nearObject(mx, my) then
        local m = cellMean(img, cx, cy)
        for i = 1, 3 do row[i] = row[i] + m[i] end
        n = n + 1
      end
    end
    if n == 0 then return nil, string.format("no uncovered grass on row %d", cy) end
    for i = 1, 3 do row[i] = row[i] // n; sum[i] = sum[i] + row[i] end
    rows[#rows + 1] = string.format("%d,%d,%d", row[1], row[2], row[3])
  end
  return { sum[1] // 4, sum[2] // 4, sum[3] // 4 }, table.concat(rows, " ")
end

local CASES = {
  { tag = "clear_day", weather = 0, hour = 12 },
  { tag = "clear_night", weather = 0, hour = 22 },
  { tag = "fog_horizontal_day", weather = 6, hour = 12 },
  { tag = "fog_horizontal_evening", weather = 6, hour = 18 },
  { tag = "fog_horizontal_night", weather = 6, hour = 22 },
  { tag = "fog_diagonal_day", weather = 9, hour = 12 },
  { tag = "fog_diagonal_night", weather = 9, hour = 22 },
}

local function run(c)
  setClock(c.hour)
  if not F.check(c.tag .. ": warp", warp(0, 16, 10, 10)) then return end
  setWeather(c.weather)
  F.idle(60)
  setVar(VAR_DEXNAV_SPECIES, SPECIES_ZIGZAGOON)
  local s, x, y
  for _ = 1, 24 do
    F.press("R", 2)
    for _ = 1, 90 do
      F.idle(1)
      s = shakingGrass()
      if s then x, y = onScreen(s); if x then break end end
    end
    if x then break end
    F.press("Start", 2); F.idle(60); F.press("B", 2); F.idle(30); settle()
  end
  if not F.check(c.tag .. ": a search shakes grass on screen", x ~= nil) then return end
  F.idle(2)
  x, y = onScreen(s)
  if not F.check(c.tag .. ": the shaking grass stays on screen", x ~= nil) then return end
  local drawn = cellMean(client.screenshotImage(), x, y)
  F.shot(c.tag)
  F.w16(s + 0x26, 200) -- y2: off screen for a few frames, so the cell shows the metatile alone
  F.idle(3)
  local img = client.screenshotImage()
  local ground = cellMean(img, x, y)
  local fogged, rows = foggedGrass(img, x, y)
  F.w16(s + 0x26, 0)
  local worst = 0
  if fogged then for i = 1, 3 do worst = math.max(worst, math.abs(drawn[i] - fogged[i])) end end
  local detail = string.format("hour %d, cell (%d,%d), drawn %d,%d,%d, ground under it %d,%d,%d, fogged grass by row %s, average %s, worst channel %d",
    localTime(), x, y, drawn[1], drawn[2], drawn[3], ground[1], ground[2], ground[3], rows,
    fogged and string.format("%d,%d,%d", fogged[1], fogged[2], fogged[3]) or "none", worst)
  F.L(c.tag .. ": " .. detail)
  F.check(c.tag .. ": the shaking grass matches the fogged grass around it", fogged ~= nil and worst <= TOLERANCE, detail)
  F.press("Start", 2); F.idle(60); F.press("B", 2); F.idle(30); settle()
  F.check(c.tag .. ": no crash", not F.crashScreen())
end

-- ---- out of sprites, out of palettes (#1035) ------------------------------------------------------
local TAG_NONE, TAG_FOGGED_GRASS, TAG_GENERAL_1, TAG_STAGED = 0xFFFF, 0x1018, 0x1005, 0x7E00
local TAG_MON_ICON = 0xDAC0 -- POKE_ICON_BASE_PAL_TAG, six palettes
local function paletteTags()
  local t, free = {}, 0
  for i = 0, 15 do
    t[i] = F.r16(S.sSpritePaletteTags + i * 2)
    if t[i] == TAG_NONE then free = free + 1 end
  end
  return t, free
end
local function hasTag(tag) local t = paletteTags(); for i = 0, 15 do if t[i] == tag then return true end end return false end
local function tagText() local t, out = paletteTags(), {}; for i = 0, 15 do out[#out + 1] = string.format("%04X", t[i]) end return table.concat(out, " ") end
local function activeObjects()
  local n = 0
  for i = 0, 15 do if (F.r8(S.gObjectEvents + i * OE.stride) & 1) == 1 then n = n + 1 end end
  return n
end
local function generatedMons()
  local n = 0
  for i = 0, 15 do
    local a = S.gObjectEvents + i * OE.stride
    local id = F.r8(a + OE.localId)
    if (F.r8(a) & 1) == 1 and id >= 249 and id <= 252 then n = n + 1 end
  end
  return n
end
-- Mark free sprite slots used and hidden. Pause the dummy sprites too:
-- ContinueAnim would advance past their single ANIM_END while the slots are held.
local ANIM_FLAGS = 0x2C -- struct Sprite: delay, animPaused, affineAnimPaused
local function takeSprites()
  local taken = {}
  for i = 0, SP.count - 1 do
    local sprite = S.gSprites + i * SP.stride
    local flags = F.r8(sprite + SP.inUse)
    if (flags & 1) == 0 then
      taken[#taken + 1] = { sprite, flags, F.r8(sprite + ANIM_FLAGS) }
      F.w8(sprite + ANIM_FLAGS, 0xC0)
      F.w8(sprite + SP.inUse, flags | 5)
    end
  end
  return taken
end
local function giveSprites(taken)
  for _, t in ipairs(taken) do
    F.w8(t[1] + SP.inUse, t[2])
    F.w8(t[1] + ANIM_FLAGS, t[3])
  end
end
local function takePalettes()
  local taken = {}
  for i = 0, 15 do
    local a = S.sSpritePaletteTags + i * 2
    if F.r16(a) == TAG_NONE then taken[#taken + 1] = a; F.w16(a, TAG_STAGED + i) end
  end
  return taken
end
local function givePalettes(taken) for _, a in ipairs(taken) do if F.r16(a) >= TAG_STAGED and F.r16(a) < TAG_STAGED + 16 then F.w16(a, TAG_NONE) end end end
local function endSearch() F.press("Start", 2); F.idle(60); F.press("B", 2); F.idle(30); settle() end

local function fogScene(tag, weather)
  setClock(12)
  if not F.check(tag .. ": warp", warp(0, 16, 10, 10)) then return false end
  setWeather(weather)
  F.idle(60)
  setVar(VAR_DEXNAV_SPECIES, SPECIES_ZIGZAGOON)
  return true
end

local function noSprites(tag, weather)
  if not fogScene(tag, weather) then return end
  for round = 1, 3 do
    local t = tag .. " round " .. round
    local _, free0 = paletteTags()
    local before = tagText()
    F.check(t .. ": the grass's own fog palette is not loaded beforehand", not hasTag(TAG_FOGGED_GRASS), before)
    local taken = takeSprites()
    F.press("R", 2)
    local shook = false
    for _ = 1, 90 do F.idle(1); if shakingGrass() then shook = true end end
    giveSprites(taken)
    local _, free1 = paletteTags()
    F.L(string.format("  %s: %d sprite slots taken, free palettes %d -> %d, tags %s", t, #taken, free0, free1, tagText()))
    F.check(t .. ": no grass could shake", not shook)
    F.check(t .. ": the failed effect holds no fog palette", not hasTag(TAG_FOGGED_GRASS), tagText())
    F.check(t .. ": no palette slot is lost", free1 >= free0, free0 .. " -> " .. free1)
    if round == 1 then F.shot(tag) end
    endSearch()
    F.check(t .. ": no crash", not F.crashScreen())
    F.check(t .. ": control returns", hasControl())
  end
  -- With the slots back the same search shakes its grass and gives the palette back when it ends.
  local s
  for _ = 1, 12 do
    F.press("R", 2)
    for _ = 1, 90 do F.idle(1); s = shakingGrass(); if s then break end end
    if s then break end
    endSearch()
  end
  if s then F.idle(5); F.shot(tag .. "_restored") end
  F.check(tag .. ": with sprite slots free the grass shakes again", s ~= nil)
  F.check(tag .. ": and wears the fog palette", hasTag(TAG_FOGGED_GRASS), tagText())
  endSearch()
  F.idle(120)
  F.check(tag .. ": the fog palette is freed when the search ends", not hasTag(TAG_FOGGED_GRASS), tagText())
end

local function noPalettes(tag, weather)
  if not fogScene(tag, weather) then return end
  -- No Repel: the route's wild Pokemon must be walking about for the search to have anything to evict.
  setVar(VAR_REPEL_STEP_COUNT, 0)
  local dirs = { "Left", "Right" }
  local done = 0
  for attempt = 1, 60 do
    if done >= 2 then break end
    for i = 1, 600 do
      if generatedMons() >= 1 and hasControl() and hasTag(TAG_GENERAL_1) then break end
      if not hasControl() then settle() end
      if i % 40 == 0 then F.step(dirs[(i // 40) % 2 + 1]) else F.idle(1) end
    end
    if generatedMons() >= 1 and hasControl() and hasTag(TAG_GENERAL_1) and not hasTag(TAG_FOGGED_GRASS) then
      local t = tag .. " search " .. (done + 1)
      local mons0, objs0 = generatedMons(), activeObjects()
      local taken = takePalettes()
      local full = tagText()
      F.press("R", 2)
      local s, mons1, objs1, monsEnd
      for _ = 1, 20 do
        F.idle(1)
        if not s then
          s = shakingGrass()
          if s then mons1, objs1 = generatedMons(), activeObjects() end
        end
        monsEnd = generatedMons()
      end
      local fogTag, iconTag, hud = hasTag(TAG_FOGGED_GRASS), false, tagText()
      for tag = TAG_MON_ICON, TAG_MON_ICON + 5 do iconTag = iconTag or hasTag(tag) end
      givePalettes(taken)
      if s then
        done = done + 1
        local pal = F.r8(s + 5) >> 4
        F.L(string.format("  %s: %d palette slots taken (%s), wild Pokemon %d -> %d (%d once the HUD is up), objects %d -> %d, grass palette slot %d tag %04X",
          t, #taken, full, mons0, mons1, monsEnd, objs0, objs1, pal, F.r16(S.sSpritePaletteTags + pal * 2)))
        F.check(t .. ": the palette pool was full", #taken >= 1 and not full:find("FFFF", 1, true), full)
        -- The search HUD's Pokemon icon needs a slot too, and may take it from a wild Pokemon. When the
        -- grass has already spent that wild Pokemon on its own palette, the icon is left without one.
        F.check(t .. ": the search icon still gets its palette", iconTag, "tags once the HUD is up: " .. hud)
        F.check(t .. ": the grass falls back to the ordinary grass palette", not fogTag
          and F.r16(S.sSpritePaletteTags + pal * 2) == TAG_GENERAL_1, string.format("slot %d", pal))
        if done == 1 then F.shot(tag) end
      end
      endSearch()
      F.check(tag .. ": no crash", not F.crashScreen())
    end
  end
  F.check(tag .. ": two searches ran with the palette pool full and a wild Pokemon out", done >= 2, "ran " .. done)
  setVar(VAR_REPEL_STEP_COUNT, 250)
  settle()
  F.check(tag .. ": control returns", hasControl())
end

local EXHAUST = {
  { tag = "no_sprites_fog_horizontal", weather = 6, run = noSprites },
  { tag = "no_sprites_fog_diagonal", weather = 9, run = noSprites },
  { tag = "no_palettes_fog_horizontal", weather = 6, run = noPalettes },
}

F.run(function()
  if not F.boot(100) then F.finish(); return end
  F.dbg(); F.idle(40); F.sel(2); F.idle(40)
  for _ = 1, 9 do F.press("Down", 2); F.idle(12) end
  F.press("A", 2); F.idle(180); F.bOut(6); F.idle(60)
  flag(FLAG_SYS_POKEMON_GET, true); flag(FLAG_SYS_POKEDEX_GET, true); flag(FLAG_SYS_DEXNAV_GET, true)
  setVar(VAR_REPEL_STEP_COUNT, 250)
  F.ensureFree()
  for _, c in ipairs(CASES) do
    if not ONLY or c.tag:find(ONLY, 1, true) then run(c) end
  end
  for _, c in ipairs(EXHAUST) do
    if not ONLY or c.tag:find(ONLY, 1, true) then c.run(c.tag, c.weather) end
  end
  F.finish()
end)

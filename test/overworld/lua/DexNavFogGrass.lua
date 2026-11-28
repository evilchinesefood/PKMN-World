-- DexNav's shaking grass looks like the fogged grass it stands on (#739).
--
-- A DexNav search shakes one grass tile with FLDEFF_SHAKING_GRASS, an opaque 16x16 grass sprite. Fog
-- is drawn by full-screen semi-transparent sprites that blend with the background, and field sprites
-- draw in front of them, so a sprite never passes through the hardware fog.
--
-- On Route 101's grass, for clear weather, horizontal fog and diagonal fog, by day and by night,
-- R starts a search and the suite waits for the shaking grass to be on screen. It reads the drawn
-- 16x16 cell from the framebuffer, hides the sprite for one frame and reads the same cell again,
-- which then shows the grass metatile under that weather. The mean colour with the sprite drawn
-- must stay within TOLERANCE of the mean without it, per channel; clear weather is the control
-- (the shaking art against the grass tile with no fog at all).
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
local TOLERANCE = 20 -- 8-bit channel units of the cell's mean colour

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
local function settle()
  for _ = 1, 600 do
    if hasControl() then F.idle(30); if hasControl() then return true end end
    F.press("B", 2); F.idle(10)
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
local function cellMean(x0, y0)
  local img = client.screenshotImage()
  local r, g, b = 0, 0, 0
  for y = y0, y0 + 15 do
    for x = x0, x0 + 15 do
      local p = img:getPixel(x, y)
      r, g, b = r + ((p >> 16) & 0xFF), g + ((p >> 8) & 0xFF), b + (p & 0xFF)
    end
  end
  return { r // 256, g // 256, b // 256 }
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
  local drawn = cellMean(x, y)
  F.shot(c.tag)
  F.w16(s + 0x26, 200) -- y2: off screen for a few frames, so the cell shows the metatile alone
  F.idle(3)
  local ground = cellMean(x, y)
  F.w16(s + 0x26, 0)
  local worst = 0
  for i = 1, 3 do worst = math.max(worst, math.abs(drawn[i] - ground[i])) end
  local detail = string.format("hour %d, cell (%d,%d), drawn %d,%d,%d, ground %d,%d,%d, worst channel %d",
    localTime(), x, y, drawn[1], drawn[2], drawn[3], ground[1], ground[2], ground[3], worst)
  F.L(c.tag .. ": " .. detail)
  F.check(c.tag .. ": the shaking grass matches the grass under it", worst <= TOLERANCE, detail)
  F.press("Start", 2); F.idle(60); F.press("B", 2); F.idle(30); settle()
  F.check(c.tag .. ": no crash", not F.crashScreen())
end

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
  F.finish()
end)

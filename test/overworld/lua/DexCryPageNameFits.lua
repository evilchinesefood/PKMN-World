-- The Pokedex CRY page prints "CRY OF" and the species name at x 82, left of the VU meter, whose
-- black frame line is screen column 143. PrintCryScreenSpeciesName printed every name in
-- FONT_NORMAL, so Dudunsparce (65 px, the one compiled-in name wider than the 61 px between the
-- two) ran its last letter and shadow over the frame line.
--
-- Setup warps to Cherrygrove City, grants the Pokedex and the National Dex, writes the seen and
-- caught flags and saves NATIONAL as the mode the Pokedex opens in. The Start menu, the list, the
-- entry and the page turns (INFO, AREA, STATS, EVO, CRY) are real input. On each CRY page the
-- suite reads the screen:
--   frame  columns 143-147 beside the name line (y 47-64) must match the same columns on
--          Feraligatr's page, the control, whose name ends well short of the frame;
--   name   the rightmost non-background pixel of the name line left of the frame. Kangaskhan
--          (60 px, the widest name that fits) must still reach the end of its FONT_NORMAL width,
--          so a name that fits is drawn as before; Dudunsparce must be drawn most of the way.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/DexCryPageNameFits.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "DexCryPageNameFits")
local G = require("glyphtext").new(F, S)

local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local FLAG_SYS_POKEDEX_GET = 0x949
local USM_ICO_POKEDEX = 0
local NATIONAL_DEX_COUNT = 1025
local ITEM = 8
local COUNT_AT = (NATIONAL_DEX_COUNT + 1) * ITEM
local SEL_AT = COUNT_AT + 2
local MODE_AT = COUNT_AT + 6
local DEX_MODE_NATIONAL = 1
local POKEDEX_MODE = 0x19 -- SaveBlock2 pokedex.mode
local CHERRYGROVE = { 0, 7, 5, 0, 0, 1, 0, 0, 0, 75, 1 }

local NAME_X, NAME_Y0, NAME_Y1 = 82, 49, 63
local FRAME_X0, FRAME_X1, FRAME_Y0, FRAME_Y1 = 143, 147, 47, 64
local CONTROL = { national = 160, name = "Feraligatr" }
local FITS = { national = 115, name = "Kangaskhan" }
local LONG = { national = 982, name = "Dudunsparce" }

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function runScript(bytes)
  local buf = S.gStringVar4 + 960
  for i, b in ipairs(bytes) do F.w8(buf + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0); F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, buf)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function enableNationalDex()
  local fn = S.EnableNationalPokedex | 1
  runScript({ 0x23, fn & 0xFF, (fn >> 8) & 0xFF, (fn >> 16) & 0xFF, fn >> 24, 0x02 })
  F.idle(60)
end
local function flag(id, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + id // 8, 1 << (id % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function setBit(base, n)
  local a = F.sb1() + base + (n - 1) // 8
  F.w8(a, F.r8(a) | (1 << ((n - 1) % 8)))
end
local function awaitControl()
  for _ = 1, 80 do
    if hasControl() then F.idle(10); return true end
    F.press("B", 2); F.idle(30)
  end
  return false
end
local function await(fn, frames)
  for _ = 1, (frames or 400) do
    if F.taskLive(fn) then return true end
    F.idle(1)
  end
  return false
end
local function inDex() return F.cb2() == (S.CB2_Pokedex & ~1) end
local function view() return F.r32(S.sPokedexView) end
local function sel() return F.r16(view() + SEL_AT) end
local function rowNum(i) return F.r16(view() + i * ITEM) end

local function openDex()
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_POKEDEX) then return false end
  F.press("A", 2)
  local ok = await(S.Task_HandlePokedexInput, 600)
  F.idle(90)
  return ok
end
local function closeDex()
  for _ = 1, 14 do
    if not inDex() then break end
    F.press("B", 2); F.idle(90)
  end
  return awaitControl()
end
-- Real D-pad: Right and Left jump seven rows, Up and Down one.
local function cursorTo(dexNum)
  local idx
  for i = 0, F.r16(view() + COUNT_AT) - 1 do if rowNum(i) == dexNum then idx = i; break end end
  if not idx then return false end
  for _ = 1, 600 do
    local s = sel()
    if s == idx then break end
    if idx - s >= 7 then F.press("Right", 2); F.idle(12)
    elseif s - idx >= 7 then F.press("Left", 2); F.idle(12)
    elseif idx > s then F.press("Down", 2); F.idle(14)
    else F.press("Up", 2); F.idle(14) end
  end
  F.idle(40)
  return sel() == idx
end
local function backToList()
  for _ = 1, 10 do
    if F.taskLive(S.Task_HandlePokedexInput) then break end
    F.press("B", 2); F.idle(80)
  end
  F.idle(30)
  return F.taskLive(S.Task_HandlePokedexInput)
end

-- Open the entry under the cursor and turn pages right until the CRY page takes input.
local function openCryPage(tag)
  F.press("A", 2)
  if not F.check(tag .. ": INFO opens", await(S.Task_HandleInfoScreenInput, 600)) then return false end
  F.idle(40)
  for _ = 1, 8 do
    F.press("Right", 2)
    if await(S.Task_HandleCryScreenInput, 150) then F.idle(90); return true end
    F.idle(20)
  end
  return false
end

-- The frame band's pixels and the name line's right edge on the current screen.
local function readCryPage()
  local img = client.screenshotImage()
  local band = {}
  for y = FRAME_Y0, FRAME_Y1 do
    for x = FRAME_X0, FRAME_X1 do band[#band + 1] = img:getPixel(x, y) & 0xFFFFFF end
  end
  local bg, right = img:getPixel(FRAME_X0 - 1, NAME_Y1 + 3) & 0xFFFFFF, nil
  for x = NAME_X, FRAME_X0 - 1 do
    for y = NAME_Y0, NAME_Y1 do
      if (img:getPixel(x, y) & 0xFFFFFF) ~= bg then right = x; break end
    end
  end
  return band, right
end
local function sameBand(a, b)
  if not a or not b or #a ~= #b then return false, "missing" end
  for i = 1, #a do
    if a[i] ~= b[i] then
      local w = FRAME_X1 - FRAME_X0 + 1
      return false, string.format("(%d,%d) is %06X, the control's %06X", FRAME_X0 + (i - 1) % w,
        FRAME_Y0 + (i - 1) // w, a[i], b[i])
    end
  end
  return true
end

local function visit(mon)
  local tag = mon.name
  if not F.check(tag .. ": the cursor reaches the entry", cursorTo(mon.national)) then return nil end
  local band, right
  if F.check(tag .. ": the CRY page opens", openCryPage(tag)) then
    band, right = readCryPage()
    F.shot(tag .. "_cry")
    F.L(string.format("  %s: name line ends at x %s", tag, tostring(right)))
  end
  F.check(tag .. ": back to the list", backToList())
  return band, right
end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  flag(FLAG_SYS_POKEDEX_GET, true)
  for _, m in ipairs({ CONTROL, FITS, LONG, { national = 206 } }) do
    setBit(S.SaveBlock1.dexSeen, m.national); setBit(S.SaveBlock1.dexCaught, m.national)
  end
  enableNationalDex()
  local w = CHERRYGROVE
  if F.check("warped to Cherrygrove City", F.warpTo(w[1], w[2], w[3], w[4], w[5], w[6], w[7], w[8], w[9], w[10], w[11], "cherrygrove")) then
    F.check("control after the warp", awaitControl())
    F.w8(F.sb2() + POKEDEX_MODE, DEX_MODE_NATIONAL)
    if F.check("the Pokedex opens", openDex()) then
      F.check("the list is in NATIONAL mode", F.r16(view() + MODE_AT) == DEX_MODE_NATIONAL)
      local ref, refRight = visit(CONTROL)
      local fitsBand, fitsRight = visit(FITS)
      local longBand, longRight = visit(LONG)
      F.check("control: Feraligatr's name ends left of the frame", refRight ~= nil and refRight < FRAME_X0 - 4, tostring(refRight))
      F.check("Kangaskhan: the frame beside the name is as on the control page", sameBand(fitsBand, ref))
      local fitsWidth = G.width("normal", FITS.name)
      F.check(string.format("Kangaskhan: the name keeps its full %d px FONT_NORMAL width", fitsWidth),
        fitsRight ~= nil and fitsRight >= NAME_X + fitsWidth - 3, tostring(fitsRight))
      F.check("Dudunsparce: the frame beside the name is as on the control page", sameBand(longBand, ref))
      F.check("Dudunsparce: the name is drawn most of the way to the frame", longRight ~= nil and longRight >= NAME_X + 45, tostring(longRight))
      F.check("control returns", closeDex())
    end
  end
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)

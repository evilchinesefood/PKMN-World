-- A pressed on the graphical Start menu while it fades back in after a screen returns to the field.
--
-- A screen opened from the menu (the Bag here) returns through CB2_ReturnToFieldWithOpenMenu, and
-- the menu is drawn again and faded in from black. The classic menu takes no input until that
-- fade-in is over (pokeemerald src/field_screen_effect.c, Task_WaitForFadeShowStartMenu creates
-- Task_ShowStartMenu only once WaitForWeatherFadeIn is true). The graphical menu read A during the
-- fade: its FadeScreen(FADE_TO_BLACK) was refused because a fade was running, and the next screen
-- took over from a half-lit field, showing three frames of the banner wiped and the icons left
-- over the map before the screen went black.
--
-- The suite opens the Bag from the menu with real input, backs out with B, and presses A once at
-- a sweep of frame offsets after the menu reopens. On every round the field must hand over only
-- from a black screen; a press during the fade-in must leave the menu open and working; a press
-- after the fade must open the Bag.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/UsmReturnFadeInput.lua <rom>
--         [--env PW_USM_FADE_EVERY=1]

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "UsmReturnFadeInput")

local SYS = 0x948
local FLAG_SYS_POKEMON_GET, FLAG_SYS_POKEDEX_GET = SYS, SYS + 1
local USM_ICO_BAG = 2
local OFFSETS = { 0, 2, 4, 6, 8, 10, 12, 14, 16, 20, 24, 40, 120 }
-- PW_USM_FADE_EVERY=1 (pass it with --env) presses on every frame from 0 to 40, then at 120.
if os.getenv("PW_USM_FADE_EVERY") == "1" then
  OFFSETS = {}
  for k = 0, 40 do OFFSETS[#OFFSETS + 1] = k end
  OFFSETS[#OFFSETS + 1] = 120
end

local function flag(id, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + (id // 8), 1 << (id % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function usmOpen() return F.r32(S.sUsmMemory) ~= 0 end
local function inBag() return F.cb2() == (S.CB2_BagMenuRun & ~1) end
local function fading() return (F.r32(S.gPaletteFade + S.PaletteFade.activeWord) >> 31) & 1 == 1 end
-- Mean 5-bit channel value over the 256 faded BG colours: 0 is a black screen.
local function brightness()
  local sum = 0
  for i = 0, 255 do
    local c = F.r16(S.gPlttBufferFaded + i * 2)
    sum = sum + (c & 31) + ((c >> 5) & 31) + ((c >> 10) & 31)
  end
  return sum / (256 * 3)
end
local function giveParty()
  F.dbg(); F.idle(40); F.sel(2); F.idle(40)
  for _ = 1, 9 do F.press("Down", 2); F.idle(12) end
  F.press("A", 2); F.idle(180); F.bOut(6); F.idle(60)
end
local function awaitBag()
  for _ = 1, 300 do F.idle(1); if inBag() then F.idle(60); return true end end
  return false
end
-- Watch the field after the press: on which frame it handed over, and how bright the last field
-- frame was.
local function watchHandover(frames)
  local prev = brightness()
  for f = 1, frames do
    if not F.ow() then return f, prev end
    prev = brightness()
    F.idle(1)
  end
  return nil, nil
end

F.run(function()
  if not F.boot(100) then F.finish(); return end
  giveParty()
  flag(FLAG_SYS_POKEMON_GET, true); flag(FLAG_SYS_POKEDEX_GET, true)
  F.ensureFree()

  F.press("Start", 2)
  for _ = 1, 60 do F.idle(2); if usmOpen() then break end end
  F.idle(30)
  local settled = brightness()
  F.L(string.format("  settled field brightness with the menu open %.2f", settled))
  if not F.check("the Start menu opens with the Bag selected", F.selectStartIcon(USM_ICO_BAG)) then F.finish(); return end
  F.press("A", 2)
  if not F.check("the Bag opens from the Start menu", awaitBag()) then F.finish(); return end

  local litCuts, duringFade, ignoredOk, lateOpened = {}, 0, 0, false
  for _, k in ipairs(OFFSETS) do
    local tag = "k" .. k
    -- B leaves the Bag; the field reloads and the menu fades back in over it.
    F.press("B", 2)
    local reopened = false
    for _ = 1, 400 do F.idle(1); if usmOpen() and F.ow() then reopened = true; break end end
    if not F.check(tag .. ": the menu reopens over the field", reopened) then break end
    F.idle(k)
    local wasFading = fading() or brightness() < settled - 0.5
    if wasFading then duringFade = duringFade + 1 end
    F.press("A", 1)
    local leftAt, lastBright = watchHandover(120)
    F.L(string.format("  %s: fade running at the press=%s, field handed over on frame %s, last field frame brightness %s",
      tag, tostring(wasFading), tostring(leftAt), lastBright and string.format("%.2f", lastBright) or "-"))
    if leftAt and lastBright >= 1.0 then
      litCuts[#litCuts + 1] = string.format("%s:%.1f", tag, lastBright)
      F.shot(tag .. "_cut_from_lit_field")
    end
    if leftAt then
      if not awaitBag() then F.check(tag .. ": the Bag opened after the press", false); break end
      if k == OFFSETS[#OFFSETS] then lateOpened = true end
    else
      -- The press was not taken. The menu must still be up and answer A once the fade is over.
      F.idle(60)
      local stillOpen = usmOpen()
      F.press("A", 2)
      local ok = stillOpen and awaitBag()
      if ok then ignoredOk = ignoredOk + 1 end
      F.check(tag .. ": the menu stayed open and A opened the Bag after the fade", ok)
      if not ok then break end
    end
  end
  F.check("presses landed while the menu was still fading in", duringFade >= 6, "presses=" .. duringFade)
  F.check("no screen change from a half-lit field", #litCuts == 0, table.concat(litCuts, " "))
  F.check("A after the fade-in opens the Bag at once", lateOpened)

  -- Back to the field: the Bag, then the menu, then control.
  F.press("B", 2)
  for _ = 1, 400 do F.idle(1); if usmOpen() and F.ow() then break end end
  F.idle(90)
  F.press("B", 2)
  for _ = 1, 120 do F.idle(1); if not usmOpen() then break end end
  F.idle(60)
  F.shot("field_after")
  F.check("the menu closes and control returns", not usmOpen() and F.ensureFree())
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)

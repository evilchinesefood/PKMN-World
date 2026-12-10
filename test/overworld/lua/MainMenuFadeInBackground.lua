-- The main menu fades in on its own World background (the scrolling Poke Ball pattern), the way the
-- Options screen does, and never on a flat purple field. The World theme put the pattern on BG3, but
-- InitMainMenu still cleared WINOUT for the fade, so the whole fade showed only the backdrop colour
-- left over from Emerald's menu (139,148,255), which then cut to the bare pattern and then to the
-- menu. Played on every way in: the title with no save, the title with a save, and B on the Options
-- screen (a fade from black). Every frame from the button press until the menu takes input is read
-- off the screen: no frame may be a purple field, and the pattern must show while the fade runs.
-- The menu must then work: Options opens and closes, and Continue reaches the field with control.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/MainMenuFadeInBackground.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "MainMenuFadeInBackground")

local HUB_GROUP = 100
local USM_ICO_SAVE = 7
local cb2 = F.cb2

local function waitFor(pred, budget)
  for i = 1, budget do
    if pred() then return true, i end
    F.idle(1)
    if i % 600 == 0 and F.noteCrash("wait" .. i) then return false, i end
  end
  return pred(), budget
end
local function softReset()
  for _ = 1, 10 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
end
local function toTitle()
  if not waitFor(function() return cb2() == S.MainCB2_Intro or cb2() == S.MainCB2_WorldTitleScreen end, 3000) then
    return false
  end
  for _ = 1, 40 do
    if cb2() == S.MainCB2_WorldTitleScreen then break end
    F.press("Start", 2); F.idle(30)
  end
  F.idle(120)
  return cb2() == S.MainCB2_WorldTitleScreen
end
local function fadeActive() return (F.r32(S.gPaletteFade + S.PaletteFade.activeWord) >> 31) & 1 == 1 end
local function menuReady() return F.taskLive(S.Task_HandleMainMenuInput) end

-- One frame read off the screen on a 30x20 grid: how many samples are purple (blue well above red;
-- the World background and boxes are grey, white and red) and how many colours there are.
local function readFrame()
  local img = client.screenshotImage()
  local purple, seen, colours, n = 0, {}, 0, 0
  for y = 4, 159, 8 do
    for x = 4, 239, 8 do
      local p = img:getPixel(x, y) & 0xFFFFFF
      local r, b = (p >> 16) & 0xFF, p & 0xFF
      if b - r >= 40 then purple = purple + 1 end
      if not seen[p] then seen[p] = true; colours = colours + 1 end
      n = n + 1
    end
  end
  return purple, colours, n
end

-- Watch the screen from the frame the opening button goes down until the menu takes input.
local function watchOpen(tag, button)
  local slug = tag:gsub("[^%w]+", "_")
  F.press(button, 1)
  local purpleFrames, patternFrames, fadeFrames, worst, frames = 0, 0, 0, 0, 0
  local shotTaken = false
  for i = 1, 400 do
    joypad.set({}); emu.frameadvance()
    frames = i
    local purple, colours, n = readFrame()
    -- Only the menu's own frames: the title and Options screens fade out first.
    local own = cb2() == S.CB2_MainMenu
    if own and purple * 10 >= n * 9 then
      purpleFrames = purpleFrames + 1
      if not shotTaken then F.shot(slug .. "_purple_field"); shotTaken = true end
    end
    if own and purple > worst then worst = purple end
    if own and fadeActive() then
      fadeFrames = fadeFrames + 1
      if colours >= 2 then patternFrames = patternFrames + 1 end
    end
    if menuReady() then break end
  end
  F.L(string.format("  %s: %d frames to the menu, %d fading, %d purple fields, %d fading frames with the pattern, worst %d purple samples",
    tag, frames, fadeFrames, purpleFrames, patternFrames, worst))
  F.check(tag .. ": the main menu takes input", menuReady(), string.format("cb2=%08X after %d frames", cb2(), frames))
  F.check(tag .. ": no frame of the fade-in is a flat purple field", purpleFrames == 0,
    string.format("%d of %d frames", purpleFrames, frames))
  F.check(tag .. ": the World background shows while the fade runs", fadeFrames > 0 and patternFrames * 2 >= fadeFrames,
    string.format("%d of %d fading frames show more than one colour", patternFrames, fadeFrames))
  F.idle(30)
  F.shot(slug .. "_menu")
  F.check(tag .. ": no crash screen", not F.crashScreen())
end

local function driveSave()
  F.w16(S.gSaveAttemptStatus, 0xFFFF)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= 0xFFFF then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == 1 and "done" or "failed"
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout"
end

F.run(function()
  client.speedmode(F.speed)
  F.idle(10)

  -- No save: the title's Start fades the menu in from white.
  F.check("setup: the World title comes up", toTitle(), string.format("cb2=%08X", cb2()))
  watchOpen("title, no save", "Start")
  F.check("no save: the menu offers NEW GAME first", F.r8(S.gSaveFileStatus) ~= 1)

  -- Options and back: B on Options fades the menu in from black.
  F.press("Down", 2); F.idle(20)
  F.press("A", 2)
  F.check("no save: Options opens from the main menu", waitFor(function() return F.taskLive(S.Task_OptionMenuProcessInput) end, 600))
  F.idle(30)
  watchOpen("back from Options", "B")
  softReset()

  -- A save: a new game played to the hub and saved, then the title again.
  if not F.check("setup: a new game reaches the hub", F.boot(HUB_GROUP)) then F.finish(); return end
  F.check("setup: save in the hub", driveSave() == "done")
  local sx, sy = F.pos()
  softReset()
  F.check("setup: the World title comes back", toTitle(), string.format("cb2=%08X", cb2()))
  watchOpen("title, with a save", "Start")
  F.check("with a save: the menu offers CONTINUE", F.r8(S.gSaveFileStatus) == 1, string.format("gSaveFileStatus=%d", F.r8(S.gSaveFileStatus)))
  F.press("A", 2)
  local ok = waitFor(function() return F.ow() end, 3000)
  F.check("with a save: CONTINUE reaches the field", ok, string.format("cb2=%08X", cb2()))
  for i = 1, 600 do
    if F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= 0 then break end
    F.idle(1)
  end
  local x, y = F.pos()
  F.check("with a save: CONTINUE lands on the saved tile", F.grp() == HUB_GROUP and x == sx and y == sy,
    string.format("%d/%d (%d,%d), saved (%d,%d)", F.grp(), F.mapn(), x, y, sx, sy))
  F.check("with a save: the field is walkable", F.step("Down") or F.step("Up"))
  F.check("no crash screen at the end", not F.crashScreen())
  F.finish()
end)

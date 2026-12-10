-- The outfit picker says "Change later at World Transit." only in the new-game intro, where the choice
-- is not final; the World Transit wardrobe opens the same picker and leaves that row blank (#1269,
-- the owner's choice 1).
--
-- From power-on, A and Start take a new game through the intro to the outfit picker; the picker is
-- read there, A confirms the first outfit and the game reaches the hub. The player walks to the
-- wardrobe at (7,7) and A opens the picker again; Down picks the next colour, which redraws it, and
-- B closes it. Oracle: the help line's box (y 119)
-- shows exactly "A: Confirm" in the intro and "A: Apply  B: Cancel" at the wardrobe, drawn from the
-- ROM's font (glyphtext.lua), which places both boxes; the row below it (y 132) shows exactly
-- "Change later at World Transit." in the intro and is one flat colour at the wardrobe. Both pickers
-- are shot.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/OutfitPickerLaterLine.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "OutfitPickerLaterLine")
local G = require("glyphtext").new(F, S)

-- sWindow: tilemapLeft 1, tilemapTop 1, 28 x 18 tiles.
local WIN_X, WIN_Y, WIN_RIGHT, WIN_BOTTOM = 8, 8, 8 + 28 * 8 - 1, 8 + 18 * 8 - 1
local HELP_Y, LATER_Y, TEXT_X = 119, 132, 8
local LATER = "Change later at World Transit."
local WARDROBE_FRONT = { 7, 8 }

local function pickerUp() return F.taskLive(S.Task_OutfitPicker) end

local function textBox(tag, what, y, height, text)
  local ok, why = G.matches(client.screenshotImage(), WIN_X + TEXT_X, WIN_Y + y, WIN_RIGHT - WIN_X - TEXT_X + 1, height,
    { { font = "small", x = 0, y = 0, text = text } })
  F.check(string.format("%s: the %s reads %s", tag, what, text), ok, why)
end

local function blankRow(tag)
  local img, ox, oy = client.screenshotImage(), WIN_X + TEXT_X, WIN_Y + LATER_Y
  local c0, bad = img:getPixel(ox, oy) & 0xFFFFFF, nil
  for y = oy, WIN_BOTTOM do
    for x = ox, WIN_RIGHT do
      if (img:getPixel(x, y) & 0xFFFFFF) ~= c0 then bad = bad or string.format("(%d,%d)", x, y) end
    end
  end
  F.check(tag .. ": the row under the help line is blank", bad == nil, bad and ("ink at " .. bad) or "")
end

-- A and Start through the title, the new-game intro and the naming screen until the picker opens.
local function toIntroPicker()
  for f = 0, 60000 do
    if pickerUp() then return true end
    if f % 30 == 15 and F.noteCrash("intro") then return false end
    local p = f % 30
    if p < 3 then joypad.set({ A = true }) elseif p >= 15 and p < 17 then joypad.set({ Start = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return false
end

F.run(function()
  client.speedmode(F.speed)
  F.check("the new-game intro reaches the outfit picker", toIntroPicker())
  F.idle(60)
  F.shot("intro_picker")
  textBox("intro", "help line", HELP_Y, 13, "A: Confirm")
  textBox("intro", "row under the help line", LATER_Y, WIN_BOTTOM - WIN_Y - LATER_Y + 1, LATER)
  if not F.boot(100) then F.check("the intro reaches the hub", false); F.finish(); return end

  F.check("walked to the wardrobe", F.route({ { 9, 4 }, { 9, 6 }, { 8, 6 }, { 8, 8 }, WARDROBE_FRONT }, "wardrobe"))
  F.face("Up")
  local opened = false
  for _ = 1, 20 do
    F.press("A", 2); F.idle(30)
    if pickerUp() then opened = true; break end
  end
  F.check("the wardrobe opens the outfit picker", opened)
  if opened then
    F.idle(60)
    F.shot("wardrobe_picker")
    textBox("wardrobe", "help line", HELP_Y, 13, "A: Apply  B: Cancel")
    blankRow("wardrobe")
    F.press("Down", 2); F.idle(60)   -- another colour redraws the picker
    F.shot("wardrobe_picker_blue")
    textBox("wardrobe, next colour", "help line", HELP_Y, 13, "A: Apply  B: Cancel")
    blankRow("wardrobe, next colour")
    F.press("B", 2); F.idle(60)
  end
  for _ = 1, 30 do
    if not pickerUp() and F.ow() then break end
    F.press("B", 2); F.idle(30)
  end
  F.check("B closes the picker and the player walks", not pickerUp() and F.dismiss(10) and not F.crashScreen())
  F.finish()
end)

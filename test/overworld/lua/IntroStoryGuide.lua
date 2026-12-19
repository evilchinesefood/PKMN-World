-- Check all six controls panels, including the last shadow row of the g in "headings".
-- Run with test/overworld/mgba-run.sh test/overworld/lua/IntroStoryGuide.lua
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "IntroStoryGuide")
local G = require("glyphtext").new(F, S)

F.run(function()
  for _ = 1, 150 do
    if F.cb2() == S.CB2_NewGameScene then break end
    F.press("A", 3); F.idle(27)
  end
  if not F.check("new game scene", F.cb2() == S.CB2_NewGameScene) then F.finish(); return end
  F.idle(220)
  -- Both pages start at tile x=6, with a six-pixel indent and 17 pixels per line.
  local img
  local function advance(page)
    F.press("A", 4); F.idle(125)
    F.shot("controls_page_" .. page)
    img = client.screenshotImage()
  end
  local function line(y, text)
    -- The red page arrow occupies the bottom-right corner of page two.
    local width = y == 137 and 170 or 186
    local ok, why = G.matches(img, 54, y, width, 15, { { font = "normal", x = 0, y = 0, text = text } })
    F.check(text, G.width("normal", text) <= width and ok, why)
  end
  advance(2)
  line(24, "Moves the main character.")
  line(41, "Also used to choose various data")
  line(58, "headings.")
  line(80, "Used to confirm a choice, check")
  line(97, "things, chat, and scroll text.")
  line(120, "Used to exit, cancel a choice,")
  line(137, "and cancel a mode.")
  advance(3)
  line(24, "Open the menu. Choose STORY")
  line(41, "to see what to do next.")
  line(64, "Used to shift items and to use")
  line(81, "a registered item.")
  line(104, "In STORY, pick a region with A.")
  line(121, "Press L or R to turn the page.")
  F.finish()
end)

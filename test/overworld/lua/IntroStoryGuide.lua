-- The controls page must teach the path to Story instead of advertising field help on L/R.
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
  for _ = 1, 2 do F.press("A", 4); F.idle(125) end
  F.shot("controls_page_3")
  local img = client.screenshotImage()
  -- Page 3 windows start at tile x=6, with a six-pixel indent and 17 pixels per line.
  local function line(y, text)
    local ok, why = G.matches(img, 54, y, 186, 15, { { font = "normal", x = 0, y = 0, text = text } })
    F.check(text, ok, why)
  end
  line(24, "Open the menu. Choose STORY")
  line(41, "to see what to do next.")
  line(104, "In STORY, pick a region with A.")
  line(121, "Press L or R to turn the page.")
  F.finish()
end)

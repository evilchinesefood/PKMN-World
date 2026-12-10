-- The Story tracker's hint lines draw the button pictures, as the Story map one A later does, and the
-- region is in capitals where it titles a row or a page (#1270, the owner's choice B):
-- overview hint "(Up/Down) region   (A) details   (B) back", detail hint "(A) Show destination on
-- map   (B) back", overview rows "KANTO  0/8", "JOHTO  0/8", "HOENN  0/8", detail titles
-- "KANTO - page 1/3".
--
-- A fresh game opens Story from the Start menu with real input; for each region the cursor is moved
-- with Down, A opens its details and Right turns to pages 2 and 3; B goes back and then out. Oracle:
-- each line's box, from its x to the window's right edge (the overview row titles stop before the
-- status column at x 88), shows exactly that text drawn from the ROM's font and keypad icons
-- (glyphtext.lua). Each screen is shot.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/StoryTrackerHintButtons.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "StoryTrackerHintButtons")
local G = require("glyphtext").new(F, S)

local USM_ICO_QUESTS = 6
local REGIONS = { "KANTO", "JOHTO", "HOENN" }
local HINT_OVERVIEW = "{U} region   {A} details   {B} back"
local HINT_DETAIL = "{A} Show destination on map   {B} back"
-- sStoryWindows: header (1,1) 28x2, body (1,4) 28x13, footer (1,18) 28x2, in tiles.
local HEADER, BODY, FOOTER = { 8, 8 }, { 8, 32 }, { 8, 144 }
local WIN_RIGHT = 8 + 28 * 8 - 1
local STATUS_X = 88

local function inStory() return (F.cb2() & ~1) == (S.CB2_Story & ~1) end
local function tap(k) F.press(k, 2); F.idle(40) end

-- The text at (x, y) in a window, in a box that runs to `right` (screen x).
local function line(tag, what, win, x, y, right, text)
  local ox, oy = win[1] + x, win[2] + y
  local ok, why = G.matches(client.screenshotImage(), ox, oy, right - ox + 1, 13,
    { { font = "small", x = 0, y = 0, text = text } })
  F.check(string.format("%s: the %s reads %s", tag, what, text:gsub("{U}", "(Up/Down)"):gsub("{A}", "(A)"):gsub("{B}", "(B)")), ok, why)
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  F.press("Start", 2); F.idle(60)
  F.check("Story icon on the start menu", F.selectStartIcon(USM_ICO_QUESTS))
  F.press("A", 2); F.idle(100)
  if not F.check("Story opens", inStory()) then F.finish(); return end
  F.shot("overview")
  for i, name in ipairs(REGIONS) do
    line("overview", "row " .. i .. " title", BODY, 8, (i - 1) * 32 + 1, BODY[1] + STATUS_X - 1, name .. "  0/8")   -- sSpace is two spaces
  end
  line("overview", "hint line", FOOTER, 2, 2, WIN_RIGHT, HINT_OVERVIEW)
  for r, name in ipairs(REGIONS) do
    for _ = 1, 3 do
      if F.r8(S.sStoryRegion) == r - 1 then break end
      tap("Down")
    end
    F.check(name .. ": cursor on its row", F.r8(S.sStoryRegion) == r - 1, "region " .. F.r8(S.sStoryRegion))
    tap("A")
    for page = 1, 3 do
      if page > 1 then tap("Right") end
      local tag = string.format("%s page %d", name, page)
      F.check(tag .. ": shown", F.r8(S.sStoryPage) == page - 1, "page " .. F.r8(S.sStoryPage))
      F.shot(string.format("%s_p%d", name:lower(), page))
      line(tag, "title", HEADER, 8, 2, WIN_RIGHT, string.format("%s - page %d/3", name, page))
      line(tag, "hint line", FOOTER, 2, 2, WIN_RIGHT, HINT_DETAIL)
    end
    tap("B")
    F.check(name .. ": B returns to the overview", inStory() and F.r8(S.sStoryRegion) == r - 1)
  end
  for _ = 1, 3 do F.press("B", 2); F.idle(50) end
  for _ = 1, 60 do if F.ow() and not inStory() then break end; F.idle(5) end
  F.check("back on the field", F.dismiss(20) and not F.crashScreen())
  F.finish()
end)

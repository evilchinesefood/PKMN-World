-- The Options list scrolls 16 rows through a 7-row window, and its scroll arrows must be seen.
--
-- CreateOptionMenuScrollArrows (src/option_menu.c) adds the shared list scroll-arrow pair, a down
-- arrow below the window while rows remain under it and an up arrow above it once the list has
-- scrolled. The screen draws them as sprites, but its window masks (REG_WININ and REG_WINOUT in
-- CB2_InitOptionMenu) enable only BG0, BG1 and BG3, so no sprite reaches the screen anywhere and
-- the first page looks like the whole menu: nothing says that nine more rows wait below Run
-- Shortcut. Every other scrolling list in the game shows these arrows.
--
-- The suite opens Options from the Start menu with real input and watches two small boxes on the
-- plain window fill, one where the down arrow sits and one where the up arrow sits, for a full
-- bob cycle each. On the first page the down box must show the arrow and the up box must not; on
-- the last page, reached with real Down presses, the up box must show it and the down box must
-- not. The sprites' own OAM entries are logged, so a failure can be told apart from an arrow that
-- was never made.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/OptionsScrollArrows.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "OptionsScrollArrows")

local USM_ICO_OPTIONS = 9
local ROWS, VISIBLE = 16, 7
-- Screen boxes on the plain window fill, inside the list window (x 16..223, y 24..135).
-- The down arrow is centred on (216,136) and the up arrow on (216,24); each box keeps clear of
-- the row text (the rightmost choice ends by x 214) and of the frame and background around it.
local DOWN_BOX = { 206, 120, 223, 135 }
local UP_BOX = { 215, 24, 223, 35 }
local FILL_AT = { 220, 60 }   -- right of the Button Mode row's last choice

local function inOptions() return F.taskLive(S.Task_OptionMenuProcessInput) end
local function marked(img, box, fill)
  local n = 0
  for y = box[2], box[4] do
    for x = box[1], box[3] do
      if img:getPixel(x, y) ~= fill then n = n + 1 end
    end
  end
  return n
end
-- The arrows bob, so look over a whole cycle and keep the most marked pixels seen in each box.
local function watch(frames)
  local down, up = 0, 0
  for _ = 1, frames do
    local img = client.screenshotImage()
    local fill = img:getPixel(FILL_AT[1], FILL_AT[2])
    down = math.max(down, marked(img, DOWN_BOX, fill))
    up = math.max(up, marked(img, UP_BOX, fill))
    emu.frameadvance()
  end
  return down, up
end
-- Visible OAM entries near the arrows' column (x 200..231), for the log.
local function arrowOam()
  local out = {}
  for i = 0, 127 do
    local a0, a1 = F.r16(0x07000000 + i * 8), F.r16(0x07000000 + i * 8 + 2)
    local hidden = (a0 & 0x0300) == 0x0200
    local x, y = a1 & 0x1FF, a0 & 0xFF
    if not hidden and x >= 200 and x < 232 then out[#out + 1] = string.format("(%d,%d)", x, y) end
  end
  return table.concat(out, " ")
end

F.run(function()
  if not F.boot(100) then F.finish(); return end
  F.ensureFree()

  F.press("Start", 2); F.idle(60)
  if not F.check("the Start menu selects Options", F.selectStartIcon(USM_ICO_OPTIONS)) then F.finish(); return end
  F.press("A", 2)
  for _ = 1, 300 do F.idle(1); if inOptions() then break end end
  if not F.check("Options opens", inOptions()) then F.finish(); return end
  F.idle(30)

  local down, up = watch(64)
  F.shot("first_page")
  F.L(string.format("  first page: down box %d marked pixels, up box %d; arrow sprites in OAM: %s",
    down, up, arrowOam()))
  F.L(string.format("  WININ=0x%04X WINOUT=0x%04X", F.r16(0x04000048), F.r16(0x0400004A)))
  F.check("first page: the down arrow shows that more rows are below", down >= 4, "marked=" .. down)
  F.check("first page: no up arrow above the first row", up == 0, "marked=" .. up)

  for _ = 1, ROWS - 1 do F.press("Down", 2); F.idle(6) end   -- onto Cancel, the last row
  F.idle(20)
  down, up = watch(64)
  F.shot("last_page")
  F.L(string.format("  last page: down box %d marked pixels, up box %d; arrow sprites in OAM: %s",
    down, up, arrowOam()))
  F.check("last page: the up arrow shows that rows are above", up >= 4, "marked=" .. up)
  F.check("last page: no down arrow below Cancel", down == 0, "marked=" .. down)

  F.press("B", 2)
  for _ = 1, 300 do F.idle(1); if not inOptions() then break end end
  F.idle(60)
  for _ = 1, 10 do
    if F.ow() and F.r32(S.sUsmMemory) == 0 then break end
    F.press("B", 2); F.idle(60)
  end
  F.idle(30)
  F.check("the field is walkable after Options", F.ensureFree())
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)

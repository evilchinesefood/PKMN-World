-- Every Battle Frontier lobby results board writes its labels in mixed case: Lv. 50 and Open Lv.
-- for the two halves, Current (a streak running) or Prev. (none), Record and Total for the rows
-- (#1271, the owner's choice C). Emerald wrote LV. 50, OPEN LV., CURRENT and PREV. in capitals, and
-- this game had already made Record mixed case, so a board read CURRENT above Record.
--
-- The player's name is seven letters and every streak, record, total and rental count is 9999. Each
-- of the 13 boards (Tower singles, doubles, multis and link multis, Dome and Palace singles and
-- doubles, Arena, Factory singles and doubles, Pike, Pyramid) is reached by a warp to its lobby and
-- a walk, then read with A twice: once with every streak running, once with none. Oracle: each label
-- box, from the label's x in src/frontier_util.c to the column before the value beside it, shows
-- exactly the label drawn from the ROM's font (glyphtext.lua), so a label that overran into its
-- value would fail too. B closes the board and the player must walk again.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/FrontierResultsLabelCase.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "FrontierResultsLabelCase")
local G = require("glyphtext").new(F, S)

local HUB_GROUP = 100
local FRONTIER = 26
local MAX = 9999
local WIN_STREAK_ACTIVE = 0xCDC   -- SaveBlock2.frontier.winStreakActiveFlags
local WIN_X, WIN_Y = 8, 8         -- sFrontierResultsWindowTemplate: tilemapLeft 1, tilemapTop 1
local LV50, OPEN, CUR, PREV, REC, TOT = "Lv. 50", "Open Lv.", "Current", "Prev.", "Record", "Total"

-- Each layout lists { label, x, y, right }: the label's place in the window and the last column
-- before the next text on its row.
local function rows(lvX, lvY, lvRight, x1, x2, ys, totalRight)
  local t = { { LV50, lvX, lvY, lvRight }, { OPEN, lvX, 97, lvRight } }
  for _, r in ipairs(ys) do
    t[#t + 1] = { r[1], x1, r[2], (r[1] == TOT and totalRight or x2) - 1 }
  end
  return t
end
local TOWER = function(x2) return rows(16, 49, 71, 72, x2, { { CUR, 49 }, { REC, 65 }, { CUR, 97 }, { REC, 113 } }) end
local DOME = rows(8, 33, 63, 64, 121, { { CUR, 33 }, { REC, 49 }, { TOT, 65 }, { CUR, 97 }, { REC, 113 }, { TOT, 129 } }, 112)
local PIKE = rows(8, 33, 63, 64, 114, { { CUR, 33 }, { REC, 49 }, { TOT, 65 }, { CUR, 97 }, { REC, 113 }, { TOT, 129 } }, 114)
local FACTORY = rows(8, 33, 151, 8, 64, { { CUR, 49 }, { REC, 65 }, { CUR, 113 }, { REC, 129 } })
local PYRAMID = rows(8, 49, 63, 64, 111, { { CUR, 49 }, { REC, 65 }, { CUR, 97 }, { REC, 113 } })

-- name, lobby map, warp digits, route, layout
local BOARDS = {
  { "tower_singles", 5, { 0, 0, 5 }, { { 12, 8 }, { 4, 8 }, { 4, 6 } }, TOWER(132) },
  { "tower_doubles", 5, { 0, 0, 5 }, { { 12, 8 }, { 8, 8 }, { 8, 6 } }, TOWER(132) },
  { "tower_multis", 5, { 0, 0, 5 }, { { 12, 8 }, { 12, 6 } }, TOWER(132) },
  { "tower_link", 5, { 0, 0, 5 }, { { 12, 8 }, { 12, 6 }, { 16, 6 } }, TOWER(132) },
  { "dome_singles", 18, { 0, 1, 8 }, { { 11, 12 }, { 4, 12 }, { 4, 11 } }, DOME },
  { "dome_doubles", 18, { 0, 1, 8 }, { { 11, 12 }, { 18, 12 }, { 18, 11 } }, DOME },
  { "palace_singles", 22, { 0, 2, 2 }, { { 4, 11 }, { 4, 8 }, { 2, 8 } }, TOWER(131) },
  { "palace_doubles", 22, { 0, 2, 2 }, { { 12, 10 }, { 16, 10 }, { 16, 8 } }, TOWER(131) },
  { "arena", 28, { 0, 2, 8 }, { { 7, 11 }, { 5, 11 }, { 5, 10 } }, TOWER(126) },
  { "factory_singles", 31, { 0, 3, 1 }, { { 9, 9 }, { 2, 9 }, { 2, 8 } }, FACTORY },
  { "factory_doubles", 31, { 0, 3, 1 }, { { 9, 9 }, { 11, 9 }, { 11, 8 } }, FACTORY },
  { "pike", 34, { 0, 3, 4 }, { { 5, 7 }, { 8, 7 }, { 8, 4 } }, PIKE },
  { "pyramid", 25, { 0, 2, 5 }, { { 7, 14 }, { 5, 14 }, { 5, 13 } }, PYRAMID },
}

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end

-- Lobby NPCs wander near the routes, so a blocked leg waits for the tile to clear and tries again.
-- The Palace singles route keeps to row 11 and column 4, outside the Black Belt's and the Beauty's
-- ranges: the Black Belt can stand on (10,9) for the whole wait.
local function walk(pts)
  for _, p in ipairs(pts) do
    local arrived = false
    for _ = 1, 8 do
      if F.leg(p[1], p[2]) then arrived = true; break end
      F.idle(60)
    end
    if not arrived then return false end
  end
  return true
end

-- A seven-letter name and 9999 in every streak, record, total and rental count.
local function seed(active)
  local sb = F.sb2()
  for i = 0, 6 do F.w8(sb + S.SaveBlock2.playerName + i, 0xD1) end   -- "WWWWWWW"
  F.w8(sb + S.SaveBlock2.playerName + 7, 0xFF)
  F.w32(sb + WIN_STREAK_ACTIVE, active and 0xFFFFFFFF or 0)
  for off = 0xCE0, 0xCFE, 2 do F.w16(sb + off, MAX) end   -- tower streaks and records
  for off = 0xD0C, 0xD22, 2 do F.w16(sb + off, MAX) end   -- dome streaks, records, championships
  for off = 0xDC8, 0xDD6, 2 do F.w16(sb + off, MAX) end   -- palace
  for off = 0xDDA, 0xDE0, 2 do F.w16(sb + off, MAX) end   -- arena
  for off = 0xDE2, 0xE00, 2 do F.w16(sb + off, MAX) end   -- factory streaks, records, rents
  for off = 0xE04, 0xE0E, 2 do F.w16(sb + off, MAX) end   -- pike
  for off = 0xE1A, 0xE20, 2 do F.w16(sb + off, MAX) end   -- pyramid
end

local function labelMatches(img, l, text)
  return G.matches(img, WIN_X + l[2], WIN_Y + l[3], l[4] - l[2] + 1, 15, { { font = "normal", x = 0, y = 0, text = text } })
end

-- Reads the board the player faces: A, then wait until its first Record row is drawn.
local function openBoard(layout)
  F.press("A", 2)
  for _ = 1, 40 do
    F.idle(5)
    if labelMatches(client.screenshotImage(), layout[4], REC) then
      F.idle(10); return true
    end
  end
  return false
end

local function closeBoard()
  for _ = 1, 10 do
    F.press("B", 2); F.idle(30)
    if F.ensureFree() then return true end
  end
  return false
end

local function readBoard(b, active)
  local tag = b[1] .. (active and " (streak running)" or " (no streak)")
  local layout = b[5]
  seed(active)
  local opened = openBoard(layout)
  F.shot(b[1] .. (active and "_current" or "_prev"))
  F.check(tag .. ": the board opens", opened, where())
  if opened then
    local img = client.screenshotImage()
    for _, l in ipairs(layout) do
      local text = l[1]
      if text == CUR and not active then text = PREV end
      local ok, why = labelMatches(img, l, text)
      F.check(string.format("%s: %s at (%d,%d), clear to x %d", tag, text, l[2], l[3], l[4]), ok, why)
    end
  end
  F.check(tag .. ": B closes the board and the player walks", closeBoard() and not F.crashScreen(), where())
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot", false); F.finish(); return end
  for _, b in ipairs(BOARDS) do
    seed(true)
    if not F.warpTo(0, 2, 6, b[3][1], b[3][2], b[3][3], 0, 0, 0, FRONTIER, b[2], b[1]) then
      F.check(b[1] .. ": warp to the lobby", false, where())
    else
      if not F.ensureFree() then F.dismiss(10) end
      local ok = walk(b[4])
      F.check(b[1] .. ": walk to the board", ok, where())
      if ok then
        F.face("Up")
        readBoard(b, true)
        F.face("Up")
        readBoard(b, false)
      end
    end
  end
  F.finish()
end)

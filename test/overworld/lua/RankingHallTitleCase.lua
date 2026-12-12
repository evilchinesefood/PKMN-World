-- Issue #1307, the owner's option C: the Ranking Hall's ten boards title themselves in mixed case,
-- "Battle Tower Single ... Lv. 50", like the level beside them (#1288) and the rows below ("Win
-- streak", "Rooms cleared"). Emerald wrote "BATTLE TOWER SINGLE": the facility name shared with the
-- Frontier receptionist's list and Match Call, then " SINGLE", " DOUBLE", " MULTI" or " LINK".
--
-- Played with real input: the hall is reached by a debug warp, each board's front tile by a
-- coordinate warp, then Up, A for page 1 (Lv. 50), A for page 2 (Open Level) and A to close. On each
-- page the title row is read from the screen: the window's first text row (screen x 16 to 224, y 9,
-- 14 rows) must show exactly the title from x 0 and the level right-aligned at 208, drawn from the
-- ROM's own font (glyphtext.lua), and nothing else. The ten boards include the Battle Tower link
-- board, whose records come from link play; reading it needs no link.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/RankingHallTitleCase.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "RankingHallTitleCase")
local G = require("glyphtext").new(F, S)

local HUB_GROUP = 100
local FRONTIER, RANKING_HALL = 26, 40
local CONTEXT_RUNNING = 0
-- sRankingHallRecordsWindowTemplate: tilemapLeft 2, tilemapTop 1, 26 tiles wide. The title prints at
-- (0, 1); the level is right-aligned in DISPLAY_WIDTH - 32.
local WIN_X, WIN_Y, WIN_W, ROW_H = 16, 8, 208, 14
local LEVELS = { "Lv. 50", "Open Level" }

-- Each board's tile (x, y) in the hall, faced Up from the tile below, and the title it must show.
local BOARDS = {
  { "tower_singles", 26, 9, "Battle Tower Single" },
  { "tower_doubles", 23, 8, "Battle Tower Double" },
  { "tower_multis",  26, 5, "Battle Tower Multi" },
  { "tower_link",    29, 8, "Battle Tower Link" },
  { "arena",         42, 9, "Battle Arena" },
  { "palace",        46, 9, "Battle Palace Single" },
  { "factory",       10, 9, "Battle Factory Single" },
  { "dome",           8, 7, "Battle Dome Single" },
  { "pike",           6, 9, "Battle Pike" },
  { "pyramid",       44, 7, "Battle Pyramid" },
}

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function free()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
-- A coordinate warp inside the hall, retried until the player stands on the tile with control.
local function warpTo(x, y)
  for _ = 1, 3 do
    runScript({ 0x39, FRONTIER, RANKING_HALL, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
    for _ = 1, 600 do
      F.idle(2)
      local px, py = F.pos()
      if F.grp() == FRONTIER and F.mapn() == RANKING_HALL and px == x and py == y and free() then F.idle(20); return true end
    end
  end
  return false
end

-- The title row as the screen shows it: exactly the title from x 0 and the level right-aligned.
local function titleRow(title, level)
  return G.matches(client.screenshotImage(), WIN_X, WIN_Y + 1, WIN_W, ROW_H, {
    { font = "normal", x = 0, y = 0, text = title },
    { font = "normal", x = WIN_W - G.width("normal", level), y = 0, text = level },
  })
end

local function board(b)
  local tag, title = b[1], b[4]
  if not F.check(tag .. ": stand below the board", warpTo(b[2], b[3] + 1), where()) then return end
  F.face("Up")
  F.press("A", 2); F.idle(90)
  for page = 1, 2 do
    F.shot(tag .. "_page" .. page)
    local ok, why = titleRow(title, LEVELS[page])
    F.check(string.format("%s: page %d's title reads \"%s\" ... \"%s\"", tag, page, title, LEVELS[page]), ok, why)
    F.press("A", 2); F.idle(60)
  end
  for _ = 1, 20 do if free() then break end F.press("B", 2); F.idle(20) end
  F.check(tag .. ": the board closes and control returns", free(), where())
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot", false); F.finish(); return end
  if not F.check("in the Ranking Hall", F.warpTo(0, 2, 6, 0, 4, 0, 0, 0, 0, FRONTIER, RANKING_HALL, "hall"), where()) then
    F.finish(); return
  end
  if not F.ensureFree() then F.dismiss(10) end
  for _, b in ipairs(BOARDS) do board(b) end
  F.check("no crash screen", not F.crashScreen())
  F.L("frames used: " .. emu.framecount())
  F.finish()
end)

-- The Battle Frontier's and the Battle Tents' rules lists write their topics in mixed case, like the
-- Exit row under them and the level menus after #1288 (the owner chose option B on #1289). Emerald
-- wrote them in capitals ("TWO STYLES", "SWAP: PARTNER", "PYRAMID: MAZE").
--
-- Played with real input from a new game, eleven lists:
--   gate        the Reception Gate's rules guide (an NPC), MULTI_FRONTIER_RULES
--   tower .. pyramid   each lobby's rules board (a sign), MULTI_BATTLE_*_RULES
--   slateport, fallarbor   the two tents' rules boards, MULTI_*_TENT_RULES
--   verdanturf  the third tent's board, SCROLL_MULTI_BATTLE_TENT_RULES: a scrolling list of seven
--               rows with six on screen, which shares the Palace's strings. It is read at the top and
--               again scrolled down to Exit.
-- Each list is read with the cursor on its first row and again on its last, then closed with B.
--
-- Oracle: the screenshot. Each row of the list's window (gWindows[sMenu.windowId], or the scrolling
-- list task's window) is compared on screen, 16 px tall from the window's top-left tile, against the
-- row drawn from the ROM's font (glyphtext.lua): the cursor at x 0 on the cursor's row only, the text
-- at x 8, y 1. A window fits when its frame is on screen, it is two tiles per row, it ends above the
-- message box's frame and every row's text ends inside it.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/FrontierRulesListCase.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "FrontierRulesListCase")
local G = require("glyphtext").new(F, S)

local HUB_GROUP = 100
local VAR_HAS_ENTERED_BATTLE_FRONTIER = 0x40D0
local CONTEXT_RUNNING = 0
local CURSOR = 0xEF                -- gText_SelectorArrow3 / gText_SelectorArrow2, "▶"
local MESSAGE_WINDOW = 0           -- the field message box
local TASK_WINDOW_ID = 13          -- ScrollableMultichoice task: tWindowId is data[13]

local EXIT = "Exit"
local LISTS = {
  gate = { "Two Styles", "Lv. 50", "Open Level", "{PKMN} Type & No.", "Hold Items", EXIT },
  tower = { "Tower Info", "Battle {PKMN}", "Battle Salon", "Multi-Link", EXIT },
  dome = { "Matchup", "Tourney Tree", "Double KO", EXIT },
  palace = { "Battle Basics", "Pokémon Nature", "Pokémon Moves", "Underpowered", "When in Danger", EXIT },
  arena = { "Battle Rules", "Judge: Mind", "Judge: Skill", "Judge: Body", EXIT },
  factory = { "Basic Rules", "Swap: Partner", "Swap: Number", "Swap: Notes", "Open Level", EXIT },
  pike = { "PokéNav and Bag", "Held Items", "Pokémon Order", EXIT },
  pyramid = { "Pyramid: Pokémon", "Pyramid: Trainers", "Pyramid: Maze", "Battle Bag", EXIT },
  slateport = { "Basic Rules", "Swap: Partner", "Swap: Number", "Swap: Notes", "Battle Pokémon", EXIT },
  fallarbor = { "Battle Trainers", "Battle Rules", "Judge: Mind", "Judge: Skill", "Judge: Body", EXIT },
  verdanturf = { "Battle Trainers", "Battle Basics", "Pokémon Nature", "Pokémon Moves", "Underpowered",
                 "When in Danger", EXIT },
}
local SHOWN = { verdanturf = 6 }   -- rows on screen at once; the others show every row

-- name, warp digits (group, map), group, map, route to the tile facing the guide or board, facing
local STOPS = {
  { "gate", { 0, 2, 6 }, { 0, 5, 0 }, 26, 50, { { 4, 6 }, { 5, 6 }, { 5, 4 }, { 6, 4 } }, "Right" },
  { "tower", { 0, 2, 6 }, { 0, 0, 5 }, 26, 5, { { 12, 7 }, { 2, 7 }, { 2, 2 } }, "Up" },
  { "dome", { 0, 2, 6 }, { 0, 1, 8 }, 26, 18, { { 11, 12 }, { 15, 12 }, { 15, 11 } }, "Up" },
  { "palace", { 0, 2, 6 }, { 0, 2, 2 }, 26, 22, { { 12, 7 }, { 10, 7 }, { 10, 5 } }, "Up" },
  { "arena", { 0, 2, 6 }, { 0, 2, 8 }, 26, 28, { { 7, 11 }, { 1, 11 }, { 1, 8 } }, "Up" },
  { "factory", { 0, 2, 6 }, { 0, 3, 1 }, 26, 31, { { 9, 5 } }, "Up" },
  { "pike", { 0, 2, 6 }, { 0, 3, 4 }, 26, 34, { { 5, 11 }, { 5, 6 }, { 1, 6 }, { 1, 4 } }, "Up" },
  { "pyramid", { 0, 2, 6 }, { 0, 2, 5 }, 26, 25, { { 7, 14 }, { 1, 14 }, { 1, 13 } }, "Up" },
  { "slateport", { 0, 0, 9 }, { 0, 0, 2 }, 9, 2, { { 6, 6 }, { 4, 6 } }, "Up" },
  { "fallarbor", { 0, 0, 5 }, { 0, 0, 1 }, 5, 1, { { 6, 6 }, { 4, 6 } }, "Up" },
  { "verdanturf", { 0, 0, 6 }, { 0, 0, 0 }, 6, 0, { { 6, 6 }, { 4, 6 } }, "Up" },
}

-- Character codes (charmap.txt) for the strings above.
local CODE = { [" "] = 0x00, ["."] = 0xAD, ["-"] = 0xAE, [":"] = 0xF0, ["&"] = 0x2D }
for i = 0, 25 do CODE[string.char(65 + i)] = 0xBB + i; CODE[string.char(97 + i)] = 0xD5 + i end
for i = 0, 9 do CODE[string.char(48 + i)] = 0xA1 + i end
local function codes(text)
  local t, i = {}, 1
  while i <= #text do
    if text:sub(i, i + 5) == "{PKMN}" then t[#t + 1] = 0x53; t[#t + 1] = 0x54; i = i + 6
    elseif text:sub(i, i + 1) == "\195\169" then t[#t + 1] = 0x1B; i = i + 2   -- é
    else t[#t + 1] = assert(CODE[text:sub(i, i)], "no character code for " .. text:sub(i, i)); i = i + 1 end
  end
  return t
end
local function textWidth(text)
  local w = 0
  for _, c in ipairs(codes(text)) do w = w + F.r8(S.gFontNormalLatinGlyphWidths + c) end
  return w
end

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function free()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
-- Lobby NPCs wander near the routes, so a blocked leg waits for the tile to clear and tries again.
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
local function liveTask(fn)
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & ~1) == (fn & ~1) then return a end
  end
  return nil
end
local function multichoiceLive() return liveTask(S.Task_HandleMultichoiceInput) ~= nil end
local function scrollTask() return liveTask(S.ScrollableMultichoice_ProcessInput) end
local function listLive() return multichoiceLive() or scrollTask() ~= nil end
-- Page the script with A until a list is up. Each press waits 30 frames for the list first, so a
-- press never lands on it.
local function toList(presses)
  for _ = 1, presses or 30 do
    for _ = 1, 30 do
      if listLive() then return true end
      F.idle(1)
    end
    F.press("A", 2)
  end
  return false
end
local function closeOut()
  for _ = 1, 60 do
    for _ = 1, 30 do if free() then F.idle(20); return true end; F.idle(1) end
    F.press(listLive() and "B" or "A", 2)
  end
  return free()
end
local function printerAt() local p = F.r32(S.sFirstTextPrinter); return p ~= 0 and F.r32(p) or 0 end
local function settle()
  local still, last = 0, -1
  for _ = 1, 600 do
    local c = printerAt()
    if c == last then still = still + 1 else still, last = 0, c end
    if still >= 30 then return end
    F.idle(1)
  end
end

local function geometry(id)
  local w = S.gWindows + id * S.Window.stride
  return { id = id, left = F.r8(w + S.Window.tilemapLeft), top = F.r8(w + S.Window.tilemapTop),
           width = F.r8(w + S.Window.width), height = F.r8(w + S.Window.height),
           live = F.r32(w + S.Window.tileData) ~= 0 }
end
local function listWindow()
  local t = scrollTask()
  if t then return geometry(F.rs16(t + S.Task.data + 2 * TASK_WINDOW_ID)) end
  return geometry(F.r8(S.sMenu + S.Menu.windowId))
end

-- The window's frame is on screen, it is two tiles per row on screen, its frame ends above the
-- message box's frame and every row's text ends inside it.
local function fits(g, rows, shown)
  local msg = geometry(MESSAGE_WINDOW)
  if not g.live then return false, "list window " .. g.id .. " is gone" end
  if not msg.live then return false, "the message box is gone" end
  local desc = string.format("window %d at (%d,%d) %dx%d tiles; message box top %d", g.id, g.left, g.top,
    g.width, g.height, msg.top)
  if g.left < 1 or g.top < 1 or g.left + g.width > 29 then return false, desc .. ": frame off screen" end
  if g.height ~= 2 * shown then return false, desc .. ": want " .. 2 * shown .. " tiles tall" end
  if g.top + g.height > msg.top - 2 then return false, desc .. ": reaches the message box's frame" end
  for _, text in ipairs(rows) do
    local w = 8 + textWidth(text)
    if w > g.width * 8 then return false, string.format("%s: %s needs %d px", desc, text, w) end
  end
  return true, desc
end

-- Rows `first`.. of `rows` on screen, the cursor on screen row `cursor` (0-based). A scrolled list's
-- up arrow (a sprite, ScrollableMultichoice_UpdateScrollArrows: centred on x (width / 2) * 8 + 12 +
-- (left - 1) * 8, bobbing 2 px) dips into the first row's top four lines, which are blank above the
-- capitals; those 16 x 4 pixels are left out.
local function screenShows(g, rows, first, shown, cursor)
  local img = client.screenshotImage()
  local arrowX = (g.width // 2) * 8 + 12 + (g.left - 1) * 8
  local function underArrow(x, y) return y < g.top * 8 + 4 and x >= arrowX - 8 and x < arrowX + 8 end
  for r = 0, shown - 1 do
    local text = rows[first + r]
    local items = { { font = "normal", x = 8, y = 1, codes = codes(text) } }
    if r == cursor then items[2] = { font = "normal", x = 0, y = 1, codes = { CURSOR } } end
    local skip = (r == 0 and first > 1) and underArrow or nil
    local ok, why = G.matches(img, g.left * 8, g.top * 8 + 16 * r, g.width * 8, 16, items, skip)
    if not ok then return false, string.format("row %d \"%s\"%s: %s", r, text, r == cursor and " (cursor)" or "", why) end
  end
  return true, table.concat(rows, " / ", first, first + shown - 1)
end

local function visit(stop)
  local tag, gd, md, grp, map, route, face = table.unpack(stop)
  local rows, shown = LISTS[tag], SHOWN[tag] or #LISTS[tag]
  F.L("== " .. tag .. " ==")
  if not F.check(tag .. ": arrived",
      F.warpTo(gd[1], gd[2], gd[3], md[1], md[2], md[3], 0, 0, 0, grp, map, tag), where()) then return end
  if not F.ensureFree() then F.dismiss(10) end
  if not F.check(tag .. ": walked to the rules", walk(route), where()) then return end
  F.face(face)
  F.press("A", 2)
  if not F.check(tag .. ": the rules list comes up", toList(30), where()) then closeOut(); return end
  settle()
  local g = listWindow()
  F.check(tag .. ": the window fits", fits(g, rows, shown))
  F.check(tag .. ": the top rows read, cursor on the first", screenShows(g, rows, 1, shown, 0))
  F.shot(tag .. "_first")
  -- Down to the last row: menu.c's multichoice by its cursor, the scrolling list by eight presses
  -- (it stops at its last row; ListMenu does not wrap).
  local first, cursor = 1, #rows - 1
  if scrollTask() then
    for _ = 1, 8 do F.press("Down", 2); F.idle(8) end
    first = F.r16(S.gScrollableMultichoice_ScrollOffset) + 1
    cursor = #rows - first
    F.check(tag .. ": the list scrolled to its last rows", first + shown - 1 == #rows,
      "scroll offset " .. (first - 1))
  else
    for _ = 1, 8 do
      if F.mcur() == #rows - 1 then break end
      F.press(F.mcur() > #rows - 1 and "Up" or "Down", 2); F.idle(10)
    end
    F.check(tag .. ": the cursor is on Exit", F.mcur() == #rows - 1, "cursor " .. F.mcur())
  end
  F.idle(10)
  F.check(tag .. ": the last rows read, cursor on Exit", screenShows(g, rows, first, shown, cursor))
  F.shot(tag .. "_last")
  F.check(tag .. ": B closes the list and the player walks again", closeOut(), where())
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot", false); F.finish(); return end
  -- The first entry into the Frontier plays the Frontier Pass scene; this visit is not the first.
  F.w16(F.sb1() + S.SaveBlock1.vars + (VAR_HAS_ENTERED_BATTLE_FRONTIER - 0x4000) * 2, 1)
  for _, stop in ipairs(STOPS) do visit(stop) end
  F.check("no crash screen", not F.crashScreen())
  F.L("frames used: " .. emu.framecount())
  F.finish()
end)

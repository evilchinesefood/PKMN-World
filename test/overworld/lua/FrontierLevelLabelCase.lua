-- The Battle Frontier's level menus and the Ranking Hall's page titles write the two levels in mixed
-- case, "Lv. 50" and "Open Level", like Exit beside them and the lobby results boards after #1271
-- (the owner chose mixed case there too, #1288). Emerald wrote LV. 50 and OPEN LEVEL.
--
-- Played with real input from a new game:
--   apprentice  The Battle Tower lobby's Apprentice (id 0, whose thanks line opens with the level he
--               was given): Yes to teaching, then his level menu, Lv. 50 picked, and his thanks.
--   lobbies     Every facility's attendant: Tower singles, Dome, Palace, Arena, Factory, Pike and
--               Pyramid, Challenge on the first menu, then the level menu, cancelled with B. The
--               Pyramid's fortune teller asks with the same menu.
--   hall        The Ranking Hall's Tower singles board, both pages.
--   rules       The Reception Gate's rules guide, whose topic list also names the two levels, is
--               opened and shot. Its topics are in mixed case too ("Two Styles", "Hold Items", #1289);
--               it keeps its own copies, which FrontierRulesListCase checks.
--
-- Oracle: a menu's window pixels (gWindows[sMenu.windowId], the window menu.c runs) are compared row by
-- row, from x 8 after the cursor at y 1 + 16 per row, with each row's text drawn from the ROM's font
-- (glyphtext.lua). The hall's title row is compared on screen from x 128 of its window to the right
-- edge, where the level is right-aligned.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/FrontierLevelLabelCase.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "FrontierLevelLabelCase")
local G = require("glyphtext").new(F, S)

local HUB_GROUP = 100
local FRONTIER = 26
local TOWER_LOBBY, RANKING_HALL, RECEPTION_GATE = 5, 40, 50
local APPRENTICE = 0xB0            -- SaveBlock2.playerApprentice: id, then lvlMode in the next byte's low bits
local VAR_HAS_ENTERED_BATTLE_FRONTIER = 0x40D0
local LV50, OPEN, EXIT = "Lv. 50", "Open Level", "Exit"
local CONTEXT_RUNNING = 0
-- sRankingHallRecordsWindowTemplate: tilemapLeft 2, tilemapTop 1; the level is right-aligned in
-- DISPLAY_WIDTH - 32 at y 1.
local HALL_X, HALL_Y, HALL_W, HALL_FROM = 16, 8, 208, 128

local CH = { [0x00] = " ", [0x77] = " ", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xB4] = "'",
             [0xB8] = ",", [0xFE] = "|", [0xFA] = "|", [0xFB] = "|", [0xAE] = "-", [0xB0] = "...", [0xF0] = ":" }
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
local function message()
  local t = {}
  for i = 0, 400 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF then break end
    if c == 0xFC or c == 0xFD then t[#t + 1] = "{}"; break end
    t[#t + 1] = CH[c] or string.format("<%02X>", c)
  end
  return table.concat(t)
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

local function multichoiceLive()
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & ~1) == (S.Task_HandleMultichoiceInput & ~1) then
      return true
    end
  end
  return false
end
-- Page the script with A until a multichoice is up. Each press waits 30 frames for the menu first, so
-- a press never lands on it.
local function toMultichoice(presses)
  for _ = 1, presses or 30 do
    for _ = 1, 30 do
      if multichoiceLive() then F.idle(20); return true end
      F.idle(1)
    end
    F.press("A", 2)
  end
  return false
end
-- B, then any pages, until the player walks again.
local function closeOut()
  for _ = 1, 40 do
    for _ = 1, 30 do if free() then F.idle(20); return true end; F.idle(1) end
    F.press(multichoiceLive() and "B" or "A", 2)
  end
  return free()
end

-- A window's own pixels (4bpp tiles, row-major); getPixel gives the colour index.
local function windowImage(id)
  local w = S.gWindows + id * S.Window.stride
  local tiles, width = F.r32(w + S.Window.tileData), F.r8(w + S.Window.width)
  return { getPixel = function(_, x, y)
    local b = F.r8(tiles + ((y // 8) * width + x // 8) * 32 + (y % 8) * 4 + (x % 8) // 2)
    return (x % 2 == 0) and (b & 0xF) or (b >> 4)
  end }, width * 8
end
-- The menu menu.c runs: each row's text from x 8 at y 1 + 16 per row, nothing else to the window's
-- right edge.
local function menuShows(rows)
  local id = F.r8(S.sMenu + S.Menu.windowId)
  local w = S.gWindows + id * S.Window.stride
  if F.r32(w + S.Window.tileData) == 0 then return false, "menu window " .. id .. " is gone" end
  local h = F.r8(w + S.Window.height)
  if h ~= 2 * #rows then return false, string.format("menu window %d is %d tiles tall, want %d", id, h, 2 * #rows) end
  local img, width = windowImage(id)
  for i, text in ipairs(rows) do
    local ok, why = G.matches(img, 8, 16 * (i - 1), width - 8, 16, { { font = "normal", x = 0, y = 1, text = text } })
    if not ok then return false, text .. ": " .. why end
  end
  return true, table.concat(rows, " / ")
end

local function menuMove(target)
  for _ = 1, 8 do
    if F.mcur() == target then return true end
    F.press(F.mcur() > target and "Up" or "Down", 2); F.idle(10)
  end
  return F.mcur() == target
end
-- The Apprentice's menus (Task_ChooseAnswer) have no task symbol: one is up while menu.c's window
-- exists (RemoveAndHideWindow frees it on an answer). A runs in the frame the question finishes
-- printing, so A is pressed only on a page that has stood still for 30 frames.
local function menuUp()
  local id = F.r8(S.sMenu + S.Menu.windowId)
  return id ~= 0 and F.r32(S.gWindows + id * S.Window.stride + S.Window.tileData) ~= 0
end
local function printerAt() local p = F.r32(S.sFirstTextPrinter); return p ~= 0 and F.r32(p) or 0 end
local function toMenuUp(presses)
  local still, last, pressed = 0, -1, 0
  for _ = 1, 4000 do
    if menuUp() then F.idle(10); return true end
    local c = printerAt()
    if c == last then still = still + 1 else still, last = 0, c end
    if still >= 30 then
      if pressed >= (presses or 30) then return false end
      F.press("A", 2); pressed, still = pressed + 1, 0
    end
    F.idle(1)
  end
  return false
end

-- ---- apprentice -----------------------------------------------------------------------------------
local function caseApprentice()
  F.L("== apprentice ==")
  F.w8(F.sb2() + APPRENTICE, 0)
  if not F.check("apprentice: warped to the Battle Tower lobby",
      F.warpTo(0, 2, 6, 0, 0, 5, 0, 0, 0, FRONTIER, TOWER_LOBBY, "tower_lobby"), where()) then return end
  if not F.ensureFree() then F.dismiss(10) end
  if not F.check("apprentice: walked up to him", walk({ { 12, 7 }, { 1, 7 }, { 1, 6 } }), where()) then return end
  F.face("Up")
  F.press("A", 2)
  local yes = toMenuUp(30) and menuMove(0)
  F.check("apprentice: he asks to be taught (Yes / No)", yes, string.format("cursor %d", F.mcur()))
  if not yes then return end
  F.press("A", 2); F.idle(40)
  local live = toMenuUp(30)
  F.check("apprentice: his level menu comes up", live, message())
  if not live then return end
  F.idle(10)
  F.shot("apprentice_level_menu")
  F.check("apprentice: his level menu reads Lv. 50 / Open Level", menuShows({ LV50, OPEN }))
  menuMove(0)
  F.press("A", 2)
  local pages, last = {}, nil
  for _ = 1, 600 do
    if free() then break end
    local t = message()
    if t ~= last then pages[#pages + 1] = t; last = t; F.L("  apprentice: \"" .. t .. "\"") end
    if _ % 40 == 39 then F.press("A", 2) end
    F.idle(1)
  end
  local thanks = pages[1] or ""
  F.check("apprentice: his thanks opens with the level as the menu wrote it", thanks:find("^Lv%. 50%?") ~= nil, thanks)
  F.check("apprentice: he took Lv. 50", (F.r8(F.sb2() + APPRENTICE + 1) & 3) == 1,
    "lvlMode=" .. (F.r8(F.sb2() + APPRENTICE + 1) & 3))
  F.check("apprentice: the player walks again", closeOut(), where())
end

-- ---- lobbies ----------------------------------------------------------------------------------------
-- name, lobby map, warp digits, route to the tile below the attendant (nil: already in the lobby), face
local LOBBIES = {
  { "tower", TOWER_LOBBY, { 0, 0, 5 }, { { 1, 7 }, { 6, 7 }, { 6, 6 } }, "Up", true },
  { "dome", 18, { 0, 1, 8 }, { { 11, 12 }, { 5, 12 }, { 5, 11 } }, "Up", false },
  { "palace", 22, { 0, 2, 2 }, { { 12, 9 }, { 5, 9 }, { 5, 7 } }, "Up", false },
  { "arena", 28, { 0, 2, 8 }, { { 7, 8 } }, "Up", false },
  { "factory", 31, { 0, 3, 1 }, { { 9, 8 }, { 4, 8 } }, "Up", false },
  { "pike", 34, { 0, 3, 4 }, { { 5, 6 } }, "Up", false },
  { "pyramid", 25, { 0, 2, 5 }, { { 7, 13 } }, "Up", false },
}

local function levelMenu(tag, challengeFirst)
  F.press("A", 2)
  if challengeFirst then
    local up = toMultichoice(30)
    F.check(tag .. ": the attendant asks Challenge / Info / Exit", up and menuShows({ "Challenge", "Info", EXIT }), message())
    if not up then return end
    F.press("A", 2)
    for _ = 1, 60 do if not multichoiceLive() then break end; F.idle(1) end
  end
  local up = toMultichoice(30)
  F.check(tag .. ": the level menu comes up", up, message())
  if up then
    F.shot(tag .. "_level_menu")
    F.check(tag .. ": the level menu reads Lv. 50 / Open Level / Exit", menuShows({ LV50, OPEN, EXIT }))
  end
  F.check(tag .. ": B cancels and the player walks again", closeOut(), where())
end

local function caseLobbies()
  for _, l in ipairs(LOBBIES) do
    local tag = l[1]
    F.L("== " .. tag .. " ==")
    local there = l[6] and F.grp() == FRONTIER and F.mapn() == l[2]
    if not there then
      there = F.warpTo(0, 2, 6, l[3][1], l[3][2], l[3][3], 0, 0, 0, FRONTIER, l[2], tag)
      if there and not F.ensureFree() then F.dismiss(10) end
    end
    if F.check(tag .. ": in the lobby", there, where())
        and F.check(tag .. ": walked to the attendant", walk(l[4]), where()) then
      F.face(l[5])
      levelMenu(tag, true)
    end
  end
  -- The Pyramid's fortune teller at (14,13) asks the level straight away.
  F.L("== pyramid fortune teller ==")
  if F.check("fortune teller: walked to him", walk({ { 7, 14 }, { 13, 14 }, { 13, 13 } }), where()) then
    F.face("Right")
    levelMenu("fortune teller", false)
  end
end

-- ---- hall --------------------------------------------------------------------------------------------
local function hallTitle(text)
  local x = HALL_W - G.width("normal", text) - HALL_FROM
  return G.matches(client.screenshotImage(), HALL_X + HALL_FROM, HALL_Y + 1, HALL_W - HALL_FROM, 14,
    { { font = "normal", x = x, y = 0, text = text } })
end
local function caseHall()
  F.L("== hall ==")
  if not F.check("hall: in the Ranking Hall",
      F.warpTo(0, 2, 6, 0, 4, 0, 0, 0, 0, FRONTIER, RANKING_HALL, "hall"), where()) then return end
  if not F.ensureFree() then F.dismiss(10) end
  if not F.check("hall: walked to the Tower singles board", walk({ { 26, 13 }, { 26, 10 } }), where()) then return end
  F.face("Up")
  F.press("A", 2); F.idle(90)
  F.shot("hall_page1")
  F.check("hall: page 1's title ends in Lv. 50, right-aligned", hallTitle(LV50))
  F.press("A", 2); F.idle(60)
  F.shot("hall_page2")
  F.check("hall: page 2's title ends in Open Level, right-aligned", hallTitle(OPEN))
  F.press("A", 2); F.idle(30)
  F.check("hall: the board closes and the player walks again", closeOut(), where())
end

-- ---- rules (shot, not checked) ---------------------------------------------------------------------
local function caseRules()
  F.L("== rules ==")
  -- The first entry plays the Frontier Pass scene; this visit is not the first.
  F.w16(F.sb1() + S.SaveBlock1.vars + (VAR_HAS_ENTERED_BATTLE_FRONTIER - 0x4000) * 2, 1)
  if not F.check("rules: in the Reception Gate",
      F.warpTo(0, 2, 6, 0, 5, 0, 0, 0, 0, FRONTIER, RECEPTION_GATE, "gate"), where()) then return end
  if not F.ensureFree() then F.dismiss(10) end
  if not F.check("rules: walked to the rules guide", walk({ { 4, 6 }, { 5, 6 }, { 5, 4 }, { 6, 4 } }), where()) then return end
  F.face("Right")
  F.press("A", 2)
  local up = toMultichoice(30)
  F.check("rules: the rules guide's topic list comes up", up, message())
  if up then F.shot("rules_topics") end
  F.check("rules: B leaves and the player walks again", closeOut(), where())
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot", false); F.finish(); return end
  caseApprentice()
  caseLobbies()
  caseHall()
  caseRules()
  F.check("no crash screen", not F.crashScreen())
  F.L("frames used: " .. emu.framecount())
  F.finish()
end)

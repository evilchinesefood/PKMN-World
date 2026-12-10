-- The Pokedex STATS page lists a species' moves with the level each is learned at, printed under
-- "LVL" in the move box. A move learned on evolving is stored at level 0 in the learnsets, and the
-- page printed that 0 ("LVL 0"), a level that does not exist in play. Pass 21 printed EVO there
-- (#1202), which reads close to "EV0" in the small font. The owner chose three dashes (#1238): a
-- level-0 move prints under LVL the same --- the page prints for egg and tutor moves, and every
-- other level-up move keeps its number.
--
-- Setup only warps, grants the Pokedex and the National Dex, writes the seen and caught flags and
-- picks the saved dex mode. The Pokedex, the list row, INFO, AREA and STATS are opened with real
-- input, and the move cursor is moved with Down. The slot is read from the move box's own window
-- buffer (WIN_STATS_MOVES_TOP): the columns of a line that hold the text colour are split at the
-- columns that hold none, one run per glyph.
--   evolution move  learnset entry 0 (level 0): under the LVL label, its slot must hold the tutor
--                   move's --- pixel for pixel (text and shadow), in the same columns.
--   level-up move   the first entry with a two-digit level: must read two glyphs (the control that
--                   the split counts digits and that a real level still prints as a number).
--   tutor move      the last move on the page, a tutor move (not a TM or HM): the page's own ---,
--                   printed with no LVL label; the control must be a dash line (text on one row).
-- Each in REGION DEX and NATIONAL mode, in Kanto, Johto and Hoenn:
--   kanto  Pallet Town: Venusaur (Petal Blizzard at 0, Razor Leaf at 12, entry 7, Swords Dance last of 56).
--   johto  Cherrygrove City: Meganium (Petal Dance at 0, Synthesis at 12, entry 6, Swords Dance last of 54).
--   hoenn  Slateport City: Sceptile (Leaf Blade at 0, Detect at 12, entry 11, Thunder Punch last of 71).
-- The learnsets are src/data/pokemon/level_up_learnsets/gen_9.h (P_LVL_UP_LEARNSETS GEN_LATEST) and
-- the generated teachable_learnsets.h (TMs and HMs first, then tutor moves); the suite checks the
-- page's own move counts against them so a changed learnset fails loudly.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/DexStatsEvoMoveLevel.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "DexStatsEvoMoveLevel")

local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local FLAG_SYS_POKEDEX_GET = 0x949
local USM_ICO_POKEDEX = 0
local NATIONAL_DEX_COUNT = 1025
local ITEM = 8
local COUNT_AT = (NATIONAL_DEX_COUNT + 1) * ITEM
local SEL_AT = COUNT_AT + 2
local MODE_AT = COUNT_AT + 6
-- struct PokedexView after pokemonListCount: nine u16, monSpriteIds[4] (u16), typeIconSpriteIds[2]
-- (u8), then moveSelected (u16), movesTotal (u16), four u8, numEggMoves (u8), numLevelUpMoves (u8).
local MOVE_SEL_AT = COUNT_AT + 28
local MOVES_TOTAL_AT = COUNT_AT + 30
local NUM_EGG_AT = COUNT_AT + 36
local NUM_LVL_AT = COUNT_AT + 37
local DEX_MODE_REGION, DEX_MODE_NATIONAL = 0, 1
local POKEDEX_MODE = 0x19 -- SaveBlock2 pokedex.mode
local WINDOW_STRIDE, WINDOWS_MAX = 12, 32

local REGIONS = {
  { tag = "kanto", warp = { 0, 3, 7, 0, 0, 0, 0, 0, 0, 37, 0 }, national = 3,   name = "Venusaur", levelUp = 17, ctrl = 7,  ctrlLevel = 12, total = 56, tutor = "Swords Dance" },
  { tag = "johto", warp = { 0, 7, 5, 0, 0, 1, 0, 0, 0, 75, 1 }, national = 154, name = "Meganium", levelUp = 16, ctrl = 6,  ctrlLevel = 12, total = 54, tutor = "Swords Dance" },
  { tag = "hoenn", warp = { 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1 },  national = 254, name = "Sceptile", levelUp = 20, ctrl = 11, ctrlLevel = 12, total = 71, tutor = "Thunder Punch" },
}

-- sStatsScreen_WindowTemplates[WIN_STATS_MOVES_TOP]: bg 2 at (12,2), 18x4, base block 269. The
-- LVL label is printed at (118, 6) and the level under it at (118, 17); an egg or tutor move's ---
-- is printed alone at (118, 12). All are FONT_SMALL with TEXT_DYNAMIC_COLOR_6 (15) over a light
-- gray shadow. A FONT_SMALL line printed at y draws its glyphs and shadow on rows y+4 to y+11.
local MOVES_TOP = { bg = 2, left = 12, top = 2, w = 18, h = 4, base = 269 }
local FG = 15
local SLOT_X0, SLOT_X1 = 116, 143
local LABEL_Y0, LABEL_Y1 = 10, 17
local LEVEL_Y0, LEVEL_Y1 = 21, 28
local DASH_Y0, DASH_Y1 = 16, 23

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function runScript(bytes)
  local buf = S.gStringVar4 + 960
  for i, b in ipairs(bytes) do F.w8(buf + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0); F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, buf)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function enableNationalDex()
  local fn = S.EnableNationalPokedex | 1
  runScript({ 0x23, fn & 0xFF, (fn >> 8) & 0xFF, (fn >> 16) & 0xFF, fn >> 24, 0x02 })
  F.idle(60)
end
local function flag(id, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + id // 8, 1 << (id % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function setBit(base, n)
  local a = F.sb1() + base + (n - 1) // 8
  F.w8(a, F.r8(a) | (1 << ((n - 1) % 8)))
end
local function awaitControl()
  for _ = 1, 80 do
    if hasControl() then F.idle(10); return true end
    F.press("B", 2); F.idle(30)
  end
  return false
end
local function await(fn, frames)
  for _ = 1, (frames or 400) do
    if F.taskLive(fn) then return true end
    F.idle(1)
  end
  return false
end
local function inDex() return F.cb2() == (S.CB2_Pokedex & ~1) end
local function view() return F.r32(S.sPokedexView) end
local function sel() return F.r16(view() + SEL_AT) end
local function rowNum(i) return F.r16(view() + i * ITEM) end

local function openDex()
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_POKEDEX) then return false end
  F.press("A", 2)
  local ok = await(S.Task_HandlePokedexInput, 600)
  F.idle(90)
  return ok
end
local function closeDex()
  for _ = 1, 14 do
    if not inDex() then break end
    F.press("B", 2); F.idle(90)
  end
  return awaitControl()
end
-- Real D-pad: Right and Left jump seven rows, Up and Down one.
local function cursorTo(dexNum)
  local idx
  for i = 0, F.r16(view() + COUNT_AT) - 1 do if rowNum(i) == dexNum then idx = i; break end end
  if not idx then return false end
  for _ = 1, 400 do
    local s = sel()
    if s == idx then break end
    if idx - s >= 7 then F.press("Right", 2); F.idle(12)
    elseif s - idx >= 7 then F.press("Left", 2); F.idle(12)
    elseif idx > s then F.press("Down", 2); F.idle(14)
    else F.press("Up", 2); F.idle(14) end
  end
  F.idle(40)
  return sel() == idx
end

local function windowData(p)
  for i = 0, WINDOWS_MAX - 1 do
    local w = S.gWindows + i * WINDOW_STRIDE
    if F.r8(w) == p.bg and F.r8(w + 1) == p.left and F.r8(w + 2) == p.top and F.r8(w + 3) == p.w
      and F.r8(w + 4) == p.h and F.r16(w + 6) == p.base then
      local data = F.r32(w + 8)
      if data ~= 0 then return data end
    end
  end
  return nil
end
local function pixel(data, x, y)
  local tile = (x // 8) + (y // 8) * MOVES_TOP.w
  local b = F.r8(data + tile * 32 + (y % 8) * 4 + (x % 8) // 2)
  return (x % 2 == 0) and (b & 0xF) or (b >> 4)
end
-- One line of the slot: its glyph runs (each a list of column strings, text colour only) and the
-- rows as text for the log.
local function readLine(y0, y1)
  local data = windowData(MOVES_TOP)
  if not data then return nil end
  local runs, cur, rows = {}, nil, {}
  for y = y0, y1 do rows[#rows + 1] = {} end
  for x = SLOT_X0, SLOT_X1 do
    local col = {}
    for y = y0, y1 do
      local px = pixel(data, x, y)
      local r = rows[y - y0 + 1]
      r[#r + 1] = px == 0 and "." or string.format("%X", px)
      col[#col + 1] = px == FG and "#" or "."
    end
    local c = table.concat(col)
    if c:find("#") then
      if not cur then cur = {}; runs[#runs + 1] = cur end
      cur[#cur + 1] = c
    else
      cur = nil
    end
  end
  for i, r in ipairs(rows) do rows[i] = table.concat(r) end
  for i, run in ipairs(runs) do runs[i] = table.concat(run, "|") end
  return runs, rows
end
local function logRows(tag, rows)
  F.L("    " .. tag)
  for _, r in ipairs(rows or {}) do F.L("      " .. r) end
end

local function statsOpen()
  F.press("A", 2)
  if not await(S.Task_HandleInfoScreenInput, 600) then return false end
  F.idle(30)
  F.press("Right", 2)
  await(S.Task_WaitForAreaScreenInput, 600)
  for _ = 1, 8 do
    F.idle(40)
    F.press("Right", 2)
    if await(S.Task_HandleStatsScreenInput, 120) then F.idle(40); return true end
  end
  return false
end
local function backToList()
  for _ = 1, 10 do
    if F.taskLive(S.Task_HandlePokedexInput) then break end
    F.press("B", 2); F.idle(80)
  end
  F.idle(30)
end
local function moveTo(n)
  for _ = 1, 100 do
    local s = F.r16(view() + MOVE_SEL_AT)
    if s == n then break end
    F.press(s < n and "Down" or "Up", 2); F.idle(16)
  end
  F.idle(20)
  return F.r16(view() + MOVE_SEL_AT) == n
end

local function readStats(r, mtag)
  local got = {}
  if not F.check(mtag .. ": STATS opens", statsOpen()) then backToList(); return got end
  F.check(mtag .. ": " .. r.name .. " has no egg moves on its page, so entry 0 leads the list",
    F.r8(view() + NUM_EGG_AT) == 0, tostring(F.r8(view() + NUM_EGG_AT)))
  F.check(mtag .. ": the page lists the learnset's " .. r.levelUp .. " level-up moves",
    F.r8(view() + NUM_LVL_AT) == r.levelUp, tostring(F.r8(view() + NUM_LVL_AT)))
  F.check(mtag .. ": the page lists the learnsets' " .. r.total .. " moves in all",
    F.r16(view() + MOVES_TOTAL_AT) == r.total, tostring(F.r16(view() + MOVES_TOTAL_AT)))
  if F.check(mtag .. ": the move cursor opens on the evolution move", moveTo(0)) then
    local label, lrows = readLine(LABEL_Y0, LABEL_Y1)
    local evo, erows = readLine(LEVEL_Y0, LEVEL_Y1)
    logRows("LVL label", lrows); logRows("evolution move slot", erows)
    got.label, got.evo, got.evoRows = label, evo, erows
    F.shot(mtag .. "_evo_move")
  end
  if F.check(mtag .. ": Down reaches the level " .. r.ctrlLevel .. " move", moveTo(r.ctrl)) then
    local lvl, rows = readLine(LEVEL_Y0, LEVEL_Y1)
    logRows("level " .. r.ctrlLevel .. " move slot", rows)
    got.lvl = lvl
    F.shot(mtag .. "_level_move")
  end
  if F.check(mtag .. ": Down reaches the tutor move " .. r.tutor, moveTo(r.total - 1)) then
    local dash, rows = readLine(DASH_Y0, DASH_Y1)
    logRows("tutor move slot (" .. r.tutor .. ")", rows)
    got.dash, got.dashRows = dash, rows
    F.shot(mtag .. "_tutor_move")
  end
  backToList()
  return got
end

local function region(r)
  F.L("== " .. r.tag)
  local w = r.warp
  if not F.check(r.tag .. ": warped in", F.warpTo(w[1], w[2], w[3], w[4], w[5], w[6], w[7], w[8], w[9], w[10], w[11], r.tag)) then return end
  F.check(r.tag .. ": control after the warp", awaitControl())
  for _, mode in ipairs({ DEX_MODE_REGION, DEX_MODE_NATIONAL }) do
    local mtag = r.tag .. (mode == DEX_MODE_REGION and "_region" or "_national")
    F.w8(F.sb2() + POKEDEX_MODE, mode)
    if F.check(mtag .. ": the Pokedex opens", openDex()) then
      F.check(mtag .. ": the list is in the saved mode", F.r16(view() + MODE_AT) == mode, tostring(F.r16(view() + MODE_AT)))
      if F.check(mtag .. ": the cursor reaches " .. r.name, cursorTo(r.national)) then
        local got = readStats(r, mtag)
        local label, evo, lvl, dash = got.label or {}, got.evo or {}, got.lvl or {}, got.dash or {}
        F.L(string.format("  %s glyphs: LVL label=%d, evolution slot=%d, level %d slot=%d, tutor slot=%d",
          mtag, #label, #evo, r.ctrlLevel, #lvl, #dash))
        F.check(mtag .. ": control, the LVL label reads three glyphs", #label == 3, tostring(#label))
        F.check(mtag .. ": control, the level " .. r.ctrlLevel .. " move reads two digits", #lvl == 2, tostring(#lvl))
        local textRows = 0
        for _, row in ipairs(got.dashRows or {}) do if row:find(string.format("%X", FG), 1, true) then textRows = textRows + 1 end end
        F.check(mtag .. ": control, the tutor move's slot is a dash line (text on one row)", #dash > 0 and textRows == 1,
          string.format("%d runs on %d rows", #dash, textRows))
        local evoRows, dashRows = got.evoRows, got.dashRows
        local same = evoRows ~= nil and dashRows ~= nil and #evoRows == #dashRows and #dash > 0
        for i = 1, (same and #evoRows or 0) do same = same and evoRows[i] == dashRows[i] end
        F.check(mtag .. ": the evolution move's slot prints the tutor move's --- pixel for pixel, in the same columns", same,
          string.format("evolution slot %d glyphs, tutor slot %d", #evo, #dash))
      end
      F.check(mtag .. ": control returns", closeDex())
    end
  end
end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  flag(FLAG_SYS_POKEDEX_GET, true)
  for _, r in ipairs(REGIONS) do
    setBit(S.SaveBlock1.dexSeen, r.national); setBit(S.SaveBlock1.dexCaught, r.national)
  end
  enableNationalDex()
  for _, r in ipairs(REGIONS) do region(r) end
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)

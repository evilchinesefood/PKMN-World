-- Names and numbers in the battle HUD, played on the real ROM (stress pass 21, lane battlehud).
--
-- Two parts, run in order in one case (about ten seconds in all):
--   1. Pop-up        The ability pop-up's possessive against the battle text around it. A Weezing
--                    lead with Neutralizing Gas, then a Gyarados lead with Intimidate, each sent out
--                    against a wild Gyarados (Intimidate). Every pop-up must read "<name>'s", the
--                    same possessive the battle text uses for the same name ("The wild Gyarados's
--                    Attack fell!"), and the same as the source game's ability lines, which write
--                    "<name>'s <ability>" for every name.
--   2. Levels        The post-battle "Your team grew stronger!" box with one start level of one
--                    digit and one of two. A level 30 Gyarados knocks out a wild Snorlax with Quick
--                    Attack while a level 5 Magikarp gets shared Exp. The arrows between the start
--                    level and the new level must stand in one column, as the new levels do.
--
-- Setup writes the party, the badges, the shared Exp toggle and starts the wild battle by script;
-- The levels part also sets the wild Snorlax's HP to 1 before the first command, so the knock-out
-- and the Exp come from one real Quick Attack. Everything after that is real input: A through the
-- intro, FIGHT and the move by A, RUN by Down, Right and A, B through the battle text.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "BattleHudStress")
local BP = S.BattlePokemon

local SPECIES = { WEEZING = 110, GYARADOS = 130, MAGIKARP = 129, SNORLAX = 143 }
-- Splash, Growl, Tail Whip, Leer: nothing that ends a battle.
local HARMLESS = { 150, 45, 39, 43 }
-- Quick Attack first, so the level 30 Gyarados always moves before the level 60 Snorlax.
local GYARADOS_MOVES = { 98, 45, 39, 43 }
-- Magikarp learns only Tackle and Flail by level; knowing both means no move prompt on the way up.
local MAGIKARP_MOVES = { 150, 33, 175, 340 }
local FLAG_QOL_SHARED_EXP = 0x21
local B_WIN_LEVEL_UP_SUMMARY = 26
-- src/battle_main.c: rows 13 pixels apart, start level and arrow at x 72, new level at x 96.
local SUMMARY_ROW_HEIGHT, SUMMARY_LEVELS_X = 13, 72
local ST_WAIT_PRESS = 3 -- sLevelUpSummaryState enum in src/battle_main.c
local TEXT_FG = 2 -- TEXT_COLOR_DARK_GRAY, the summary's glyph colour

local function decode(addr, max)
  local t = {}
  for i = 0, (max or 300) - 1 do
    local b = F.r8(addr + i)
    if b == 0xFF then break end
    if b >= 0xA1 and b <= 0xAA then t[#t + 1] = string.char(48 + b - 0xA1)
    elseif b >= 0xBB and b <= 0xD4 then t[#t + 1] = string.char(65 + b - 0xBB)
    elseif b >= 0xD5 and b <= 0xEE then t[#t + 1] = string.char(97 + b - 0xD5)
    elseif b == 0xAB then t[#t + 1] = "!" elseif b == 0xAC then t[#t + 1] = "?"
    elseif b == 0xAD then t[#t + 1] = "." elseif b == 0xB4 then t[#t + 1] = "'"
    elseif b == 0x00 or b == 0xFE or b == 0xFA or b == 0xFB then t[#t + 1] = " "
    else t[#t + 1] = "~" end
  end
  return table.concat(t)
end
local function battleText() return decode(S.gDisplayedStringBattle, 400) end
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function fading() return (F.r32(S.gPaletteFade + S.PaletteFade.activeWord) & 0x80000000) ~= 0 end
local function controller(b) return F.r32(S.gBattlerControllerFuncs + 4 * b) & ~1 end
local function actionReady()
  for b = 0, 3 do
    for _, p in ipairs(S.ActionInputFunctions) do if controller(b) == p then return b end end
  end
  return nil
end

local function runFieldScript(bytes)
  local addr = S.gStringVar4 + 960
  for i, b in ipairs(bytes) do F.w8(addr + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, addr)
  F.w8(S.sGlobalScriptContextStatus, 0)
end
local function le16(v) return v & 255, (v >> 8) & 255 end

-- createmon through ScrCmd_createmon: side 0, slot 6 (next free), level, abilityNum, four moves.
local function createMon(species, level, abilityNum, moves)
  local fn = S.ScrCmd_createmon | 1
  local b = { 0x23, fn & 255, (fn >> 8) & 255, (fn >> 16) & 255, fn >> 24, 0, 6 }
  local s1, s2 = le16(species); b[#b + 1] = s1; b[#b + 1] = s2
  b[#b + 1] = level; b[#b + 1] = 0
  local flags = 0x001E0000 | 8 -- four moves and the ability slot
  for i = 0, 3 do b[#b + 1] = (flags >> (8 * i)) & 255 end
  b[#b + 1] = abilityNum; b[#b + 1] = 0
  for i = 1, 4 do local m1, m2 = le16(moves[i]); b[#b + 1] = m1; b[#b + 1] = m2 end
  b[#b + 1] = 0x02
  runFieldScript(b); F.idle(45)
end
local function startWild(species, level)
  local s1, s2 = le16(species)
  runFieldScript({ 0xB6, s1, s2, level, 0, 0, 0, 0, 0, 0, 0, 0xB7, 0x02 })
end
local function clearParty()
  for off = 0, 6 * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
end
local function flag(n)
  local a = F.sb1() + S.SaveBlock1.flags + n // 8
  F.w8(a, F.r8(a) | (1 << (n % 8)))
end
local function setInstantText()
  local o = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(o, (F.r16(o) & ~0x207) | (1 << 9) | 3)
end
local function joinList(t) return #t == 0 and "(none)" or table.concat(t, " | ") end

-- One wild battle against a Gyarados: advance the intro with A, watch the send-out, then RUN.
-- Returns every distinct value the pop-up's name buffer held and every battle message.
local function popupBattle(tag, nameStem)
  startWild(SPECIES.GYARADOS, 40)
  local names, order, texts, shotUntil, fellAt = {}, {}, {}, nil, nil
  local lastText, started, ranAt = "", false, nil
  for i = 1, 4000 do
    if F.reportCrash(tag) then break end
    if inBattle() then started = true end
    if started and F.ow() and not inBattle() then break end
    local t = battleText()
    if t ~= lastText then
      lastText = t; texts[#texts + 1] = t
      if t:find("Attack fell") and not fellAt then fellAt = i; shotUntil = i + 150 end
    end
    -- The pop-up prints gStringVar1 ("<nickname>'" plus "s") onto its sprite while it slides in.
    local v = decode(S.gStringVar1, 20)
    if inBattle() and v:sub(1, #nameStem + 1) == nameStem .. "'" and not names[v] then
      names[v] = true; order[#order + 1] = v; shotUntil = math.max(shotUntil or 0, i + 60)
    end
    if shotUntil and i <= shotUntil and i % 6 == 0 then F.shot(tag .. "_popup") end
    if inBattle() and t:find("encountered") then
      if i % 30 == 0 then F.press("A", 2) else F.idle(1) end
    elseif inBattle() and actionReady() and not fading() then
      if not ranAt then F.shot(tag .. "_command_menu"); ranAt = i end
      F.press("Down", 2); F.idle(8); F.press("Right", 2); F.idle(8); F.press("A", 2); F.idle(30)
    elseif inBattle() and ranAt and i % 30 == 0 then
      F.press("B", 2)
    else
      F.idle(1)
    end
  end
  for _ = 1, 600 do if F.ow() and not fading() and not inBattle() then break end F.idle(1) end
  F.idle(60)
  return order, texts
end

local function partPopup()
  createMon(SPECIES.WEEZING, 100, 1, HARMLESS) -- Neutralizing Gas
  createMon(SPECIES.GYARADOS, 100, 0, HARMLESS) -- Intimidate
  F.check("pop-up party built", F.r8(S.gPartiesCount) == 2, "count=" .. F.r8(S.gPartiesCount))

  -- 1. Weezing (a name without a final s) against a wild Gyarados: Neutralizing Gas pops up.
  local weezing = popupBattle("weezing_lead", "Weezing")
  F.L("  pop-up names: " .. joinList(weezing))
  F.check("Weezing's pop-up reads Weezing's", #weezing == 1 and weezing[1] == "Weezing's", joinList(weezing))

  -- 2. Gyarados lead against a wild Gyarados: both Intimidates pop up, and both names end in s.
  local a, b = S.gParties, S.gParties + S.Pokemon.size
  for o = 0, S.Pokemon.size - 1, 4 do
    local t = F.r32(a + o); F.w32(a + o, F.r32(b + o)); F.w32(b + o, t)
  end
  local gyarados, texts = popupBattle("gyarados_lead", "Gyarados")
  F.L("  pop-up names: " .. joinList(gyarados))
  local fell = {}
  for _, t in ipairs(texts) do if t:find("Attack fell") then fell[#fell + 1] = t end end
  F.L("  stat texts: " .. joinList(fell))
  local wild = false
  for _, t in ipairs(fell) do if t:find("The wild Gyarados's Attack fell", 1, true) then wild = true end end
  F.check("the battle text writes Gyarados's", wild, joinList(fell))
  F.check("Gyarados's pop-ups read Gyarados's, as the battle text does",
    #gyarados == 1 and gyarados[1] == "Gyarados's", joinList(gyarados))
end

-- The right edge of the start level and its arrow in summary row `row`: the last column left of
-- the new level (x 96) that holds a glyph pixel. nil when the row has none.
local function arrowRightEdge(row)
  local window = S.gWindows + B_WIN_LEVEL_UP_SUMMARY * S.Window.stride
  local tiles = F.r32(window + S.Window.tileData)
  local width = F.r8(window + S.Window.width)
  for x = SUMMARY_LEVELS_X + 23, SUMMARY_LEVELS_X, -1 do
    for y = SUMMARY_ROW_HEIGHT * row, SUMMARY_ROW_HEIGHT * row + SUMMARY_ROW_HEIGHT - 1 do
      local word = F.r32(tiles + ((y // 8) * width + x // 8) * 32 + (y % 8) * 4)
      if (word >> (4 * (x % 8))) & 0xF == TEXT_FG then return x end
    end
  end
  return nil
end

local function partLevels()
  flag(FLAG_QOL_SHARED_EXP)
  createMon(SPECIES.GYARADOS, 30, 0, GYARADOS_MOVES)
  createMon(SPECIES.MAGIKARP, 5, 0, MAGIKARP_MOVES)
  F.check("levels party built", F.r8(S.gPartiesCount) == 2, "count=" .. F.r8(S.gPartiesCount))

  local tag = "levels"
  startWild(SPECIES.SNORLAX, 60)
  local started, weakened, edges, starts = false, false, nil, nil
  local lastText, changedAt = "", 0
  for i = 1, 6000 do
    if F.reportCrash(tag) then break end
    if inBattle() then started = true end
    if started and F.ow() and not inBattle() then break end
    local t = battleText()
    if t ~= lastText then lastText = t; changedAt = i end
    if not edges and F.r8(S.sLevelUpSummaryState) == ST_WAIT_PRESS then
      F.idle(10)
      starts = { F.r8(S.gLevelUpStartLevels), F.r8(S.gLevelUpStartLevels + 1) }
      edges = { arrowRightEdge(0), arrowRightEdge(1) }
      F.shot(tag .. "_summary")
      F.press("A", 2); F.idle(20)
    elseif inBattle() and t:find("encountered") then
      if i % 30 == 0 then F.press("A", 2) else F.idle(1) end
    elseif inBattle() and actionReady() and not fading() then
      local b = actionReady()
      if not weakened then F.w16(S.gBattleMons + BP.size + BP.hp, 1); weakened = true end
      F.press("A", 2) -- FIGHT
      for _ = 1, 200 do if controller(b) == (S.HandleInputChooseMove & ~1) then break end F.idle(1) end
      F.idle(20); F.shot(tag .. "_move_menu")
      F.press("A", 2); F.idle(30) -- Quick Attack, slot 1
    elseif inBattle() and i - changedAt > 90 and i % 30 == 0 then
      F.press("B", 2)
    else
      F.idle(1)
    end
  end
  for _ = 1, 600 do if F.ow() and not fading() and not inBattle() then break end F.idle(1) end

  F.check("the summary box opened", edges ~= nil)
  starts = starts or {}
  edges = edges or {}
  F.L(string.format("  start levels %s and %s; arrow right edges x=%s and x=%s", tostring(starts[1]),
    tostring(starts[2]), tostring(edges[1]), tostring(edges[2])))
  F.check("one start level of two digits and one of one", starts[1] == 30 and starts[2] == 5,
    tostring(starts[1]) .. ", " .. tostring(starts[2]))
  F.check("both rows print a start level and arrow", edges[1] ~= nil and edges[2] ~= nil)
  F.check("the arrows stand in one column", edges[1] ~= nil and edges[1] == edges[2],
    string.format("Gyarados row ends at x=%s, Magikarp row at x=%s", tostring(edges[1]), tostring(edges[2])))
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  setInstantText()
  -- Every region's badges, so a level 30 or 100 Pokemon obeys wherever the save says it is.
  for id = 0x94F, 0x956 do flag(id) end
  for id = 0xA4B, 0xA52 do flag(id) end
  F.w8(S.gSaveblock3 + S.SaveBlock3.johtoFlags + 127, 0xFF)
  clearParty()
  partPopup()
  clearParty()
  partLevels()
  F.finish()
end)

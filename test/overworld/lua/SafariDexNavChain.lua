-- The DexNav chain inside a Safari Zone, now that a DexNav battle there is a Safari battle (#1165).
--
-- FreeResetData_ReturnToOvOrDoEvolutions (src/battle_main.c) adds one to the chain when a DexNav
-- battle is won or its Pokemon caught and sets it to 0 otherwise; a Safari battle cannot be won, so
-- in a Safari Zone only a catch keeps the chain. Each zone is entered through its real counter and
-- played by real input: R searches for the bound species, the player walks onto the shaking grass,
-- and every Safari Ball is thrown from the action menu. In each zone, battle after battle:
--   - the chain is 0 on arrival;
--   - a catch adds one to the chain, a Pokemon that flees and a RUN set it to 0;
--   - R responds right after the battle without taking a step, even when a scan finds no target;
--   - the search window shows the chain, its caught mark follows the catch, and the search level
--     stays 0 (USE_DEXNAV_SEARCH_LEVELS is FALSE, include/config/dexnav.h);
--   - after two catches in a row (the chain at 2) a RUN ends the chain, and the game goes on with
--     the balls left.
-- The DexNav screen itself is not in the Safari start menu (sUsmContextItems, as the vanilla
-- BuildSafariZoneStartMenu), so the search window is where the chain shows.
--
-- Setup only builds the party, binds the DexNav species (what the DexNav menu's register does),
-- sets badges, money and the region, warps to entrances and to a grass cell, holds a Repel against
-- random grass battles, and tops the Safari Balls up to 30 in RAM before each DexNav battle (Oddish
-- and Rhyhorn flee often). R, the walk, the battle, the throws and every prompt are real input.
--
-- PW_SDC_ONLY=<zone> runs one zone (for example "hoenn").
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/SafariDexNavChain.lua <rom.gba>
-- PW_SDN_ONLY=<text> runs matching zone_scenario names (for example "kanto_catch").
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/SafariDexNavBattle.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "SafariDexNavChain"
local F = require("lib").new(S, CASE)
local ONLY = os.getenv("PW_SDC_ONLY")

local REGION_KANTO, REGION_JOHTO, REGION_HOENN = 1, 2, 3
local SYS = 0x948
local FLAG_SYS_POKEMON_GET, FLAG_SYS_POKEDEX_GET = SYS, SYS + 1
local FLAG_SYS_DEXNAV_SEARCHING, FLAG_SYS_DEXNAV_GET = SYS + 0xBD, SYS + 0xBE
local FLAG_SYS_SAFARI_MODE = 0x974
local VAR_REPEL_STEP_COUNT = 0x4021
local VAR_DEXNAV_SPECIES = 0x40FE
local ITEM_POKE_BALL, ITEM_POKEBLOCK_CASE = 1, 722
local POCKET_POKE_BALLS = 1
local SPECIES_MEW, SPECIES_RATTATA = 151, 19
local SPECIES_ODDISH, SPECIES_RHYHORN, SPECIES_GEODUDE = 43, 111, 74
local MOVE_SURF, MOVE_SPLASH = 57, 150
local BATTLE_TYPE_SAFARI = 1 << 7
local B_OUTCOME_RAN, B_OUTCOME_MON_FLED, B_OUTCOME_CAUGHT, B_OUTCOME_NO_SAFARI_BALLS = 4, 6, 7, 8
local ACT_BALL, ACT_NEAR, ACT_RUN = 0, 2, 3
local CONTEXT_RUNNING = 0
local PARTY_SIZE, BOXES, PER_BOX, BOX_MON = 6, 14, 30, S.BoxPokemon.size
local MON_SIZE = S.Pokemon.size
local BADGES = { 0x94F, 0x950, 0x951, 0x952, 0x953, 0x954, 0x955, 0x956,
  0xA4B, 0xA4C, 0xA4D, 0xA4E, 0xA4F, 0xA50, 0xA51, 0xA52,
  0x63F8, 0x63F9, 0x63FA, 0x63FB, 0x63FC, 0x63FD, 0x63FE, 0x63FF }

local ZONES = {
  { name = "kanto", region = REGION_KANTO, steps = 600, entG = 45, entM = 0, zoneG = 35, zoneM = 63,
    warp = { 0, 4, 5, 0, 0, 0, 0, 0, 2 }, approach = { { 4, 4 } }, trigger = "Up",
    grass = { 35, 63, 17, 9 }, species = SPECIES_RHYHORN },
  { name = "johto", region = REGION_JOHTO, steps = 500, entG = 96, entM = 2, zoneG = 96, zoneM = 4,
    warp = { 0, 9, 6, 0, 0, 2, 0, 0, 1 }, approach = { { 9, 3 } }, trigger = "Up",
    grass = { 96, 6, 12, 24 }, species = SPECIES_GEODUDE },
  { name = "hoenn", region = REGION_HOENN, steps = 500, entG = 23, entM = 0, zoneG = 26, zoneM = 3,
    warp = { 0, 2, 3, 0, 0, 0, 0, 0, 2 }, approach = { { 14, 4 }, { 9, 4 } }, trigger = "Left",
    grass = { 26, 3, 33, 10 }, species = SPECIES_ODDISH },
}

-- ---- memory -----------------------------------------------------------------------------------

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function on(g, m) return F.grp() == g and F.mapn() == m end
local function key32() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) end
local function money() return F.r32(F.sb1() + S.SaveBlock1.money) ~ key32() end
local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ key32()) end
local function balls() return F.r8(S.gNumSafariBalls) end
local function steps() return F.r16(S.gSafariZoneStepCounter) end
local function flagAddr(n)
  if n >= 0x6000 then return F.sb3() + S.SaveBlock3.johtoFlags + (n - 0x6000) // 8 end
  return F.sb1() + S.SaveBlock1.flags + n // 8
end
local function flag(n) return (F.r8(flagAddr(n)) & (1 << (n % 8))) ~= 0 end
local function setFlagRaw(n) F.w8(flagAddr(n), F.r8(flagAddr(n)) | (1 << (n % 8))) end
local function safari() return flag(FLAG_SYS_SAFARI_MODE) end
local function setVar(id, v) F.w16(F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2, v) end
local function setRegion(r)
  F.w32(S.gCurrentRegion, r)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, r)
end
local function partyCount() return F.r8(S.gPartiesCount) end
local function inBattle() return (F.cb2() & ~1) == (S.BattleMainCB2 & ~1) end
local function dnPtr()
  local p = F.r32(S.sDexNavSearchDataPtr)
  if p >= 0x02000000 and p < 0x02040000 then return p end
end
local function searching() return flag(FLAG_SYS_DEXNAV_SEARCHING) or dnPtr() ~= nil end

local function pokeBalls()
  local k = F.r16(F.sb2() + S.SaveBlock2.encryptionKey)
  local base = F.r32(S.gBagPockets + POCKET_POKE_BALLS * S.BagPocket.stride)
  for i = 0, F.pocketCap(POCKET_POKE_BALLS) - 1 do
    if F.r16(base + i * 4) == ITEM_POKE_BALL then return F.r16(base + i * 4 + 2) ~ k end
  end
  return 0
end

local function storage() return F.r32(S.gPokemonStoragePtr) end
local function boxSlot(box, slot) return storage() + 4 + (box * PER_BOX + slot) * BOX_MON end
local function occupied(a) return F.r32(a) ~= 0 or F.r32(a + 4) ~= 0 end
local function clearSlot(a) for o = 0, BOX_MON - 4, 4 do F.w32(a + o, 0) end end
local function boxCount()
  local n = 0
  for box = 0, BOXES - 1 do for slot = 0, PER_BOX - 1 do if occupied(boxSlot(box, slot)) then n = n + 1 end end end
  return n
end
-- Party members by personality, in order. (Not the checksum: walking raises friendship.)
local function partySig()
  local t = {}
  for i = 0, partyCount() - 1 do t[#t + 1] = string.format("%08X", F.r32(S.gParties + i * MON_SIZE)) end
  return table.concat(t, ",")
end

-- ---- control and text -------------------------------------------------------------------------

local function scriptLive() return F.r8(S.sGlobalScriptContextStatus) == CONTEXT_RUNNING end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and not scriptLive()
end
local function awaitControl(budget)
  local calm = 0
  for i = 1, budget or 1200 do
    calm = hasControl() and calm + 1 or 0
    if calm >= 20 then return true end
    if calm == 0 and i % 24 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return hasControl()
end
local function yesNoLive() return F.taskLive(S.Task_HandleYesNoInput) end

local function decodeStr(addr, maxLen)
  local out = {}
  for i = 0, (maxLen or 400) - 1 do
    local b = F.r8(addr + i)
    if b == 0xFF then break end
    local c
    if b == 0x00 then c = " "
    elseif b >= 0xA1 and b <= 0xAA then c = string.char(48 + b - 0xA1)
    elseif b == 0xAB then c = "!"
    elseif b == 0xAC then c = "?"
    elseif b == 0xAD then c = "."
    elseif b == 0xAE then c = "-"
    elseif b == 0xB8 then c = ","
    elseif b == 0xB4 then c = "'"
    elseif b >= 0xBB and b <= 0xD4 then c = string.char(65 + b - 0xBB)
    elseif b >= 0xD5 and b <= 0xEE then c = string.char(97 + b - 0xD5)
    elseif b == 0xFA or b == 0xFB or b == 0xFE then c = " "
    elseif b == 0xFC or b == 0xFD then c = ""
    else c = "~" end
    out[#out + 1] = c
  end
  return table.concat(out)
end
local seen = {}
local function clearText() F.w8(S.gStringVar4, 0xFF); F.w8(S.gDisplayedStringBattle, 0xFF); seen = {} end
local function sampleText()
  for _, a in ipairs({ S.gStringVar4, S.gDisplayedStringBattle }) do
    if F.r8(a) ~= 0xFF then
      local s = decodeStr(a)
      if #s > 0 and seen[#seen] ~= s then seen[#seen + 1] = s end
    end
  end
end
local function saw(p)
  for _, s in ipairs(seen) do if s:find(p, 1, true) then return s end end
  return nil
end
local function seenText() return table.concat(seen, " | ") end

-- ---- setup through injected script commands ---------------------------------------------------

local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 200 do F.idle(4); if hasControl() then break end end
  F.idle(20)
end
local function giveItem(item, qty) local b = { 0x44 }; le16(b, item); le16(b, qty); b[#b + 1] = 0x02; runScript(b) end
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function warpXY(g, m, x, y, tag)
  local b = { 0x39, g, m, 0xFF }
  le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 600 do
    F.idle(4)
    if F.reportCrash("warp_" .. tag) then return false end
    if on(g, m) and F.ow() then awaitControl(600); return true end
  end
  return false
end
local function tapDown(n) for _ = 1, n do F.press("Down", 3); F.idle(16) end end
local function debugAction(path)
  F.dbg(); F.idle(60)
  for i, row in ipairs(path) do
    tapDown(row); F.press("A", 3); F.idle(i == #path and 240 or 60)
  end
  for _ = 1, 40 do
    if F.ensureFree() then return true end
    F.press("B", 3); F.idle(20)
  end
  return F.ensureFree()
end

-- ---- real input: the counter, the search, the battle ------------------------------------------

-- Page every message and answer every Yes/No with `answer` ("A" yes, "B" no) until the field is free.
local function settle(answer, maxPresses)
  local calm = 0
  for _ = 1, maxPresses or 300 do
    if F.reportCrash("settle") then return false end
    sampleText()
    if hasControl() then
      calm = calm + 1
      if calm >= 4 then return true end
      F.idle(20)
    else
      calm = 0
      if yesNoLive() then F.press(answer, 2) else F.press("B", 2) end
      F.idle(18)
    end
  end
  return false
end

local function toEntrance(z, tag)
  if not F.warpTo(z.warp[1], z.warp[2], z.warp[3], z.warp[4], z.warp[5], z.warp[6],
      z.warp[7], z.warp[8], z.warp[9], z.entG, z.entM, z.name .. "_" .. tag .. "_entrance") then
    return F.check(z.name .. " " .. tag .. ": warp to the entrance", false, where())
  end
  setRegion(z.region)
  settle("B", 30)
  return true
end

local function enter(z, tag)
  for _, p in ipairs(z.approach) do F.leg(p[1], p[2]) end
  F.step(z.trigger)
  local paid = money()
  for _ = 1, 400 do
    F.press("A", 2); F.idle(18)
    if on(z.zoneG, z.zoneM) and F.ow() then break end
  end
  settle("B", 60)
  if not on(z.zoneG, z.zoneM) then F.shot(z.name .. "_" .. tag .. "_not_in") end
  return F.check(z.name .. " " .. tag .. ": the counter lets the player in for 500",
    on(z.zoneG, z.zoneM) and safari() and balls() == 30 and steps() == z.steps and money() == paid - 500,
    string.format("%s safari=%s balls=%d steps=%d money %d->%d", where(), tostring(safari()), balls(), steps(),
      paid, money()))
end

local function toGrass(z, tag)
  return warpXY(z.grass[1], z.grass[2], z.grass[3], z.grass[4], tag)
    or F.check(tag .. ": warp to the grass", false, where())
end

-- R searches for the bound species; walk onto the shaking grass. With `beforeLast`, call it just
-- before the step that lands on the target and report that the step was taken. Returns true once
-- a battle has started (or the last step has been taken).
local function dexNavWalk(z, tag, beforeLast, onSearch)
  setVar(VAR_DEXNAV_SPECIES, z.species)
  setVar(VAR_REPEL_STEP_COUNT, 250)
  F.w8(S.gParties + 0x54, 100) -- the Repel compares the lead's level byte
  local startSteps = steps()
  for attempt = 1, 12 do
    awaitControl(300)
    F.press("R", 2)
    local p
    for _ = 1, 120 do F.idle(1); p = dnPtr(); if p and F.r16(p + 0) == z.species then break end; p = nil end
    -- TryStartHiddenMonFieldEffect rolls for each nearby tile. A "not
    -- found nearby" reply is a completed scan, even if several miss in a row.
    if attempt == 1 then
      local miss = scriptLive() and decodeStr(S.gStringVar4):find("found nearby", 1, true) ~= nil
      F.check(tag .. ": R responded without a step", steps() == startSteps and (p ~= nil or miss),
        string.format("steps=%d->%d, target=%s", startSteps, steps(), tostring(p ~= nil)))
    end
    if p then
      local tx, ty = F.rs16(p + 18) - 7, F.rs16(p + 20) - 7
      local x, y = F.pos()
      F.L(string.format("  %s search %d: target (%d,%d) player (%d,%d)", tag, attempt, tx, ty, x, y))
      if onSearch then onSearch(p, attempt) end
      for _ = 1, 30 do
        if inBattle() then return true end
        if not dnPtr() then break end
        x, y = F.pos()
        if x == tx and y == ty then break end
        local dir
        if x < tx then dir = "Right" elseif x > tx then dir = "Left" elseif y < ty then dir = "Down" else dir = "Up" end
        if beforeLast and math.abs(tx - x) + math.abs(ty - y) == 1 then
          beforeLast()
          clearText()
          if F.step(dir) then return true end
          break
        end
        if not F.step(dir) then
          local alt = (dir == "Left" or dir == "Right") and ((y < ty) and "Down" or "Up") or ((x < tx) and "Right" or "Left")
          if not F.step(alt) then break end
        end
        for _ = 1, 30 do if inBattle() then return true end; emu.frameadvance() end
      end
      for _ = 1, 200 do if inBattle() then return true end; emu.frameadvance() end
    else
      F.L(string.format("  %s search %d: no search data at %s", tag, attempt, where()))
    end
    settle("B", 20)
    if not on(z.grass[1], z.grass[2]) or not safari() then return false end
  end
  return inBattle()
end

local function isAction()
  local cb = F.r32(S.gBattlerControllerFuncs) & ~1
  for _, fn in ipairs(S.ActionInputFunctions) do if cb == (fn & ~1) then return true end end
  return false
end
-- The action box is two by two: Up and Left reach the top-left choice, then Right and Down.
local function choose(action)
  F.press("Up", 2); F.idle(6); F.press("Left", 2); F.idle(6)
  if action == 1 or action == 3 then F.press("Right", 2); F.idle(6) end
  if action >= 2 then F.press("Down", 2); F.idle(6) end
  F.press("A", 2); F.idle(30)
end

-- Run one battle: `pick(turn)` names the action at each action prompt. B pages the battle's text
-- and declines a nickname. Returns the outcome and the Safari flag seen at the first prompt.
local function fight(tag, pick)
  local outcome, flags, turn, shot = 0, nil, 0, false
  for i = 1, 20000 do
    if F.outcome() ~= 0 then outcome = F.outcome() end
    if not inBattle() then break end
    sampleText()
    if isAction() then
      F.idle(20)
      turn = turn + 1
      if not flags then flags = F.battleFlags() end
      if not shot then F.shot(tag .. "_action"); shot = true end
      choose(pick(turn, flags))
    elseif i % 15 == 0 then
      F.press("B", 2); joypad.set({}) -- keys stay held until released
    else
      emu.frameadvance()
    end
    if i % 120 == 0 and F.reportCrash(tag .. "_battle") then break end
  end
  return outcome, flags or F.battleFlags()
end

local function isSafari(tag, flags)
  return F.check(tag .. ": the DexNav battle is a Safari battle", flags ~= nil and (flags & BATTLE_TYPE_SAFARI) ~= 0,
    string.format("flags=0x%X", flags or 0))
end

-- After a battle that leaves the game running: back on the zone's grass, the game and its balls
-- as expected, no live search, the field free.
local function stillPlaying(z, tag, wantBalls, sig)
  local ok = awaitControl(900)
  F.check(tag .. ": the game goes on with " .. wantBalls .. " balls", safari() and balls() == wantBalls
    and on(z.grass[1], z.grass[2]), string.format("%s safari=%s balls=%d", where(), tostring(safari()), balls()))
  if sig then F.check(tag .. ": the party is the same", partySig() == sig, partySig() .. " vs " .. sig) end
  F.check(tag .. ": no DexNav search is left and the field is free", ok and not searching(),
    string.format("searching=%s control=%s", tostring(searching()), tostring(ok)))
end

local function assertOut(z, tag, sig, bag)
  F.check(tag .. ": the game is over at the entrance", on(z.entG, z.entM) and not safari() and balls() == 0
    and steps() == 0, string.format("%s safari=%s balls=%d steps=%d", where(), tostring(safari()), balls(), steps()))
  F.check(tag .. ": no DexNav search is left", not searching(), "searching=" .. tostring(searching()))
  if sig then F.check(tag .. ": the party is as it was", partySig() == sig, partySig() .. " vs " .. sig) end
  F.check(tag .. ": the Bag's Poke Balls are untouched", pokeBalls() == bag, "balls=" .. pokeBalls())
  F.check(tag .. ": the field is free and walkable", awaitControl(600)
    and (F.step("Down") or F.step("Up") or F.step("Left") or F.step("Right")), where())
  F.check(tag .. ": no crash", not F.crashScreen())
end

local function retire(z)
  if not safari() then return end
  awaitControl(600)
  F.press("Start", 2); F.idle(60)
  if F.selectStartIcon(10) then F.press("A", 3); F.idle(60); settle("A", 200) end
  if safari() then F.L("  retire failed at " .. where()) end
end

-- ---- scenarios -------------------------------------------------------------------------------

-- ---- the chain ---------------------------------------------------------------------------------

local MAX_SPRITES = 64
local SRCH_LEVEL, SRCH_OWNED = 14, 32 -- struct DexNavSearch (src/dexnav.c)
-- dexNavChain is SaveBlock3's first field with this ROM's config (load_save.c pins region at 0x08).
local function chain() return F.r8(F.sb3()) end

-- What the search window shows when the search starts: the chain is the last thing it prints, into
-- gStringVar4 ("{NO} n"); the caught mark is a sprite; the level is the search's own.
local function windowNow(p)
  F.idle(2)
  local s = decodeStr(S.gStringVar4, 40)
  return { shown = tonumber(s:match("(%d+)%s*$") or "-1"), owned = F.r8(p + SRCH_OWNED) ~= MAX_SPRITES,
    level = F.r8(p + SRCH_LEVEL), text = s }
end

local function scChain(z, bag)
  local tag = z.name .. " chain"
  local c0 = chain()
  F.check(tag .. ": the chain is 0 on arrival", c0 == 0, "chain=" .. c0)
  local want, caught, fled, battles, bad = 0, 0, 0, 0, {}
  local okWindow, okMark, okLevel = true, true, true
  local log = {}
  while battles < 16 and want < 2 do
    battles = battles + 1
    F.w8(S.gNumSafariBalls, 30) -- setup: a flight-heavy run must not end the game on balls
    local win, presses
    local started = dexNavWalk(z, tag .. battles, nil, function(p, attempt)
      win = windowNow(p); presses = attempt
    end)
    if not F.check(tag .. ": DexNav battle " .. battles .. " starts", started and win ~= nil, where()) then return end
    if win.shown ~= want then okWindow = false end
    if win.owned ~= (caught > 0) then okMark = false end
    if win.level ~= 0 then okLevel = false end
    local before = balls()
    local outcome, flags = fight(tag .. battles, function(_, fl)
      if (fl & BATTLE_TYPE_SAFARI) == 0 then return ACT_RUN end
      return ACT_BALL
    end)
    if not isSafari(tag .. " " .. battles, flags) then return end
    settle("B", 200)
    awaitControl(600)
    if outcome == B_OUTCOME_CAUGHT then caught = caught + 1; want = want + 1
    else fled = fled + 1; want = 0 end
    log[#log + 1] = string.format("%d:o%d R%d win[%d %s L%d] chain=%d balls %d->%d", battles, outcome, presses,
      win.shown, win.owned and "owned" or "-", win.level, chain(), before, balls())
    if chain() ~= want then bad[#bad + 1] = string.format("battle %d outcome %d chain %d want %d", battles, outcome, chain(), want) end
    if not safari() or not on(z.grass[1], z.grass[2]) then break end
  end
  F.L("  " .. tag .. ": " .. table.concat(log, " | "))
  F.check(tag .. ": two catches in a row came within sixteen DexNav battles", want >= 2, table.concat(log, " | "))
  F.check(tag .. ": a catch adds one to the chain and a flight sets it to 0", #bad == 0, table.concat(bad, "; "))
  F.check(tag .. ": the search window shows the chain", okWindow, table.concat(log, " | "))
  F.check(tag .. ": the search window's caught mark follows the catch", okMark, table.concat(log, " | "))
  F.check(tag .. ": the search level stays 0", okLevel, table.concat(log, " | "))
  if want < 2 then return end
  -- A RUN ends the chain; the game goes on with the balls left.
  local win
  local left = balls()
  if not F.check(tag .. ": the search after the catches starts", dexNavWalk(z, tag .. " run", nil,
      function(p) win = windowNow(p) end) and win ~= nil, where()) then return end
  F.check(tag .. ": the window shows the chain of " .. want, win.shown == want and win.owned,
    string.format("shown=%d owned=%s text=%s", win.shown, tostring(win.owned), win.text))
  local outcome, flags = fight(tag .. " run", function() return ACT_RUN end)
  isSafari(tag .. " run", flags)
  F.check(tag .. ": RUN got away and set the chain to 0", outcome == B_OUTCOME_RAN and chain() == 0,
    string.format("outcome=%d chain=%d", outcome, chain()))
  stillPlaying(z, tag .. " run", left)
end

-- ---- run -------------------------------------------------------------------------------------

local function want(z) return not ONLY or z.name:find(ONLY, 1, true) end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  awaitControl(600)
  setFlagRaw(FLAG_SYS_POKEMON_GET); setFlagRaw(FLAG_SYS_POKEDEX_GET); setFlagRaw(FLAG_SYS_DEXNAV_GET)
  createMon(SPECIES_MEW, 60, { MOVE_SURF, MOVE_SPLASH })
  createMon(SPECIES_RATTATA, 5, { MOVE_SPLASH })
  giveItem(ITEM_POKEBLOCK_CASE, 1)
  giveItem(ITEM_POKE_BALL, 10)
  for _, b in ipairs(BADGES) do setFlagRaw(b) end
  F.check("setup: a Mew leads a party of two, ten Poke Balls in the Bag", partyCount() == 2 and pokeBalls() == 10,
    string.format("party=%d balls=%d", partyCount(), pokeBalls()))
  for _, z in ipairs(ZONES) do
    if want(z) then
      F.L("== " .. z.name)
      for slot = 0, PER_BOX - 1 do clearSlot(boxSlot(0, slot)) end
      setMoney(50000)
      if toEntrance(z, "a") and enter(z, "a") and toGrass(z, z.name .. " a") then scChain(z, pokeBalls()) end
      retire(z)
    end
  end
  F.L("frames used: " .. tostring(emu.framecount()))
  F.check("no crash", not F.crashScreen())
  F.finish()
end)

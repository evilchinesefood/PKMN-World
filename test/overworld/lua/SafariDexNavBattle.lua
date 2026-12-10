-- A DexNav battle inside a Safari Zone must be a Safari battle.
--
-- DexNav's battle starts from a script (`dowildbattle`), which ran an ordinary wild battle inside
-- all three Safari Zones: the party fought, the Bag's own balls could be thrown and no Safari Ball
-- was spent. Each zone is entered through its real counter and played by real input:
--   run       the battle is a Safari battle; RUN keeps the 30 balls and the game going.
--   catch     Safari Balls catch the Pokemon: the balls go down, the catch joins the party or the
--             PC, the party keeps its members and the Bag's Poke Balls are not used.
--   flee      the Pokemon runs from GO NEAR or ROCK; the game goes on with every ball.
--   laststep  the step onto the shaking grass is the clock's last: "Time's up!" comes instead of
--             the battle, the search ends, and NO walks the player out through the gate.
--   lastball  one ball left, thrown in the DexNav battle: the out-of-balls prompt follows, and NO
--             walks the player out through the gate.
--   full      a full party and one free box slot: the catch fills the slot, and in the next DexNav
--             battle the ball is refused because the boxes are full. RETIRE ends the game.
-- After each exit: the entrance, no Safari game, no live DexNav search, the party and the Bag
-- intact, and a walkable field.
--
-- Setup only builds the party, binds the DexNav species (what the DexNav menu's register does),
-- fills and frees PC slots, sets badges, money and the region, warps to entrances and to a grass
-- cell, holds a Repel against random grass battles, and lowers the Safari clock or ball count in
-- RAM to one left. R, the walk, the battle, the throws and every prompt are real input.
--
-- PW_SDN_ONLY=<text> runs matching zone_scenario names (for example "kanto_catch").
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/SafariDexNavBattle.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "SafariDexNavBattle"
local F = require("lib").new(S, CASE)
local ONLY = os.getenv("PW_SDN_ONLY")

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
local function dexNavWalk(z, tag, beforeLast)
  setVar(VAR_DEXNAV_SPECIES, z.species)
  setVar(VAR_REPEL_STEP_COUNT, 250)
  F.w8(S.gParties + 0x54, 100) -- the Repel compares the lead's level byte
  for attempt = 1, 12 do
    awaitControl(300)
    F.press("R", 2)
    local p
    for _ = 1, 120 do F.idle(1); p = dnPtr(); if p and F.r16(p + 0) == z.species then break end; p = nil end
    if p then
      local tx, ty = F.rs16(p + 18) - 7, F.rs16(p + 20) - 7
      local x, y = F.pos()
      F.L(string.format("  %s search %d: target (%d,%d) player (%d,%d)", tag, attempt, tx, ty, x, y))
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

local function scRun(z, bag)
  local tag = z.name .. " run"
  local sig = partySig()
  if not F.check(tag .. ": a DexNav battle starts", dexNavWalk(z, tag), where()) then return false end
  local outcome, flags = fight(tag, function() return ACT_RUN end)
  F.L(string.format("  %s: outcome=%d flags=0x%X balls=%d", tag, outcome, flags, balls()))
  isSafari(tag, flags)
  F.check(tag .. ": RUN got away", outcome == B_OUTCOME_RAN, "outcome=" .. outcome)
  stillPlaying(z, tag, 30, sig)
  F.shot(tag .. "_after")
  return true
end

local function scCatch(z, bag)
  local tag = z.name .. " catch"
  local sig, party, boxed = partySig(), partyCount(), boxCount()
  for attempt = 1, 4 do
    local before = balls()
    if not F.check(tag .. ": a DexNav battle starts", dexNavWalk(z, tag), where()) then return end
    local outcome, flags = fight(tag, function(_, fl)
      if (fl & BATTLE_TYPE_SAFARI) == 0 then return ACT_RUN end
      return ACT_BALL
    end)
    F.L(string.format("  %s try %d: outcome=%d flags=0x%X balls %d->%d party=%d boxed=%d", tag, attempt, outcome,
      flags, before, balls(), partyCount(), boxCount()))
    if not isSafari(tag, flags) then return end
    settle("B", 200)
    if outcome == B_OUTCOME_CAUGHT then
      F.check(tag .. ": the catch joined the party or the PC, and nothing else moved",
        partySig():sub(1, #sig) == sig and partyCount() + boxCount() == party + boxed + 1,
        string.format("party=%d boxed=%d (was %d, %d)", partyCount(), boxCount(), party, boxed))
      F.check(tag .. ": Safari Balls were spent, not the Bag's", balls() < before and pokeBalls() == bag,
        string.format("safari %d->%d bag=%d", before, balls(), pokeBalls()))
      stillPlaying(z, tag, balls())
      return
    end
    stillPlaying(z, tag, balls())
  end
  F.check(tag .. ": a Safari Ball caught it within four battles", false, "balls=" .. balls())
end

local function scFlee(z, bag)
  local tag = z.name .. " flee"
  local sig = partySig()
  for attempt = 1, 4 do
    local before = balls()
    if not F.check(tag .. ": a DexNav battle starts", dexNavWalk(z, tag), where()) then return end
    local outcome, flags = fight(tag, function(turn, fl)
      if (fl & BATTLE_TYPE_SAFARI) == 0 or turn > 40 then return ACT_RUN end
      return ACT_NEAR
    end)
    F.L(string.format("  %s try %d: outcome=%d flags=0x%X", tag, attempt, outcome, flags))
    if not isSafari(tag, flags) then return end
    if outcome == B_OUTCOME_MON_FLED then
      F.check(tag .. ": no ball was spent", balls() == before, "balls=" .. balls())
      stillPlaying(z, tag, before, sig)
      return
    end
    settle("B", 100)
  end
  F.check(tag .. ": the Pokemon fled within four battles", false, where())
end

local function scLastStep(z, bag)
  local tag = z.name .. " laststep"
  local sig = partySig()
  local took = dexNavWalk(z, tag, function() F.w16(S.gSafariZoneStepCounter, 1) end)
  if not F.check(tag .. ": the step onto the shaking grass is taken", took and not inBattle(), where()) then return end
  local battled = false
  for _ = 1, 240 do
    sampleText()
    if inBattle() then battled = true; break end
    F.idle(1)
  end
  F.shot(tag .. "_timesup")
  F.check(tag .. ": the clock runs out instead of the battle", not battled and steps() == 0 and scriptLive(),
    string.format("battle=%s steps=%d script=%s", tostring(battled), steps(), tostring(scriptLive())))
  F.check(tag .. ": the search is over", not searching(), "searching=" .. tostring(searching()))
  settle("B", 300)
  F.L("  " .. tag .. " said: " .. seenText())
  F.check(tag .. ": the clock's message", saw("Time's up") ~= nil, seenText())
  F.shot(tag .. "_out")
  assertOut(z, tag, sig, bag)
end

local function scLastBall(z, bag)
  local tag = z.name .. " lastball"
  for attempt = 1, 4 do
    F.w8(S.gNumSafariBalls, 1)
    if not F.check(tag .. ": a DexNav battle starts", dexNavWalk(z, tag), where()) then return retire(z) end
    clearText()
    local outcome, flags = fight(tag, function(_, fl)
      if (fl & BATTLE_TYPE_SAFARI) == 0 then return ACT_RUN end
      return ACT_BALL
    end)
    F.L(string.format("  %s try %d: outcome=%d flags=0x%X balls=%d", tag, attempt, outcome, flags, balls()))
    if not isSafari(tag, flags) then return retire(z) end
    if outcome == B_OUTCOME_CAUGHT or outcome == B_OUTCOME_NO_SAFARI_BALLS then
      local sig = partySig()
      settle("B", 300)
      F.L("  " .. tag .. " said: " .. seenText())
      F.shot(tag .. "_out")
      F.check(tag .. ": the out-of-balls prompt follows the battle", saw("run out of SAFARI BALLS") ~= nil
        and saw("continue your") ~= nil, seenText())
      F.check(tag .. ": NO ends the game", saw("Game is over") ~= nil, seenText())
      assertOut(z, tag, sig, bag)
      return
    end
    -- It fled before the throw: the ball is still there; try again.
    settle("B", 100)
    if not safari() then return F.check(tag .. ": a flight leaves the game running", false, where()) end
  end
  F.check(tag .. ": the last ball was thrown within four battles", false, where())
  retire(z)
end

local function scFull(z, bag)
  local tag = z.name .. " full"
  local sig = partySig()
  F.check(tag .. ": setup: a full party and one free box slot", partyCount() == PARTY_SIZE
    and boxCount() == BOXES * PER_BOX - 1, string.format("party=%d boxed=%d", partyCount(), boxCount()))
  local caught = false
  for attempt = 1, 4 do
    if not F.check(tag .. ": a DexNav battle starts", dexNavWalk(z, tag), where()) then return retire(z) end
    local outcome, flags = fight(tag, function(_, fl)
      if (fl & BATTLE_TYPE_SAFARI) == 0 then return ACT_RUN end
      return ACT_BALL
    end)
    F.L(string.format("  %s try %d: outcome=%d flags=0x%X balls=%d boxed=%d", tag, attempt, outcome, flags, balls(), boxCount()))
    if not isSafari(tag, flags) then return retire(z) end
    settle("B", 200)
    if outcome == B_OUTCOME_CAUGHT then caught = true; break end
  end
  if not F.check(tag .. ": the catch filled the last box slot", caught and boxCount() == BOXES * PER_BOX
      and partySig() == sig, string.format("boxed=%d party=%s", boxCount(), partySig())) then return retire(z) end
  -- Storage is full now: the next DexNav battle's ball is refused and the Pokemon stays.
  if not F.check(tag .. ": a second DexNav battle starts", dexNavWalk(z, tag .. "2"), where()) then return retire(z) end
  clearText()
  local before = balls()
  local outcome = fight(tag .. "2", function(turn) return turn == 1 and ACT_BALL or ACT_RUN end)
  F.L(string.format("  %s second: outcome=%d balls %d->%d said: %s", tag, outcome, before, balls(), seenText()))
  -- The whole line, BOX in capitals as in the Bag's refusal and the transfer lines (#1261).
  F.check(tag .. ": with full boxes the ball is refused and none is spent", saw("The BOX is full! You can't catch any more!") ~= nil
    and balls() == before and outcome == B_OUTCOME_RAN, string.format("outcome=%d balls=%d", outcome, balls()))
  stillPlaying(z, tag .. "2", before, sig)
  retire(z)
  assertOut(z, tag, sig, bag)
end

-- ---- run -------------------------------------------------------------------------------------

local function want(z, s) return not ONLY or (z.name .. "_" .. s):find(ONLY, 1, true) end

local function zone(z, bag)
  F.L("== " .. z.name)
  -- Room for this zone's catches: box 0 empty.
  for slot = 0, PER_BOX - 1 do clearSlot(boxSlot(0, slot)) end
  setMoney(50000)
  if want(z, "run") or want(z, "catch") or want(z, "flee") or want(z, "laststep") then
    if toEntrance(z, "a") and enter(z, "a") and toGrass(z, z.name .. " a") then
      if want(z, "run") then scRun(z, bag) end
      if want(z, "catch") then scCatch(z, bag) end
      if want(z, "flee") then scFlee(z, bag) end
      if want(z, "laststep") then scLastStep(z, bag) else retire(z) end
    end
    retire(z)
  end
  if want(z, "lastball") then
    if toEntrance(z, "b") and enter(z, "b") and toGrass(z, z.name .. " b") then scLastBall(z, bag) end
    retire(z)
  end
  if want(z, "full") and toEntrance(z, "c") then
    setVar(VAR_DEXNAV_SPECIES, 0) -- the debug menu's R must not start a search
    while partyCount() < PARTY_SIZE do createMon(SPECIES_RATTATA, 5, { MOVE_SPLASH }) end
    if boxCount() < BOXES * PER_BOX then debugAction({ 1, 1, 0 }) end
    clearSlot(boxSlot(BOXES - 1, PER_BOX - 1))
    if enter(z, "c") and toGrass(z, z.name .. " c") then scFull(z, bag) end
    retire(z)
  end
end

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
  for _, z in ipairs(ZONES) do zone(z, pokeBalls()) end
  F.L("frames used: " .. tostring(emu.framecount()))
  F.check("no crash", not F.crashScreen())
  F.finish()
end)

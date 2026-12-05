-- The World Transit Harbor Master's three-rung ticket ladder, climbed a title at a time.
--
-- He holds the EON TICKET (champion of one region), the OLD SEA MAP (two) and the MYSTIC TICKET
-- (all three), one per chat, lowest rung first, and each hand-over must also set the matching
-- FLAG_ENABLE_SHIP_* or the LILYCOVE and VERMILION counters refuse a ticket the player is
-- holding. Every title here is earned in that region's own Hall of Fame, through the room's own
-- ON_FRAME ceremony, so the rungs are tested against the real champion flags rather than written
-- ones.
--
--   none      no title: he names the rule and hands over nothing
--   one       after HOENN: the EON TICKET plus FLAG_ENABLE_SHIP_SOUTHERN_ISLAND, once
--   two       after JOHTO: the OLD SEA MAP plus FLAG_ENABLE_SHIP_FARAWAY_ISLAND, once
--   fullbag   after KANTO, with the KEY ITEMS pocket full: no MYSTIC TICKET and, crucially, no
--             FLAG_ENABLE_SHIP_NAVEL_ROCK either
--   three     a slot freed: the MYSTIC TICKET and its flag, then "every special pass"
--
-- `PW_HTL_SEED=<n>` reseeds the induction mash.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/HarborTicketLadder.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "HarborTicketLadder")

local HUB = { 100, 0 }
local MASTER_X, MASTER_STAND_Y = 3, 15
local HOENN_HOF, JOHTO_HOF, KANTO_HOF = { 16, 11 }, { 99, 10 }, { 35, 80 }
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local ROW_PARTY_MENU, ROW_SET = 2, 9
local USM_ICO_SAVE = 7
local SENTINEL = 0xFFFF
local POCKET_KEY = 4
local ITEM_EON_TICKET, ITEM_MYSTIC_TICKET, ITEM_OLD_SEA_MAP = 728, 729, 731
local FLAG_ENABLE_SHIP_SOUTHERN_ISLAND = 0x99B
local FLAG_ENABLE_SHIP_FARAWAY_ISLAND = 0x9BE
local FLAG_ENABLE_SHIP_NAVEL_ROCK = 0x9C8
local FLAG_KANTO_CHAMPION, FLAG_JOHTO_CHAMPION, FLAG_HOENN_CHAMPION = 0xA48, 0xA49, 0xA4A
local VAR_LEAGUE_STATE = 0xA080 + 0x3B
local REGION_VARS_START = 0xA000
local SEED = tonumber(os.getenv("PW_HTL_SEED") or "") or 1097

local MASH = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }
local rngState = SEED
local function rnd(n)
  rngState = (rngState * 1103515245 + 12345) & 0x7FFFFFFF
  return (rngState >> 8) % n
end

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function on(m) return F.grp() == m[1] and F.mapn() == m[2] end
local function flagAddr(id)
  if id >= 0x6000 then return F.sb3() + S.SaveBlock3.johtoFlags + (id - 0x6000) // 8, (id - 0x6000) % 8 end
  return F.sb1() + S.SaveBlock1.flags + id // 8, id % 8
end
local function flag(id) local a, b = flagAddr(id); return (F.r8(a) >> b) & 1 == 1 end
local function setRegionVar(id, v) F.w16(F.sb3() + S.SaveBlock3.regionVars + (id - REGION_VARS_START) * 2, v) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function free(n)
  for _ = 1, n or 40 do
    if hasControl() then return true end
    F.press("B", 2); F.idle(20)
  end
  return hasControl()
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
local function warp(m, x, y)
  for attempt = 1, 3 do
    free(120)
    runScript({ 0x39, m[1], m[2], 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
    for _ = 1, 700 do
      F.idle(4)
      local px, py = F.pos()
      if on(m) and px == x and py == y and hasControl() then F.idle(20); return true end
    end
    F.L(string.format("  warp attempt %d ended at %s", attempt, where()))
  end
  return false
end
-- A Hall of Fame room takes the controls as it loads, so this one waits only for the map, and it
-- enters through the room's own warp 0 rather than a coordinate.
local function warpToScene(m)
  free(120)
  runScript({ 0x39, m[1], m[2], 0, 0, 0, 0, 0, 0x27, 0x02 })
  for _ = 1, 700 do
    F.idle(4)
    if on(m) then return true end
  end
  return false
end

local function tapDown(n) for _ = 1, n do F.press("Down", 3); F.idle(16) end end
local function setParty()
  F.dbg(); F.idle(60)
  tapDown(ROW_PARTY_MENU); F.press("A", 3); F.idle(60)
  tapDown(ROW_SET); F.press("A", 3); F.idle(180)
  for _ = 1, 6 do F.press("B", 3); F.idle(20) end
end
local function driveSave()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == 1 and "done" or "failed"
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout"
end

local function isHof(c)
  return c == S.CB2_DoHallOfFameScreen or c == S.CB2_DoHallOfFameScreenFrlg
    or c == S.CB2_HallOfFame or c == S.CB2_HofIdle
end
local function isFrontEnd(c)
  return c == S.MainCB2_Intro or c == S.CB2_InitCopyrightScreenAfterBootup
    or c == S.MainCB2_WorldTitleScreen or c == S.CB2_InitMainMenu or c == S.CB2_MainMenu
    or c == S.CB2_InitTitleScreen
end
local function mashToFrontEnd(tag, budget)
  local seen, f, nextCrash = { hof = false }, 0, 600
  while f < budget do
    local c = F.cb2()
    if isHof(c) then seen.hof = true end
    if isFrontEnd(c) then seen.frontEnd = c; break end
    if f >= nextCrash then
      nextCrash = nextCrash + 600
      if F.noteCrash(tag .. "_mash" .. f) then break end
    end
    local hold, btn = 2 + rnd(5), MASH[rnd(#MASH) + 1]
    for _ = 1, hold do joypad.set({ [btn] = true }); emu.frameadvance() end
    local gap = rnd(6)
    for _ = 1, gap do joypad.set({}); emu.frameadvance() end
    f = f + hold + gap
  end
  joypad.set({})
  seen.frames = f
  return seen
end
local function continueFromFrontEnd()
  for _ = 1, 3000 do
    local c = F.cb2()
    if c == S.MainCB2_WorldTitleScreen or c == S.CB2_MainMenu then break end
    if c == S.MainCB2_Intro then F.press("Start", 2) end
    F.idle(1)
  end
  if F.cb2() == S.MainCB2_WorldTitleScreen then F.idle(120); F.press("Start", 2) end
  for _ = 1, 600 do if F.cb2() == S.CB2_MainMenu then break end F.idle(1) end
  F.idle(90)
  if F.cb2() ~= S.CB2_MainMenu then return false end
  F.press("A", 2)
  for _ = 1, 3000 do if F.ow() then break end F.idle(1) end
  return F.ow()
end

-- Earn one region's title in its own Hall of Fame, then come back to the hub desk.
local function induct(tag, room, before)
  if before then before() end
  if not F.check(tag .. ": warped into the Hall of Fame", warpToScene(room), where()) then return false end
  local seen = mashToFrontEnd(tag, 60000)
  F.L(string.format("  %s: hof=%s frontEnd=%08X after %d frames", tag, tostring(seen.hof), seen.frontEnd or 0, seen.frames))
  F.check(tag .. ": the Hall of Fame screen ran", seen.hof)
  if F.reportCrash(tag .. "_after_mash") then F.check(tag .. ": no crash screen", false); return false end
  if not F.check(tag .. ": Continue reaches the field", continueFromFrontEnd(), string.format("cb2=%08X", F.cb2())) then
    return false
  end
  F.idle(60); free(300)
  return F.check(tag .. ": back at the harbor desk", warp(HUB, MASTER_X, MASTER_STAND_Y), where())
end

local function playOut(tag)
  local started = false
  for i = 1, 20000 do
    if i % 30 == 0 and F.reportCrash(tag) then return false, started end
    local running = F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_SHUTDOWN
    if running then started = true end
    if (started or i > 600) and hasControl() then break end
    joypad.set({ A = true }); emu.frameadvance()
    joypad.set({}); emu.frameadvance()
  end
  joypad.set({})
  local back = free(60)
  F.idle(8)
  return back
end
local function talk(tag)
  F.face("Up")
  F.press("A", 2)
  F.idle(80)
  F.shot(tag .. "_box")
  return playOut(tag)
end

local function keyPocket()
  local ptr = F.r32(S.gBagPockets + POCKET_KEY * S.BagPocket.stride)
  return ptr, F.pocketCap(POCKET_KEY)
end
local function bagKey() return F.r16(F.sb2() + S.SaveBlock2.encryptionKey) end
local function keyPocketDump()
  local ptr, cap = keyPocket()
  local t = {}
  for s = 0, cap - 1 do t[#t + 1] = F.r16(ptr + s * 4) .. "x" .. (F.r16(ptr + s * 4 + 2) ~ bagKey()) end
  return table.concat(t, " ")
end
-- Pack the KEY ITEMS pocket with placeholder ids, the way SeaCottageCellSeparator does.
local function fillKeyPocket(skip)
  local ptr, cap = keyPocket()
  local id, filled = 900, 0
  for s = 0, cap - 1 do
    if F.r16(ptr + s * 4) == 0 then
      while id == skip do id = id + 1 end
      F.w16(ptr + s * 4, id); F.w16(ptr + s * 4 + 2, 1 ~ bagKey())
      id = id + 1; filled = filled + 1
    end
  end
  return filled
end
local function freeOneKeySlot()
  local ptr, cap = keyPocket()
  for s = cap - 1, 0, -1 do
    if F.r16(ptr + s * 4) >= 900 then F.w16(ptr + s * 4, 0); F.w16(ptr + s * 4 + 2, 0 ~ bagKey()); return true end
  end
  return false
end

F.run(function()
  if not F.boot(HUB[1]) then F.check("boot to the hub", false); F.finish(); return end
  F.idle(40)
  setParty()
  F.check("setup: the debug party is published", F.r8(S.gPartiesCount) > 0, "n=" .. F.r8(S.gPartiesCount))
  F.check("setup: a save exists before the first induction", driveSave() == "done")

  F.L("-- none")
  if not F.check("none: at the harbor desk", warp(HUB, MASTER_X, MASTER_STAND_Y), where()) then F.finish(); return end
  F.check("none: the talk returns control", talk("none"), where())
  F.check("none: no ticket without a title",
    F.itemCount(ITEM_EON_TICKET) + F.itemCount(ITEM_OLD_SEA_MAP) + F.itemCount(ITEM_MYSTIC_TICKET) == 0)
  F.check("none: no ship flag either",
    not flag(FLAG_ENABLE_SHIP_SOUTHERN_ISLAND) and not flag(FLAG_ENABLE_SHIP_FARAWAY_ISLAND)
      and not flag(FLAG_ENABLE_SHIP_NAVEL_ROCK))

  F.L("-- one")
  if not induct("hoenn", HOENN_HOF) then F.finish(); return end
  F.check("one: the HOENN title is set", flag(FLAG_HOENN_CHAMPION))
  F.check("one: the talk returns control", talk("one"), where())
  F.check("one: one EON TICKET", F.itemCount(ITEM_EON_TICKET) == 1, "slots=" .. F.itemCount(ITEM_EON_TICKET))
  F.check("one: SOUTHERN ISLAND is enabled", flag(FLAG_ENABLE_SHIP_SOUTHERN_ISLAND))
  F.check("one: nothing from the upper rungs yet",
    F.itemCount(ITEM_OLD_SEA_MAP) == 0 and F.itemCount(ITEM_MYSTIC_TICKET) == 0)
  F.check("one: the second talk returns control", talk("one_again"), where())
  F.check("one: still exactly one EON TICKET and no OLD SEA MAP",
    F.itemCount(ITEM_EON_TICKET) == 1 and F.itemCount(ITEM_OLD_SEA_MAP) == 0)

  F.L("-- two")
  if not induct("johto", JOHTO_HOF, function() setRegionVar(VAR_LEAGUE_STATE, 6) end) then F.finish(); return end
  F.check("two: the JOHTO title is set", flag(FLAG_JOHTO_CHAMPION))
  F.check("two: the talk returns control", talk("two"), where())
  F.check("two: one OLD SEA MAP", F.itemCount(ITEM_OLD_SEA_MAP) == 1, "slots=" .. F.itemCount(ITEM_OLD_SEA_MAP))
  F.check("two: FARAWAY ISLAND is enabled", flag(FLAG_ENABLE_SHIP_FARAWAY_ISLAND))
  F.check("two: no MYSTIC TICKET on two titles", F.itemCount(ITEM_MYSTIC_TICKET) == 0)
  F.check("two: NAVEL ROCK stays closed", not flag(FLAG_ENABLE_SHIP_NAVEL_ROCK))

  F.L("-- fullbag")
  if not induct("kanto", KANTO_HOF) then F.finish(); return end
  F.check("fullbag: the KANTO title is set", flag(FLAG_KANTO_CHAMPION))
  local filled = fillKeyPocket(ITEM_MYSTIC_TICKET)
  F.check("fullbag: the KEY ITEMS pocket is full", filled > 0 and F.keyItemSlot(0) == -1, "filled=" .. filled)
  local before = keyPocketDump()
  F.check("fullbag: the talk returns control", talk("fullbag"), where())
  F.check("fullbag: no MYSTIC TICKET into a full pocket", F.itemCount(ITEM_MYSTIC_TICKET) == 0)
  F.check("fullbag: NAVEL ROCK is NOT enabled by a refused hand-over", not flag(FLAG_ENABLE_SHIP_NAVEL_ROCK))
  F.check("fullbag: the pocket is unchanged", keyPocketDump() == before)

  F.L("-- three")
  F.check("three: a slot freed", freeOneKeySlot())
  F.check("three: the talk returns control", talk("three"), where())
  F.check("three: one MYSTIC TICKET", F.itemCount(ITEM_MYSTIC_TICKET) == 1, "slots=" .. F.itemCount(ITEM_MYSTIC_TICKET))
  F.check("three: NAVEL ROCK is enabled", flag(FLAG_ENABLE_SHIP_NAVEL_ROCK))
  F.check("three: the last talk returns control", talk("allgiven"), where())
  F.check("three: still one of each pass",
    F.itemCount(ITEM_EON_TICKET) == 1 and F.itemCount(ITEM_OLD_SEA_MAP) == 1 and F.itemCount(ITEM_MYSTIC_TICKET) == 1)
  F.check("the field is walkable", F.ensureFree(), where())
  F.finish()
end)

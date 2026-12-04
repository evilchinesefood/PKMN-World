-- OLIVINE's ticket woman, played by a real KANTO LEAGUE CHAMPION.
--
-- She hands over the AURORA TICKET, the only in-game source of it (the other giver is the
-- Mystery Gift script, which needs a link), and with it the whole BIRTH ISLAND / DEOXYS trip
-- that the LILYCOVE, VERMILION and OLIVINE counters all serve. Her gate is a title flag, so
-- this suite earns the title the way a player does instead of writing the flag: it walks into
-- the real KANTO Hall of Fame, lets the room's own ON_FRAME ceremony run (that is what calls
-- EventScript_SetDefeatedEliteFourFlagsVars and sets FLAG_KANTO_CHAMPION), mashes through the
-- induction to the title screen, Continues the file, and only then warps to OLIVINE and talks
-- to her with a real A press.
--
-- Checks, in order:
--   before    a player with no Hall of Fame entry is refused and gets no ticket
--   title     the KANTO Hall of Fame really conferred the KANTO title
--   champion  the champion is offered the ticket, and the BIRTH ISLAND ship flag comes with it
--   again     a second talk gives nothing more, and the field is walkable throughout
--
-- `PW_CTG_SEED=<n>` reseeds the induction mash.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/ChampionTicketGate.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "ChampionTicketGate")

local HUB = 100
local OLIVINE = { 87, 0 }
local KANTO_HOF = { 35, 80 }
local PALLET = { 37, 0 }
local WOMAN_X, WOMAN_STAND_Y = 26, 53
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local ROW_PARTY_MENU, ROW_SET = 2, 9
local USM_ICO_SAVE = 7
local SENTINEL = 0xFFFF
local ITEM_AURORA_TICKET = 730
local FLAG_SYS_GAME_CLEAR = 0x94C
local FLAG_KANTO_CHAMPION, FLAG_JOHTO_CHAMPION, FLAG_HOENN_CHAMPION = 0xA48, 0xA49, 0xA4A
local FLAG_ENABLE_SHIP_BIRTH_ISLAND = 0x9BD
local FLAG_IS_KANTO_CHAMPION = 0x613D   -- the HnS Johto-bank flag the gate used to read
local SEED = tonumber(os.getenv("PW_CTG_SEED") or "") or 1094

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

-- A raw `warp` + `waitstate` + `end` run through the global script context: debug setup only,
-- it never touches the state under test.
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
  free()
  runScript({ 0x39, m[1], m[2], 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
  for _ = 1, 700 do
    F.idle(4)
    local px, py = F.pos()
    if on(m) and px == x and py == y and hasControl() then F.idle(20); return true end
  end
  return false
end

-- The Hall of Fame's own ON_FRAME ceremony takes the controls the moment the map loads, so this
-- one only waits for the map, never for a standing player.
local function warpToScene(m, x, y)
  free()
  runScript({ 0x39, m[1], m[2], 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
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

-- The induction saves the file; Continue needs a save to exist beforehand in case the ceremony's
-- own write is the one that lands.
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

local function continueFromFrontEnd(tag)
  for _ = 1, 3000 do
    local c = F.cb2()
    if c == S.MainCB2_WorldTitleScreen or c == S.CB2_MainMenu then break end
    if c == S.MainCB2_Intro then F.press("Start", 2) end
    F.idle(1)
  end
  if F.cb2() == S.MainCB2_WorldTitleScreen then F.idle(120); F.press("Start", 2) end
  for _ = 1, 600 do if F.cb2() == S.CB2_MainMenu then break end F.idle(1) end
  F.idle(90)
  F.shot(tag .. "_main_menu")
  if F.cb2() ~= S.CB2_MainMenu then return false end
  F.press("A", 2)
  for _ = 1, 3000 do if F.ow() then break end F.idle(1) end
  return F.ow()
end

-- Run whatever script the last A press started, then wait for the field back.
local function play(tag)
  local started = false
  for i = 1, 20000 do
    if i % 30 == 0 and F.reportCrash(tag) then return false, started end
    local running = F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_SHUTDOWN
    if running then started = true end
    if (started or i > 600) and hasControl() then break end
    joypad.set(running and { A = true } or {})
    emu.frameadvance()
    joypad.set({})
    emu.frameadvance()
  end
  joypad.set({})
  local back = free(60)
  F.idle(8)
  F.shot(tag)
  return back, started
end

-- Shoot her first box before the A-mash pages it away: which line she opens with is the
-- visible half of the gate.
local function talkToWoman(tag)
  F.face("Up")
  F.press("A", 2)
  F.idle(80)
  F.shot(tag .. "_box")
  return play(tag)
end

F.run(function()
  if not F.boot(HUB) then F.check("boot to the hub", false); F.finish(); return end
  F.idle(40)
  setParty()
  F.check("the debug party is published", F.r8(S.gPartiesCount) > 0, "n=" .. F.r8(S.gPartiesCount))
  F.check("a save exists before the induction", driveSave() == "done")

  -- before: no Hall of Fame entry at all
  F.L("-- before")
  F.check("before: no champion title yet",
    not flag(FLAG_SYS_GAME_CLEAR) and not flag(FLAG_KANTO_CHAMPION)
      and not flag(FLAG_JOHTO_CHAMPION) and not flag(FLAG_HOENN_CHAMPION),
    string.format("clear=%s kanto=%s johto=%s hoenn=%s", tostring(flag(FLAG_SYS_GAME_CLEAR)),
      tostring(flag(FLAG_KANTO_CHAMPION)), tostring(flag(FLAG_JOHTO_CHAMPION)), tostring(flag(FLAG_HOENN_CHAMPION))))
  if F.check("before: below the ticket woman", warp(OLIVINE, WOMAN_X, WOMAN_STAND_Y), where()) then
    local back = talkToWoman("before_talk")
    F.check("before: the talk returns control", back, where())
    F.check("before: no AURORA TICKET for a non-champion", F.itemCount(ITEM_AURORA_TICKET) == 0,
      "slots=" .. F.itemCount(ITEM_AURORA_TICKET))
    F.check("before: the BIRTH ISLAND ship flag stays clear", not flag(FLAG_ENABLE_SHIP_BIRTH_ISLAND))
  end

  -- title: the real Kanto Hall of Fame
  F.L("-- title")
  if not F.check("title: warped into the KANTO Hall of Fame", warpToScene(KANTO_HOF, 5, 12), where()) then
    F.finish(); return
  end
  F.shot("kanto_hof_room")
  local seen = mashToFrontEnd("kanto", 60000)
  F.L(string.format("  kanto: hof=%s frontEnd=%08X after %d frames",
    tostring(seen.hof), seen.frontEnd or 0, seen.frames))
  F.check("title: the Hall of Fame screen ran", seen.hof)
  F.check("title: mashing ends at the front end", seen.frontEnd ~= nil,
    string.format("cb2=%08X after %d frames", F.cb2(), seen.frames))
  if F.reportCrash("kanto_after_mash") then F.check("title: no crash screen", false); F.finish(); return end
  if not F.check("title: Continue reaches the field", continueFromFrontEnd("kanto"), string.format("cb2=%08X", F.cb2())) then
    F.finish(); return
  end
  F.idle(60)
  free(200)
  F.shot("kanto_continued")
  F.check("title: Continue lands in PALLET TOWN", on(PALLET), where())
  F.check("title: the KANTO title is set", flag(FLAG_KANTO_CHAMPION))
  F.check("title: the first Hall of Fame bit is set", flag(FLAG_SYS_GAME_CLEAR))
  F.check("title: the HnS second-Johto-clear flag is NOT what a KANTO champion holds",
    not flag(FLAG_IS_KANTO_CHAMPION))

  -- champion: the same woman, same A press
  F.L("-- champion")
  if not F.check("champion: below the ticket woman", warp(OLIVINE, WOMAN_X, WOMAN_STAND_Y), where()) then
    F.finish(); return
  end
  local back = talkToWoman("champion_talk")
  F.check("champion: the talk returns control", back, where())
  F.check("champion: the KANTO champion is handed one AURORA TICKET",
    F.itemCount(ITEM_AURORA_TICKET) == 1, "slots=" .. F.itemCount(ITEM_AURORA_TICKET))
  F.check("champion: the BIRTH ISLAND ship flag comes with it", flag(FLAG_ENABLE_SHIP_BIRTH_ISLAND))

  F.L("-- again")
  back = talkToWoman("again_talk")
  F.check("again: the second talk returns control", back, where())
  F.check("again: still exactly one AURORA TICKET", F.itemCount(ITEM_AURORA_TICKET) == 1,
    "slots=" .. F.itemCount(ITEM_AURORA_TICKET))
  F.check("again: the field is walkable", F.ensureFree(), where())
  F.finish()
end)

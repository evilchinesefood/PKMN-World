-- The classic list Start menu (src/start_menu.c) in every context a player meets it.
--
-- A ROM built with PW_GRAPHICAL_START_MENU FALSE opens this menu on Start everywhere; the suite then
-- opens it with Start. On the default build it reaches the same menu the way the link rooms do
-- (F.openClassicStartMenu), so the sweep keeps the classic code covered. The build is read from the
-- symbol table (sUsmState is absent with the graphical menu compiled out).
--
-- Each context checks the rows in order and the box height (eight rows at most, then the list
-- scrolls), walks the cursor down through every row and back up past the top, and checks that the
-- cursor's row is always one of the eight drawn. Save answered NO with A and with B, and the Pyramid's
-- Rest and Retire answered NO, give the menu back with the cursor where it was. Save in flight (Sky
-- Charm) is refused and gives the menu back. On the classic build, Options and Story return to the
-- open menu with the cursor kept, and Retire answered NO in a Safari Zone or the Bug-Catching Contest
-- ends the prompt script with releaseall and hands the field back, as in all three source games
-- (data/scripts/safari_zone.inc); the graphical build's `initusm` reopening is a no-op there.
--
-- On the classic build every row that opens a screen (Pokedex, Pokemon, Bag, PokeNav, Player,
-- Options, the Pyramid Bag, DexNav, Story) is also picked with A and left with B: the screen opens,
-- B brings back the open menu with the cursor on that row and the rows and box unchanged, and B then
-- hands the field back. DexNav on a map without wild Pokemon is refused with the menu left open.
--
-- Cases (the runner's case name): ClassicStartMenuContexts (the hub before and after the Pokedex, a
-- 7-letter name, a town in each region, flight, the three Safari Zones, the contest, a Frontier
-- lobby), ClassicStartMenuPyramid (the real Lv. 50 Pyramid challenge, floor one),
-- ClassicStartMenuPike (the real Lv. 50 Pike challenge, the three-path room) and
-- ClassicStartMenuMulti (the real Lv. 50 Tower multi challenge, the partner room).
-- ClassicStartMenuRows plays the screen rows from the hub, a route in each region, the three Safari
-- Zones and the contest; it only does work on a classic build, so it has no registry row.
-- PW_CSM_ONLY=<text> plays only the contexts whose tag contains it.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/ClassicStartMenuContexts.lua <rom.gba>
-- On a classic build: set PW_GRAPHICAL_START_MENU FALSE in include/config/start_menu.h, build, and
-- pass that pokemonworld.gba (its .elf beside it).

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "ClassicStartMenuContexts"
local F = require("lib").new(S, CASE)

local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local SYS = 0x948
local FLAG_SYS_POKEMON_GET, FLAG_SYS_POKEDEX_GET, FLAG_SYS_POKENAV_GET = SYS, SYS + 1, SYS + 2
local FLAG_SYS_DEXNAV_GET = SYS + 0xBE
local FLAG_SYS_SAFARI_MODE = SYS + 0x2C
local FLAG_SYS_BUG_CONTEST_MODE = SYS + 0x21
local FLAG_SYS_FRONTIER_PASS = SYS + 0x72
local FLAG_KANTO_BASE = 0xA40
local VAR_BUG_CONTEST_STATE = 0xA080 + 0x0E
local REGION_HOENN, REGION_KANTO, REGION_JOHTO = 0, 1, 2
local ITEM_SKY_CHARM = 891
local A_SAVE, A_OPTION, A_RETIRE_SAFARI, A_REST, A_RETIRE_PYRAMID, A_STORY, A_RETIRE_CONTEST = 5, 6, 8, 10, 11, 16, 17
local NAMES = { [0] = "Pokedex", "Pokemon", "Bag", "PokeNav", "Player", "Save", "Options", "Exit",
  "RetireSafari", "PlayerLink", "Rest", "RetirePyramid", "PyramidBag", "Debug", "DexNav", "Quest", "Story",
  "RetireContest" }
local CLASSIC_BUILD = (S.sUsmState or 0) == 0
local ONLY = os.getenv("PW_CSM_ONLY")
local function want(tag) return not ONLY or tag:find(ONLY, 1, true) ~= nil end

local function flag(id, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + (id // 8), 1 << (id % 8)
  if on == nil then return (F.r8(a) & m) ~= 0 end
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end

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
end
local function settle(budget)
  for _ = 1, budget or 300 do
    if F.reportCrash("settle") then return false end
    if hasControl() then F.idle(60); return true end
    F.press("B", 2); F.idle(10)
  end
  return false
end
local function warp(g, n, x, y, native)
  local b = {}
  if native then b[#b + 1] = 0x23; le32(b, native | 1) end
  b[#b + 1] = 0x39; b[#b + 1] = g; b[#b + 1] = n; b[#b + 1] = 0xFF; le16(b, x); le16(b, y)
  b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 400 do
    F.idle(4)
    if F.reportCrash("warp") then return false end
    if F.grp() == g and F.mapn() == n and F.ow() then return settle() end
  end
  F.L(string.format("  warp to %d.%d failed at %d.%d", g, n, F.grp(), F.mapn()))
  return false
end
local function addItem(id, n) runScript({ 0x44, id & 0xFF, id >> 8, n or 1, 0, 0x02 }); F.idle(30) end
local function giveMon(species)
  local h, t, o = species // 100, (species // 10) % 10, species % 10
  F.dbg(); F.sel(3); F.sel(1); F.idle(20)
  F.spin(h, t, o); F.idle(20); F.spin(0, 3, 0); F.idle(60); F.bOut(4)
end
local function giveParty()
  F.dbg(); F.idle(40); F.sel(2); F.idle(40)
  for _ = 1, 9 do F.press("Down", 2); F.idle(12) end
  F.press("A", 2); F.idle(180); F.bOut(6); F.idle(60)
end

-- The classic menu: its task, the input handler (not a save or Retire question), rows and cursor.
local function menuTask() return F.taskLive(S.Task_ShowStartMenu) end
local function menuInput()
  return menuTask() and (F.r32(S.gMenuCallback) & ~1) == (S.HandleStartMenuInput & ~1)
    and F.r32(S.sFirstTextPrinter) == 0
end
local function rows()
  local n, t = F.r8(S.sNumStartMenuActions), {}
  for i = 0, n - 1 do t[#t + 1] = F.r8(S.sCurrentStartMenuActions + i) end
  return t
end
local function names(t)
  local o = {}
  for _, v in ipairs(t) do o[#o + 1] = NAMES[v] or tostring(v) end
  return table.concat(o, ",")
end
local function cursor() return F.r8(S.sStartMenuCursorPos) end
local function offset() return F.r8(S.sStartMenuScrollOffset) end
local function boxHeight()
  local win = F.r8(S.sStartMenuWindowId)
  if win == 0xFF then return -1 end
  return F.r8(S.gWindows + win * S.Window.stride + S.Window.height)
end
local function awaitInput(budget)
  for _ = 1, budget or 240 do if menuInput() then return true end; F.idle(1) end
  return false
end
local function openMenu()
  if not CLASSIC_BUILD then
    if not (F.openClassicStartMenu() and awaitInput(120)) then return false end
    F.idle(10)
    return true
  end
  for _ = 1, 3 do
    F.press("Start", 2)
    if awaitInput(120) then F.idle(10); return true end
    F.idle(30)
  end
  return false
end
local function closeMenu()
  F.press("B", 2)
  for _ = 1, 90 do F.idle(2); if not menuTask() then break end end
  F.idle(30)
  return not menuTask()
end
-- Walk the cursor with real Down presses until it rests on the action `act`.
local function moveTo(act)
  for _ = 1, 20 do
    if rows()[cursor() + 1] == act then return true end
    F.press("Down", 2); F.idle(14)
  end
  return false
end
-- A YES/NO box driven by sMenu, with nothing left printing.
local function yesNoUp()
  local win = F.r8(S.sYesNoWindowId)
  return F.r32(S.sFirstTextPrinter) == 0 and win ~= 0xFF
    and F.r8(S.gWindows + win * S.Window.stride + S.Window.bg) ~= 0xFF
    and F.r8(S.sMenu + S.Menu.windowId) == win and F.rs8(S.sMenu + S.Menu.maxCursorPos) == 1
end
local function awaitYesNo(budget)
  local printing = false
  for _ = 1, 200 do if F.r32(S.sFirstTextPrinter) ~= 0 then printing = true; break end; F.idle(1) end
  -- A multi-page question (the Pyramid's Rest) waits for A at each page; A only pages while a
  -- printer runs, so it can never answer the box.
  for i = 1, budget or 600 do
    if printing and yesNoUp() then F.idle(10); return true end
    if i % 40 == 0 and F.r32(S.sFirstTextPrinter) ~= 0 then F.press("A", 2) else F.idle(1) end
  end
  return false
end

local ROWS = {
  fresh = "Bag,Player,Story,Save,Options,Exit",
  party = "Pokemon,Bag,Player,Story,Save,Options,Exit",
  field = "Pokedex,DexNav,Pokemon,Bag,PokeNav,Player,Story,Save,Options,Exit",
  safari = "RetireSafari,Pokedex,Pokemon,Bag,Player,Story,Options,Exit",
  contest = "Pokedex,DexNav,Pokemon,Bag,PokeNav,Player,Story,Options,RetireContest,Exit",
  pyramid = "Pokemon,PyramidBag,Player,Story,Rest,RetirePyramid,Options,Exit",
}
local function shown() local c, o = cursor(), offset(); return c >= o and c < o + 8 end

local function tour(tag, expect, everyRow)
  if not want(tag) then return nil end
  if not F.check(tag .. ": the Start menu opens", openMenu()) then return nil end
  local t = rows()
  F.L(string.format("  %s: %d rows [%s] cursor=%d offset=%d box=%d tiles", tag, #t, names(t), cursor(), offset(), boxHeight()))
  F.check(tag .. ": the rows, in order", names(t) == expect, names(t))
  F.check(tag .. ": the box fits the rows, eight at most", boxHeight() == math.min(#t, 8) * 2 + 2, "height=" .. boxHeight())
  F.check(tag .. ": the cursor's row is drawn", shown(), string.format("cursor=%d offset=%d", cursor(), offset()))
  F.shot(tag .. "_open")
  if everyRow then
    local drawn, c0 = true, cursor()
    for i = 1, #t do
      F.press("Down", 2); F.idle(16)
      drawn = drawn and shown()
      F.shot(string.format("%s_down%d_c%d_o%d", tag, i, cursor(), offset()))
    end
    F.check(tag .. ": Down through every row keeps the cursor's row drawn and comes round", drawn and cursor() == c0,
      string.format("cursor %d->%d", c0, cursor()))
    F.press("Up", 2); F.idle(16)
    F.check(tag .. ": Up past the top keeps the cursor's row drawn", shown(), string.format("cursor=%d offset=%d", cursor(), offset()))
    F.shot(string.format("%s_up_c%d_o%d", tag, cursor(), offset()))
  end
  F.check(tag .. ": the Start menu closes", closeMenu())
  F.check(tag .. ": control returns", settle(120))
  return t
end

-- Pick `act` and answer its YES/NO question NO with `key` (A on NO, or B). The classic menu must
-- take input again with the cursor where it was.
local function answerNo(tag, act, key, defaultNo, closes)
  if not want(tag) then return end
  if not (F.check(tag .. ": menu opens", openMenu()) and F.check(tag .. ": cursor reaches " .. NAMES[act], moveTo(act))) then
    if menuTask() then closeMenu() end
    settle(120); return
  end
  local c0, o0 = cursor(), offset()
  local x0, y0 = F.pos()
  F.shot(tag .. "_before")
  F.press("A", 2)
  local up = awaitYesNo()
  F.shot(tag .. "_question")
  if F.check(tag .. ": the question waits with a YES/NO box", up) then
    F.check(tag .. ": the box starts on " .. (defaultNo and "NO" or "YES"), F.mcur() == (defaultNo and 1 or 0), "cursor=" .. F.mcur())
    if key == "A" then
      if F.mcur() ~= 1 then F.press("Down", 2); F.idle(12) end
      F.press("A", 2)
    else
      F.press("B", 2)
    end
    if closes then
      -- The script prompt's NO ends the script with releaseall, as in all three source games
      -- (safari_zone.inc). On the graphical build `initusm` reopens the graphical menu; on the
      -- classic build it is a no-op, so the field comes back with no menu.
      local free = false
      for _ = 1, 300 do if hasControl() then free = true; break end; F.idle(1) end
      F.idle(30)
      F.shot(tag .. "_after_no")
      F.check(tag .. ": NO hands the field back where the player stood", free and not menuTask()
        and x0 == select(1, F.pos()) and y0 == select(2, F.pos()), where())
    else
      local back = awaitInput(300)
      F.idle(30)
      F.shot(tag .. "_after_no")
      F.check(tag .. ": NO gives the Start menu back", back, where())
      F.check(tag .. ": the cursor stays on " .. NAMES[act], cursor() == c0 and offset() == o0,
        string.format("cursor %d->%d offset %d->%d", c0, cursor(), o0, offset()))
    end
  end
  if menuTask() then closeMenu() end
  settle(120)
end

-- Pick `act` (a screen that returns to the open menu) and back out with B.
local function roundTrip(tag, act)
  -- On the graphical build CB2_ReturnToFieldWithOpenMenu reopens the graphical menu instead.
  if not want(tag) or not CLASSIC_BUILD then return end
  if not (F.check(tag .. ": menu opens", openMenu()) and F.check(tag .. ": cursor reaches " .. NAMES[act], moveTo(act))) then
    if menuTask() then closeMenu() end
    settle(120); return
  end
  local c0, o0 = cursor(), offset()
  F.press("A", 2)
  for _ = 1, 120 do F.idle(2); if not F.ow() then break end end
  F.idle(120); F.shot(tag .. "_screen")
  for _ = 1, 6 do
    if F.ow() then break end
    F.press("B", 2); F.idle(90)
  end
  local back = awaitInput(400)
  F.idle(20)
  F.shot(tag .. "_back")
  F.check(tag .. ": B returns to the open Start menu", back, string.format("cb2=%08X", F.cb2()))
  F.check(tag .. ": the cursor stays on " .. NAMES[act], cursor() == c0 and offset() == o0,
    string.format("cursor %d->%d offset %d->%d", c0, cursor(), o0, offset()))
  if menuTask() then closeMenu() end
  settle(120)
end

-- Every row that opens a screen, picked with A and left with B: the screen opens, B brings back the
-- open menu with the cursor on that row and the rows unchanged, and B then hands the field back.
local SCREEN_ROWS = { [0] = true, [1] = true, [2] = true, [3] = true, [4] = true, [6] = true, [12] = true,
  [14] = true, [16] = true }
local function rowTrip(tag, act, noEncounters)
  if not CLASSIC_BUILD then return end
  if not (F.check(tag .. ": menu opens", openMenu()) and F.check(tag .. ": cursor reaches " .. NAMES[act], moveTo(act))) then
    if menuTask() then closeMenu() end
    settle(120); return
  end
  local c0, o0, r0 = cursor(), offset(), names(rows())
  F.press("A", 2)
  if act == 14 and noEncounters then
    -- DexNav on a map with no wild Pokemon: the menu ignores A (expansion's MapHasNoEncounterData).
    F.idle(120)
    F.shot(tag .. "_refused")
    F.check(tag .. ": no wild Pokemon here, so A leaves the menu open on DexNav", F.ow() and menuInput()
      and cursor() == c0, string.format("cb2=%08X cursor=%d", F.cb2(), cursor()))
    closeMenu(); settle(120)
    return
  end
  local left = false
  for _ = 1, 240 do F.idle(1); if not F.ow() then left = true; break end end
  F.idle(150)
  local screen = F.cb2()
  F.shot(tag .. "_screen")
  F.check(tag .. ": A opens the screen", left, string.format("cb2=%08X", screen))
  for _ = 1, 8 do
    if F.ow() then break end
    F.press("B", 2)
    for _ = 1, 240 do F.idle(1); if F.ow() or F.cb2() ~= screen then break end end
    if not F.ow() then F.idle(60) end
    screen = F.cb2()
  end
  local back = awaitInput(400)
  F.idle(40)
  F.shot(tag .. "_back")
  F.check(tag .. ": B returns to the open Start menu", back, string.format("cb2=%08X", F.cb2()))
  F.check(tag .. ": the cursor stays on " .. NAMES[act], cursor() == c0 and offset() == o0,
    string.format("cursor %d->%d offset %d->%d", c0, cursor(), o0, offset()))
  F.check(tag .. ": the rows are unchanged", names(rows()) == r0, names(rows()))
  F.check(tag .. ": the box fits the rows", boxHeight() == math.min(#rows(), 8) * 2 + 2, "height=" .. boxHeight())
  if menuTask() then F.check(tag .. ": the menu closes", closeMenu()) end
  F.check(tag .. ": control returns", settle(120))
  F.shot(tag .. "_field")
end
local function rowTrips(tag, noEncounters)
  if not want(tag) or not CLASSIC_BUILD then return end
  if not openMenu() then F.check(tag .. ": menu opens", false); return end
  local t = rows()
  closeMenu(); settle(120)
  for _, act in ipairs(t) do
    if SCREEN_ROWS[act] then rowTrip(tag .. "_" .. NAMES[act], act, noEncounters) end
  end
end

-- Script menus (the Pyramid attendant): A through messages until a YES/NO or multichoice task runs,
-- then move the cursor to `target` and confirm.
local function scriptMenuActive()
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    local fn = F.r32(a + S.Task.func) & 0xFFFFFFFE
    if F.r8(a + S.Task.isActive) ~= 0
      and (fn == S.Task_HandleYesNoInput or fn == S.Task_HandleMultichoiceInput or fn == S.Task_CallYesOrNoCallback) then
      return true
    end
  end
  return false
end
local function scriptPick(target, tag)
  for _ = 1, 80 do
    if scriptMenuActive() then
      F.idle(12)
      for _ = 1, 10 do
        local c = F.mcur()
        if c == target then F.press("A", 2); F.idle(40); return true end
        F.press(c > target and "Up" or "Down", 2); F.idle(12)
      end
      return false
    end
    F.press("A", 2); F.idle(25)
  end
  F.L("  " .. tag .. ": no menu")
  return false
end
local function inPartyMenu()
  local c = F.cb2()
  return c == (S.CB2_UpdatePartyMenu & ~1) or c == (S.CB2_InitPartyMenu & ~1)
end
local function chooseThree(n)
  n = n or 3
  for _ = 1, 300 do
    if inPartyMenu() then break end
    F.press("A", 2); F.idle(20)
  end
  if not inPartyMenu() then return false end
  F.idle(60)
  for i = 1, n do
    F.press("A", 2); F.idle(30)
    F.press("A", 2); F.idle(40)
    if i < n then F.press("Down", 2); F.idle(20) end
  end
  F.press("Start", 2); F.idle(40)
  for _ = 1, 8 do
    if not inPartyMenu() then break end
    F.press("A", 2); F.idle(60)
  end
  return not inPartyMenu()
end

local function setName(s)
  local a = F.sb2() + S.SaveBlock2.playerName
  for i = 1, 7 do
    local c = s:byte(i)
    F.w8(a + i - 1, c and (0xBB + c - 65) or 0xFF)
  end
  F.w8(a + 7, 0xFF)
end

-- The Battle Pyramid: the real Lv. 50 challenge from the lobby attendant, then the floor's menu, its
-- Floor box, Rest answered NO and Retire answered NO.
local function pyramidCase()
  for _, sp in ipairs({ 1, 4, 7, 25, 152, 258 }) do giveMon(sp) end
  F.check("pyramid: six Pokemon in the party", F.r8(S.gPartiesCount) == 6, "n=" .. F.r8(S.gPartiesCount))
  if F.check("warp to the Pyramid lobby", warp(26, 25, 7, 13)) then
    F.w32(S.gCurrentRegion, REGION_HOENN)
    F.face("Up")
    F.press("A", 2); F.idle(40)
    local took = scriptPick(0, "take_challenge") and scriptPick(0, "level_50")
    F.check("pyramid: took the Lv. 50 challenge", took)
    local chose = took and chooseThree()
    F.check("pyramid: chose three Pokemon", chose)
    F.check("pyramid: agreed to save before the challenge", chose and scriptPick(0, "save_before"))
    local arrived = false
    for i = 1, 8000 do
      if F.grp() == 26 and F.mapn() == 26 and i % 60 == 0 and F.ow() and F.r8(S.sLockFieldControls) == 0
        and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING then F.idle(60); arrived = true; break end
      if i % 40 == 1 then joypad.set({ A = true }) else joypad.set({}) end
      emu.frameadvance()
    end
    if F.check("pyramid: reached the first floor in control", arrived, where()) then
      tour("pyramid_floor", ROWS.pyramid, true)
      rowTrips("pyramid_floor")
      answerNo("pyramid_rest_no_a", A_REST, "A", false)
      answerNo("pyramid_rest_no_b", A_REST, "B", false)
      answerNo("pyramid_retire_no_a", A_RETIRE_PYRAMID, "A", true)
      answerNo("pyramid_retire_no_b", A_RETIRE_PYRAMID, "B", true)
      F.check("pyramid: still on the first floor with three Pokemon", F.grp() == 26 and F.mapn() == 26
        and F.r8(S.gPartiesCount) == 3, where() .. " party=" .. F.r8(S.gPartiesCount))
    end
  end
end

local function fieldCase()
  tour("fresh_noparty", ROWS.fresh, true)

  giveParty()
  flag(FLAG_SYS_POKEMON_GET, true)
  F.ensureFree()
  tour("party_nodex", ROWS.party)

  flag(FLAG_SYS_POKEDEX_GET, true); flag(FLAG_SYS_POKENAV_GET, true); flag(FLAG_SYS_DEXNAV_GET, true)
  tour("hub_all", ROWS.field, true)
  answerNo("hub_save_no_a", A_SAVE, "A", false)
  answerNo("hub_save_no_b", A_SAVE, "B", false)
  roundTrip("hub_options", A_OPTION)
  roundTrip("hub_story", A_STORY)
  if want("longname") then
    for _, nm in ipairs({ "WWWWWWW", "MMMMMMM" }) do
      setName(nm)
      tour("longname_" .. nm, ROWS.field)
    end
    setName("TOSH")
  end

  if want("_town") or want("flying") then
    if F.check("warp to Petalburg City", warp(0, 0, 15, 8)) then
      F.w32(S.gCurrentRegion, REGION_HOENN); tour("hoenn_town", ROWS.field)
    end
    if F.check("warp to Pallet Town", warp(37, 0, 6, 8)) then
      F.w32(S.gCurrentRegion, REGION_KANTO); tour("kanto_town", ROWS.field)
      if want("flying") then
        for i = 0, 7 do flag(FLAG_KANTO_BASE + 0x0B + i, true) end
        addItem(ITEM_SKY_CHARM, 1)
        F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_SKY_CHARM)
        F.press("Select", 2); F.idle(150)
        for _ = 1, 10 do if hasControl() then break end; F.press("B", 2); F.idle(40) end
        local fly = F.r8(S.sFlightActive) ~= 0
        if F.check("flying: the Sky Charm takes off", fly, where()) then
          tour("flying", ROWS.field)
          -- Save in flight is refused; the menu must come back.
          if openMenu() and moveTo(A_SAVE) then
            local c0 = cursor()
            F.press("A", 2)
            local printed = false
            for _ = 1, 200 do if F.r32(S.sFirstTextPrinter) ~= 0 then printed = true; break end; F.idle(1) end
            for _ = 1, 600 do if printed and F.r32(S.sFirstTextPrinter) == 0 then break end; F.idle(1) end
            F.idle(20); F.shot("flying_save_refused")
            F.check("flying: Save prints the refusal and waits", printed and menuTask() and not menuInput())
            F.press("A", 2)
            local back = awaitInput(300)
            F.idle(20); F.shot("flying_save_back")
            F.check("flying: the refused save gives the Start menu back", back)
            F.check("flying: the cursor stays on Save", cursor() == c0, "cursor=" .. cursor())
            if menuTask() then closeMenu() end
            settle(120)
          end
        end
      end
    end
    if F.check("warp to New Bark Town", warp(75, 0, 6, 4)) then
      F.w32(S.gCurrentRegion, REGION_JOHTO); tour("johto_town", ROWS.field)
    end
  end

  local function safari(tag)
    tour(tag, ROWS.safari, true)
    F.w8(S.gNumSafariBalls, 1)
    if want(tag) and openMenu() then F.shot(tag .. "_balls1"); closeMenu(); settle(120) end
    F.w8(S.gNumSafariBalls, 30)
    if CLASSIC_BUILD then
      answerNo(tag .. "_retire_no_a", A_RETIRE_SAFARI, "A", false, true)
      answerNo(tag .. "_retire_no_b", A_RETIRE_SAFARI, "B", false, true)
    end
  end
  if want("safari") then
    if F.check("warp to the Hoenn Safari gate", warp(23, 0, 9, 6)) then
      F.w32(S.gCurrentRegion, REGION_HOENN)
      if F.check("enter the Hoenn Safari Zone", warp(26, 3, 32, 33, S.EnterSafariMode) and flag(FLAG_SYS_SAFARI_MODE)) then
        safari("safari_hoenn")
      end
    end
    flag(FLAG_SYS_SAFARI_MODE, false)
    if F.check("warp to the Kanto Safari gate", warp(45, 0, 4, 4)) then
      F.w32(S.gCurrentRegion, REGION_KANTO)
      if F.check("enter the Kanto Safari Zone", warp(35, 63, 26, 30, S.EnterSafariMode) and flag(FLAG_SYS_SAFARI_MODE)) then
        safari("safari_kanto")
      end
    end
    flag(FLAG_SYS_SAFARI_MODE, false)
    if F.check("warp to the Johto Safari gate", warp(96, 2, 9, 6)) then
      F.w32(S.gCurrentRegion, REGION_JOHTO)
      if F.check("enter the Johto Safari Zone", warp(96, 4, 14, 1, S.EnterSafariMode) and flag(FLAG_SYS_SAFARI_MODE)) then
        safari("safari_johto")
      end
    end
    flag(FLAG_SYS_SAFARI_MODE, false)
  end

  if want("bug_contest") and F.check("warp to the National Park gate", warp(83, 7, 4, 2)) then
    F.w32(S.gCurrentRegion, REGION_JOHTO)
    F.face("Left"); F.press("A", 3); F.idle(40)
    local cstate = function() return F.r16(F.sb3() + S.SaveBlock3.regionVars + (VAR_BUG_CONTEST_STATE - 0xA000) * 2) end
    for _ = 1, 400 do
      F.press("A", 2); F.idle(18)
      if F.grp() == 83 and F.mapn() == 5 and F.ow() and cstate() == 2 then break end
      if F.reportCrash("contest_entry") then break end
    end
    settle()
    if F.check("in the Bug-Catching Contest", F.grp() == 83 and F.mapn() == 5 and flag(FLAG_SYS_BUG_CONTEST_MODE)) then
      tour("bug_contest", ROWS.contest, true)
      if CLASSIC_BUILD then
        answerNo("bug_contest_retire_no_a", A_RETIRE_CONTEST, "A", false, true)
        answerNo("bug_contest_retire_no_b", A_RETIRE_CONTEST, "B", false, true)
      end
    end
    flag(FLAG_SYS_BUG_CONTEST_MODE, false)
  end

  if want("frontier") and F.check("warp to the Battle Tower lobby", warp(26, 5, 12, 7)) then
    F.w32(S.gCurrentRegion, REGION_HOENN)
    flag(FLAG_SYS_FRONTIER_PASS, true)
    tour("frontier_lobby", ROWS.field)
  end

end

-- Every screen row from the field of each region, the three Safari Zones and the contest.
local function seeSome()
  for n = 0, 9 do
    for _, off in ipairs({ S.SaveBlock1.dexSeen, S.SaveBlock1.dexCaught }) do
      local a = F.sb1() + off + n // 8
      F.w8(a, F.r8(a) | (1 << (n % 8)))
    end
  end
end
local function rowsCase()
  giveParty()
  flag(FLAG_SYS_POKEMON_GET, true); flag(FLAG_SYS_POKEDEX_GET, true); flag(FLAG_SYS_POKENAV_GET, true)
  flag(FLAG_SYS_DEXNAV_GET, true)
  seeSome()
  F.ensureFree()
  rowTrips("hub", true)
  if want("route") then
    if F.check("warp to Route 101", warp(0, 16, 10, 10)) then F.w32(S.gCurrentRegion, REGION_HOENN); rowTrips("hoenn_route") end
    if F.check("warp to Route 1", warp(37, 19, 10, 10)) then F.w32(S.gCurrentRegion, REGION_KANTO); rowTrips("kanto_route") end
    if F.check("warp to Route 29", warp(75, 2, 32, 11)) then F.w32(S.gCurrentRegion, REGION_JOHTO); rowTrips("johto_route") end
  end
  local safaris = {
    { "safari_hoenn", REGION_HOENN, { 23, 0, 9, 6 }, { 26, 3, 32, 33 } },
    { "safari_kanto", REGION_KANTO, { 45, 0, 4, 4 }, { 35, 63, 26, 30 } },
    { "safari_johto", REGION_JOHTO, { 96, 2, 9, 6 }, { 96, 4, 14, 1 } },
  }
  for _, s in ipairs(safaris) do
    if want(s[1]) and F.check("warp to the gate for " .. s[1], warp(table.unpack(s[3]))) then
      F.w32(S.gCurrentRegion, s[2])
      local z = s[4]
      if F.check("enter " .. s[1], warp(z[1], z[2], z[3], z[4], S.EnterSafariMode) and flag(FLAG_SYS_SAFARI_MODE)) then
        rowTrips(s[1])
      end
    end
    flag(FLAG_SYS_SAFARI_MODE, false)
  end
  if want("bug_contest") and F.check("warp to the National Park gate", warp(83, 7, 4, 2)) then
    F.w32(S.gCurrentRegion, REGION_JOHTO)
    F.face("Left"); F.press("A", 3); F.idle(40)
    local cstate = function() return F.r16(F.sb3() + S.SaveBlock3.regionVars + (VAR_BUG_CONTEST_STATE - 0xA000) * 2) end
    for _ = 1, 400 do
      F.press("A", 2); F.idle(18)
      if F.grp() == 83 and F.mapn() == 5 and F.ow() and cstate() == 2 then break end
      if F.reportCrash("contest_entry") then break end
    end
    settle()
    if F.check("in the Bug-Catching Contest", F.grp() == 83 and F.mapn() == 5 and flag(FLAG_SYS_BUG_CONTEST_MODE)) then
      rowTrips("bug_contest")
    end
    flag(FLAG_SYS_BUG_CONTEST_MODE, false)
  end
end

-- A Frontier challenge that leaves the player free in a room: the Battle Pike's three-path room and
-- the Battle Tower's multi partner room, each reached by the real Lv. 50 challenge from its lobby
-- attendant. The room's menu and every screen row.
local FRONTIER_ROOMS = {
  pike = { lobby = { 26, 34, 5, 6 }, pick = 3, room = 36, rows = "Pokedex,Pokemon,Player,Story,Options,Exit" },
  multi = { lobby = { 26, 5, 14, 6 }, pick = 2, room = 15, rows = "Pokemon,Player,Story,Options,Exit" },
}
local function frontierRoomCase(tag)
  local c = FRONTIER_ROOMS[tag]
  for _, sp in ipairs({ 1, 4, 7, 25, 152, 258 }) do giveMon(sp) end
  flag(FLAG_SYS_POKEDEX_GET, true)
  seeSome()
  if F.check(tag .. ": warp to the lobby", warp(table.unpack(c.lobby))) then
    F.w32(S.gCurrentRegion, REGION_HOENN)
    F.face("Up")
    F.press("A", 2); F.idle(40)
    local took = scriptPick(0, "take_challenge") and scriptPick(0, "level_50")
    F.check(tag .. ": took the Lv. 50 challenge", took)
    local chose = took and chooseThree(c.pick)
    F.check(tag .. ": chose the team", chose)
    F.check(tag .. ": agreed to save before the challenge", chose and scriptPick(0, "save_before"))
    local arrived = false
    for i = 1, 8000 do
      if F.grp() == 26 and F.mapn() == c.room and i % 60 == 0 and F.ow() and F.r8(S.sLockFieldControls) == 0
        and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING then F.idle(60); arrived = true; break end
      if i % 40 == 1 then joypad.set({ A = true }) else joypad.set({}) end
      emu.frameadvance()
    end
    if F.check(tag .. ": reached the room in control", arrived, where()) then
      tour(tag .. "_room", c.rows, true)
      rowTrips(tag .. "_room")
      F.check(tag .. ": still in the room with the team", F.grp() == 26 and F.mapn() == c.room
        and F.r8(S.gPartiesCount) == c.pick, where() .. " party=" .. F.r8(S.gPartiesCount))
    end
  end
end

F.run(function()
  if not F.boot(100) then F.finish(); return end
  F.idle(60)
  F.L("  build: " .. (CLASSIC_BUILD and "classic Start menu (PW_GRAPHICAL_START_MENU FALSE)" or "graphical Start menu; classic reached by debug setup"))
  if CASE:find("Pyramid", 1, true) then pyramidCase()
  elseif CASE:find("Pike", 1, true) then frontierRoomCase("pike")
  elseif CASE:find("Multi", 1, true) then frontierRoomCase("multi")
  elseif CASE:find("Rows", 1, true) then rowsCase()
  else fieldCase() end
  F.L("frames used: " .. emu.framecount())
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)

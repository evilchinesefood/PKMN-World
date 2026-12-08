-- Retire on the Battle Pyramid's graphical Start menu, answered NO, must give the Start menu back as
-- it was, the way the Safari Zones' and the Bug-Catching Contest's Retire do.
--
-- Task_SaveDialogHandleBattlePyramidRetire (src/save_dialog.c) reopened the menu with
-- Usm_InitStartMenu inside the task that read the NO. The new menu's task runs later in that same
-- frame and reads the same key press: A on NO picked the reopened menu's first icon, Party, and
-- the party screen opened by itself; B on NO closed the reopened menu at once.
--
-- The suite gives six distinct Pokemon, takes the real Lv. 50 Pyramid challenge at the lobby
-- attendant with real input and waits for control on the first floor. It then picks Retire twice:
-- once answering NO with A (the box starts on NO), once with B. Each time the Start menu must be
-- open 150 frames later, still on the field, with the player held; B must then close it and the
-- challenge must go on, on the same floor with three Pokemon. The reopened menu must select Retire,
-- as the Safari Zones' and the contest's do (#1232); before that it reset the cursor to Party.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/PyramidRetireNoKeepsMenu.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "PyramidRetireNoKeepsMenu")

local HUB_GROUP = 100
local FRONTIER = 26
local LOBBY, FLOOR = 25, 26
local USM_ICO_RETIRE = 10
local SPECIES = { 1, 4, 7, 25, 152, 258 }
local QUESTION = "Are you sure you want to quit your PYRAMID quest?"
local CONTEXT_RUNNING = 0

-- The Pyramid floor is dark and walled, so a Left/Right step probe is unreliable; read the locks.
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function onFloor() return F.grp() == FRONTIER and F.mapn() == FLOOR end

local CH = { [0x00] = " ", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xB4] = "'", [0xB8] = ",",
             [0xFE] = " ", [0xFA] = " ", [0xFB] = " " }
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
local function text()
  local t = {}
  for i = 0, 200 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF then break end
    t[#t + 1] = CH[c] or "#"
  end
  return table.concat(t)
end

-- The graphical Start menu's live state (src/unbound_start_menu.c struct Usm_State).
local function usm()
  local p = F.r32(S.sUsmState)
  if F.r32(S.sUsmMemory) == 0 or p < 0x02000000 or p >= 0x02040000 then return nil end
  return p
end
local function usmSelected()
  local p = usm()
  if not p then return nil end
  return F.r8(p + 11 + F.r8(p + 10) + F.r8(p + 5))
end
local function inPartyMenu()
  local c = F.cb2()
  return c == (S.CB2_UpdatePartyMenu & ~1) or c == (S.CB2_InitPartyMenu & ~1)
end
-- The save dialog's YES/NO box runs without a task. It is up once the question has printed (no
-- text printer left), the YES/NO window exists and sMenu drives it; sMenu alone still holds the
-- last YES/NO box (the challenge's own save prompt) while the question prints.
local function yesNoUp()
  local win = F.r8(S.sYesNoWindowId)
  return text() == QUESTION and F.r32(S.sFirstTextPrinter) == 0
    and F.r8(S.gWindows + win * S.Window.stride + S.Window.bg) ~= 0xFF
    and F.r8(S.sMenu + S.Menu.windowId) == win and F.rs8(S.sMenu + S.Menu.maxCursorPos) == 1
end

local function giveMon(species)
  local h, t, o = species // 100, (species // 10) % 10, species % 10
  F.dbg(); F.sel(3); F.sel(1); F.idle(20)
  F.spin(h, t, o); F.idle(20); F.spin(0, 3, 0); F.idle(60); F.bOut(4)
end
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
local function menu(want, tag)
  for _ = 1, 80 do
    if scriptMenuActive() then
      F.idle(12)
      for _ = 1, 10 do
        local c = F.mcur()
        if c == want then
          F.shot(tag)
          F.press("A", 2); F.idle(40)
          return true
        end
        F.press(c > want and "Up" or "Down", 2); F.idle(12)
      end
      return false
    end
    F.press("A", 2); F.idle(25)
  end
  F.L("  menu " .. tag .. ": never opened")
  return false
end
local function choose(n)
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

local function retireNo(tag, key)
  F.press("Start", 2); F.idle(60)
  if not F.check(tag .. ": the Pyramid Start menu offers Retire", F.selectStartIcon(USM_ICO_RETIRE)) then return false end
  F.idle(20)
  F.press("A", 2)
  -- The question must print first: the previous round left the same text and sMenu behind.
  local printing, up = false, false
  for _ = 1, 200 do if F.r32(S.sFirstTextPrinter) ~= 0 then printing = true; break end; F.idle(1) end
  for _ = 1, 400 do if printing and yesNoUp() then up = true; break end; F.idle(1) end
  F.idle(20)
  F.shot(tag .. "_question")
  if not F.check(tag .. ": Retire asks \"" .. QUESTION .. "\" with the box on NO", up and F.mcur() == 1,
    string.format("up=%s text=%s cursor=%d win=%d yesno=%d max=%d", tostring(up), text(), F.mcur(),
      F.r8(S.sMenu + S.Menu.windowId), F.r8(S.sYesNoWindowId), F.rs8(S.sMenu + S.Menu.maxCursorPos))) then return false end
  local x0, y0 = F.pos()
  F.press(key, 2)
  F.idle(150)
  F.shot(tag .. "_after_no")
  local open, sel, party, ow = usm() ~= nil, usmSelected(), inPartyMenu(), F.ow()
  local walked = F.step("Up") or F.step("Down")
  local x1, y1 = F.pos()
  F.L(string.format("  %s: after NO (%s): menu=%s selected=%s party=%s field=%s cb2=%08X", tag, key,
    tostring(open), tostring(sel), tostring(party), tostring(ow), F.cb2()))
  F.check(tag .. ": NO keeps the player on the field, with no party screen", ow and not party,
    string.format("cb2=%08X", F.cb2()))
  F.check(tag .. ": NO gives the Start menu back", open and usm() ~= nil)
  F.check(tag .. ": the reopened menu selects Retire", sel == USM_ICO_RETIRE, "selected=" .. tostring(sel))
  F.check(tag .. ": the player cannot walk under the menu", not walked and x1 == x0 and y1 == y0,
    string.format("from (%d,%d) to (%d,%d)", x0, y0, x1, y1))
  for _ = 1, 12 do
    if not usm() and hasControl() then break end
    if inPartyMenu() then F.press("B", 2); F.idle(90) else F.press("B", 2); F.idle(40) end
  end
  F.check(tag .. ": B closes the menu and the challenge goes on", not usm() and hasControl() and onFloor()
    and F.r8(S.gPartiesCount) == 3, where() .. " party=" .. F.r8(S.gPartiesCount))
  return true
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  for _, sp in ipairs(SPECIES) do giveMon(sp) end
  F.check("six Pokemon in the party", F.r8(S.gPartiesCount) == 6, "n=" .. F.r8(S.gPartiesCount))

  if not F.warpTo(0, 2, 6, 0, 2, 5, 0, 0, 0, FRONTIER, LOBBY, "pyramid lobby") then
    F.check("warped to the Pyramid lobby", false); F.finish(); return
  end
  if not F.ensureFree() then F.dismiss(10) end
  F.check("walked to the Pyramid attendant", F.route({ { 7, 14 }, { 7, 13 } }, "attendant"), where())
  F.face("Up")
  F.press("A", 2); F.idle(40)
  local took = menu(0, "take_challenge") and menu(0, "level_50")
  F.check("took the Lv. 50 Pyramid challenge", took)
  local chose = took and choose(3)
  F.check("chose three Pokemon", chose)
  F.check("agreed to save before the challenge", chose and menu(0, "save_before"))

  local arrived = false
  for i = 1, 8000 do
    if onFloor() and i % 60 == 0 and hasControl() then F.idle(60); arrived = true; break end
    if i % 40 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  F.check("reached the first Pyramid floor in control", arrived, where())
  if not arrived then F.finish(); return end

  if retireNo("no_with_a", "A") then retireNo("no_with_b", "B") end
  F.L("frames used: " .. emu.framecount())
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)

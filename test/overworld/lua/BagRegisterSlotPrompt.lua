-- The key item wheel's REGISTER prompt must be readable. With one key item already on SELECT, REGISTER
-- on another asks for a D-pad direction ("Press any key to register item in that slot.") in the
-- Bag's description window. The prompt was printed while the Use/Register/Cancel menu was still on
-- screen, so that menu covered most of it, and its three lines overflowed the two-line description
-- window, so "in that slot." was never drawn.
--
-- From a free hub with a Mach Bike, an Old Rod and a Good Rod in the Bag (setup), every key is real
-- input: the Bag opens from Start on Key Items; REGISTER on the Mach Bike takes slot Up with no
-- prompt; REGISTER on the Old Rod opens the prompt, and Right puts the rod in slot Right; REGISTER on
-- the Good Rod opens the prompt again, and B leaves the wheel as it was.
-- Oracle, at each prompt: no action menu window is open (gBagMenu->windowIds for the four menu
-- shapes are WINDOW_NONE), and the prompt has at most two lines, the description window's height.
-- The offset of windowIds is checked first against the open action menu, which must own one.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/BagRegisterSlotPrompt.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "BagRegisterSlotPrompt")

local HUB = 100
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local USM_ICO_BAG = 2
local POCKET_KEY = 4
local ITEM_MACH_BIKE, ITEM_OLD_ROD, ITEM_GOOD_ROD = 707, 709, 710
local ACTION_REGISTER = 2
local WINDOW_NONE = 0xFF
local MENU_WINDOWS = 4                    -- ITEMWIN_1x1, ITEMWIN_1x2, ITEMWIN_2x2, ITEMWIN_2x3
local DESCRIPTION_LINES = 2               -- sDefaultBagWindows[WIN_DESCRIPTION] is 4 tiles high

local function waitUntil(pred, frames)
  for _ = 1, (frames or 600) // 5 do if pred() then return true end; F.idle(5) end
  return pred()
end
local function freeOnField()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function inBag() return F.cb2() == (S.CB2_BagMenuRun & ~1) end
local function onItemList() return F.taskLive(S.Task_BagMenu_HandleInput) end
local function menuOpen()
  return F.taskLive(S.Task_ItemContext_MultipleRows) or F.taskLive(S.Task_ItemContext_SingleRow)
end
local function prompting() return F.taskLive(S.Task_RegisterUsingDpad) end
local function slot(i) return F.r16(F.sb1() + S.SaveBlock1.registeredItem + i * 2) end
local function slots() return string.format("Up=%d Right=%d Down=%d Left=%d", slot(0), slot(1), slot(2), slot(3)) end

local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 600 do F.idle(1); if F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING then break end end
end
local function addItem(id) runScript({ 0x44, id & 0xFF, id >> 8, 1, 0, 0x02 }) end

-- struct BagMenu: `u8 windowIds[ITEMWIN_COUNT]; u8 toSwapPos; u8 <bitfields>; u8 unused1[2]; u8
-- pocketScrollArrowsTask; u8 pocketSwitchArrowsTask; const u8 *contextMenuItemsPtr; u8
-- contextMenuItemsBuffer[4]; u8 contextMenuNumItems;`. The pointer is found as BagAfterTmMenu finds
-- it (a buffer-built menu points four bytes past itself); windowIds ends 6 bytes and an alignment pad
-- before it, ITEMWIN_COUNT (16) bytes long.
local ctxOff
local function bagBase() return F.r32(S.gBagMenu) end
local function findCtx()
  if ctxOff then return ctxOff end
  local base = bagBase()
  for o = 0x400, 0x1400, 4 do if F.r32(base + o) == base + o + 4 then ctxOff = o; break end end
  return ctxOff
end
local function windowIdsOff() return findCtx() - 0x18 end
local function menuWindows()
  local t, base = {}, bagBase() + windowIdsOff()
  for i = 0, MENU_WINDOWS - 1 do t[#t + 1] = F.r8(base + i) end
  return t
end
local function menuWindowsStr() return table.concat(menuWindows(), ",") end
local function noMenuWindow()
  for _, w in ipairs(menuWindows()) do if w ~= WINDOW_NONE then return false end end
  return true
end
local function promptLines()
  local lines, n = 1, 0
  for i = 0, 200 do
    local c = F.r8(S.gText_PressAnyDpadKey + i)
    if c == 0xFF then break end
    if c == 0xFE then lines = lines + 1 end
    n = n + 1
  end
  return lines, n
end

local function openBagOnKeyItems()
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_BAG) then return false end
  F.press("A", 2)
  if not (waitUntil(inBag, 300) and waitUntil(onItemList, 300)) then return false end
  F.idle(40)
  for _ = 1, 6 do
    if F.r8(S.gBagPosition + 5) == POCKET_KEY then break end
    F.press("Right", 2); F.idle(40)
  end
  waitUntil(onItemList, 120); F.idle(20)
  return F.r8(S.gBagPosition + 5) == POCKET_KEY
end
local function cursorIndex()
  return F.r16(S.gBagPosition + 8 + POCKET_KEY * 2) + F.r16(S.gBagPosition + 18 + POCKET_KEY * 2)
end
local function toItem(id)
  local want = F.keyItemSlot(id)
  for _ = 1, 40 do
    local c = cursorIndex()
    if c == want then break end
    F.press(c < want and "Down" or "Up", 2); F.idle(12)
  end
  F.idle(10)
  return want >= 0 and cursorIndex() == want
end
-- A on the item, then the cursor to REGISTER and A. Returns whether the action menu offered it.
local function chooseRegister(tag, id)
  F.check(tag .. ": the cursor reaches the item", toItem(id), "cursor " .. cursorIndex())
  F.press("A", 2)
  local opened = waitUntil(menuOpen, 200)
  F.idle(20)
  local base = bagBase() + findCtx()
  local ptr, n = F.r32(base), F.r8(base + 8)
  local at
  for i = 0, n - 1 do if F.r8(ptr + i) == ACTION_REGISTER then at = i end end
  if not F.check(tag .. ": the item's menu offers REGISTER", opened and at ~= nil, "rows " .. n) then return false end
  for _ = 1, 6 do
    if F.mcur() == at then break end
    F.press(F.mcur() < at and (at - F.mcur() >= 2 and "Down" or "Right") or (F.mcur() - at >= 2 and "Up" or "Left"), 2)
    F.idle(10)
  end
  F.press("A", 2); F.idle(40)
  return true
end
local function checkPrompt(tag)
  F.check(tag .. ": the D-pad prompt waits for a direction", waitUntil(prompting, 120), slots())
  F.idle(30)
  F.shot(tag:gsub(" ", "_") .. "_prompt")
  F.check(tag .. ": no action menu covers the prompt", noMenuWindow(), "menu windows " .. menuWindowsStr())
  local lines, len = promptLines()
  F.check(tag .. ": the prompt fits the two-line description window", lines <= DESCRIPTION_LINES,
    string.format("%d lines, %d bytes", lines, len))
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  for _, id in ipairs({ ITEM_MACH_BIKE, ITEM_OLD_ROD, ITEM_GOOD_ROD }) do addItem(id) end
  if not F.check("the Bag opens on Key Items", openBagOnKeyItems()) then F.finish(); return end

  -- The first registration needs no prompt; its open menu proves where windowIds is.
  F.check("mach: the cursor reaches the Mach Bike", toItem(ITEM_MACH_BIKE), "cursor " .. cursorIndex())
  F.press("A", 2)
  F.check("mach: the action menu opens", waitUntil(menuOpen, 200))
  F.idle(20)
  F.check("the open action menu owns a menu window (windowIds offset)", not noMenuWindow(),
    string.format("ctxOff=0x%X windows %s", findCtx() or -1, menuWindowsStr()))
  F.press("B", 2)
  F.check("mach: B closes the menu, no menu window left", waitUntil(onItemList, 200) and noMenuWindow(), menuWindowsStr())
  F.idle(20)
  if chooseRegister("mach", ITEM_MACH_BIKE) then
    F.check("mach: REGISTER with nothing registered takes slot Up", waitUntil(onItemList, 200) and slot(0) == ITEM_MACH_BIKE, slots())
  end

  if chooseRegister("old rod", ITEM_OLD_ROD) then
    checkPrompt("old rod")
    F.press("Right", 2)
    F.check("old rod: Right registers it to slot Right", waitUntil(onItemList, 200) and slot(1) == ITEM_OLD_ROD
      and slot(0) == ITEM_MACH_BIKE, slots())
    F.idle(20)
    F.check("old rod: back on the list with no menu window", noMenuWindow(), menuWindowsStr())
    F.shot("old_rod_registered")
  end

  if chooseRegister("good rod", ITEM_GOOD_ROD) then
    checkPrompt("good rod")
    F.press("B", 2)
    F.check("good rod: B at the prompt registers nothing", waitUntil(onItemList, 200) and slot(0) == ITEM_MACH_BIKE
      and slot(1) == ITEM_OLD_ROD and slot(2) == 0 and slot(3) == 0, slots())
    F.idle(20)
    F.check("good rod: back on the list with no menu window", noMenuWindow(), menuWindowsStr())
    F.shot("good_rod_cancelled")
  end

  for _ = 1, 20 do if freeOnField() then break end; F.press("B", 2); F.idle(25) end
  F.check("the Bag closes to a free field", freeOnField())
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)

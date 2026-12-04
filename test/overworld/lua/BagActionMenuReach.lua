-- Every row the Bag's item action menu draws must be reachable with the D-pad.
--
-- The action menu (src/swsh_item_menu.c, OpenContextMenu) is a 2x2 or 2x3 grid stored as a flat
-- list, with ACTION_DUMMY for an empty cell. Task_ItemContext_MultipleRows refuses to move the
-- cursor onto an ACTION_DUMMY cell, so a grid whose only paths to a row run through empty cells
-- leaves that row drawn but unreachable. Stress pass 14 (#1073) blanked GIVE on the TM/HM pocket
-- ({USE, GIVE / DUMMY, CANCEL} became {USE, DUMMY / DUMMY, CANCEL}), which left CANCEL diagonal to
-- USE with both cells between them empty.
--
-- Each case puts one item in its pocket, opens the Bag from the Start menu, opens the action menu
-- with A and walks the cursor depth-first with real D-pad presses (every move is undone with the
-- opposite press, so the walk is a true search of what the player can reach). The rows the menu
-- drew are read out of gBagMenu (contextMenuItemsPtr and contextMenuNumItems, found by probing,
-- not assumed), so the oracle is the menu's own row list. Then the cursor is driven onto CANCEL
-- and A must close the menu back to the item list with the item untouched.
--
-- The TM/HM cases run first, so every later pocket's menu is also checked for a row left stale in
-- the shared contextMenuItemsBuffer. The Key Items case plays REGISTER, so the reopened menu must
-- show DESELECT in that cell.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/BagActionMenuReach.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "BagActionMenuReach")

local HUB = 100
local CONTEXT_SHUTDOWN = 2
local USM_ICO_BAG = 2

-- src/swsh_item_menu.c action enum
local ACTION_NAMES = { [0] = "USE", "TOSS", "REGISTER", "GIVE", "CANCEL", "BATTLE_USE", "CHECK",
  "WALK", "DESELECT", "CHECK_TAG", "CONFIRM", "SHOW", "GIVE_FAVOR", "CONFIRM_QUIZ", "BY_NAME",
  "BY_TYPE", "BY_AMOUNT", "BY_INDEX", "-" }
local ACTION_CANCEL, ACTION_DESELECT, ACTION_DUMMY, ACTION_REGISTER = 4, 8, 18, 2

local POCKET_ITEMS, POCKET_BALLS, POCKET_TMS, POCKET_BERRIES, POCKET_KEY = 0, 1, 2, 3, 4
local ITEM_POKE_BALL, ITEM_POTION, ITEM_ORAN_BERRY = 1, 28, 520
local ITEM_TM06, ITEM_HM01, ITEM_BICYCLE = 587, 682, 706

local function freeOnField()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function inBag() return F.cb2() == (S.CB2_BagMenuRun & ~1) end
local function onItemList() return F.taskLive(S.Task_BagMenu_HandleInput) end
local function menuOpen()
  return F.taskLive(S.Task_ItemContext_MultipleRows) or F.taskLive(S.Task_ItemContext_SingleRow)
end
local function waitUntil(pred, frames)
  for _ = 1, (frames or 600) // 5 do if pred() then return true end; F.idle(5) end
  return pred()
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end

-- ------------------------------------------------------------------ pockets

local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride) end
local function qtyKey() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function setPocket(p, id, qty)
  local ptr, cap = pocketPtr(p), F.pocketCap(p)
  for s = 0, cap - 1 do F.w16(ptr + s * 4, 0); F.w16(ptr + s * 4 + 2, qtyKey()) end
  F.w16(ptr, id)
  F.w16(ptr + 2, qty ~ qtyKey())
end
local function slot0(p)
  local ptr = pocketPtr(p)
  return F.r16(ptr), F.r16(ptr + 2) ~ qtyKey()
end

local function openBag(pocket)
  F.w8(S.gBagPosition + 5, pocket)
  for p = 0, 4 do
    F.w16(S.gBagPosition + 8 + p * 2, 0)
    F.w16(S.gBagPosition + 18 + p * 2, 0)
  end
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_BAG) then return false end
  F.press("A", 2)
  if not waitUntil(inBag, 300) then return false end
  local ok = waitUntil(onItemList, 300)
  F.idle(60)
  return ok
end
local function leaveBag(tag)
  for _ = 1, 40 do
    if freeOnField() then return true end
    F.press("B", 2); F.idle(25)
  end
  F.shot((tag or "x") .. "_stuck")
  return freeOnField()
end

-- ------------------------------------------------------------------ action menu rows

-- struct BagMenu holds `const u8 *contextMenuItemsPtr; u8 contextMenuItemsBuffer[4]; u8
-- contextMenuNumItems;`. Find the pointer's offset once, from a menu that is built in the buffer
-- (the pointer then holds the address four bytes past itself), and read through it afterwards.
local ctxOff
local function bagMenu() return F.r32(S.gBagMenu) end
local function probeCtxOff()
  local base = bagMenu()
  for o = 0x400, 0x1400, 4 do
    if F.r32(base + o) == base + o + 4 then return o end
  end
end
local function rows()
  local base = bagMenu()
  local ptr, n = F.r32(base + ctxOff), F.r8(base + ctxOff + 8)
  local t = {}
  for i = 0, n - 1 do t[i] = F.r8(ptr + i) end
  return t, n
end
local function describe(t, n)
  local s = {}
  for i = 0, n - 1 do s[#s + 1] = ACTION_NAMES[t[i]] or tostring(t[i]) end
  return table.concat(s, " ")
end

local INVERSE = { Up = "Down", Down = "Up", Left = "Right", Right = "Left" }
-- Depth-first walk of the cursor with real presses. A move that changes the cursor is undone with
-- the opposite press, which must bring it back (the grid moves are symmetric), so every position
-- the player can reach from the opening one is visited.
local function reachable(tag)
  local seen, ok = {}, true
  local function walk(pos, depth)
    seen[pos] = true
    if depth > 8 then return end
    for _, d in ipairs({ "Right", "Down", "Left", "Up" }) do
      F.press(d, 2); F.idle(8)
      local now = F.mcur()
      if now ~= pos then
        if not seen[now] then walk(now, depth + 1) end
        F.press(INVERSE[d], 2); F.idle(8)
        if F.mcur() ~= pos then
          ok = false
          F.L(string.format("    %s: %s from %d then back left the cursor on %d", tag, d, pos, F.mcur()))
          return
        end
      end
    end
  end
  walk(F.mcur(), 0)
  return seen, ok
end

-- Drive the cursor to `target` by a breadth-first route over the cells the walk proved reachable.
local function driveTo(target, seen)
  for _ = 1, 12 do
    local here = F.mcur()
    if here == target then return true end
    local moved = false
    for _, d in ipairs({ "Down", "Right", "Up", "Left" }) do
      F.press(d, 2); F.idle(8)
      local now = F.mcur()
      if now ~= here then
        local closer = math.abs(now - target) < math.abs(here - target)
        if closer then moved = true; break end
        F.press(INVERSE[d], 2); F.idle(8)
      end
    end
    if not moved then return F.mcur() == target end
  end
  return F.mcur() == target
end

-- One case: open the action menu on the pocket's only item, prove every drawn row is reachable,
-- then CANCEL from its own cell and check the item is untouched.
local function actionMenu(c)
  F.L("== " .. c.tag)
  setPocket(c.pocket, c.item, c.qty or 1)
  if not F.check(c.tag .. ": the Bag opens on the item list", openBag(c.pocket)) then leaveBag(c.tag); return end
  F.press("A", 2)
  if not F.check(c.tag .. ": A opens the action menu", waitUntil(menuOpen, 200)) then
    local live = {}
    for i = 0, S.Task.count - 1 do
      local t = S.gTasks + i * S.Task.stride
      if F.r8(t + S.Task.isActive) ~= 0 then live[#live + 1] = string.format("%08X", F.r32(t + S.Task.func)) end
    end
    F.L(string.format("    tasks %s; multi=%08X single=%08X", table.concat(live, " "),
      S.Task_ItemContext_MultipleRows or 0, S.Task_ItemContext_SingleRow or 0))
    F.shot(c.tag .. "_nomenu")
    leaveBag(c.tag); return
  end
  F.idle(20)
  F.check(c.tag .. ": the menu is for the intended item", F.r16(S.gSpecialVar_ItemId) == c.item,
    "item=" .. F.r16(S.gSpecialVar_ItemId))
  ctxOff = ctxOff or probeCtxOff()
  if not F.check(c.tag .. ": located the action menu's row list", ctxOff ~= nil) then leaveBag(c.tag); return end
  local t, n = rows()
  F.L(string.format("    %s rows: %s (opens on %d)", c.tag, describe(t, n), F.mcur()))
  F.shot(c.tag .. "_menu")
  if c.expect then
    F.check(c.tag .. ": the menu draws " .. c.expect, describe(t, n) == c.expect, describe(t, n))
  end

  local seen, symmetric = reachable(c.tag)
  F.check(c.tag .. ": every cursor move can be undone", symmetric)
  local cancelAt
  for i = 0, n - 1 do
    if t[i] ~= ACTION_DUMMY then
      F.check(string.format("%s: row %d (%s) is reachable with the D-pad", c.tag, i, ACTION_NAMES[t[i]]),
        seen[i] == true)
    end
    if t[i] == ACTION_CANCEL then cancelAt = i end
  end
  F.check(c.tag .. ": the menu offers CANCEL", cancelAt ~= nil)

  if cancelAt and seen[cancelAt] then
    F.check(c.tag .. ": the cursor reaches CANCEL", driveTo(cancelAt, seen), "cursor " .. F.mcur())
    F.shot(c.tag .. "_on_cancel")
    F.press("A", 2)
    F.check(c.tag .. ": A on CANCEL returns to the item list", waitUntil(onItemList, 200))
  else
    F.press("B", 2)
    F.check(c.tag .. ": B returns to the item list", waitUntil(onItemList, 200))
  end
  local id, qty = slot0(c.pocket)
  F.check(c.tag .. ": the item is untouched", id == c.item and qty == (c.qty or 1),
    string.format("id=%d qty=%d", id, qty))
  if c.after then c.after() end
  F.check(c.tag .. ": the Bag closes to a free field", leaveBag(c.tag))
  F.check(c.tag .. ": no crash screen", not F.crashScreen())
end

-- REGISTER from the Key Items menu with real input, then reopen: the cell must read DESELECT.
local function registerBike()
  F.L("== key_register")
  if not F.check("key_register: the Bag opens", openBag(POCKET_KEY)) then leaveBag("key_register"); return end
  F.press("A", 2)
  if not F.check("key_register: A opens the action menu", waitUntil(menuOpen, 200)) then leaveBag("key_register"); return end
  F.idle(20)
  local t = rows()
  local regAt
  for i, a in pairs(t) do if a == ACTION_REGISTER then regAt = i end end
  if not F.check("key_register: the menu offers REGISTER", regAt ~= nil) then leaveBag("key_register"); return end
  F.check("key_register: the cursor reaches REGISTER", driveTo(regAt), "cursor " .. F.mcur())
  F.press("A", 2); F.idle(60)
  for _ = 1, 10 do
    if onItemList() then break end
    F.press("A", 2); F.idle(30)
  end
  F.check("key_register: back on the item list after REGISTER", waitUntil(onItemList, 200))
  F.press("A", 2)
  F.check("key_register: A reopens the action menu", waitUntil(menuOpen, 200))
  F.idle(20)
  local t2, n2 = rows()
  F.L("    key_register rows: " .. describe(t2, n2))
  F.shot("key_register_menu")
  F.check("key_register: the reopened menu shows DESELECT where REGISTER was", t2[regAt] == ACTION_DESELECT,
    describe(t2, n2))
  F.press("B", 2)
  F.check("key_register: B returns to the item list", waitUntil(onItemList, 200))
  F.check("key_register: the Bag closes to a free field", leaveBag("key_register"))
end

local CASES = {
  { tag = "tm", pocket = POCKET_TMS, item = ITEM_TM06 },
  { tag = "hm", pocket = POCKET_TMS, item = ITEM_HM01 },
  { tag = "items", pocket = POCKET_ITEMS, item = ITEM_POTION, qty = 3, expect = "USE GIVE TOSS CANCEL" },
  { tag = "balls", pocket = POCKET_BALLS, item = ITEM_POKE_BALL, qty = 5, expect = "GIVE - TOSS CANCEL" },
  { tag = "berries", pocket = POCKET_BERRIES, item = ITEM_ORAN_BERRY, qty = 2 },
  { tag = "key", pocket = POCKET_KEY, item = ITEM_BICYCLE, expect = "USE REGISTER - CANCEL" },
}

F.run(function()
  if not F.check("boots to the hub", F.boot(HUB)) then F.finish(); return end
  instantText()
  F.idle(30)
  for _, c in ipairs(CASES) do actionMenu(c) end
  registerBike()
  -- The TM menu once more, after every other pocket has written the shared buffer.
  actionMenu({ tag = "tm_again", pocket = POCKET_TMS, item = ITEM_TM06 })
  F.check("the field is walkable at the end", F.ensureFree())
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)

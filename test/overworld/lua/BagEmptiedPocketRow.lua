-- Emptying a Bag pocket by selling or giving its last stack leaves no ghost row.
--
-- At a mart's SELL, the Bag rebuilds its item list as soon as "Turned over the Nugget and received
-- ¥5,000." has printed, before the player presses A. When that sale empties the pocket, the rebuilt
-- list has no rows, but on master the cursor bar and the Nugget's icon stay on the empty first row
-- for as long as the message is up. They go only when A closes the message, because only that path
-- hides an empty pocket's cursor and icon. Tossing the last stack hides them at once.
--
-- Giving the last berry of the Berries pocket from the Bag's party column closes the column on an
-- empty pocket, but on master the cursor and its bar stay on the empty first row and the given
-- berry's description stays under them, until the player changes pocket.
--
-- By real input in the hub: the mart clerk, SELL, the only Nugget in the Items pocket, Yes. Oracle:
-- the list's first row on screen while the sale message waits must equal the same row once the
-- message is closed. Control: the row before the sale, with the Nugget on it, differs from the row
-- after it, so the compared box does cover the cursor bar and the icon. A second sale, of a whole
-- Nugget stack with a Potion below it, must show the Potion's row under the message as before. For
-- the give (Start, BAG, Berries, A, Give, the party's Bulbasaur): the first row and the description
-- after the column closes must equal the same boxes once the pocket is left and opened again, which
-- is how the Bag draws an empty pocket.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/BagEmptiedPocketRow.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "BagEmptiedPocketRow")

local HUB_GROUP = 100
local CONTEXT_SHUTDOWN = 2
local POCKET_ITEMS, POCKET_BERRIES = 0, 3
local USM_ICO_BAG = 2
local MON = S.Pokemon.size
local ITEM_PECHA_BERRY = 516
local SPECIES_BULBASAUR, MOVE_TACKLE = 1, 33
-- The description box under the list.
local DESC_X0, DESC_X1, DESC_Y0, DESC_Y1 = 80, 236, 128, 158
local ITEM_POTION, ITEM_NUGGET = 28, 135
local BAGPOS_POCKET, BAGPOS_CURSOR, BAGPOS_SCROLL = 5, 8, 18
-- The item list's first row, from the item icon to the scroll bar (screen pixels): the bar and the
-- icon. Left of it the cursor sways and the Bag's background drifts.
local ROW_X0, ROW_X1, ROW_Y0, ROW_Y1 = 90, 230, 27, 46

local function key32() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) end
local function key16() return key32() & 0xFFFF end
local function money() return F.r32(F.sb1() + S.SaveBlock1.money) ~ key32() end
local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ key32()) end
local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride) end
local function setSlot(p, s, id, n) local ptr = pocketPtr(p); F.w16(ptr + s * 4, id); F.w16(ptr + s * 4 + 2, n ~ key16()) end
local function clearPocket(p)
  local ptr, cap = pocketPtr(p), F.pocketCap(p)
  for s = 0, cap - 1 do F.w16(ptr + s * 4, 0); F.w16(ptr + s * 4 + 2, key16()) end
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function findTask(fn)
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & ~1) == (fn & ~1) then return a end
  end
end
local function pump(pred, key, frames, every)
  for i = 1, frames do
    if pred() then return true end
    if F.reportCrash("pump") then return false end
    if key and i % (every or 20) == 0 then F.press(key, 2) else F.idle(1) end
  end
  return pred()
end
local function tap(k, n) F.press(k, 2); F.idle(n or 10) end
local function rowPixels()
  local img, t = client.screenshotImage(), {}
  for y = ROW_Y0, ROW_Y1 do for x = ROW_X0, ROW_X1 do t[#t + 1] = img:getPixel(x, y) & 0xFFFFFF end end
  return t
end
local function rowAndDescPixels()
  local img, t = client.screenshotImage(), {}
  for y = ROW_Y0, ROW_Y1 do for x = ROW_X0, ROW_X1 do t[#t + 1] = img:getPixel(x, y) & 0xFFFFFF end end
  for y = DESC_Y0, DESC_Y1 do for x = DESC_X0, DESC_X1 do t[#t + 1] = img:getPixel(x, y) & 0xFFFFFF end end
  return t
end
local function differing(a, b)
  local n = 0
  for i = 1, #a do if a[i] ~= b[i] then n = n + 1 end end
  return n
end

-- Opens SELL at the hub mart with the Items pocket on its first row; returns true in the Bag.
local function openSell(tag)
  if not F.leg(2, 4) or not F.leg(2, 7) then return F.check(tag .. ": walked to the clerk", false) end
  F.face("Left")
  F.w32(S.sMartInfo + 12, 0)
  if not F.check(tag .. ": the mart menu opens", pump(function() return findTask(S.Task_ShopMenu) ~= nil end, "A", 600, 30)) then return false end
  F.idle(20)
  F.w8(S.gBagPosition + BAGPOS_POCKET, POCKET_ITEMS)
  F.w16(S.gBagPosition + BAGPOS_CURSOR, 0)
  F.w16(S.gBagPosition + BAGPOS_SCROLL, 0)
  tap("Down", 12); tap("A")
  if not F.check(tag .. ": SELL opens the Bag", pump(function() return F.cb2() == (S.CB2_Bag & ~1) end, nil, 400)) then return false end
  F.idle(90)
  return true
end

-- Sells the stack on the first row (one Nugget, or a stack sold whole with Down on the count).
local function sellFirstRow(tag, whole)
  local before = money()
  tap("A", 40)
  if whole then tap("Down", 12); tap("A", 40) end
  tap("A", 40)                                    -- Yes to "I can pay ..."
  if not F.check(tag .. ": the sale is paid", pump(function() return money() > before end, nil, 300), money()) then return nil end
  F.idle(60)
  F.shot(tag .. "_message")
  return rowPixels()
end

local function leave(tag)
  for i = 1, 900 do
    if hasControl() then break end
    if i % 20 == 0 then F.press("B", 2) else F.idle(1) end
  end
  F.check(tag .. ": control returns on the field", hasControl())
end

-- ---- the give from the party column ----------------------------------------------------------------
local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function createBulbasaur()
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, SPECIES_BULBASAUR); le16(b, 20)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  le16(b, MOVE_TACKLE); le16(b, 0); le16(b, 0); le16(b, 0)
  b[#b + 1] = 0x02
  for i, v in ipairs(b) do F.w8(SCRIPT_BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0); F.w8(S.sGlobalScriptContext + 1, 1); F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
  for _ = 1, 200 do F.idle(4); if hasControl() then break end end
  F.idle(20)
end
local function inBag() return F.cb2() == (S.CB2_BagMenuRun & ~1) end
local function fading() return (F.r32(S.gPaletteFade + S.PaletteFade.activeWord) & 0x80000000) ~= 0 end
local function onList() return F.taskLive(S.Task_BagMenu_HandleInput) and not fading() end
local function onMenu() return F.taskLive(S.Task_ItemContext_MultipleRows) or F.taskLive(S.Task_ItemContext_SingleRow) end
local function onColumn() return F.taskLive(S.Task_BagMenu_PartyInput) end
local function waitFor(pred, n) for _ = 1, n or 300 do if pred() then F.idle(12); return true end; F.idle(2) end; return false end
local function bagPocket() return F.r8(S.gBagPosition + BAGPOS_POCKET) end
local function switchPocket(key)
  local before = bagPocket()
  tap(key, 10)
  for _ = 1, 80 do if bagPocket() ~= before then break end; F.idle(3) end
  waitFor(onList); F.idle(30)
end

local function giveLastBerry()
  clearPocket(POCKET_BERRIES)
  setSlot(POCKET_BERRIES, 0, ITEM_PECHA_BERRY, 1)
  for off = 0, 6 * MON - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
  createBulbasaur()
  F.w8(S.gBagPosition + BAGPOS_POCKET, POCKET_BERRIES)
  F.w16(S.gBagPosition + BAGPOS_CURSOR + POCKET_BERRIES * 2, 0)
  F.w16(S.gBagPosition + BAGPOS_SCROLL + POCKET_BERRIES * 2, 0)
  F.press("Start", 2); F.idle(60)
  if not F.check("give: the Start menu's BAG", F.selectStartIcon(USM_ICO_BAG)) then return end
  F.press("A", 2)
  for _ = 1, 200 do if inBag() then break end; F.idle(2) end
  if not F.check("give: the Bag opens on Berries", inBag() and waitFor(onList) and bagPocket() == POCKET_BERRIES,
    "pocket=" .. bagPocket()) then return end
  F.idle(30)
  local listed = rowAndDescPixels()
  F.shot("give_listed")
  tap("A", 4)
  if not F.check("give: A opens the item menu", waitFor(onMenu)) then return end
  F.idle(20); tap("Right", 16)
  tap("A", 4)
  if not F.check("give: Give opens the party column", waitFor(onColumn)) then return end
  tap("A", 30)
  for _ = 1, 30 do F.idle(30); if onList() or onColumn() then break end; tap("A", 4) end
  F.idle(40)
  F.check("give: the berry left the Bag and the column closed", onList() and F.r16(pocketPtr(POCKET_BERRIES)) == 0)
  F.shot("give_closed")
  local closed = rowAndDescPixels()
  switchPocket("Right"); switchPocket("Left")
  F.check("give: back on Berries", bagPocket() == POCKET_BERRIES, "pocket=" .. bagPocket())
  F.shot("give_reopened")
  local reopened = rowAndDescPixels()
  F.check("give: control, the berry's row and description differ from the empty pocket's",
    differing(listed, reopened) > 40, "pixels differing=" .. differing(listed, reopened))
  F.check("give: after the column closes, the emptied pocket shows no cursor bar or old description",
    differing(closed, reopened) == 0, "pixels differing=" .. differing(closed, reopened))
  for _ = 1, 30 do
    if not inBag() and hasControl() then break end
    F.press("B", 2); F.idle(30)
  end
  F.check("give: control returns on the field", hasControl())
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  instantText()
  F.ensureFree()

  -- 1. The only stack in the pocket.
  clearPocket(POCKET_ITEMS)
  setSlot(POCKET_ITEMS, 0, ITEM_NUGGET, 1)
  setMoney(1000)
  if openSell("last") then
    local listed = rowPixels()
    F.shot("last_listed")
    local during = sellFirstRow("last", false)
    if during then
      tap("A", 60)
      F.shot("last_closed")
      local after = rowPixels()
      F.check("last: control, the Nugget's row differs from the emptied pocket's", differing(listed, after) > 40,
        "pixels differing=" .. differing(listed, after))
      F.check("last: under the sale message the emptied row shows no cursor bar or icon",
        differing(during, after) == 0, "pixels differing=" .. differing(during, after))
    end
    leave("last")
  end

  -- 2. A whole stack with another below it: the next item takes the row, as before.
  clearPocket(POCKET_ITEMS)
  setSlot(POCKET_ITEMS, 0, ITEM_NUGGET, 5)
  setSlot(POCKET_ITEMS, 1, ITEM_POTION, 1)
  setMoney(1000)
  if openSell("next") then
    local during = sellFirstRow("next", true)
    if during then
      tap("A", 60)
      F.shot("next_closed")
      local after = rowPixels()
      F.check("next: under the sale message the Potion already has the row", differing(during, after) == 0,
        "pixels differing=" .. differing(during, after))
    end
    leave("next")
  end

  -- 3. The last berry given from the Bag's party column.
  giveLastBerry()

  F.check("no crash screen", not F.crashScreen())
  F.L(string.format("  %d frames", emu.framecount()))
  F.finish()
end)

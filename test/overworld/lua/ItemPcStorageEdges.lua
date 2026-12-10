-- The item PC (PLAYER's PC -> ITEM STORAGE) at its quantity and capacity edges, driven with real
-- input: walking to the bedroom PC, the PC's own menus, the list, the "how many" roller and the
-- toss Yes/No. The bag and the PC are seeded in RAM; every verdict is read back from RAM.
--
-- Why this suite exists: #24 grew the item PC from 50 slots to 150 and the Items pocket from 30 to
-- 60, and VerifyBagLayout pins those sizes in the save block -- but nothing ever drove the storage
-- screen itself. The withdraw/toss roller, the three refusals (bag full, PC full, key item) and the
-- PC's own Sort Items had no runtime coverage at all, so a stack that silently vanished between
-- the PC and the bag would have passed every gate in the tree.
--
-- The four ItemStorage task functions are how a scenario knows where it is: the list, the roller,
-- the post-action message and an error message all run inside CB2_Overworld with no callback
-- change, so nothing on screen distinguishes them from outside.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/ItemPcStorageEdges.lua <rom>
-- PW_ITEMPC_ONLY=<text> (runner --env) runs only the scenarios whose tag contains <text>.

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "ItemPcStorageEdges")

local HUB_GROUP = 100
local ONLY = os.getenv("PW_ITEMPC_ONLY")

-- Littleroot, Brendan's house 2F. The bedroom PC is at (0,1) and is used from (0,2) facing Up;
-- warp 0 is a non-animated door, so the engine steps the player off it to (7,2). The script is
-- MALE-gated, so the gender is seeded before the warp (VerifyBedroomPC does the same).
local BEDROOM = { grp = 1, map = 1, warp = 0, land = { 7, 2 }, stand = { 0, 2 } }
local MALE = 0

-- src/player_pc.c menu rows.
local PC_ITEMSTORAGE = 0
local MENU_WITHDRAW, MENU_DEPOSIT, MENU_TOSS, MENU_SORT, MENU_EXIT = 0, 1, 2, 3, 4

local PC_ITEMS_COUNT = 150          -- include/constants/items.h, pinned by VerifyBagLayout
local MAX_BAG_ITEM_CAPACITY = 999
local POCKET_ITEMS, POCKET_KEY = 0, 4

local ITEM_POTION, ITEM_SUPER_POTION, ITEM_REPEL, ITEM_ANTIDOTE = 28, 29, 114, 43
local ITEM_TOWN_MAP = 713

-- src/player_pc.c task data; the storage screen reuses one task for every state.
local tQuantity, tInTossMenu = 2, 3
-- src/swsh_item_menu.c's bag tasks keep their running quantity in data[8] (tItemCount), which the
-- deposit roller shares with the sell and toss rollers.
local BAG_tItemCount = 8
-- gBagPosition fields (shared with EconomyStress's sell driver).
local BAGPOS_POCKET, BAGPOS_CURSOR, BAGPOS_SCROLL = 5, 8, 18

-- ---- RAM -------------------------------------------------------------------------------------
local function key16() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end

local function bagPocket(p)
  return F.r32(S.gBagPockets + p * S.BagPocket.stride), F.pocketCap(p)
end

-- Total quantity of an item across the bag (bag quantities are XORed with the key; the item id is
-- plaintext, which is why a RAM read compares against the same value checkitem does).
local function bagQty(id)
  local n = 0
  for p = 0, 4 do
    local ptr, cap = bagPocket(p)
    if ptr >= 0x02000000 and ptr < 0x02040000 then
      for s = 0, cap - 1 do
        if F.r16(ptr + s * 4) == id then n = n + (F.r16(ptr + s * 4 + 2) ~ key16()) end
      end
    end
  end
  return n
end

local function clearBagPocket(p)
  local ptr, cap = bagPocket(p)
  for s = 0, cap - 1 do F.w16(ptr + s * 4, 0); F.w16(ptr + s * 4 + 2, key16()) end
end

local function setBagSlot(p, s, id, n)
  local ptr = bagPocket(p)
  F.w16(ptr + s * 4, id); F.w16(ptr + s * 4 + 2, n ~ key16())
end

-- The PC's slots are the same ItemSlot shape but are stored in the CLEAR (BagPocket_GetSlotDataPC,
-- src/item.c) -- only the bag XORs the quantity.
local function pcAddr(i) return F.sb1() + S.SaveBlock1.pcItems + i * 4 end
local function pcId(i) return F.r16(pcAddr(i)) end
local function pcQty(i) return F.r16(pcAddr(i) + 2) end
local function setPcSlot(i, id, n) F.w16(pcAddr(i), id); F.w16(pcAddr(i) + 2, n) end
local function clearPc() for i = 0, PC_ITEMS_COUNT - 1 do setPcSlot(i, 0, 0) end end

local function pcUsed()
  local n = 0
  for i = 0, PC_ITEMS_COUNT - 1 do if pcId(i) ~= 0 then n = n + 1 end end
  return n
end

local function pcTotal(id)
  local n = 0
  for i = 0, PC_ITEMS_COUNT - 1 do if pcId(i) == id then n = n + pcQty(i) end end
  return n
end

local function pcDump(limit)
  local t = {}
  for i = 0, (limit or PC_ITEMS_COUNT) - 1 do
    if pcId(i) ~= 0 then t[#t + 1] = string.format("%d:%dx%d", i, pcId(i), pcQty(i)) end
  end
  return table.concat(t, " ")
end

local function findTask(fn)
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & ~1) == (fn & ~1) then return a end
  end
  return nil
end
local function taskData(a, i) return F.rs16(a + S.Task.data + i * 2) end

local function listUp()   return findTask(S.ItemStorage_ProcessInput) ~= nil end
local function rollerUp() return findTask(S.ItemStorage_HandleQuantityRolling) ~= nil end
local function doneUp()   return findTask(S.ItemStorage_HandleRemoveItem) ~= nil end
local function errUp()    return findTask(S.ItemStorage_HandleErrorMessageInput) ~= nil end
local function storageMenuUp() return findTask(S.ItemStorageMenuProcessInput) ~= nil end
local function depositRollerUp() return findTask(S.Task_ChooseHowManyToDeposit) ~= nil end
local function depositErrUp() return findTask(S.WaitDepositErrorMessage) ~= nil end
local function inBag() return F.cb2() == (S.CB2_BagMenuRun & ~1) end

local function rollerCount()
  local a = findTask(S.ItemStorage_HandleQuantityRolling)
  return a and taskData(a, tQuantity) or -1
end
local function depositCount()
  local a = findTask(S.Task_ChooseHowManyToDeposit)
  return a and taskData(a, BAG_tItemCount) or -1
end
-- struct PlayerPCItemPageStruct (include/player_pc.h): u16 cursorPos, u16 itemsAbove,
-- u8 pageItems, u8 count. `count` is the list's row total, so it is the slot count plus CANCEL.
local function listRows() return F.r8(S.gPlayerPCItemPageInfo + 5) end

local function state()
  return string.format("cb2=%08X list=%s roll=%s done=%s err=%s menu=%s bag=%s",
    F.cb2(), tostring(listUp()), tostring(rollerUp()), tostring(doneUp()), tostring(errUp()),
    tostring(storageMenuUp()), tostring(inBag()))
end

-- Wait up to `frames` for pred, pressing `key` every `every` frames (nil key: just wait).
local function pump(pred, key, frames, every)
  for i = 1, frames or 600 do
    if pred() then return true end
    if F.reportCrash("pump") then return false end
    if key and i % (every or 20) == 0 then F.press(key, 2) else F.idle(1) end
  end
  return pred()
end

local function tap(k, n) F.press(k, 2); F.idle(n or 12) end
-- GBA charset to ASCII, enough for the PC's own lines.
local function textAt(a)
  local out = {}
  for i = 0, 99 do
    local c = F.r8(a + i)
    if c == 0xFF then break end
    if c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c == 0x00 or c == 0xFE then out[#out + 1] = " "
    elseif c == 0xAD then out[#out + 1] = "."
    end
  end
  return table.concat(out)
end

-- ---- driving the PC ---------------------------------------------------------------------------

-- sMenu is a STATIC and keeps the last menu's fields, so a PC that silently never opened would
-- report the previous menu's row count. Poison, then wait for the game to overwrite it.
local POISON = 0x7F
local function poisonMenu()
  F.w8(S.sMenu + S.Menu.maxCursorPos, POISON)
  F.w8(S.sMenu + S.Menu.windowId, 0xFF)
end
local function menuReady() return F.rs8(S.sMenu + S.Menu.maxCursorPos) ~= POISON end

-- The PC's top menu runs Menu_ProcessInputNoWrap, which CLAMPS at maxCursorPos: a cursor driven
-- past the last row can never come back, so drive downward only and read sMenu.cursorPos.
local function cursorTo(row, budget)
  for _ = 1, (budget or 10) do
    if F.mcur() == row then return true end
    tap("Down")
  end
  return F.mcur() == row
end

-- The deposit Bag opens on gBagPosition's saved pocket and row, so seeding it BEFORE the Bag
-- opens is what puts the cursor on the slot a scenario means to deposit. Writing it while the
-- Bag is already up changes nothing: the ListMenu has already been built.
local function bagCursorTo(p)
  F.w8(S.gBagPosition + BAGPOS_POCKET, p)
  F.w16(S.gBagPosition + BAGPOS_CURSOR + p * 2, 0)
  F.w16(S.gBagPosition + BAGPOS_SCROLL + p * 2, 0)
end

local function drainToField()
  for _ = 1, 40 do F.press("B", 3); F.idle(20) end
  local free = F.ensureFree()
  F.idle(20)
  return free
end

-- Open the bedroom PC and pick ITEM STORAGE, then the storage sub-menu row. The script runs the
-- PC turn-on effect and a msgbox before the menu exists, so press-then-poll: a fixed delay between
-- two A presses either eats the second press or selects a row by accident.
local function openStorage(row)
  if not F.leg(BEDROOM.stand[1], BEDROOM.stand[2]) then return false, "could not reach the PC tile" end
  F.face("Up")
  poisonMenu()
  local opened = false
  for _ = 1, 6 do
    F.press("A", 2)
    for _ = 1, 150 do
      if menuReady() then opened = true; break end
      F.idle(1)
    end
    if opened then break end
  end
  if not opened then return false, "the PC menu never opened: " .. state() end
  F.idle(25)
  if not cursorTo(PC_ITEMSTORAGE) then return false, "cursor never reached ITEM STORAGE" end
  tap("A", 40)
  if not pump(storageMenuUp, nil, 400) then return false, "the storage menu never opened: " .. state() end
  F.idle(25)
  if not cursorTo(row) then return false, "cursor never reached storage row " .. row end
  tap("A", 40)
  return true
end

-- WITHDRAW / TOSS open a list; A on its top row starts the action (and the roller when the slot
-- holds more than one).
local function enterList(row)
  local ok, err = openStorage(row)
  if not ok then return false, err end
  if not pump(listUp, nil, 500) then return false, "the item list never opened: " .. state() end
  F.idle(30)
  return true
end

local function leavePc()
  for _ = 1, 60 do
    if F.ow() and not listUp() and not rollerUp() and not storageMenuUp() and not inBag()
      and F.r8(S.sLockFieldControls) == 0 then break end
    F.press("B", 2); F.idle(18)
  end
  return drainToField()
end

local function scenario(tag, body)
  if ONLY and not tag:find(ONLY, 1, true) then return end
  F.L("== " .. tag .. " ==")
  local ok, err = pcall(body)
  if not ok then F.check(tag .. ": scenario ran", false, tostring(err)) end
  F.check(tag .. ": no crash screen", not F.crashScreen(), state())
  leavePc()
end

-- Fill a pocket or the PC the way EconomyStress fills the Ball pocket: one real item of that
-- pocket repeated across every slot. A made-up spread of ids would put Balls and Berries in the
-- Items pocket, which no game path can produce and which the list would draw wrong.
local function fillBagItemsPocket()
  local _, cap = bagPocket(POCKET_ITEMS)
  setBagSlot(POCKET_ITEMS, 0, ITEM_POTION, MAX_BAG_ITEM_CAPACITY)
  for s = 1, cap - 1 do setBagSlot(POCKET_ITEMS, s, ITEM_SUPER_POTION, MAX_BAG_ITEM_CAPACITY) end
  return cap
end

-- ---- scenarios ---------------------------------------------------------------------------------

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end

  F.w8(F.sb2() + S.SaveBlock2.playerGender, MALE)
  if not F.warpTo(0, 0, 1, 0, 0, 1, 0, 0, 0, BEDROOM.grp, BEDROOM.map, "bedroom") then
    F.check("reach the bedroom PC", false, "warp failed"); F.finish(); return
  end
  F.idle(120)
  local x, y = F.pos()
  if not F.check("landed beside the bedroom PC", x == BEDROOM.land[1] and y == BEDROOM.land[2],
    string.format("(%d,%d)", x, y)) then F.finish(); return end

  -- 1. The withdraw roller: it opens at 1, wraps to the slot's own quantity and back, steps by ten
  --    sideways, and hands over exactly what it shows.
  scenario("withdraw roller", function()
    clearBagPocket(POCKET_ITEMS)
    clearPc()
    setPcSlot(0, ITEM_POTION, MAX_BAG_ITEM_CAPACITY)
    local ok, err = enterList(MENU_WITHDRAW)
    if not F.check("withdraw roller: the item list opens", ok, tostring(err)) then return end
    F.check("withdraw roller: the list has the slot plus CANCEL", listRows() == 2, "rows=" .. listRows())
    tap("A", 30)
    if not F.check("withdraw roller: the how-many roller opens", pump(rollerUp, nil, 300), state()) then return end
    F.check("withdraw roller: opens at 1", rollerCount() == 1, "count=" .. rollerCount())
    tap("Down"); F.check("withdraw roller: Down at 1 wraps to the whole stack", rollerCount() == 999,
      "count=" .. rollerCount())
    F.shot("roller_999")
    tap("Up"); F.check("withdraw roller: Up at the top wraps to 1", rollerCount() == 1, "count=" .. rollerCount())
    tap("Right"); F.check("withdraw roller: Right steps by ten", rollerCount() == 11, "count=" .. rollerCount())
    tap("Left"); F.check("withdraw roller: Left steps back", rollerCount() == 1, "count=" .. rollerCount())
    tap("Down")
    tap("A", 30)
    F.check("withdraw roller: the withdrawal reports back", pump(doneUp, nil, 300), state())
    F.shot("withdrew_999")
    tap("A", 40)
    pump(listUp, nil, 300)
    F.check("withdraw roller: all 999 reached the Bag", bagQty(ITEM_POTION) == 999, "bag=" .. bagQty(ITEM_POTION))
    F.check("withdraw roller: the PC slot is empty", pcUsed() == 0, "pc=[" .. pcDump(8) .. "]")
    F.check("withdraw roller: the list is down to CANCEL", listRows() == 1, "rows=" .. listRows())
  end)

  -- 2. A withdrawal the Bag cannot take must be refused with the PC untouched. Every Items slot is
  --    used and the Potion stack in it is already at the per-slot cap, so there is nowhere to put
  --    one more.
  scenario("withdraw into a full pocket", function()
    clearBagPocket(POCKET_ITEMS)
    clearPc()
    local cap = fillBagItemsPocket()
    setPcSlot(0, ITEM_POTION, 5)
    F.check("withdraw into a full pocket: every Items slot is used", bagQty(ITEM_SUPER_POTION) == 999 * (cap - 1),
      "superpotions=" .. bagQty(ITEM_SUPER_POTION))
    local ok, err = enterList(MENU_WITHDRAW)
    if not F.check("withdraw into a full pocket: the item list opens", ok, tostring(err)) then return end
    tap("A", 30)
    if not F.check("withdraw into a full pocket: the roller opens", pump(rollerUp, nil, 300), state()) then return end
    tap("A", 30)
    F.check("withdraw into a full pocket: refused with a message", pump(errUp, nil, 300), state())
    F.shot("bag_full")
    F.check("withdraw into a full pocket: the PC kept all five", pcTotal(ITEM_POTION) == 5,
      "pc=" .. pcTotal(ITEM_POTION))
    F.check("withdraw into a full pocket: the Bag's Potions are unchanged", bagQty(ITEM_POTION) == 999,
      "bag=" .. bagQty(ITEM_POTION))
    tap("A", 40)
    F.check("withdraw into a full pocket: the list comes back", pump(listUp, nil, 400), state())
  end)

  -- 3. Tossing from the PC: the roller's ten-step, the Yes/No, and the slot disappearing once the
  --    last one goes.
  scenario("toss from the pc", function()
    clearBagPocket(POCKET_ITEMS)
    clearPc()
    setPcSlot(0, ITEM_POTION, MAX_BAG_ITEM_CAPACITY)
    local ok, err = enterList(MENU_TOSS)
    if not F.check("toss from the pc: the item list opens", ok, tostring(err)) then return end
    tap("A", 30)
    if not F.check("toss from the pc: the roller opens", pump(rollerUp, nil, 300), state()) then return end
    tap("Down")
    tap("Left")
    F.check("toss from the pc: the roller reads 989", rollerCount() == 989, "count=" .. rollerCount())
    tap("A", 30)
    -- The confirmation is a Yes/No; YES is the row the box opens on.
    tap("A", 40)
    F.check("toss from the pc: the toss reports back", pump(doneUp, nil, 400), state())
    tap("A", 40)
    pump(listUp, nil, 400)
    F.check("toss from the pc: ten are left", pcTotal(ITEM_POTION) == 10, "pc=" .. pcTotal(ITEM_POTION))
    F.check("toss from the pc: nothing reached the Bag", bagQty(ITEM_POTION) == 0, "bag=" .. bagQty(ITEM_POTION))
    -- Toss the rest and the slot must go with them.
    tap("A", 30)
    if F.check("toss from the pc: the roller opens again", pump(rollerUp, nil, 300), state()) then
      tap("Down")
      F.check("toss from the pc: the roller caps at what is left", rollerCount() == 10, "count=" .. rollerCount())
      tap("A", 30); tap("A", 40)
      pump(doneUp, nil, 400)
      tap("A", 40)
      pump(listUp, nil, 400)
      F.check("toss from the pc: the slot is gone", pcUsed() == 0, "pc=[" .. pcDump(8) .. "]")
      F.check("toss from the pc: the list is down to CANCEL", listRows() == 1, "rows=" .. listRows())
      F.shot("tossed_out")
    end
  end)

  -- 4. Depositing: the bag side's roller and an exact handover.
  scenario("deposit a full stack", function()
    clearBagPocket(POCKET_ITEMS)
    clearPc()
    setBagSlot(POCKET_ITEMS, 0, ITEM_POTION, MAX_BAG_ITEM_CAPACITY)
    bagCursorTo(POCKET_ITEMS)
    local ok, err = openStorage(MENU_DEPOSIT)
    if not F.check("deposit a full stack: the storage menu opens", ok, tostring(err)) then return end
    if not F.check("deposit a full stack: the Bag opens", pump(inBag, nil, 600), state()) then return end
    F.idle(90)
    tap("A", 30)
    if not F.check("deposit a full stack: the deposit roller opens", pump(depositRollerUp, nil, 400), state()) then return end
    F.check("deposit a full stack: opens at 1", depositCount() == 1, "count=" .. depositCount())
    tap("Down")
    F.check("deposit a full stack: Down wraps to the whole stack", depositCount() == 999, "count=" .. depositCount())
    F.shot("deposit_999")
    tap("A", 60)
    -- Task_RemoveItemFromBag waits for a key before the Bag side of the move happens.
    tap("A", 60)
    F.idle(60)
    F.check("deposit a full stack: all 999 reached the PC", pcTotal(ITEM_POTION) == 999, "pc=" .. pcTotal(ITEM_POTION))
    F.check("deposit a full stack: the Bag has none left", bagQty(ITEM_POTION) == 0, "bag=" .. bagQty(ITEM_POTION))
    F.check("deposit a full stack: it went into one slot", pcUsed() == 1, "pc=[" .. pcDump(8) .. "]")
  end)

  -- 5. A key item must not be storable, and saying so must not cost the player the item.
  scenario("deposit a key item", function()
    clearBagPocket(POCKET_ITEMS)
    clearBagPocket(POCKET_KEY)
    clearPc()
    setBagSlot(POCKET_KEY, 0, ITEM_TOWN_MAP, 1)
    bagCursorTo(POCKET_KEY)
    local ok, err = openStorage(MENU_DEPOSIT)
    if not F.check("deposit a key item: the storage menu opens", ok, tostring(err)) then return end
    if not F.check("deposit a key item: the Bag opens", pump(inBag, nil, 600), state()) then return end
    F.idle(90)
    tap("A", 30)
    F.check("deposit a key item: refused with a message", pump(depositErrUp, nil, 400), state())
    F.shot("key_item_refused")
    F.check("deposit a key item: the PC stayed empty", pcUsed() == 0, "pc=[" .. pcDump(8) .. "]")
    F.check("deposit a key item: the key item stayed in the Bag", bagQty(ITEM_TOWN_MAP) == 1,
      "bag=" .. bagQty(ITEM_TOWN_MAP))
  end)

  -- 6. A deposit into a PC with all 150 slots used must be refused with the Bag untouched.
  scenario("deposit into a full pc", function()
    clearBagPocket(POCKET_ITEMS)
    clearPc()
    -- Super Potions in every slot: the PC has no free slot AND no Potion stack to grow, so
    -- AddPCItem has nowhere to put the Bag's one Potion.
    for i = 0, PC_ITEMS_COUNT - 1 do setPcSlot(i, ITEM_SUPER_POTION, 1) end
    setBagSlot(POCKET_ITEMS, 0, ITEM_POTION, 1)
    bagCursorTo(POCKET_ITEMS)
    F.check("deposit into a full pc: every PC slot is used", pcUsed() == PC_ITEMS_COUNT, "used=" .. pcUsed())
    local ok, err = openStorage(MENU_DEPOSIT)
    if not F.check("deposit into a full pc: the storage menu opens", ok, tostring(err)) then return end
    if not F.check("deposit into a full pc: the Bag opens", pump(inBag, nil, 600), state()) then return end
    F.idle(90)
    tap("A", 30)
    F.check("deposit into a full pc: refused with a message", pump(depositErrUp, nil, 400), state())
    F.shot("pc_full")
    F.check("deposit into a full pc: the Potion stayed in the Bag", bagQty(ITEM_POTION) == 1,
      "bag=" .. bagQty(ITEM_POTION))
    F.check("deposit into a full pc: the PC is still exactly full", pcUsed() == PC_ITEMS_COUNT,
      "used=" .. pcUsed())
  end)

  -- 7. Sort Items reorders the PC in place. Nothing may be dropped, duplicated or left in a hole.
  scenario("sort the pc", function()
    clearBagPocket(POCKET_ITEMS)
    clearPc()
    local seeded = { { ITEM_REPEL, 7 }, { ITEM_ANTIDOTE, 3 }, { ITEM_SUPER_POTION, 40 },
                     { ITEM_POTION, 999 }, { ITEM_TOWN_MAP, 1 } }
    -- Leave holes between them: Sort has to carry the whole range, not stop at the first gap.
    local at = { 0, 3, 4, 9, 20 }
    for i, s in ipairs(seeded) do setPcSlot(at[i], s[1], s[2]) end
    local ok, err = openStorage(MENU_SORT)
    if not F.check("sort the pc: the storage menu opens", ok, tostring(err)) then return end
    F.idle(120)
    F.shot("sorted")
    -- "The items were sorted." stays up until a press (#1268): before, the storage menu came
    -- straight back as soon as the line printed and wrote its own help line over it.
    F.check("sort the pc: the sorted line waits for a press",
      findTask(S.Task_ContinueTaskAfterMessagePrints) ~= nil and not storageMenuUp()
        and textAt(S.gStringVar4) == "The items were sorted.", state() .. " text='" .. textAt(S.gStringVar4) .. "'")
    tap("A", 40)
    F.check("sort the pc: A brings the storage menu back", pump(storageMenuUp, nil, 200), state())
    local kept = true
    for _, s in ipairs(seeded) do
      if pcTotal(s[1]) ~= s[2] then kept = false end
    end
    F.check("sort the pc: every stack survived with its own count", kept, "pc=[" .. pcDump(30) .. "]")
    F.check("sort the pc: the slot count is unchanged", pcUsed() == #seeded, "used=" .. pcUsed())
    local packed = true
    for i = 0, #seeded - 1 do if pcId(i) == 0 then packed = false end end
    F.check("sort the pc: the holes are gone", packed, "pc=[" .. pcDump(30) .. "]")
  end)

  clearPc()
  clearBagPocket(POCKET_ITEMS)
  F.finish()
end)

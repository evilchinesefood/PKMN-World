-- The Poke Mart's "IN BAG:" counter with more than one stack of the item in the bag.
--
-- Task_BuyHowManyDialogueInit prints CountTotalItemQuantityInBag through
-- ConvertIntToDecimalStringN(..., MAX_ITEM_DIGITS + 1), a FOUR digit right-aligned field, and a
-- pass-15 note filed the fourth digit as unreachable on the grounds that a stack caps at
-- MAX_BAG_ITEM_CAPACITY (999). It is not unreachable: BagPocket_AddItem's `default` branch
-- (src/item.c) spills a buy across as many free slots as the pocket has for every pocket except
-- TM/HM and Berries, so the Items pocket alone holds 60 x 999 = 59,940 of one item and the
-- Poke Balls pocket 16 x 999 = 15,984. A four digit field is exactly right up to 9,999.
--
-- Scenarios (`PW_MARTBAG_ONLY=<name>` runs one):
--   one_stack  - 900 Potions in a single slot: the counter is a plain three digit number.
--   spilled    - 2,200 across three slots: the counter must read the TOTAL, with its fourth digit.
--   five_digit - 10,990 across eleven slots: more than the field can hold. The printed number is
--                read back and compared with the bag's real total, so a silent truncation here is
--                recorded as evidence rather than assumed.
--
-- The bag is written in RAM; the walk to the Violet City Mart clerk, the conversation and the item
-- pick are real input, and the counter is read out of gStringVar4 where the shop expands it. That
-- mart's pre-badge stock starts with a POTION, which is also what the bag is stacked with.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/MartInBagFourDigits.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "MartInBagFourDigits")

local HUB_GROUP = 100
-- MAP_VIOLET_CITY_MART = (3 | (78 << 8)): group 78, map 3. (4,3) is the tile the clerk is served
-- from; the counter at (3,3) is MB_COUNTER, which field_control_avatar.c looks across.
local MART_GROUP, MART_NUM = 78, 3
local CONTEXT_SHUTDOWN = 2
local POCKET_ITEMS = 0
local ITEM_POTION = 28
local MAX_STACK = 999
local ONLY = os.getenv("PW_MARTBAG_ONLY")

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0
    and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function qtyKey() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function slotAddr(i) return F.r32(S.gBagPockets + POCKET_ITEMS * S.BagPocket.stride) + i * 4 end
local function clearItems()
  for i = 0, F.pocketCap(POCKET_ITEMS) - 1 do F.w16(slotAddr(i), 0); F.w16(slotAddr(i) + 2, qtyKey()) end
end
-- Lay `total` down the way a run of buys would: full stacks first, the remainder in the next slot.
local function stockItems(total)
  clearItems()
  local left, i = total, 0
  while left > 0 and i < F.pocketCap(POCKET_ITEMS) do
    local n = left > MAX_STACK and MAX_STACK or left
    F.w16(slotAddr(i), ITEM_POTION)
    F.w16(slotAddr(i) + 2, n ~ qtyKey())
    left = left - n; i = i + 1
  end
  return left == 0, i
end
local function itemTotal()
  local n = 0
  for i = 0, F.pocketCap(POCKET_ITEMS) - 1 do
    if F.r16(slotAddr(i)) == ITEM_POTION then n = n + (F.r16(slotAddr(i) + 2) ~ qtyKey()) end
  end
  return n
end

local CH = { [0x00] = " ", [0x1B] = "e", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xAE] = "-",
             [0xB0] = "...", [0xB8] = ",", [0xB4] = "'", [0xBA] = ":", [0xFE] = " ", [0xFA] = " ",
             [0xFB] = " " }
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
local function text()
  local t = {}
  for i = 0, 200 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF then break end
    t[#t + 1] = CH[c] or "#"
  end
  return (table.concat(t):gsub("%s+", " "))
end

local function drain(tries)
  for i = 1, tries or 40 do
    F.press("B", 3); F.idle(20)
    if i % 5 == 0 and hasControl() then return true end
  end
  return hasControl()
end

-- Talk to the clerk, page "How may I serve you?", then A on the first item (a Potion) to open
-- the How-many dialogue, which is what prints the counter.
local function openQuantityDialogue(tag)
  F.face("Left"); F.idle(20)
  F.press("A", 2)
  for i = 1, 600 do
    if F.cb2() == (S.CB2_BuyMenu & ~1) then break end
    if i % 20 == 0 then F.press("A", 2) else F.idle(1) end
  end
  if F.cb2() ~= (S.CB2_BuyMenu & ~1) then
    F.L("  " .. tag .. ": the shop never opened, cb2=" .. string.format("%08X", F.cb2()))
    return false
  end
  F.idle(60)
  F.press("A", 2)
  for _ = 1, 300 do
    if F.taskLive(S.Task_BuyHowManyDialogueHandleInput) then return true end
    F.idle(2)
  end
  return F.taskLive(S.Task_BuyHowManyDialogueHandleInput)
end

local function scenario(tag, total, wantDigits)
  for _ = 1, 40 do if hasControl() then break end F.press("B", 2); F.idle(15) end
  local laid, slots = stockItems(total)
  F.check(tag .. ": the bag holds " .. total .. " Potions",
    laid and itemTotal() == total, string.format("total=%d slots=%d", itemTotal(), slots))
  if not F.check(tag .. ": the How-many dialogue opens", openQuantityDialogue(tag), where()) then
    F.shot(tag .. "_nodialogue"); drain(40); return
  end
  F.idle(20)
  local line = text()
  F.L(string.format("  %s: gStringVar4 = %q (bag holds %d in %d slots)", tag, line, itemTotal(), slots))
  F.shot(tag)
  local shown = line:match("IN BAG:%s*(%d+)")
  F.check(tag .. ": the counter is printed at all", shown ~= nil, line)
  if shown then
    F.check(tag .. ": the counter reads the bag's real total", tonumber(shown) == total,
      string.format("shows %s, bag holds %d", shown, total))
    F.check(tag .. ": the counter is " .. wantDigits .. " digits wide", #shown == wantDigits,
      string.format("%q is %d digits", shown, #shown))
  end
  drain(40)
  F.check(tag .. ": control returns to the mart floor", hasControl(), where())
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.idle(40)
  if not F.check("warped into the Violet City Mart",
    F.warpTo(0, 7, 8, 0, 0, 3, 0, 0, 0, MART_GROUP, MART_NUM, "mart"), where()) then
    F.finish(); return
  end
  F.idle(90)
  if not F.check("walked to the clerk counter tile", F.leg(4, 3), where()) then
    F.shot("walkfail"); F.finish(); return
  end
  local SCENARIOS = {
    { "one_stack", 900, 3 },
    { "spilled", 2200, 4 },
    { "five_digit", 10990, 5 },
  }
  for _, sc in ipairs(SCENARIOS) do
    if not ONLY or ONLY == sc[1] then scenario(sc[1], sc[2], sc[3]) end
  end
  F.check("no crash", not F.crashScreen())
  F.finish()
end)

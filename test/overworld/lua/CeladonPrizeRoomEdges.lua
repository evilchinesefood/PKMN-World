-- The Celadon Game Corner prize room's TM clerk and battle-item clerk at their coin and pocket
-- edges. CeladonSlotsPrizes drives the third clerk (the Pokemon one) and the slot machines; the
-- two prize counters that hand over an ITEM had never been played, and they are the pair that
-- spends coins and then calls additem.
--
-- The three clerks stand at (2,2), (4,2) and (6,2) behind a counter row, so each is talked to from
-- (x,4) facing Up. Setup warps, sets Kanto, picks Instant text and writes the Coin Case, the coin
-- balance and bag slots; every prize is chosen through the real multichoice and Yes/No boards with
-- A presses only (both boards open on row 0 and the Yes/No opens on YES, so no directional press
-- is needed and none can slide the cursor).
--
-- What each run must hold: coins only ever leave the case when an item arrives, the bag-full and
-- not-enough-coins refusals keep the balance intact, and a TM already owned is refused in its own
-- words rather than sold twice.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "CeladonPrizeRoomEdges")

local HUB_GROUP = 100
local CONTEXT_SHUTDOWN = 2
local REGION_KANTO = 1
local PRIZE_ROOM = { g = 44, m = 15 }
local POCKET_ITEMS, POCKET_TM_HM, POCKET_KEY_ITEMS = 0, 2, 4
local ITEM_COIN_CASE = 718
local ITEM_TM01, ITEM_TM13, ITEM_TM65 = 582, 594, 646
local ITEM_SMOKE_BALL = 468
local CLERK_ITEMS_X, CLERK_TMS_X = 2, 6

local function key16() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride) end
local function setSlot(p, s, id, n)
  local ptr = pocketPtr(p)
  F.w16(ptr + s * 4, id); F.w16(ptr + s * 4 + 2, n ~ key16())
end
local function qty(p, id)
  local ptr, cap, n = pocketPtr(p), F.pocketCap(p), 0
  for s = 0, cap - 1 do
    if F.r16(ptr + s * 4) == id then n = n + (F.r16(ptr + s * 4 + 2) ~ key16()) end
  end
  return n
end
local function emptySlots(p)
  local ptr, cap, n = pocketPtr(p), F.pocketCap(p), 0
  for s = 0, cap - 1 do if F.r16(ptr + s * 4) == 0 then n = n + 1 end end
  return n
end
local function clearPocket(p)
  for s = 0, F.pocketCap(p) - 1 do setSlot(p, s, 0, 0) end
end
local function coins() return F.r16(F.sb1() + S.SaveBlock1.coins) ~ key16() end
local function setCoins(v) F.w16(F.sb1() + S.SaveBlock1.coins, v ~ key16()) end

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function backToControl()
  for _ = 1, 80 do
    if hasControl() then return true end
    F.press("B", 2); F.idle(20)
  end
  return hasControl()
end
local function decode(addr, max)
  local out = {}
  for i = 0, (max or 220) - 1 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c == 0x00 then out[#out + 1] = " "
    elseif c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c == 0xAB then out[#out + 1] = "!"
    elseif c == 0xAD then out[#out + 1] = "."
    elseif c == 0xB4 then out[#out + 1] = "'"
    elseif c == 0xFE or c == 0xFA or c == 0xFB then out[#out + 1] = " "
    else out[#out + 1] = "~" end
  end
  return table.concat(out)
end
local function interact(tag)
  F.w8(S.gStringVar4, 0xFF)
  local seen, last = {}, nil
  F.press("A", 2)
  for i = 1, 900 do
    local t = decode(S.gStringVar4)
    if t ~= last and t ~= "" then seen[#seen + 1] = t; last = t; F.L("  " .. tag .. ": " .. t) end
    if i > 40 and hasControl() then break end
    if i % 8 == 0 and F.reportCrash(tag) then break end
    joypad.set((i % 30 < 2) and { A = true } or {})
    emu.frameadvance()
  end
  joypad.set({})
  F.idle(20)
  F.shot(tag)
  return table.concat(seen, " | ")
end
-- The two loiterers stand in the aisle columns the clerks are above -- the balding man on (2,6)
-- and the old man on (6,7) -- so a straight walk up either column is blocked. Column 4 is clear,
-- so every approach climbs there and crosses along row 4, the free strip under the counter.
local function atClerk(x)
  local _, py = F.pos()
  if py ~= 4 then
    if py > 8 then F.step("Up") end
    if not F.route({ { 4, 8 }, { 4, 4 } }, "aisle") then return false end
  end
  if not F.leg(x, 4) then return false end
  F.face("Up")
  return true
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  local opt = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(opt, (F.r16(opt) & ~7) | 3)                           -- instant text
  F.check("warp to the Celadon prize room",
    F.warpTo(0, 4, 4, 0, 1, 5, 0, 0, 0, PRIZE_ROOM.g, PRIZE_ROOM.m, "prizeroom"), where())
  F.w32(S.gCurrentRegion, REGION_KANTO)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_KANTO)
  clearPocket(POCKET_ITEMS)
  clearPocket(POCKET_TM_HM)

  -- 1. No Coin Case: the clerk says so and the board never opens.
  setCoins(9999)
  F.check("stand at the TM clerk", atClerk(CLERK_TMS_X), where())
  local said = interact("tm_no_case")
  F.check("tm_no_case: a COIN CASE is required", said:find("COIN CASE is required", 1, true) ~= nil, said)
  F.check("tm_no_case: the coins are untouched", coins() == 9999, "coins=" .. coins())

  setSlot(POCKET_KEY_ITEMS, 0, ITEM_COIN_CASE, 1)

  -- 2. One coin short of TM13 (4,000): refused with the coins kept and no TM.
  setCoins(3999)
  F.face("Up")
  said = interact("tm_short")
  F.check("tm_short: the clerk asks for more coins", said:find("more COINS", 1, true) ~= nil, said)
  F.check("tm_short: the coins are untouched", coins() == 3999, "coins=" .. coins())
  F.check("tm_short: no TM13 in the bag", qty(POCKET_TM_HM, ITEM_TM13) == 0)

  -- 3. Exactly 4,000 buys it and empties the case.
  setCoins(4000)
  F.face("Up")
  said = interact("tm_exact")
  F.check("tm_exact: TM13 is in the bag", qty(POCKET_TM_HM, ITEM_TM13) == 1,
    string.format("tm13=%d -- %s", qty(POCKET_TM_HM, ITEM_TM13), said))
  F.check("tm_exact: exactly 4,000 coins were spent", coins() == 0, "coins=" .. coins())

  -- 4. A TM already owned is refused in its own words before any coin moves.
  setCoins(9999)
  F.face("Up")
  said = interact("tm_dup")
  F.check("tm_dup: the clerk says the TM is already owned", said:find("already have", 1, true) ~= nil, said)
  F.check("tm_dup: the coins are untouched", coins() == 9999, "coins=" .. coins())
  F.check("tm_dup: still exactly one TM13", qty(POCKET_TM_HM, ITEM_TM13) == 1,
    string.format("tm13=%d", qty(POCKET_TM_HM, ITEM_TM13)))

  -- 5. A full TM pocket with no TM13 in it: refused with the coins kept.
  local tmCap = F.pocketCap(POCKET_TM_HM)
  for s = 0, tmCap - 1 do
    local id = ITEM_TM01 + s
    if id == ITEM_TM13 then id = ITEM_TM65 end
    setSlot(POCKET_TM_HM, s, id, 1)
  end
  F.check("the TM pocket is full and holds no TM13",
    qty(POCKET_TM_HM, ITEM_TM13) == 0 and emptySlots(POCKET_TM_HM) == 0,
    string.format("cap=%d empty=%d", tmCap, emptySlots(POCKET_TM_HM)))
  F.face("Up")
  said = interact("tm_full")
  F.check("tm_full: the clerk says the bag is full", said:find("BAG is full", 1, true) ~= nil, said)
  F.check("tm_full: the coins are untouched", coins() == 9999, "coins=" .. coins())
  F.check("tm_full: no TM13 arrived", qty(POCKET_TM_HM, ITEM_TM13) == 0,
    string.format("tm13=%d", qty(POCKET_TM_HM, ITEM_TM13)))
  F.check("tm_full: control returns", backToControl())

  -- 6. The battle-item clerk with a full Items pocket: SMOKE BALL (800) refused, coins kept.
  local itemCap = F.pocketCap(POCKET_ITEMS)
  for s = 0, itemCap - 1 do setSlot(POCKET_ITEMS, s, 40 + s, 1) end
  F.check("the Items pocket is full and holds no SMOKE BALL",
    qty(POCKET_ITEMS, ITEM_SMOKE_BALL) == 0 and emptySlots(POCKET_ITEMS) == 0,
    string.format("cap=%d empty=%d", itemCap, emptySlots(POCKET_ITEMS)))
  F.check("stand at the battle-item clerk", atClerk(CLERK_ITEMS_X), where())
  said = interact("item_full")
  F.check("item_full: the clerk says the bag is full", said:find("BAG is full", 1, true) ~= nil, said)
  F.check("item_full: the coins are untouched", coins() == 9999, "coins=" .. coins())
  F.check("item_full: no SMOKE BALL arrived", qty(POCKET_ITEMS, ITEM_SMOKE_BALL) == 0)

  -- 7. The same clerk with room and exactly 800 coins.
  clearPocket(POCKET_ITEMS)
  setCoins(800)
  F.face("Up")
  said = interact("item_exact")
  F.check("item_exact: the SMOKE BALL is in the bag", qty(POCKET_ITEMS, ITEM_SMOKE_BALL) == 1,
    string.format("smoke=%d -- %s", qty(POCKET_ITEMS, ITEM_SMOKE_BALL), said))
  F.check("item_exact: exactly 800 coins were spent", coins() == 0, "coins=" .. coins())
  F.check("item_exact: control returns", backToControl())
  F.check("the field is walkable", F.ensureFree(), where())
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)

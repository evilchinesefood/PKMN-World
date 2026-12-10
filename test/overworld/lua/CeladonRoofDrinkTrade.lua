-- Celadon Dept. Store roof: the vending machines and the thirsty girl's drink-for-TM trade, at
-- their money and pocket edges, with real input.
--
-- The machines are bg-event signs at (10..12,3); the girl stands at (5,4). Setup only warps,
-- sets the region, picks instant text and writes bag slots and the wallet; every purchase and
-- every line of the trade is driven by A presses through the real multichoice boards (both open
-- on row 0, so a pure-A mash buys FRESH WATER and hands FRESH WATER over).
--
-- The trade is the point. CeladonCity_DepartmentStore_Roof_EventScript_GiveDrink does
-- `removeitem <drink>` BEFORE `checkitemspace <TM>`, so a full TM pocket swallows the drink and
-- hands back nothing: the girl says "You don't have space for this!", the can is gone, the TM is
-- not in the bag and the flag is clear, so the trade can never be completed with that can.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "CeladonRoofDrinkTrade")

local HUB_GROUP = 100
local CONTEXT_SHUTDOWN = 2
local REGION_KANTO = 1
local ROOF = { g = 44, m = 5 }
local POCKET_ITEMS, POCKET_TM_HM = 0, 2
local ITEM_FRESH_WATER = 35
local ITEM_TM01, ITEM_TM16, ITEM_TM65 = 582, 597, 646
local FLAG_GOT_TM16_FROM_THIRSTY_GIRL = 3286
local MACHINE = { 11, 4 }       -- stand below the middle vending-machine sign, face Up
local GIRL_HOME = { 5, 4 }      -- the wandering girl's home tile
local GIRL_SPOT = { 5, 3 }      -- unused fallback park tile, north of her home
-- A gRngValue state (include/random.h struct Sfc32State) whose first 64 Random() % 64 are not 0, so
-- the machine's 1-in-64 bonus can never drops while it is held (#1243).
local RNG_MISS = { 0xBAAFF794, 0x851EF58C, 0x5DDB2769, 0xF50AE547 }

local function key16() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride) end
local function setSlot(p, s, id, n)
  local ptr = pocketPtr(p)
  F.w16(ptr + s * 4, id); F.w16(ptr + s * 4 + 2, n ~ key16())
end
-- total quantity of one item id across a pocket's slots (quantities are XORed, ids are not)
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
local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ F.r32(F.sb2() + S.SaveBlock2.encryptionKey)) end
local function flagGet(id) return (F.r8(F.sb1() + S.SaveBlock1.flags + (id // 8)) & (1 << (id % 8))) ~= 0 end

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
  for i = 0, (max or 200) - 1 do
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
-- A-only driver: no directional press can slide a multichoice row, and both boards here open on
-- the row this suite wants (FRESH WATER). `hold`, when given, is written into gRngValue's four words
-- on every frame.
local function interact(tag, budget, hold)
  F.w8(S.gStringVar4, 0xFF)
  local seen, last = {}, nil
  F.press("A", 2)
  for i = 1, (budget or 900) do
    if hold then for k = 1, 4 do F.w32(S.gRngValue + (k - 1) * 4, hold[k]) end end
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

-- Walkable cells of the roof, read off the layout's blockdata. F.leg is axis-first, not a
-- pathfinder, and row 3 stops at x=8 while rows 5 and 6 have a wall at x=4..5, so every move here
-- is routed along row 4. The girl also wanders into the corridor, so each route is retried.
local WALK = { [3] = { 1, 8 }, [4] = { 1, 15 }, [5] = { 6, 15 }, [7] = { 1, 15 }, [8] = { 1, 15 } }
local function walkable(x, y)
  local r = WALK[y]
  if y == 5 and x >= 1 and x <= 3 then return true end
  return r ~= nil and x >= r[1] and x <= r[2]
end
local function goTo(pts, tag)
  for _ = 1, 5 do
    local px = select(1, F.pos())
    if F.route({ { px, 4 }, table.unpack(pts) }, tag) then return true end
    F.idle(50)
  end
  return false
end
local function atMachine()
  if not goTo({ { MACHINE[1], MACHINE[2] } }, "machine") then return false end
  F.face("Up")
  return true
end

-- The girl is MOVEMENT_TYPE_WANDER_AROUND over x 3..7, y 3..5, so a fixed approach tile talks to
-- nobody: the first run of this suite stepped onto her empty home tile and logged no text at all.
-- Read her live position each attempt, stand on a walkable neighbour and turn into her.
local GIRL_LOCAL_ID = 2
local function girlPos()
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1 and F.r8(b + S.ObjectEvent.localId) == GIRL_LOCAL_ID then
      return F.rs16(b + S.ObjectEvent.x) - 7, F.rs16(b + S.ObjectEvent.y) - 7
    end
  end
  return nil, nil
end
local function talkToGirl(tag, budget)
  for attempt = 1, 10 do
    local gx, gy = girlPos()
    if not gx then return nil end
    local ax, ay, dir
    for _, c in ipairs({ { gx, gy + 1, "Up" }, { gx, gy - 1, "Down" },
                         { gx + 1, gy, "Left" }, { gx - 1, gy, "Right" } }) do
      if ax == nil and walkable(c[1], c[2]) then ax, ay, dir = c[1], c[2], c[3] end
    end
    if ax and goTo({ { ax, 4 }, { ax, ay } }, tag .. "_walk" .. attempt) then
      F.press(dir, 2)
      local nx, ny = girlPos()
      if nx == gx and ny == gy then return interact(tag, budget) end
    end
    F.idle(60)
  end
  return nil
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  local opt = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(opt, (F.r16(opt) & ~7) | 3)                           -- instant text
  F.check("warp to the Celadon dept. store roof",
    F.warpTo(0, 4, 4, 0, 0, 5, 0, 0, 0, ROOF.g, ROOF.m, "roof"), where())
  F.w32(S.gCurrentRegion, REGION_KANTO)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_KANTO)

  -- 1. The machine's repeat loop: five cans at 200 each empty a 1,000 wallet exactly, each put away
  --    (#1243). The bonus roll is held on a miss, so no free can drops.
  clearPocket(POCKET_ITEMS)
  clearPocket(POCKET_TM_HM)
  setMoney(1000)
  F.check("stand at the vending machine", atMachine(), where())
  local said = interact("vend_buy", 1500, RNG_MISS)
  F.check("vend_buy: five cans dropped down", said:find("Clang! A can of Fresh Water dropped down", 1, true) ~= nil, said)
  local _, putAway = said:gsub("put away the Fresh Water in the ITEMS POCKET", "")
  F.check("vend_buy: each can is put away in the ITEMS POCKET", putAway == 5, putAway .. " put-away lines")
  F.check("vend_buy: the bag holds 5 FRESH WATER", qty(POCKET_ITEMS, ITEM_FRESH_WATER) == 5,
    string.format("fresh water=%d", qty(POCKET_ITEMS, ITEM_FRESH_WATER)))
  F.check("vend_buy: 1,000 bought exactly five and left 0", F.money() == 0, "money=" .. F.money())
  F.check("vend_buy: control returns", backToControl())

  -- 2. The trade with a full TM pocket. Every slot holds a different TM and none of them is TM16,
  --    so additem could not take the reward and checkitemspace says so.
  local tmCap = F.pocketCap(POCKET_TM_HM)
  for s = 0, tmCap - 1 do
    local id = ITEM_TM01 + s
    if id == ITEM_TM16 then id = ITEM_TM65 end
    setSlot(POCKET_TM_HM, s, id, 1)
  end
  F.check("the TM pocket is full and holds no TM16",
    qty(POCKET_TM_HM, ITEM_TM16) == 0 and emptySlots(POCKET_TM_HM) == 0,
    string.format("cap=%d tm16=%d empty=%d", tmCap, qty(POCKET_TM_HM, ITEM_TM16), emptySlots(POCKET_TM_HM)))
  said = talkToGirl("trade_tm_full")
  F.check("trade_tm_full: the girl was reached and said something", said ~= nil and said ~= "", tostring(said))
  said = said or ""
  F.check("trade_tm_full: the girl says there is no space", said:find("space", 1, true) ~= nil, said)
  F.check("trade_tm_full: the can is still in the bag", qty(POCKET_ITEMS, ITEM_FRESH_WATER) == 5,
    string.format("fresh water=%d", qty(POCKET_ITEMS, ITEM_FRESH_WATER)))
  F.check("trade_tm_full: no TM16 in the bag", qty(POCKET_TM_HM, ITEM_TM16) == 0,
    string.format("tm16=%d", qty(POCKET_TM_HM, ITEM_TM16)))
  F.check("trade_tm_full: the trade flag is clear", not flagGet(FLAG_GOT_TM16_FROM_THIRSTY_GIRL))
  F.check("trade_tm_full: control returns", backToControl())
  F.check("trade_tm_full: the field is walkable", F.ensureFree(), where())

  -- 3. The same trade with one TM slot free: the can buys TM16.
  setSlot(POCKET_TM_HM, tmCap - 1, 0, 0)
  said = talkToGirl("trade_room")
  F.check("trade_room: the girl was reached and said something", said ~= nil and said ~= "", tostring(said))
  said = said or ""
  F.check("trade_room: the girl hands over a TM", said:find("TM", 1, true) ~= nil, said)
  F.check("trade_room: TM16 is in the bag", qty(POCKET_TM_HM, ITEM_TM16) == 1,
    string.format("tm16=%d", qty(POCKET_TM_HM, ITEM_TM16)))
  F.check("trade_room: exactly one can was spent", qty(POCKET_ITEMS, ITEM_FRESH_WATER) == 4,
    string.format("fresh water=%d", qty(POCKET_ITEMS, ITEM_FRESH_WATER)))
  F.check("trade_room: the trade flag is set", flagGet(FLAG_GOT_TM16_FROM_THIRSTY_GIRL))
  F.check("trade_room: control returns", backToControl())

  -- 4. A wallet one yen short of the cheapest can buys nothing.
  setMoney(199)
  local cans = qty(POCKET_ITEMS, ITEM_FRESH_WATER)
  F.check("stand at the vending machine with 199", atMachine(), where())
  said = interact("vend_short")
  F.check("vend_short: the machine refuses", said:find("Not enough money", 1, true) ~= nil, said)
  F.check("vend_short: the wallet is untouched", F.money() == 199, "money=" .. F.money())
  F.check("vend_short: no can came out", qty(POCKET_ITEMS, ITEM_FRESH_WATER) == cans,
    string.format("fresh water=%d", qty(POCKET_ITEMS, ITEM_FRESH_WATER)))
  F.check("vend_short: control returns", backToControl())

  -- 5. A full Items pocket at the money cap: the can is refused before the money moves.
  local itemCap = F.pocketCap(POCKET_ITEMS)
  for s = 0, itemCap - 1 do setSlot(POCKET_ITEMS, s, 40 + s, 1) end
  setMoney(999999)
  F.check("the Items pocket is full and holds no FRESH WATER",
    qty(POCKET_ITEMS, ITEM_FRESH_WATER) == 0 and emptySlots(POCKET_ITEMS) == 0,
    string.format("cap=%d empty=%d", itemCap, emptySlots(POCKET_ITEMS)))
  F.check("stand at the vending machine with a full bag", atMachine(), where())
  said = interact("vend_full_bag")
  F.check("vend_full_bag: the machine says the Bag is full", said:find("BAG is full", 1, true) ~= nil, said)
  F.check("vend_full_bag: the wallet is untouched", F.money() == 999999, "money=" .. F.money())
  F.check("vend_full_bag: no can reached the bag", qty(POCKET_ITEMS, ITEM_FRESH_WATER) == 0,
    string.format("fresh water=%d", qty(POCKET_ITEMS, ITEM_FRESH_WATER)))
  F.check("vend_full_bag: control returns", backToControl())
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)

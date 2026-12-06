-- Game Corner prize counters at their coin, pocket and storage edges, played with real menu input.
--
-- Mauville's doll counter (no suite had played it): no COIN CASE, one coin short, exactly 1,000,
-- three dolls in one talk, NO at the confirmation, B on the list, a full doll shelf in the PC and a
-- seeded mash. Mauville's TM counter one short, exact, and with the TM pocket full. Celadon's item
-- counter with 999 Smoke Balls held, once with the Items pocket full and once with room for a new
-- stack. Goldenrod's Pokemon counter with a full party and every box full, then with one free box
-- slot at exactly the price.
--
-- Every row of the Mauville doll and TM lists and of Goldenrod's Pokemon list must quote the coins
-- its purchase takes. Goldenrod's list was rebuilt from a compatibility stub without the prices
-- pokemonHnS shows ("ABRA 120 COINS"), so a player saw five names and no cost.
--
-- Each case checks the coins, the bag, the PC decorations, the party and boxes, and the exact last
-- lines the clerk said (read from gStringVar4, where ShowFieldMessage expands them). A row's quoted
-- price is read from the multichoice table the menu draws. Setup is a coordinate warp, the COIN
-- CASE, the coin balance, bag slots, decoration slots and the party and boxes; every row, YES, NO
-- and B is real input.
--
-- PW_PRIZE_SEED reseeds the mash (default 23). PW_PRIZE_ONLY=<text> runs matching cases.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/PrizeCounterEdges.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "PrizeCounterEdges")

local CONTEXT_SHUTDOWN = 2
local BUF = S.gStringVar4 + 900
local SEED = tonumber(os.getenv("PW_PRIZE_SEED") or "23")
local ONLY = os.getenv("PW_PRIZE_ONLY")

local POCKET_ITEMS, POCKET_TM_HM, POCKET_KEY_ITEMS = 0, 2, 4
local ITEM_COIN_CASE, ITEM_SMOKE_BALL, ITEM_POTION = 718, 468, 28
local ITEM_TM01, ITEM_TM100 = 582, 681
local TM_DOUBLE_TEAM, TM_PSYCHIC, TM_FLAMETHROWER, TM_THUNDERBOLT, TM_ICE_BEAM = 613, 610, 616, 605, 594
local DECORCAT_DOLL = 6
local DECOR_PICHU_DOLL, DECOR_TREECKO_DOLL, DECOR_TORCHIC_DOLL, DECOR_MUDKIP_DOLL = 76, 88, 89, 90
local BOXES, PER_BOX = 14, 30

local MAUVILLE = { g = 10, m = 3 }
local CELADON_PRIZES = { g = 44, m = 15 }
local GOLDENROD = { g = 84, m = 12 }

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function key16() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function coins() return F.r16(F.sb1() + S.SaveBlock1.coins) ~ key16() end
local function setCoins(v) F.w16(F.sb1() + S.SaveBlock1.coins, v ~ key16()) end
local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride) end
local function setSlot(p, s, id, n)
  local ptr = pocketPtr(p)
  F.w16(ptr + s * 4, id); F.w16(ptr + s * 4 + 2, n ~ key16())
end
local function qty(p, id)
  local ptr, n = pocketPtr(p), 0
  for s = 0, F.pocketCap(p) - 1 do
    if F.r16(ptr + s * 4) == id then n = n + (F.r16(ptr + s * 4 + 2) ~ key16()) end
  end
  return n
end
local function used(p)
  local ptr, n = pocketPtr(p), 0
  for s = 0, F.pocketCap(p) - 1 do if F.r16(ptr + s * 4) ~= 0 then n = n + 1 end end
  return n
end
local function clearPocket(p) for s = 0, F.pocketCap(p) - 1 do setSlot(p, s, 0, 0) end end

-- gDecorationInventories[category]: { u8 *items; u8 size; }
local function decorInv(cat) local a = S.gDecorationInventories + cat * 8; return F.r32(a), F.r8(a + 4) end
local function dolls(id)
  local items, size = decorInv(DECORCAT_DOLL)
  local n = 0
  for i = 0, size - 1 do local v = F.r8(items + i); if v ~= 0 and (id == nil or v == id) then n = n + 1 end end
  return n
end
local function setDolls(id, count)
  local items, size = decorInv(DECORCAT_DOLL)
  for i = 0, size - 1 do F.w8(items + i, i < count and id or 0) end
end

local function partyCount() return F.r8(S.gPartiesCount) end
local function box(slot) return F.r32(S.gPokemonStoragePtr) + 4 + slot * S.BoxPokemon.size end
local function present(address) return (F.r8(address + 19) & 2) ~= 0 end
local function boxed()
  local n = 0
  for i = 0, BOXES * PER_BOX - 1 do if present(box(i)) then n = n + 1 end end
  return n
end

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function taskUp(fn)
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & ~1) == (fn & ~1) then return true end
  end
  return false
end
local function multichoiceUp() return taskUp(S.Task_HandleMultichoiceInput) end
local function yesNoUp() return taskUp(S.Task_HandleYesNoInput) end

-- charmap.txt: ' ' 00, 'é' 1B, '0'-'9' A1-AA, '!' AB, '?' AC, '.' AD, '-' AE, '…' B0, '\'' B4,
-- ',' B8, '/' BA, 'A'-'Z' BB-D4, 'a'-'z' D5-EE, ':' F0, '\l' FA, '\p' FB, '\n' FE, EOS FF.
local function decode(addr)
  local out = {}
  for i = 0, 399 do
    local b = F.r8(addr + i)
    if b == 0xFF then break end
    local c
    if b == 0x00 then c = " "
    elseif b >= 0xA1 and b <= 0xAA then c = string.char(48 + b - 0xA1)
    elseif b >= 0xBB and b <= 0xD4 then c = string.char(65 + b - 0xBB)
    elseif b >= 0xD5 and b <= 0xEE then c = string.char(97 + b - 0xD5)
    else
      c = ({ [0x1B] = "e", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xAE] = "-", [0xB0] = "...",
             [0xB4] = "'", [0xB8] = ",", [0xBA] = "/", [0xF0] = ":", [0xFA] = "\\l", [0xFB] = "\\p",
             [0xFE] = "\\n" })[b] or string.format("<%02X>", b)
    end
    out[#out + 1] = c
  end
  return table.concat(out)
end

local function settle(tag)
  for i = 1, 900 do
    if F.reportCrash(tag) then return false end
    if hasControl() then F.idle(30); if hasControl() then return true end end
    if i % 15 == 0 then F.press("B", 2) else F.idle(1) end
  end
  F.shot(tag .. "_stuck")
  return false
end
local function warp(g, n, x, y)
  local bytes = { 0x39, g, n, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 }
  for i, v in ipairs(bytes) do F.w8(BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
  for _ = 1, 600 do
    F.idle(4)
    local px, py = F.pos()
    if F.grp() == g and F.mapn() == n and px == x and py == y and hasControl() then F.idle(30); instantText(); return true end
  end
  return false
end
local function at(map, x, y)
  local px, py = F.pos()
  if F.grp() == map.g and F.mapn() == map.m and px == x and py == y then return true end
  return warp(map.g, map.m, x, y)
end

-- Talk to the clerk ahead and drive the conversation by `plan`: each multichoice takes the next
-- step (a row number or "B"), each Yes/No takes "yes" or "no" (B). A pages every other message.
-- Returns the distinct lines seen, in order, and whether every step was spent with control back.
local menuShots = {}
local function converse(tag, plan)
  F.w8(S.gStringVar4, 0xFF)
  F.face("Up")
  F.press("A", 2)
  local seen, last, step = {}, nil, 1
  local ok = true
  for i = 1, 6000 do
    if F.reportCrash(tag) then ok = false; break end
    local t = decode(S.gStringVar4)
    if t ~= last and t ~= "" then seen[#seen + 1] = t; last = t end
    local mc, yn = multichoiceUp(), yesNoUp()
    if mc or yn then
      F.idle(8)
      if mc and not menuShots[tag] then menuShots[tag] = true; F.shot(tag:gsub("[^%w]+", "_") .. "_menu") end
      local want = plan[step]
      step = step + 1
      if want == nil then F.L("  " .. tag .. ": unplanned menu"); ok = false; want = "B" end
      if want == "B" or want == "no" then
        F.press("B", 2)
      elseif want == "yes" then
        F.press("A", 2)
      else
        for _ = 1, 12 do
          local c = F.mcur()
          if c == want then break end
          F.press(c > want and "Up" or "Down", 2); F.idle(8)
        end
        if F.mcur() ~= want then F.L("  " .. tag .. ": row " .. want .. " not reached"); ok = false end
        F.press("A", 2)
      end
      -- Wait for the answered menu to close before looking for the next one.
      local fn = mc and S.Task_HandleMultichoiceInput or S.Task_HandleYesNoInput
      for _ = 1, 60 do if not taskUp(fn) then break end F.idle(1) end
    else
      if i > 30 and hasControl() then F.idle(20); if hasControl() then break end end
      if i % 10 == 0 then F.press("A", 2) else F.idle(1) end
    end
  end
  local back = settle(tag)
  if step <= #plan then F.L("  " .. tag .. ": plan left " .. (#plan - step + 1) .. " steps"); ok = false end
  F.L("  " .. tag .. " said: " .. table.concat(seen, " | "))
  return seen, ok and back
end
local function said(seen, line)
  for _, s in ipairs(seen) do if s == line then return true end end
  return false
end
local function wanted(name) return not ONLY or name:find(ONLY, 1, true) ~= nil end

-- The rows a script multichoice draws come from sMultichoiceLists[id] = { MenuAction *list; u8 count }
-- and each MenuAction starts with its text pointer. Find a list by its first row, so the suite
-- names no enum value: `rows` are the leading words of its first rows.
local function rom(a) return a >= 0x08000000 and a < 0x0A000000 end
local function findList(rows, count)
  for id = 0, 255 do
    local e = S.sMultichoiceLists + id * 8
    local list = F.r32(e)
    if not rom(list) then break end
    local match = F.r8(e + 4) == count
    for r, word in ipairs(rows) do
      match = match and rom(F.r32(list + (r - 1) * 8)) and decode(F.r32(list + (r - 1) * 8)):find(word, 1, true) == 1
    end
    if match then return list end
  end
  return nil
end
local function rowText(list, row) return list and decode(F.r32(list + row * 8)) or "" end
-- "ABRA<FC><11>@120 COINS" -> 120; nil when the row quotes no price.
local function quoted(list, row)
  local digits = rowText(list, row):match("([%d,]+) COINS")
  return digits and tonumber((digits:gsub(",", ""))) or nil
end

local T = {
  welcome = "Welcome.\\pYou can exchange your COINS for\\nprizes here.",
  short = "You don't have enough COINS.",
  sentHome = "Thank you!\\nWe'll send it to your PC at home.",
  thatSo = "Oh, is that so? \\nYou need to save some COINS before\\lcoming back here.",
  hereYouGo = "Here you go!",
  bagFull = "Too bad!\\nThe BAG is full...",
  noRoomDoll = "Too bad! There's no room left for\\nanother TREECKO DOLL...",
  noRoomMon = "Hm? You don't seem to have any room\\nfor this POKeMON.",
}

local function case(name, fn)
  if not wanted(name) then return end
  F.L("== " .. name)
  fn(name)
  F.shot(name:gsub("[^%w]+", "_"))
end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  instantText()
  clearPocket(POCKET_TM_HM)

  -- ---- Mauville's doll counter (clerk at (14,2), talked to from (14,4)) -----------------------
  case("dolls, no COIN CASE", function(n)
    F.check(n .. ": at the counter", at(MAUVILLE, 14, 4), where())
    setCoins(5000)
    local seen, ok = converse(n, {})
    F.check(n .. ": control returns with no list", ok, where())
    F.check(n .. ": welcome, then nothing", #seen == 1 and seen[1] == T.welcome, table.concat(seen, " | "))
    F.check(n .. ": coins kept", coins() == 5000, "coins=" .. coins())
  end)
  setSlot(POCKET_KEY_ITEMS, F.pocketCap(POCKET_KEY_ITEMS) - 1, ITEM_COIN_CASE, 1)
  F.check("the COIN CASE is in the bag", F.itemCount(ITEM_COIN_CASE) == 1, "count=" .. F.itemCount(ITEM_COIN_CASE))

  case("dolls, 999 coins", function(n)
    at(MAUVILLE, 14, 4); setDolls(0, 0); setCoins(999)
    local seen, ok = converse(n, { 0, "yes", "B" })
    F.check(n .. ": control returns", ok, where())
    F.check(n .. ": refused in her words", said(seen, T.short), table.concat(seen, " | "))
    F.check(n .. ": coins kept, no doll", coins() == 999 and dolls() == 0, string.format("coins=%d dolls=%d", coins(), dolls()))
  end)
  case("dolls, exactly 1,000", function(n)
    at(MAUVILLE, 14, 4); setDolls(0, 0); setCoins(1000)
    local seen, ok = converse(n, { 0, "yes", "B" })
    F.check(n .. ": control returns", ok, where())
    F.check(n .. ": sent home", said(seen, T.sentHome), table.concat(seen, " | "))
    F.check(n .. ": every coin spent on one TREECKO DOLL", coins() == 0 and dolls(DECOR_TREECKO_DOLL) == 1 and dolls() == 1,
      string.format("coins=%d treecko=%d dolls=%d", coins(), dolls(DECOR_TREECKO_DOLL), dolls()))
    F.check(n .. ": B on the list says goodbye", seen[#seen] == T.thatSo, seen[#seen])
  end)
  case("dolls, three in one talk", function(n)
    at(MAUVILLE, 14, 4); setDolls(0, 0); setCoins(3000)
    local seen, ok = converse(n, { 0, "yes", 1, "yes", 2, "yes", 3 })
    F.check(n .. ": control returns", ok, where())
    F.check(n .. ": one of each doll for 3,000",
      coins() == 0 and dolls(DECOR_TREECKO_DOLL) == 1 and dolls(DECOR_TORCHIC_DOLL) == 1 and dolls(DECOR_MUDKIP_DOLL) == 1,
      string.format("coins=%d dolls=%d", coins(), dolls()))
    F.check(n .. ": EXIT says goodbye", seen[#seen] == T.thatSo, seen[#seen])
  end)
  case("dolls, NO at the confirmation", function(n)
    at(MAUVILLE, 14, 4); setDolls(0, 0); setCoins(5000)
    local seen, ok = converse(n, { 1, "no" })
    F.check(n .. ": control returns", ok, where())
    F.check(n .. ": nothing taken", coins() == 5000 and dolls() == 0, string.format("coins=%d dolls=%d", coins(), dolls()))
    F.check(n .. ": goodbye", seen[#seen] == T.thatSo, seen[#seen])
  end)
  case("dolls, the shelf is full", function(n)
    at(MAUVILLE, 14, 4)
    local _, size = decorInv(DECORCAT_DOLL)
    setDolls(DECOR_PICHU_DOLL, size); setCoins(5000)
    local seen, ok = converse(n, { 0, "yes", "B" })
    F.check(n .. ": control returns", ok, where())
    F.check(n .. ": no room for another", said(seen, T.noRoomDoll), table.concat(seen, " | "))
    F.check(n .. ": coins kept, shelf unchanged", coins() == 5000 and dolls(DECOR_PICHU_DOLL) == size and dolls() == size,
      string.format("coins=%d dolls=%d/%d", coins(), dolls(), size))
  end)
  case("dolls, mash", function(n)
    at(MAUVILLE, 14, 4)
    local _, size = decorInv(DECORCAT_DOLL)
    setDolls(DECOR_PICHU_DOLL, size - 3); setCoins(9999)
    local seed, presses = SEED, 0
    local keys = { "A", "A", "A", "B", "Up", "Down", "Start", "Select" }
    for talk = 1, 6 do
      if not at(MAUVILLE, 14, 4) then break end
      F.face("Up"); F.press("A", 2)
      for i = 1, 3000 do
        if F.reportCrash(n) then break end
        if i > 30 and hasControl() then F.idle(30); if hasControl() then break end end
        seed = (seed * 1103515245 + 12345) % 2147483648
        if i % 3 == 0 then F.press(keys[(seed >> 8) % #keys + 1], 2); presses = presses + 1 else F.idle(1) end
      end
      settle(n)
    end
    local added = dolls() - (size - 3)
    F.check(n .. ": every doll cost 1,000 and the shelf never overflowed",
      added >= 0 and added <= 3 and coins() == 9999 - added * 1000 and dolls() <= size,
      string.format("seed=%d presses=%d added=%d coins=%d dolls=%d/%d", SEED, presses, added, coins(), dolls(), size))
  end)

  case("dolls, every row costs what it quotes", function(n)
    local list = findList({ "TREECKO DOLL" }, 4)
    F.check(n .. ": the doll list is in the ROM", list ~= nil)
    for row = 0, 2 do
      at(MAUVILLE, 14, 4); setDolls(0, 0); setCoins(9999)
      local _, ok = converse(n .. " row " .. row, { row, "yes", "B" })
      local price = quoted(list, row)
      F.check(string.format("%s: row %d [%s] charges its price", n, row, rowText(list, row)),
        ok and price ~= nil and 9999 - coins() == price and dolls() == 1,
        string.format("quoted=%s taken=%d dolls=%d", tostring(price), 9999 - coins(), dolls()))
    end
  end)

  -- ---- Mauville's TM counter (clerk at (13,2), talked to from (13,4)) --------------------------
  case("TMs, every row costs what it quotes", function(n)
    local list = findList({ "TM32", "TM29" }, 6)
    F.check(n .. ": the TM list is in the ROM", list ~= nil)
    for row = 0, 4 do
      at(MAUVILLE, 13, 4); clearPocket(POCKET_TM_HM); setCoins(9999)
      local _, ok = converse(n .. " row " .. row, { row, "yes", "B" })
      local price = quoted(list, row)
      F.check(string.format("%s: row %d [%s] charges its price", n, row, rowText(list, row)),
        ok and price ~= nil and 9999 - coins() == price and used(POCKET_TM_HM) == 1,
        string.format("quoted=%s taken=%d tms=%d", tostring(price), 9999 - coins(), used(POCKET_TM_HM)))
    end
  end)
  case("TMs, 1,499 coins for TM32", function(n)
    at(MAUVILLE, 13, 4); clearPocket(POCKET_TM_HM); setCoins(1499)
    local seen, ok = converse(n, { 0, "yes", "B" })
    F.check(n .. ": control returns", ok, where())
    F.check(n .. ": refused in her words", said(seen, T.short), table.concat(seen, " | "))
    F.check(n .. ": coins kept, no TM", coins() == 1499 and qty(POCKET_TM_HM, TM_DOUBLE_TEAM) == 0, "coins=" .. coins())
  end)
  case("TMs, exactly 1,500 for TM32", function(n)
    at(MAUVILLE, 13, 4); clearPocket(POCKET_TM_HM); setCoins(1500)
    local seen, ok = converse(n, { 0, "yes", "B" })
    F.check(n .. ": control returns", ok, where())
    F.check(n .. ": here you go", said(seen, T.hereYouGo), table.concat(seen, " | "))
    F.check(n .. ": every coin for one TM32", coins() == 0 and qty(POCKET_TM_HM, TM_DOUBLE_TEAM) == 1,
      string.format("coins=%d tm32=%d", coins(), qty(POCKET_TM_HM, TM_DOUBLE_TEAM)))
  end)
  case("TMs, the TM pocket is full", function(n)
    at(MAUVILLE, 13, 4); clearPocket(POCKET_TM_HM)
    local prize = { [TM_DOUBLE_TEAM] = true, [TM_PSYCHIC] = true, [TM_FLAMETHROWER] = true, [TM_THUNDERBOLT] = true, [TM_ICE_BEAM] = true }
    local cap, s = F.pocketCap(POCKET_TM_HM), 0
    for id = ITEM_TM01, ITEM_TM100 do
      if s >= cap then break end
      if not prize[id] then setSlot(POCKET_TM_HM, s, id, 1); s = s + 1 end
    end
    F.check(n .. ": setup fills the pocket", used(POCKET_TM_HM) == cap, string.format("%d/%d", used(POCKET_TM_HM), cap))
    setCoins(9999)
    local seen, ok = converse(n, { 3, "yes", "B" })
    F.check(n .. ": control returns", ok, where())
    F.check(n .. ": the bag is full", said(seen, T.bagFull), table.concat(seen, " | "))
    F.check(n .. ": coins kept, no TM24", coins() == 9999 and qty(POCKET_TM_HM, TM_THUNDERBOLT) == 0, "coins=" .. coins())
  end)
  clearPocket(POCKET_TM_HM)

  -- ---- Celadon's item counter (clerk at (2,2), talked to from (2,4)) ---------------------------
  case("items, 999 SMOKE BALLs and a full pocket", function(n)
    F.check(n .. ": at the counter", at(CELADON_PRIZES, 2, 4), where())
    clearPocket(POCKET_ITEMS)
    local cap = F.pocketCap(POCKET_ITEMS)
    setSlot(POCKET_ITEMS, 0, ITEM_SMOKE_BALL, 999)
    for s = 1, cap - 1 do setSlot(POCKET_ITEMS, s, ITEM_POTION, 1) end
    setCoins(9999)
    local seen, ok = converse(n, { 0, "yes" })
    F.check(n .. ": control returns", ok, where())
    F.check(n .. ": the bag is full", said(seen, T.bagFull), table.concat(seen, " | "))
    F.check(n .. ": coins kept, still 999", coins() == 9999 and qty(POCKET_ITEMS, ITEM_SMOKE_BALL) == 999,
      string.format("coins=%d smoke=%d", coins(), qty(POCKET_ITEMS, ITEM_SMOKE_BALL)))
  end)
  case("items, 999 SMOKE BALLs and room for a new stack", function(n)
    at(CELADON_PRIZES, 2, 4)
    clearPocket(POCKET_ITEMS)
    setSlot(POCKET_ITEMS, 0, ITEM_SMOKE_BALL, 999)
    setCoins(800)
    local seen, ok = converse(n, { 0, "yes" })
    F.check(n .. ": control returns", ok, where())
    F.check(n .. ": a 1,000th SMOKE BALL for exactly 800",
      coins() == 0 and qty(POCKET_ITEMS, ITEM_SMOKE_BALL) == 1000 and used(POCKET_ITEMS) == 2,
      string.format("coins=%d smoke=%d slots=%d", coins(), qty(POCKET_ITEMS, ITEM_SMOKE_BALL), used(POCKET_ITEMS)))
    F.check(n .. ": the obtained line names it", said(seen, "Obtained the Smoke Ball!"), table.concat(seen, " | "))
  end)
  clearPocket(POCKET_ITEMS)

  -- ---- Goldenrod's Pokemon counter (clerk at (16,2), talked to from (16,4)) ----------------------
  case("mons, exactly 120 with room in the party", function(n)
    F.check(n .. ": at the counter", at(GOLDENROD, 16, 4), where())
    setCoins(120)
    local p0 = partyCount()
    local seen, ok = converse(n, { 0, "yes", "no" })
    F.check(n .. ": control returns", ok, where())
    F.check(n .. ": ABRA joins for every coin", coins() == 0 and partyCount() == p0 + 1,
      string.format("coins=%d party %d -> %d", coins(), p0, partyCount()))
  end)
  case("mons, every row costs what it quotes", function(n)
    local list = findList({ "ABRA", "CLEFAIRY", "WOBBUFFET" }, 6)
    F.check(n .. ": the Pokemon list is in the ROM", list ~= nil)
    for row = 0, 4 do
      at(GOLDENROD, 16, 4); setCoins(9999)
      local p0, b0 = partyCount(), boxed()
      local _, ok = converse(n .. " row " .. row, { row, "yes", p0 < 6 and "no" or nil })
      local price = quoted(list, row)
      F.check(string.format("%s: row %d [%s] charges its price", n, row, rowText(list, row)),
        ok and price ~= nil and 9999 - coins() == price and partyCount() + boxed() == p0 + b0 + 1,
        string.format("quoted=%s taken=%d party %d -> %d", tostring(price), 9999 - coins(), p0, partyCount()))
    end
  end)
  case("mons, full party and full boxes", function(n)
    F.check(n .. ": at the counter", at(GOLDENROD, 16, 4), where())
    F.check(n .. ": a party to copy", partyCount() >= 1 and present(S.gParties), "party=" .. partyCount())
    for i = partyCount(), 5 do
      for o = 0, S.Pokemon.size - 1 do F.w8(S.gParties + i * S.Pokemon.size + o, F.r8(S.gParties + o)) end
    end
    F.w8(S.gPartiesCount, 6)
    F.dbg(); F.idle(60); F.sel(1); F.idle(40); F.sel(1); F.idle(40); F.sel(0); F.idle(240)
    settle(n .. " fill")
    F.check(n .. ": setup fills every box", boxed() == BOXES * PER_BOX and partyCount() == 6, "boxed=" .. boxed())
    at(GOLDENROD, 16, 4)
    setCoins(120)
    local seen, ok = converse(n, { 0, "yes" })
    F.check(n .. ": control returns", ok, where())
    F.check(n .. ": no room", said(seen, T.noRoomMon), table.concat(seen, " | "))
    F.check(n .. ": coins kept, nothing added", coins() == 120 and partyCount() == 6 and boxed() == BOXES * PER_BOX,
      string.format("coins=%d party=%d boxed=%d", coins(), partyCount(), boxed()))
  end)
  case("mons, one free box slot at exactly 120", function(n)
    at(GOLDENROD, 16, 4)
    local last = box(BOXES * PER_BOX - 1)
    for o = 0, S.BoxPokemon.size - 1 do F.w8(last + o, 0) end
    setCoins(120)
    local b0 = boxed()
    local seen, ok = converse(n, { 0, "yes" })
    F.check(n .. ": control returns", ok, where())
    F.check(n .. ": ABRA fills the last slot for every coin", coins() == 0 and boxed() == b0 + 1 and partyCount() == 6,
      string.format("coins=%d boxed %d -> %d", coins(), b0, boxed()))
  end)

  F.L("frames " .. emu.framecount())
  F.finish()
end)

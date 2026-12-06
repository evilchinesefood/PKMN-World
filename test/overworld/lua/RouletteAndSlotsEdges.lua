-- The Game Corner roulette tables and Mauville's slot machines at their coin edges, played with real
-- input.
--
-- Roulette (no suite had played it): Mauville's table 1 (minimum wager 1) and table 2 (minimum 3)
-- and Goldenrod's table at 0, 1, 2 and 3 coins, near 9,999 and at 9,999, each round driven
-- through the bet grid with a seeded mash of A and the D-pad and left at "Keep playing?" by B
-- after a set number of balls. The coins live in the roulette task (data[13]) until the game ends,
-- so the suite reads that counter at every "Keep playing?" and requires it to stay between 0 and
-- 9,999, and requires the saved coins after the screen fades back to equal the last counter. A
-- table that cannot be played must say so in its own words and leave the coins alone. A soft reset
-- in the middle of a spin, after a save at the table, must Continue with the saved coins.
--
-- A table that is declined with B must also leave the coins alone.
--
-- Slots: Mauville's machine 0 at 0, 1, 2, 9,998 and 9,999 coins and through a seeded mash of A, B
-- and Start, and Celadon's machine 5 at 0, 1 and 9,999. The machine keeps its own count until the
-- game ends, so the saved balance must stay within 0 to 9,999 and be untouched when nothing spun.
--
-- Every case must hand control back on a walkable field with no crash screen. Setup is a coordinate
-- warp, the COIN CASE and the coin balance; every bet, spin and answer is real input.
--
-- PW_TABLES_SEED reseeds the mashes (default 29). PW_TABLES_ONLY=<text> runs matching cases.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/RouletteAndSlotsEdges.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "RouletteAndSlotsEdges")

local CONTEXT_SHUTDOWN = 2
local BUF = S.gStringVar4 + 900
local SEED = tonumber(os.getenv("PW_TABLES_SEED") or "29")
local ONLY = os.getenv("PW_TABLES_ONLY")
local MAX_COINS = 9999
local POCKET_KEY_ITEMS = 4
local ITEM_COIN_CASE = 718
local USM_ICO_SAVE = 7
local SENTINEL = 0xFFFF
local T_COINS = 13

local MAUVILLE = { g = 10, m = 3 }
local GOLDENROD = { g = 84, m = 12 }

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function key16() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function coins() return F.r16(F.sb1() + S.SaveBlock1.coins) ~ key16() end
local function setCoins(v) F.w16(F.sb1() + S.SaveBlock1.coins, v ~ key16()) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function taskWith(fn)
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & ~1) == (fn & ~1) then return a end
  end
  return nil
end
local function yesNo() return taskWith(S.Task_CallYesOrNoCallback) end
local function taskData(t, i) return F.rs16(t + S.Task.data + i * 2) end

local function decode(addr)
  local out = {}
  for i = 0, 199 do
    local b = F.r8(addr + i)
    if b == 0xFF then break end
    local c
    if b == 0x00 then c = " "
    elseif b >= 0xA1 and b <= 0xAA then c = string.char(48 + b - 0xA1)
    elseif b >= 0xBB and b <= 0xD4 then c = string.char(65 + b - 0xBB)
    elseif b >= 0xD5 and b <= 0xEE then c = string.char(97 + b - 0xD5)
    else
      c = ({ [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xB0] = "...", [0xB4] = "'", [0xB8] = ",",
             [0xFA] = "\\l", [0xFB] = "\\p", [0xFE] = "\\n" })[b] or string.format("<%02X>", b)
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
-- The refusal and the NO at the minimum-wager question unlock the field without resuming the script
-- context, which `special PlayRoulette` left waiting (its implicit waitstate). Upstream does the same
-- (pokeemerald-expansion data/specials.inc:181 and src/roulette.c:3400-3419), and a waiting context
-- does not hold the player, so these paths are judged by the field lock alone.
local function freed(tag)
  for i = 1, 300 do
    if F.reportCrash(tag) then return false end
    if F.ow() and F.r8(S.sLockFieldControls) == 0 then F.idle(10); return true end
    if i % 60 == 0 then F.press("A", 2) else F.idle(1) end
  end
  F.shot(tag:gsub("[^%w]+", "_") .. "_locked")
  return false
end
local function walkable(tag)
  if F.reportCrash(tag) then return false end
  for _, d in ipairs({ { "Down", "Up" }, { "Up", "Down" }, { "Left", "Right" }, { "Right", "Left" } }) do
    if F.step(d[1]) then F.step(d[2]); return true end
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
local function wanted(name) return not ONLY or name:find(ONLY, 1, true) ~= nil end
local function case(name, fn)
  if not wanted(name) then return end
  F.L("== " .. name)
  fn(name)
end

local TEXT = {
  notEnough = "You don't have enough COINS.",
  minBet1 = "The minimum wager at this table\\nis 1. Do you want to play?",
  minBet3 = "The minimum wager at this table\\nis 3. Do you want to play?",
}

-- One visit to a roulette table: face it, answer the minimum-wager question (A for YES unless
-- opts.answer is "B"), play `balls` balls through a seeded mash on the bet grid, then B at "Keep
-- playing?". opts.quiet skips the screenshots; opts.seed reseeds the mash. Returns what happened.
local function roulette(tag, map, x, y, facing, have, balls, opts)
  opts = opts or {}
  local function shot(what) if not opts.quiet then F.shot(tag:gsub("[^%w]+", "_") .. "_" .. what) end end
  local r = { entered = false, balls = 0, counters = {}, text = "", bad = nil }
  if not at(map, x, y) then r.bad = "no table " .. where(); return r end
  setCoins(have)
  F.w8(S.gStringVar4, 0xFF)
  F.face(facing)
  F.press("A", 2)
  for _ = 1, 240 do
    if yesNo() or hasControl() then break end
    F.idle(1)
  end
  F.idle(10)
  r.text = decode(S.gStringVar4)
  if not yesNo() then
    shot("refused")
    F.press("A", 2)
    r.back = freed(tag)
    return r
  end
  shot("entry")
  if opts.answer == "B" then
    F.press("B", 2)
    r.back = freed(tag)
    return r
  end
  F.press("A", 2)
  for _ = 1, 600 do if not F.ow() then r.entered = true; break end F.idle(1) end
  local seed = opts.seed or SEED
  local keys = { "A", "A", "Left", "Up", "Right", "Down" }
  local shotSpin = false
  for i = 1, 40000 do
    if F.reportCrash(tag) then r.bad = "crash"; break end
    if F.ow() and i > 60 then break end
    local yn = not F.ow() and yesNo()
    if yn then
      local c = taskData(yn, T_COINS)
      r.balls = r.balls + 1
      r.counters[#r.counters + 1] = c
      if c < 0 or c > MAX_COINS then r.bad = "counter " .. c end
      if r.balls == 1 then shot("keep_playing") end
      r.quitAt = r.balls >= balls and c or nil
      F.press(r.balls >= balls and "B" or "A", 2)
      for _ = 1, 120 do if not yesNo() then break end F.idle(1) end
    else
      seed = (seed * 1103515245 + 12345) % 2147483648
      if i % 8 == 0 then F.press(keys[(seed >> 8) % #keys + 1], 2) else F.idle(1) end
      if not shotSpin and i == 900 then shotSpin = true; shot("spin") end
    end
  end
  r.back = settle(tag)
  return r
end

local function driveSave()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == 1 and "done" or "failed"
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout"
end
local function softReset()
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  instantText()
  local ptr = F.r32(S.gBagPockets + POCKET_KEY_ITEMS * S.BagPocket.stride)
  local slot = F.pocketCap(POCKET_KEY_ITEMS) - 1
  F.w16(ptr + slot * 4, ITEM_COIN_CASE); F.w16(ptr + slot * 4 + 2, 1 ~ key16())
  F.check("the COIN CASE is in the bag", F.itemCount(ITEM_COIN_CASE) == 1)

  -- ---- Roulette that cannot start --------------------------------------------------------------
  for _, c in ipairs({ { "roulette, table 1 with 0 coins", 13, 0 }, { "roulette, table 2 with 2 coins", 17, 2 } }) do
    case(c[1], function(n)
      local r = roulette(n, MAUVILLE, c[2], 7, "Right", c[3], 0)
      F.check(n .. ": refused in its words", not r.entered and r.text == TEXT.notEnough, "text=[" .. r.text .. "]")
      F.check(n .. ": coins kept, the field unlocks", r.back and coins() == c[3], string.format("coins=%d %s", coins(), where()))
      F.check(n .. ": the field is walkable", walkable(n), where())
    end)
  end
  case("roulette, table 1 declined with B", function(n)
    local r = roulette(n, MAUVILLE, 13, 7, "Right", 40, 0, { answer = "B" })
    F.check(n .. ": asked, then never started", r.text == TEXT.minBet1 and not r.entered, "text=[" .. r.text .. "]")
    F.check(n .. ": coins kept, the field unlocks", r.back and coins() == 40, string.format("coins=%d %s", coins(), where()))
    F.check(n .. ": the field is walkable", walkable(n), where())
  end)

  -- ---- Roulette that plays ---------------------------------------------------------------------
  local function played(n, map, x, y, facing, have, balls, minBet)
    local r = roulette(n, map, x, y, facing, have, balls)
    F.check(n .. ": asked the right minimum", r.text == (minBet == 1 and TEXT.minBet1 or TEXT.minBet3), "text=[" .. r.text .. "]")
    F.check(n .. ": the game ran and control returns", r.entered and r.back and r.bad == nil,
      string.format("entered=%s back=%s bad=%s %s", tostring(r.entered), tostring(r.back), tostring(r.bad), where()))
    -- Quitting at "Keep playing?" banks the count shown there; running dry banks what is left.
    local banked = r.quitAt ~= nil and coins() == r.quitAt or r.quitAt == nil and coins() < minBet
    F.check(n .. ": the saved coins are what the game counted", coins() <= MAX_COINS and banked,
      string.format("seed=%d balls=%d counters=%s quitAt=%s coins=%d", SEED, r.balls, table.concat(r.counters, ","),
        tostring(r.quitAt), coins()))
    F.shot(n:gsub("[^%w]+", "_") .. "_back")
    F.check(n .. ": the field is walkable", walkable(n), where())
    return r
  end
  case("roulette, table 1 with 1 coin", function(n) played(n, MAUVILLE, 13, 7, "Right", 1, 6, 1) end)
  case("roulette, table 2 with 3 coins", function(n) played(n, MAUVILLE, 17, 7, "Right", 3, 6, 3) end)
  case("roulette, table 1 at 9,990 for twelve balls", function(n) played(n, MAUVILLE, 13, 7, "Right", 9990, 12, 1) end)
  case("roulette, table 1 at 9,999", function(n)
    local r = played(n, MAUVILLE, 13, 7, "Right", MAX_COINS, 3, 1)
    F.check(n .. ": the first ball costs one coin and a win stops at the cap",
      r.counters[1] == MAX_COINS - 1 or r.counters[1] == MAX_COINS, "counters=" .. table.concat(r.counters, ","))
  end)
  -- From 9,998 a 3-coin wager leaves 9,995, and the smallest win (3 x 3) would make 10,004. One
  -- ball per visit, each from 9,998 and with its own mash seed, until a ball wins.
  case("roulette, table 2 at 9,998, a win passes the cap", function(n)
    local seen, banked, capped = {}, true, false
    for v = 1, 25 do
      local r = roulette(n .. " visit " .. v, MAUVILLE, 17, 7, "Right", 9998, 1, { quiet = v > 1, seed = SEED + v })
      local c = r.counters[1]
      seen[#seen + 1] = tostring(c)
      banked = banked and r.entered and r.back and r.bad == nil and c ~= nil and coins() == c
      if c == MAX_COINS then capped = true; break end
    end
    F.shot("roulette_9998_capped_back")
    F.check(n .. ": every visit banked its count", banked, string.format("seed=%d counters=%s coins=%d", SEED, table.concat(seen, ","), coins()))
    F.check(n .. ": a win stopped at 9,999", capped, string.format("seed=%d counters=%s", SEED, table.concat(seen, ",")))
    F.check(n .. ": the field is walkable", walkable(n), where())
  end)
  case("roulette, Goldenrod with 3 coins", function(n) played(n, GOLDENROD, 17, 7, "Right", 3, 6, 3) end)
  case("roulette, Goldenrod at 9,999", function(n) played(n, GOLDENROD, 17, 7, "Right", MAX_COINS, 6, 3) end)

  -- ---- Soft reset in the middle of a spin -----------------------------------------------------
  case("roulette, soft reset mid-spin", function(n)
    F.check(n .. ": at the table", at(MAUVILLE, 13, 7), where())
    setCoins(500)
    F.face("Right")
    local saved = driveSave()
    F.check(n .. ": saved at the table", saved == "done", saved)
    settle(n .. " save")
    F.face("Right")
    F.press("A", 2)
    for _ = 1, 240 do if yesNo() then break end F.idle(1) end
    F.idle(10); F.press("A", 2)
    for _ = 1, 600 do if not F.ow() then break end F.idle(1) end
    local inGame = not F.ow()
    for _ = 1, 400 do F.idle(1) end
    for _ = 1, 6 do F.press("A", 2); F.idle(30) end
    F.idle(60)
    F.shot("soft_reset_mid_spin")
    F.check(n .. ": the roulette was running", inGame and not F.ow(), "cb2=" .. string.format("%08X", F.cb2()))
    softReset()
    F.idle(60)
    local booted = F.boot(nil, true)
    F.check(n .. ": continued to the field", booted)
    F.check(n .. ": the saved coins are back", booted and coins() == 500, "coins=" .. coins())
    F.check(n .. ": at the table again", booted and F.grp() == MAUVILLE.g and F.mapn() == MAUVILLE.m, where())
    F.check(n .. ": control returns", booted and settle(n .. " continue"), where())
    instantText()
  end)

  -- ---- Slot machines: Mauville's machine 0 from (1,6), Celadon's machine 5 from (4,9) -------------
  -- Celadon asks "Want to play?" first (MSGBOX_YESNO), answered YES.
  local MAUVILLE_SLOT = { map = MAUVILLE, x = 1, y = 6 }
  local CELADON_SLOT = { map = { g = 44, m = 14 }, x = 4, y = 9, asks = true }
  local function slots(n, have, play, machine)
    machine = machine or MAUVILLE_SLOT
    if not at(machine.map, machine.x, machine.y) then F.check(n .. ": at the machine", false, where()); return end
    setCoins(have)
    F.face("Right")
    F.press("A", 2)
    if machine.asks then
      for _ = 1, 240 do if taskWith(S.Task_HandleYesNoInput) then break end F.idle(1) end
      F.idle(10); F.press("A", 2)
    end
    local started = false
    for _ = 1, 600 do if not F.ow() then started = true; break end F.idle(1) end
    F.idle(300)
    F.check(n .. ": the machine starts", started, where())
    if not started then settle(n); return end
    F.shot(n:gsub("[^%w]+", "_") .. "_machine")
    local spun = play()
    F.shot(n:gsub("[^%w]+", "_") .. "_played")
    -- B asks "Quit the game?" (or closes a message); A answers YES.
    for _ = 1, 80 do
      if F.ow() then break end
      if F.reportCrash(n) then break end
      F.press("B", 2); F.idle(30)
      if F.ow() then break end
      F.press("A", 2); F.idle(60)
    end
    F.check(n .. ": control returns", settle(n), where())
    F.check(n .. ": the balance stays in the case", coins() >= 0 and coins() <= MAX_COINS, "coins=" .. coins())
    if not spun then F.check(n .. ": no spin, no change", coins() == have, string.format("coins %d -> %d", have, coins())) end
    F.check(n .. ": the field is walkable", walkable(n), where())
  end
  local function stopReels() for _ = 1, 3 do F.idle(60); F.press("A", 2) end F.idle(400) end
  case("slots, 0 coins", function(n)
    slots(n, 0, function() F.press("Down", 2); F.idle(30); F.press("R", 2); F.idle(60); F.press("A", 2); F.idle(30); return false end)
  end)
  case("slots, 1 coin", function(n)
    slots(n, 1, function() F.press("Down", 2); F.idle(20); F.press("A", 2); F.idle(60); stopReels(); return true end)
  end)
  case("slots, 2 coins and a max bet", function(n)
    slots(n, 2, function() F.press("R", 2); F.idle(60); F.press("A", 2); F.idle(30); return false end)
  end)
  case("slots, 9,998 and a one-coin bet", function(n)
    slots(n, 9998, function() F.press("Down", 2); F.idle(20); F.press("A", 2); F.idle(60); stopReels(); return true end)
  end)
  case("slots, 9,999", function(n)
    slots(n, MAX_COINS, function() F.press("R", 2); F.idle(30); F.press("Down", 2); F.idle(30); F.press("A", 2); F.idle(60); return false end)
  end)
  case("slots, mash of A, B and Start through the reels", function(n)
    slots(n, 300, function()
      local seed, keys = SEED, { "A", "B", "Start", "A", "Down", "R" }
      for i = 1, 3000 do
        if F.reportCrash(n) or F.ow() then break end
        seed = (seed * 1103515245 + 12345) % 2147483648
        if i % 5 == 0 then F.press(keys[(seed >> 8) % #keys + 1], 2) else F.idle(1) end
      end
      return true
    end)
  end)

  case("Celadon slots, 0 coins", function(n)
    slots(n, 0, function() F.press("Down", 2); F.idle(30); F.press("A", 2); F.idle(30); return false end, CELADON_SLOT)
  end)
  case("Celadon slots, 1 coin", function(n)
    slots(n, 1, function() F.press("Down", 2); F.idle(20); F.press("A", 2); F.idle(60); stopReels(); return true end, CELADON_SLOT)
  end)
  case("Celadon slots, 9,999", function(n)
    slots(n, MAX_COINS, function() F.press("R", 2); F.idle(30); F.press("A", 2); F.idle(60); return false end, CELADON_SLOT)
  end)

  F.L("frames " .. emu.framecount())
  F.finish()
end)

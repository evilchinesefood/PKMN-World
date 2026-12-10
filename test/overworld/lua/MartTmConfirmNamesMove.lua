-- MartTmConfirmNamesMove.lua -- stress pass 22, lane shops.
--
-- A Poke Mart that sells TMs asks "You wanted TM38?" and nothing on the buy screen names the move:
-- the list row is the item name and the description is the move's effect. Every other TM line in the
-- game names it: a found or hidden TM, an NPC's TM gift (#1205, the owner chose "Obtained the TM05
-- Roar!"), the Game Corner prize clerks ("So your choice is the TM32 Double Team?") and the Bag's TM
-- pocket. FireRed's own TM mart printed the move name above the description.
--
-- Every row of the five TM marts is played: Lilycove Department Store 4F (Hoenn), the Slateport
-- market's Power TM clerk (Hoenn), Celadon Department Store 2F (Kanto), Goldenrod Department Store
-- 5F (Johto) and the World Transit hub's TM vendor. Each row's confirmation must read "You wanted TMnn <move>?" with the price on the
-- second line, and NO must leave the money and the TM pocket alone. Then the first row of each mart
-- is bought with YES: the money drops by the quoted price and that TM is in the Bag. Setup is a
-- coordinate warp, the money and an empty TM pocket; the clerk, Buy, the list, YES and NO are real
-- input. The confirmation is read from gStringVar4, where the shop expands it before printing.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/MartTmConfirmNamesMove.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "MartTmConfirmNamesMove")

local CONTEXT_SHUTDOWN = 2
local BUF = S.gStringVar4 + 900
local POCKET_TM_HM = 2
local ITEM_TM01 = 582

-- TM number -> the move it teaches, as the Bag's TM pocket prints it.
local MOVE = {
  [2] = "Dragon Claw", [4] = "Calm Mind", [5] = "Roar", [10] = "Hidden Power", [13] = "Ice Beam",
  [14] = "Blizzard", [15] = "Hyper Beam", [16] = "Light Screen", [17] = "Protect", [20] = "Safeguard",
  [24] = "Thunderbolt", [25] = "Thunder", [26] = "Earthquake", [28] = "Dig", [29] = "Psychic",
  [30] = "Shadow Ball", [31] = "Brick Break", [33] = "Reflect", [35] = "Flamethrower", [38] = "Fire Blast",
  [43] = "Secret Power", [45] = "Attract",
}

local MARTS = {
  { name = "Lilycove 4F", g = 13, m = 19, x = 9, y = 4, face = "Down", rows = 8 },
  -- He stands in the market once the Route 111 Secret Power gift clears his hide flag.
  { name = "Slateport Power TMs", g = 0, m = 1, x = 11, y = 48, face = "Up", rows = 2, clear = 0x3B4 },
  { name = "Celadon 2F", g = 44, m = 1, x = 3, y = 6, face = "Left", rows = 6 },
  { name = "Goldenrod 5F", g = 84, m = 8, x = 17, y = 9, face = "Down", rows = 8 },
  { name = "World Transit hub", g = 100, m = 0, x = 19, y = 10, face = "Down", rows = 16 },
}

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function key32() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) end
local function key16() return key32() & 0xFFFF end
local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ key32()) end
local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride) end
local function clearPocket(p)
  local ptr = pocketPtr(p)
  for s = 0, F.pocketCap(p) - 1 do F.w16(ptr + s * 4, 0); F.w16(ptr + s * 4 + 2, 0 ~ key16()) end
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
local function waitTask(fn, frames, pageA)
  for i = 1, frames do
    if taskUp(fn) then F.idle(6); return true end
    if F.reportCrash("wait") then return false end
    if pageA and i % 30 == 0 then F.press("A", 2) else F.idle(1) end
  end
  return false
end

-- charmap.txt: ' ' 00, '0'-'9' A1-AA, '!' AB, '?' AC, '.' AD, '-' AE, '\'' B4, '¥' B7, ',' B8,
-- 'A'-'Z' BB-D4, 'a'-'z' D5-EE, ':' F0, '\n' FE, EOS FF.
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
      c = ({ [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xAE] = "-", [0xB4] = "'", [0xB7] = "Y",
             [0xB8] = ",", [0xF0] = ":", [0xFE] = "\\n" })[b] or string.format("<%02X>", b)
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
  F.shot(tag:gsub("[^%w]+", "_") .. "_stuck")
  return false
end
local function runScript(bytes)
  for i, v in ipairs(bytes) do F.w8(BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
end
local function clearFlag(id)
  runScript({ 0x2A, id & 0xFF, id >> 8, 0x02 })
  for _ = 1, 300 do F.idle(1); if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then return end end
end
local function warp(g, n, x, y)
  runScript({ 0x39, g, n, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
  for _ = 1, 600 do
    F.idle(4)
    local px, py = F.pos()
    if F.grp() == g and F.mapn() == n and px == x and py == y and hasControl() then F.idle(30); instantText(); return true end
  end
  return false
end

-- The mart's stock, read from sMartInfo { callback; menuActions; const u16 *itemList; u16 itemCount; }.
local function stock()
  local list, count = F.r32(S.sMartInfo + 8), F.r16(S.sMartInfo + 12)
  local items = {}
  for i = 0, count - 1 do items[#items + 1] = F.r16(list + i * 2) end
  return items
end

local function playMart(mart)
  local tag = mart.name
  F.L("== " .. tag)
  if mart.clear then clearFlag(mart.clear) end
  if not F.check(tag .. ": at the clerk", warp(mart.g, mart.m, mart.x, mart.y), where()) then return end
  setMoney(999999); clearPocket(POCKET_TM_HM)
  F.face(mart.face)
  F.press("A", 2)
  -- The clerk's greeting waits for A before the Buy / Sell / Quit menu.
  if not F.check(tag .. ": the shop menu opens", waitTask(S.Task_ShopMenu, 300, true)) then settle(tag); return end
  F.press("A", 2)
  if not F.check(tag .. ": the buy list opens", waitTask(S.Task_BuyMenu, 300)) then settle(tag); return end
  F.idle(20)
  local items = stock()
  F.check(tag .. ": " .. mart.rows .. " TMs for sale", #items == mart.rows, "count=" .. #items)

  local named, firstPrice = 0, nil
  for row, id in ipairs(items) do
    local n = id - ITEM_TM01 + 1
    local want = string.format("You wanted TM%02d %s?", n, MOVE[n] or "?")
    if row > 1 then F.press("Down", 2); F.idle(10) end
    F.press("A", 2)
    local up = waitTask(S.Task_CallYesOrNoCallback, 120)
    local text = decode(S.gStringVar4)
    local first, second = text:match("^(.-)\\n(.*)$")
    local quoted = second and second:match("^That'll be Y([%d,]+)%. Will that be okay%?$")
    local price = quoted and tonumber((quoted:gsub(",", "")))
    if row == 1 then firstPrice = price end
    F.shot(string.format("%s_row%02d", tag:gsub("[^%w]+", "_"), row))
    local ok = up and first == want and price ~= nil
    if ok then named = named + 1 end
    F.check(string.format("%s: row %d names TM%02d's move", tag, row, n), ok,
      string.format("yesno=%s got [%s] want [%s\\nThat'll be Y<price>. Will that be okay?]", tostring(up), text, want))
    F.press("B", 2)
    F.check(string.format("%s: row %d NO goes back to the list", tag, row), waitTask(S.Task_BuyMenu, 120))
  end
  F.check(tag .. ": NO took nothing", F.money() == 999999 and used(POCKET_TM_HM) == 0,
    string.format("money=%d tms=%d named=%d/%d", F.money(), used(POCKET_TM_HM), named, #items))

  -- Back to the first row and buy it.
  for _ = 2, #items do F.press("Up", 2); F.idle(10) end
  F.press("A", 2)
  waitTask(S.Task_CallYesOrNoCallback, 120)
  F.press("A", 2)
  F.idle(40)
  F.shot(tag:gsub("[^%w]+", "_") .. "_bought")
  F.press("A", 2)
  waitTask(S.Task_BuyMenu, 300)
  F.check(tag .. ": YES buys the first TM for its quoted price",
    firstPrice ~= nil and F.money() == 999999 - firstPrice and qty(POCKET_TM_HM, items[1]) == 1,
    string.format("quoted=%s money=%d tm=%d", tostring(firstPrice), F.money(), qty(POCKET_TM_HM, items[1])))

  F.press("B", 2)
  waitTask(S.Task_ShopMenu, 300)
  F.press("B", 2)
  F.check(tag .. ": control returns", settle(tag), where())
end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  instantText()
  for _, mart in ipairs(MARTS) do playMart(mart) end
  F.L("frames " .. emu.framecount())
  F.finish()
end)

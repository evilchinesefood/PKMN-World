-- CounterAmountCommas.lua -- stress pass 22, lane commas, issue #1267 (the owner chose B).
--
-- A Poke Mart in each region writes every amount of money from 1,000 up with a comma between groups
-- of three digits, as the game's own counter lists do ("50 COINS ¥1,000"): the money box at 999,999,
-- each price in the list column, the price box beside the quantity and the "That will be" line.
-- Amounts under 1,000 have no comma. Hoenn is Lilycove Department Store 2F's right clerk (Max Potion
-- ¥2,500), Kanto is Celadon Department Store 4F (King's Rock ¥10,000) and Johto is Goldenrod
-- Department Store 2F (Fire Stone ¥3,000).
--
-- Setup is a coordinate warp and the money; the clerk, Buy, the cursor, the quantity, NO and the way
-- out are real input. The boxes and the column are read from the windows' own pixel buffers: each
-- drawn glyph is a run of columns holding the text colour, and a comma is a narrow glyph whose ink
-- starts well below the digits' top row. A price must read 1 to 3 digits, then groups of a comma
-- and 3 digits. The line is read from gStringVar4, where the shop expands it before printing. NO
-- must leave the money alone.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/CounterAmountCommas.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "CounterAmountCommas")

local CONTEXT_SHUTDOWN = 2
local BUF = S.gStringVar4 + 900
local MONEY = 999999
-- src/shop.c sShopBuyMenuWindowTemplates: WIN_MONEY, WIN_ITEM_LIST, WIN_QUANTITY_PRICE base blocks.
local BASE_MONEY, BASE_LIST, BASE_QTY = 0x1E, 0x32, 0x18E
local ROWS_SHOWN = 8

-- down: presses from the first row to the row bought; price: that row's price.
local MARTS = {
  { region = "hoenn", name = "Lilycove 2F right clerk", g = 13, m = 17, x = 10, y = 7, face = "Up", down = 3, price = 2500 },
  { region = "kanto", name = "Celadon 4F", g = 44, m = 3, x = 3, y = 14, face = "Up", down = 9, price = 10000 },
  { region = "johto", name = "Goldenrod 2F", g = 84, m = 5, x = 14, y = 9, face = "Down", down = 11, price = 3000 },
}

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function key32() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) end
local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ key32()) end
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
local function settle(tag)
  for i = 1, 900 do
    if F.reportCrash(tag) then return false end
    if hasControl() then F.idle(30); if hasControl() then return true end end
    if i % 15 == 0 then F.press("B", 2) else F.idle(1) end
  end
  F.shot(tag .. "_stuck")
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
local function warp(g, n, x, y)
  runScript({ 0x39, g, n, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
  for _ = 1, 600 do
    F.idle(4)
    local px, py = F.pos()
    if F.grp() == g and F.mapn() == n and px == x and py == y and hasControl() then F.idle(30); instantText(); return true end
  end
  return false
end

-- charmap.txt: ' ' 00, '0'-'9' A1-AA, '?' AC, '.' AD, '\'' B4, '¥' B7, ',' B8, 'A'-'Z' BB-D4, 'a'-'z' D5-EE.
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
      c = ({ [0xAC] = "?", [0xAD] = ".", [0xB4] = "'", [0xB7] = "Y", [0xB8] = ",", [0xFE] = " " })[b] or "~"
    end
    out[#out + 1] = c
  end
  return table.concat(out)
end

-- "2,500" and "999,999" are grouped; "2500" is not; "700" is.
local function grouped(s)
  local head, rest = s:match("^(%d%d?%d?)(.*)$")
  if not head then return false end
  while rest ~= "" do
    local nxt = rest:match("^,%d%d%d(.*)$")
    if not nxt then return false end
    rest = nxt
  end
  return true
end

-- The live BG0 window with this base block.
local function window(base)
  for i = 0, 31 do
    local b = S.gWindows + i * S.Window.stride
    if F.r8(b + S.Window.bg) == 0 and F.r32(b + S.Window.tileData) ~= 0 and F.r16(b + S.Window.baseBlock) == base then
      return { w = F.r8(b + S.Window.width), h = F.r8(b + S.Window.height), data = F.r32(b + S.Window.tileData) }
    end
  end
end
local function pixel(w, x, y)
  local byte = F.r8(w.data + ((y >> 3) * w.w + (x >> 3)) * 32 + (y & 7) * 4 + ((x & 7) >> 1))
  if (x & 1) == 0 then return byte & 15 end
  return byte >> 4
end
-- Glyphs are runs of columns holding the foreground colour (2 in every window here); the shadow
-- (3) fills the column between two glyphs, so it is left out.
local function glyphs(w, y0)
  local out, cur = {}, nil
  for x = 0, w.w * 8 - 1 do
    local top
    for y = y0, y0 + 15 do
      if pixel(w, x, y) == 2 then top = top or y - y0 end
    end
    if top then
      if cur then cur.r = x; cur.top = math.min(cur.top, top)
      else cur = { l = x, r = x, top = top } end
    elseif cur then out[#out + 1] = cur; cur = nil end
  end
  if cur then out[#out + 1] = cur end
  return out
end
-- The rightmost run of glyphs (the amount, right-aligned) as "Ydd,ddd": the ¥, then d per digit and
-- "," per comma. nil when the band has no glyphs.
local function amountShape(w, y0)
  local g = glyphs(w, y0)
  if #g == 0 then return nil end
  local first = #g
  while first > 1 and g[first].l - g[first - 1].r - 1 < 5 do first = first - 1 end
  local digitTop = 99
  for i = first, #g do digitTop = math.min(digitTop, g[i].top) end
  local s = { "Y" }
  for i = first + 1, #g do
    local narrow, low = g[i].r - g[i].l + 1 <= 3, g[i].top >= digitTop + 4
    s[#s + 1] = (narrow and low) and "," or "d"
  end
  return table.concat(s)
end
local function shapeOk(shape) return shape ~= nil and grouped(shape:sub(2):gsub("d", "0")) end

local function playMart(mart)
  local tag = mart.region .. " " .. mart.name
  local shot = mart.region
  F.L("== " .. tag)
  if not F.check(tag .. ": at the clerk", warp(mart.g, mart.m, mart.x, mart.y), where()) then return end
  setMoney(MONEY)
  F.face(mart.face)
  F.press("A", 2)
  if not F.check(tag .. ": the shop menu opens", waitTask(S.Task_ShopMenu, 300, true)) then settle(tag); return end
  F.press("A", 2)
  if not F.check(tag .. ": the buy list opens", waitTask(S.Task_BuyMenu, 300)) then settle(tag); return end
  F.idle(20)
  F.shot(shot .. "_list")

  -- The box: the money box at 999,999.
  local money = window(BASE_MONEY)
  local shape = money and amountShape(money, 0)
  F.check(tag .. ": the money box reads 999,999", shape == "Yddd,ddd", tostring(shape))

  -- The column: every price in the list, before and after scrolling to the row bought.
  local list = window(BASE_LIST)
  local function column(when)
    local bad, wide, n = {}, 0, 0
    for r = 0, ROWS_SHOWN - 1 do
      local sh = amountShape(list, r * 16)
      if sh and sh:sub(1, 1) == "Y" and sh:find("d") then
        n = n + 1
        if not shapeOk(sh) then bad[#bad + 1] = r .. ":" .. sh end
        if sh:find(",") then wide = wide + 1 end
      end
    end
    F.check(string.format("%s: every price in the column is grouped (%s)", tag, when), list and n > 0 and #bad == 0,
      string.format("rows=%d bad=%s", n, table.concat(bad, " ")))
    return wide
  end
  column("first page")
  for _ = 1, mart.down do F.press("Down", 2); F.idle(8) end
  F.idle(20)
  F.shot(shot .. "_row")
  F.check(tag .. ": the column shows a price of 1,000 or more with its comma", column("at the row bought") > 0)

  -- The price box beside the quantity, then the line.
  F.press("A", 2)
  if not F.check(tag .. ": the quantity box opens", waitTask(S.Task_BuyHowManyDialogueHandleInput, 120)) then settle(tag); return end
  F.idle(10)
  F.shot(shot .. "_qty")
  local qty = window(BASE_QTY)
  shape = qty and amountShape(qty, 0)
  F.check(tag .. ": the price box reads " .. mart.price, shapeOk(shape) and shape:find(",") ~= nil, tostring(shape))
  F.press("A", 2)
  local up = waitTask(S.Task_CallYesOrNoCallback, 120)
  local text = decode(S.gStringVar4)
  local amount = text:match("That will be Y([%d,]+)%.")
  F.shot(shot .. "_line")
  F.check(tag .. ": the line quotes the price with its comma", up and amount ~= nil and grouped(amount)
    and tonumber((amount:gsub(",", ""))) == mart.price, text)
  F.press("B", 2)
  F.check(tag .. ": NO goes back to the list", waitTask(S.Task_BuyMenu, 120))
  F.check(tag .. ": NO spends nothing", F.money() == MONEY, "money=" .. F.money())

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

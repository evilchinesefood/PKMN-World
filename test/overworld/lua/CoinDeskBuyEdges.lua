-- The Celadon and Mauville coin desks at their edges, played with real menu input.
--
-- Each desk is asked for coins with no COIN CASE, then with a COIN CASE the player finds in the
-- Goldenrod Underground (Johto): at money 0, one short of each row's price, exactly the price, with
-- 9,950 coins held (49 fit, for 980) and with a full case of 9,999, and under a seeded mash on the
-- desk's menu. Every talk checks the money, the coins and the exact text of the clerk's last line,
-- read from gStringVar4 where ShowFieldMessage expands it. Only the wallet and the coin balance are
-- seeded. Every talk must hand control back with no crash screen and a walkable field.
--
-- PW_COIN_DESK_SEED reseeds the mashes (default 19). PW_COIN_DESK_ONLY=<text> runs matching cases.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/CoinDeskBuyEdges.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "CoinDeskBuyEdges")

local JOHTO_G, TUNNEL_M = 84, 27
local KANTO_G, CELADON_GC_M = 44, 14
local HOENN_G, MAUVILLE_GC_M = 10, 3
local ITEM_COIN_CASE = 718
local CONTEXT_SHUTDOWN = 2
local BUF = S.gStringVar4 + 900
local SEED = tonumber(os.getenv("PW_COIN_DESK_SEED") or "19")
local ONLY = os.getenv("PW_COIN_DESK_ONLY")
local SPEED = tonumber(os.getenv("PW_COIN_DESK_SPEED") or "3")

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function key32() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) end
local function coins() return F.r16(F.sb1() + S.SaveBlock1.coins) ~ (key32() & 0xFFFF) end
local function setCoins(v) F.w16(F.sb1() + S.SaveBlock1.coins, v ~ (key32() & 0xFFFF)) end
local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ key32()) end

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | SPEED)
end
local function multichoiceUp()
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    local fn = F.r32(a + S.Task.func) & 0xFFFFFFFE
    if F.r8(a + S.Task.isActive) ~= 0 and fn == (S.Task_HandleMultichoiceInput & ~1) then return true end
  end
  return false
end

-- charmap.txt: ' ' 00, '0'-'9' A1-AA, '!' AB, '?' AC, '.' AD, '-' AE, '…' B0, '\'' B4, '¥' B7,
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
      c = ({ [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xAE] = "-", [0xB0] = "...", [0xB4] = "'",
             [0xB7] = "Y", [0xB8] = ",", [0xBA] = "/", [0xF0] = ":", [0xFA] = "\\l", [0xFB] = "\\p",
             [0xFE] = "\\n" })[b] or string.format("<%02X>", b)
    end
    out[#out + 1] = c
  end
  return table.concat(out)
end
local function lastText() return decode(S.gStringVar4) end
local function poisonText() F.w8(S.gStringVar4, 0xFF) end

local TEXT = {
  celadon = {
    welcome = "Welcome to ROCKET GAME CORNER!\\pDo you need some game COINS?\\nWould you like to buy some?",
    noCase = "Oh, I'm sorry.\\nYou don't have a COIN CASE.",
    declined = "No?\\nPlease come play sometime!",
    full = "Whoops!\\nYour COIN CASE is full.",
    poor = "You can't afford the COINS.",
    bought = "Thank you.\\nHere are your COINS!",
  },
  mauville = {
    noCase = "Okay, you wanted some COINS for\\nthe games?\\pBut you don't have a COIN CASE for\\nstowing the COINS.",
    declined = "Oh... You don't need COINS, then?\\nGood luck on your adventure!",
    full = "Oh?\\nYour COIN CASE is full.",
    poor = "Um... You don't appear to have\\nenough money...",
    bought = "Thank you very much!\\nHere are your COINS!",
  },
}
local DESK = {
  celadon = { g = KANTO_G, m = CELADON_GC_M, x = 6, y = 4 },
  mauville = { g = HOENN_G, m = MAUVILLE_GC_M, x = 11, y = 4 },
}

local function settle(tag)
  for i = 1, 900 do
    if F.reportCrash(tag) then return false end
    if hasControl() then F.idle(30); if hasControl() then return true end end
    if i % 15 == 0 then F.press("B", 2) else F.idle(1) end
  end
  F.shot(tag .. "_stuck")
  return false
end
local function walkable(tag)
  if F.reportCrash(tag) then return false end
  for _, d in ipairs({ { "Down", "Up" }, { "Left", "Right" }, { "Right", "Left" } }) do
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
local function atDesk(desk)
  local d = DESK[desk]
  local x, y = F.pos()
  if F.grp() == d.g and F.mapn() == d.m and x == d.x and y == d.y then return true end
  return warp(d.g, d.m, d.x, d.y)
end
-- Face the clerk and press A until her script starts.
local function talk(tag)
  F.face("Up")
  for _ = 1, 4 do
    F.idle(20)
    F.press("A", 2)
    F.idle(4)
    if not hasControl() then return true end
  end
  F.shot(tag .. "_nothing")
  return false
end
-- A through messages until the desk's menu is up. Returns false when the talk ends first.
local function toMenu(tag)
  for _ = 1, 80 do
    if F.reportCrash(tag) then return false end
    if multichoiceUp() then F.idle(10); return true end
    if hasControl() then F.idle(20); if hasControl() then return false end end
    F.press("A", 2); F.idle(12)
  end
  return false
end
local function pickRow(row)
  for _ = 1, 12 do
    local c = F.mcur()
    if c == row then F.press("A", 2); F.idle(30); return true end
    F.press(c > row and "Up" or "Down", 2); F.idle(10)
  end
  return false
end

local menuShot = {}
local function wanted(name)
  return not ONLY or name:find(ONLY, 1, true) ~= nil
end

-- One purchase: seed the wallet and the case, talk, take `row` (or B when row is "B"), then require
-- the coins, the money and the clerk's last line.
local function buy(desk, tag, money, have, row, wantCoins, wantMoney, wantText)
  local name = desk .. ", " .. tag
  if not wanted(name) then return end
  if not F.check(name .. ": at the desk", atDesk(desk), where()) then return end
  setMoney(money)
  setCoins(have)
  poisonText()
  local ok = talk(name)
  local menu = ok and toMenu(name)
  if menu and desk == "celadon" then
    F.check(name .. ": the welcome line", lastText() == TEXT.celadon.welcome, lastText())
  end
  if menu and not menuShot[desk] then menuShot[desk] = true; F.shot(desk .. "_menu") end
  local chosen = menu and (row == "B" and (function() F.press("B", 2); F.idle(30); return true end)() or pickRow(row))
  F.shot(name:gsub("[^%w]+", "_"))
  local back = settle(name)
  local text = lastText()
  F.check(name .. ": control returns", back, where())
  if wantText == TEXT.mauville.noCase then
    F.check(name .. ": no menu without a COIN CASE", ok and not menu, "menu=" .. tostring(menu))
  else
    F.check(name .. ": the desk's menu took the choice", chosen, "menu=" .. tostring(menu))
  end
  F.check(name .. ": coins", coins() == wantCoins, string.format("coins=%d want=%d", coins(), wantCoins))
  F.check(name .. ": money", F.money() == wantMoney, string.format("money=%d want=%d", F.money(), wantMoney))
  F.check(name .. ": text", text == wantText, string.format("got [%s] want [%s]", text, wantText))
end

-- Seeded mashes from the moment the desk's menu is up until the talk ends, `talks` times in a row.
-- In every talk each coin gained must cost exactly 20 and the case must never pass 9,999; the
-- clerk's last line must be one of hers and must match what happened to the coins.
local function mash(desk, tag, money, have, keys, talks)
  local name = desk .. ", mash " .. tag
  if not wanted(name) then return end
  setMoney(money)
  setCoins(have)
  local seed = SEED
  local t = TEXT[desk]
  local bad, presses, bought, last = nil, 0, 0, ""
  for n = 1, talks do
    if not atDesk(desk) then bad = "lost the desk at talk " .. n .. " " .. where(); break end
    local c0, m0 = coins(), F.money()
    poisonText()
    if not (talk(name) and toMenu(name)) then bad = "no menu at talk " .. n; break end
    for i = 1, 4000 do
      if F.reportCrash(name) then break end
      if hasControl() then F.idle(30); if hasControl() then break end end
      seed = (seed * 1103515245 + 12345) % 2147483648
      if i % 3 == 0 then F.press(keys[(seed >> 8) % #keys + 1], 2); presses = presses + 1 else F.idle(1) end
    end
    if not settle(name) then bad = "control did not return at talk " .. n; break end
    local gained, spent, text = coins() - c0, m0 - F.money(), lastText()
    last = text
    local fits = (gained > 0 and text == t.bought) or (gained == 0 and (text == t.full or text == t.poor or text == t.declined))
    if gained < 0 or coins() > 9999 or spent ~= gained * 20 or not fits then
      bad = string.format("talk %d: coins %d -> %d, money %d -> %d, text [%s]", n, c0, coins(), m0, F.money(), text)
      break
    end
    if gained > 0 then bought = bought + 1 end
  end
  F.check(name .. ": every talk charges 20 a coin, holds the case and says so", bad == nil,
    string.format("seed=%d presses=%d bought %d of %d talks, coins %d -> %d, money %d -> %d, last [%s] %s",
      SEED, presses, bought, talks, have, coins(), money, F.money(), last, bad or ""))
end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  instantText()
  F.check("no COIN CASE at the start", F.itemCount(ITEM_COIN_CASE) == 0, "count=" .. F.itemCount(ITEM_COIN_CASE))

  -- No COIN CASE. Celadon asks first and refuses on the row; Mauville refuses before the menu.
  buy("celadon", "no COIN CASE", 5000, 0, 0, 0, 5000, TEXT.celadon.noCase)
  buy("celadon", "no COIN CASE, B on the menu", 5000, 0, "B", 0, 5000, TEXT.celadon.declined)
  buy("mauville", "no COIN CASE", 5000, 0, 0, 0, 5000, TEXT.mauville.noCase)

  -- The COIN CASE from the Goldenrod Underground, by real input.
  F.check("warp to the Goldenrod Underground", warp(JOHTO_G, TUNNEL_M, 12, 11), where())
  F.check("walk to the COIN CASE ball", F.route({ { 12, 12 }, { 12, 13 } }, "ball"), where())
  F.face("Right")
  F.press("A", 2)
  F.check("the ball's message closes", settle("ball"), where())
  F.check("found the COIN CASE in Johto", F.itemCount(ITEM_COIN_CASE) == 1, "count=" .. F.itemCount(ITEM_COIN_CASE))

  for _, desk in ipairs({ "celadon", "mauville" }) do
    local t = TEXT[desk]
    buy(desk, "money 0, 50 coins", 0, 0, 0, 0, 0, t.poor)
    buy(desk, "999, one short of 50 coins", 999, 0, 0, 0, 999, t.poor)
    buy(desk, "exactly 1,000 for 50 coins", 1000, 0, 0, 50, 0, t.bought)
    buy(desk, "9,999, one short of 500 coins", 9999, 0, 1, 0, 9999, t.poor)
    buy(desk, "exactly 10,000 for 500 coins", 10000, 100, 1, 600, 0, t.bought)
    buy(desk, "99,999, one short of 5,000 coins", 99999, 0, 2, 0, 99999, t.poor)
    buy(desk, "9,950 held, 50 coins fill it for 980", 999999, 9950, 0, 9999, 999999 - 980, t.bought)
    buy(desk, "9,950 held, 500 coins fill it for 980", 50000, 9950, 1, 9999, 50000 - 980, t.bought)
    buy(desk, "9,950 held, 979 is one short of the fill", 979, 9950, 2, 9950, 979, t.poor)
    buy(desk, "9,950 held, exactly 980 fills it", 980, 9950, 2, 9999, 0, t.bought)
    buy(desk, "9,999 held, case full", 999999, 9999, 0, 9999, 999999, t.full)
    buy(desk, "9,999 held and money 0, case full first", 0, 9999, 2, 9999, 0, t.full)
    buy(desk, "B on the menu", 50000, 100, "B", 100, 50000, t.declined)
    buy(desk, "EXIT on the menu", 50000, 100, 3, 100, 50000, t.declined)
    mash(desk, "A and B", 50000, 9000, { "A", "A", "A", "B" }, 8)
    mash(desk, "A and B at 9,950", 999999, 9950, { "A", "A", "B" }, 6)
    mash(desk, "A and B on a thin wallet", 2500, 0, { "A", "A", "A", "B", "Down" }, 8)
    mash(desk, "every button", 120000, 0, { "A", "A", "A", "B", "Up", "Down", "Start", "Select", "L", "R" }, 10)
  end

  F.check("field walkable after the desks", walkable("end"), where())
  F.L("frames " .. emu.framecount())
  F.finish()
end)

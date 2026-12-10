-- CounterMenuExit.lua -- stress pass 21, lane bagmart2, issue #1216 (owner: "'Exit' everywhere").
--
-- Every counter menu with a price column ends with "Exit", in every region: Hoenn's vending machine
-- and prize clerk, Kanto's prize room clerks, coin desk, vending machine and bike shop, and Johto's
-- Game Corner counters and Goldenrod's vending machine. Each counter is opened by talking to it, at
-- 999,999 money and 9,999 coins. The last row of each menu window's own pixels must equal the "Exit"
-- row of Lilycove's vending machine (read first, from the same screen). Then the cursor goes down to
-- that row and A picks it: the menu closes, control comes back, and no money or coins are spent.
-- The warps, the money, the coins and the Coin Case are setup; the talking and the menu are real input.

local S = require("symbols")
local F = require("lib").new(S, "CounterMenuExit")

local HUB = 100
local CONTEXT_SHUTDOWN = 2
local EXIT_COLS = 64          -- the row's first 64 pixels after the cursor hold "Exit" and "No Thanks"

local function key() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) end
local function money() return F.r32(F.sb1() + S.SaveBlock1.money) ~ key() end
local function coins() return F.r16(F.sb1() + S.SaveBlock1.coins) ~ (key() & 0xFFFF) end
local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ key()) end
local function setCoins(v) F.w16(F.sb1() + S.SaveBlock1.coins, v ~ (key() & 0xFFFF)) end
local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride) end
local function setSlot(p, s, id, qty)
  local ptr = pocketPtr(p)
  F.w16(ptr + s * 4, id); F.w16(ptr + s * 4 + 2, qty ~ (key() & 0xFFFF))
end

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function menuUp() return F.taskLive(S.Task_HandleMultichoiceInput) end
local function untilMenu(tag)
  for i = 1, 1500 do
    if menuUp() then F.idle(24); return true end
    if i > 30 and hasControl() then F.shot(tag .. "_nomenu"); return false end
    if i % 45 == 0 then F.press("A", 2) else F.idle(1) end
  end
  F.shot(tag .. "_timeout")
  return false
end
local function drain()
  for _ = 1, 60 do
    if hasControl() then return true end
    F.press("B", 2); F.idle(24)
  end
  return hasControl()
end
local function k(btn, n, gap) for _ = 1, (n or 1) do F.press(btn, 2); F.idle(gap or 16) end end
local function dig(n) return n // 100, (n // 10) % 10, n % 10 end
local function warp(grp, num, tag)
  local a, b, c = dig(grp)
  local d, e, f = dig(num)
  return F.warpTo(a, b, c, d, e, f, 0, 0, 0, grp, num, tag)
end
-- The Goldenrod Game Corner's lass wanders over the lane to the prize clerks, and where she stands
-- after a talk depends on how many frames the talk took; wait for her to step aside and go on.
local function walk(pts)
  for _, p in ipairs(pts) do
    local ok = F.leg(p[1], p[2])
    for _ = 1, 6 do
      if ok then break end
      F.idle(90); ok = F.leg(p[1], p[2])
    end
    if not ok then return false end
  end
  return true
end

-- The open menu's window and the pixels of its last row (colour indices, row by row).
local function menuWin()
  local b = S.gWindows + F.r8(S.sMenu + S.Menu.windowId) * S.Window.stride
  return { left = F.r8(b + S.Window.tilemapLeft), top = F.r8(b + S.Window.tilemapTop),
           w = F.r8(b + S.Window.width), h = F.r8(b + S.Window.height), data = F.r32(b + S.Window.tileData) }
end
local function pixel(w, x, y)
  local byte = F.r8(w.data + ((y >> 3) * w.w + (x >> 3)) * 32 + (y & 7) * 4 + ((x & 7) >> 1))
  if (x & 1) == 0 then return byte & 15 end
  return byte >> 4
end
local function lastRow(w, rows)
  local out, ink = {}, 0
  for y = (rows - 1) * 16, rows * 16 - 1 do
    for x = 8, 8 + EXIT_COLS - 1 do
      local p = pixel(w, x, y)
      out[#out + 1] = string.format("%x", p)
      if p == 2 then ink = ink + 1 end
    end
  end
  return table.concat(out), ink
end

local EXIT_ROW

local function visit(tag, face)
  if not F.check(tag .. ": free to talk", drain()) then return end
  local m0, c0 = money(), coins()
  F.face(face); F.idle(10)
  F.press("A", 2)
  if not F.check(tag .. ": the counter menu opens", untilMenu(tag)) then drain(); return end
  local w = menuWin()
  local rows = F.r8(S.sMenu + S.Menu.maxCursorPos) + 1
  local row, ink = lastRow(w, rows)
  F.L(string.format("  %s: menu at %d,%d %dx%d, %d rows", tag, w.left, w.top, w.w, w.h, rows))
  F.shot(tag)
  if not EXIT_ROW then
    EXIT_ROW = row
    F.check(tag .. ": the reference \"Exit\" row holds text", ink > 20, "ink=" .. ink)
  else
    F.check(tag .. ": the last entry reads \"Exit\"", row == EXIT_ROW, "ink=" .. ink)
  end
  k("Down", rows - 1, 20)
  F.check(tag .. ": the cursor is on the last entry", F.mcur() == rows - 1, "cursor=" .. F.mcur())
  k("A", 1, 30)
  local closed = false
  for _ = 1, 120 do if not menuUp() then closed = true; break end; F.idle(2) end
  F.check(tag .. ": the last entry closes the menu", closed)
  F.check(tag .. ": control comes back", drain())
  F.check(tag .. ": nothing is spent", money() == m0 and coins() == c0,
          string.format("money %d->%d coins %d->%d", m0, money(), c0, coins()))
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  F.idle(40)
  setSlot(4, 0, 718, 1)     -- Coin Case
  setMoney(999999); setCoins(9999)

  -- Hoenn: the reference row, then the prize clerk.
  F.check("warp: Lilycove rooftop", warp(13, 21, "lilyroof")); F.idle(60)
  F.check("walk: vending machine", walk({ { 13, 4 }, { 9, 4 }, { 9, 2 } })); visit("Hoenn vending", "Up")
  F.check("warp: Mauville Game Corner", warp(10, 3, "mauvgc")); F.idle(60)
  F.check("walk: TM clerk", walk({ { 11, 5 }, { 13, 5 }, { 13, 4 } })); visit("Hoenn TM prizes", "Up")

  -- Kanto.
  F.check("warp: Celadon prize room", warp(44, 15, "celprize")); F.idle(60)
  F.check("walk: Pokemon clerk", walk({ { 3, 7 }, { 4, 7 }, { 4, 4 } })); visit("Kanto prize Pokemon", "Up")
  F.check("walk: TM clerk", walk({ { 6, 4 } })); visit("Kanto TM prizes", "Up")
  F.check("walk: item clerk", walk({ { 2, 4 } })); visit("Kanto held-item prizes", "Up")
  F.check("warp: Celadon Game Corner", warp(44, 14, "celgc")); F.idle(60)
  F.check("walk: coin desk", walk({ { 9, 12 }, { 9, 5 }, { 6, 5 }, { 6, 4 } })); visit("Kanto coin desk", "Up")
  F.check("warp: Celadon roof", warp(44, 5, "celroof")); F.idle(60)
  F.check("walk: vending machine", walk({ { 10, 6 }, { 10, 4 } })); visit("Kanto vending", "Up")
  F.check("warp: Cerulean bike shop", warp(41, 6, "bike")); F.idle(60)
  F.check("walk: bike clerk", walk({ { 4, 7 }, { 7, 7 }, { 7, 3 } })); visit("Kanto bike shop", "Right")

  -- Johto.
  F.check("warp: Goldenrod Game Corner", warp(84, 12, "goldgc")); F.idle(60)
  F.check("walk: coin desk", walk({ { 3, 11 }, { 3, 5 }, { 3, 4 } })); visit("Johto coin desk", "Up")
  F.check("walk: Pokemon clerk", walk({ { 3, 5 }, { 16, 5 }, { 16, 4 } })); visit("Johto prize Pokemon", "Up")
  F.check("walk: TM clerk", walk({ { 18, 4 } })); visit("Johto TM prizes", "Up")
  F.check("warp: Goldenrod Dept. Store 6F", warp(84, 9, "gold6f")); F.idle(60)
  F.check("walk: vending machine", walk({ { 24, 10 }, { 16, 10 }, { 16, 7 }, { 12, 7 }, { 12, 6 } })); visit("Johto vending", "Up")

  F.check("no crash screen", not F.reportCrash("end"))
  F.finish()
end)

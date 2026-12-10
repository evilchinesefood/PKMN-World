-- KantoCounterPriceColumns.lua -- stress pass 21, lane bagmart4, issues #1201 (the owner chose A3) and #1220.
--
-- Kanto's six counters with a price menu (the Celadon prize room's Pokemon, TM and held-item clerks, the
-- Game Corner coin desk, the department store roof's vending machine and the Cerulean bike shop) print
-- every row in the normal font, as Hoenn's and Johto's counters do. Each name ends at least 3 px before
-- its price, and the prices a menu places with CLEAR_TO end in one column. The coins or money box beside
-- the menu stays whole: its frame shares no tile with another frame and no drawn pixel touches one, its
-- VRAM tiles are its own pixels, and BG0 shows all of it. The prize Pokemon and held-item menus stay 18
-- tiles wide at column 11 beside the coins box at 1,1. Money is 999,999 and coins 9,999, the widest
-- values. The warps, the money, the coins and the Coin Case are setup; each counter is opened by talking
-- to it, by real input.
--
-- Pixels come from the menu window's own buffer. Where a row's name stops and its price starts comes from
-- the row's string (its CLEAR_TO, or its "¥" in a list aligned with spaces), measured with the ROM's glyph
-- widths. The font check: the normal font's capitals and digits start one pixel row higher than the small
-- font's, so no name or price may start lower than the menu's last row, "Exit", which is normal font.

local S = require("symbols")
local F = require("lib").new(S, "KantoCounterPriceColumns")

local HUB = 100
local CONTEXT_SHUTDOWN = 2
local VRAM = 0x06000000
local COINS_BASE, MONEY_BASE = 0x141, 8
local MIN_GAP = 3
local FRAME = tonumber(os.getenv("PW_FRAME") or "")   -- optional window frame type (0-19); the save's own by default
local SEED = tonumber(os.getenv("PW_SEED") or "2101")   -- the bike shop mash
-- include/constants/characters.h and include/text.h
local EXT, EXT_FONT, EXT_CLEAR_TO, CHAR_YEN, EOS = 0xFC, 0x06, 0x13, 0xB7, 0xFF
local FONT_SMALL = 0

local function key() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) end
local function money() return F.r32(F.sb1() + S.SaveBlock1.money) ~ key() end
local function coins() return F.r16(F.sb1() + S.SaveBlock1.coins) ~ (key() & 0xFFFF) end
local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ key()) end
local function setCoins(v) F.w16(F.sb1() + S.SaveBlock1.coins, v ~ (key() & 0xFFFF)) end
local function setSlot(p, s, id, qty)
  local ptr = F.r32(S.gBagPockets + p * S.BagPocket.stride)
  F.w16(ptr + s * 4, id); F.w16(ptr + s * 4 + 2, qty ~ (key() & 0xFFFF))
end

local function bgcnt(bg) return F.r16(0x04000008 + bg * 2) end
local function mapEntry(x, y) return F.r16(VRAM + ((bgcnt(0) >> 8) & 31) * 0x800 + 2 * ((y & 31) * 32 + (x & 31))) end
local function tileAddr(tile) return VRAM + ((bgcnt(0) >> 2) & 3) * 0x4000 + tile * 32 end
-- One pixel of BG0 as the screen shows it (colour index, 0 = transparent).
local function bgPixel(px, py)
  local e = mapEntry(px >> 3, py >> 3)
  local cx, cy = px & 7, py & 7
  if (e & 0x400) ~= 0 then cx = 7 - cx end
  if (e & 0x800) ~= 0 then cy = 7 - cy end
  local byte = F.r8(tileAddr(e & 0x3FF) + cy * 4 + (cx >> 1))
  if (cx & 1) == 0 then return byte & 15 end
  return byte >> 4
end

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function menuTask()
  for i = 0, S.Task.count - 1 do
    local t = S.gTasks + i * S.Task.stride
    if F.r8(t + S.Task.isActive) ~= 0 and (F.r32(t + S.Task.func) & ~1) == (S.Task_HandleMultichoiceInput & ~1) then return t end
  end
end
local function untilMenu(tag)
  for i = 1, 1500 do
    if menuTask() then F.idle(30); return true end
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
local function dig(n) return n // 100, (n // 10) % 10, n % 10 end
local function warp(grp, num, tag)
  local a, b, c = dig(grp)
  local d, e, f = dig(num)
  return F.warpTo(a, b, c, d, e, f, 0, 0, 0, grp, num, tag)
end
local function walk(pts) for _, p in ipairs(pts) do if not F.leg(p[1], p[2]) then return false end end; return true end

-- Live BG0 windows, by slot.
local function win(i)
  local b = S.gWindows + i * S.Window.stride
  if F.r8(b + S.Window.bg) ~= 0 or F.r32(b + S.Window.tileData) == 0 then return nil end
  return { id = i, left = F.r8(b + S.Window.tilemapLeft), top = F.r8(b + S.Window.tilemapTop),
           w = F.r8(b + S.Window.width), h = F.r8(b + S.Window.height),
           base = F.r16(b + S.Window.baseBlock), data = F.r32(b + S.Window.tileData) }
end
local function liveWindows()
  local out = {}
  for i = 0, 31 do local w = win(i); if w then out[#out + 1] = w end end
  return out
end
local function findBase(base)
  for _, w in ipairs(liveWindows()) do if w.base == base then return w end end
end
local function frame(w) return { l = w.left - 1, r = w.left + w.w, t = w.top - 1, b = w.top + w.h } end
local function meet(a, b) return a.l <= b.r and b.l <= a.r and a.t <= b.b and b.t <= a.b end
local function rs(f) return string.format("cols %d..%d rows %d..%d", f.l, f.r, f.t, f.b) end
local function tiles(w) return w.base, w.base + w.w * w.h - 1 end

-- Blank screen pixels between two frames that share no tile: 8 or more unless they sit in adjacent
-- tile columns or rows, where the drawn borders decide.
local function frameGap(a, b)
  if a.l > b.r then a, b = b, a end
  if a.r + 1 == b.l and a.t <= b.b and b.t <= a.b then
    local gap = 99
    for py = math.max(a.t, b.t) * 8, (math.min(a.b, b.b) + 1) * 8 - 1 do
      local ar, bl
      for px = a.r * 8, a.r * 8 + 7 do if bgPixel(px, py) ~= 0 then ar = px end end
      for px = b.l * 8 + 7, b.l * 8, -1 do if bgPixel(px, py) ~= 0 then bl = px end end
      if ar and bl then gap = math.min(gap, bl - ar - 1) end
    end
    return gap
  end
  if a.t > b.b then a, b = b, a end
  if a.b + 1 == b.t and a.l <= b.r and b.l <= a.r then
    local gap = 99
    for px = math.max(a.l, b.l) * 8, (math.min(a.r, b.r) + 1) * 8 - 1 do
      local ab, bt
      for py = a.b * 8, a.b * 8 + 7 do if bgPixel(px, py) ~= 0 then ab = py end end
      for py = b.t * 8 + 7, b.t * 8, -1 do if bgPixel(px, py) ~= 0 then bt = py end end
      if ab and bt then gap = math.min(gap, bt - ab - 1) end
    end
    return gap
  end
  return 8
end

-- BG0 shows every tile of the window, and VRAM holds the window's own pixels.
local function checkWhole(tag, name, w)
  local shown, bad, ink = 0, {}, false
  for ty = 0, w.h - 1 do
    for tx = 0, w.w - 1 do
      local idx = ty * w.w + tx
      if (mapEntry(w.left + tx, w.top + ty) & 0x3FF) == w.base + idx then shown = shown + 1 end
      local same = true
      for off = 0, 28, 4 do
        local want = F.r32(w.data + idx * 32 + off)
        if want ~= 0x11111111 and want ~= 0 then ink = true end
        if F.r32(tileAddr(w.base + idx) + off) ~= want then same = false end
      end
      if not same then bad[#bad + 1] = tostring(idx) end
    end
  end
  F.check(tag .. ": BG0 shows the whole " .. name, shown == w.w * w.h, shown .. "/" .. (w.w * w.h))
  F.check(tag .. ": the " .. name .. " holds text", ink)
  F.check(tag .. ": VRAM holds the " .. name .. "'s own pixels", #bad == 0, "tiles differ: " .. table.concat(bad, " "))
end

-- The row strings of the open multichoice, split where the price starts.
local function glyphWidth(font, g)
  return F.r8((font == FONT_SMALL and S.gFontSmallLatinGlyphWidths or S.gFontNormalLatinGlyphWidths) + g)
end
local function parseRow(ptr)
  local x, font, priceAt, clear, n = 0, 1, nil, nil, 0
  while n < 80 do
    local c = F.r8(ptr + n)
    if c == EOS then break end
    if c == EXT then
      local code, arg = F.r8(ptr + n + 1), F.r8(ptr + n + 2)
      if code == EXT_CLEAR_TO then
        if not priceAt then priceAt = x; clear = arg end
        x = math.max(x, arg); n = n + 3
      elseif code == EXT_FONT then font = arg; n = n + 3
      else n = n + 2 end
    else
      if c == CHAR_YEN and not priceAt then priceAt = x end
      x = x + glyphWidth(font, c); n = n + 1
    end
  end
  if not priceAt then return nil end
  return { nameEnd = priceAt, priceStart = clear and math.max(priceAt, clear) or priceAt, column = clear ~= nil }
end
local function pixel(w, x, y)
  local byte = F.r8(w.data + ((y >> 3) * w.w + (x >> 3)) * 32 + (y & 7) * 4 + ((x & 7) >> 1))
  if (x & 1) == 0 then return byte & 15 end
  return byte >> 4
end
-- Ink (anything but the window's fill, colour 1) in row r between window columns x0 and x1.
local function inkSpan(w, r, x0, x1)
  local first, last, top
  for x = x0, x1 do
    for y = 0, 15 do
      if pixel(w, x, r * 16 + y) ~= 1 then
        first = first or x; last = x
        if not top or y < top then top = y end
      end
    end
  end
  return first, last, top
end

-- `aligned`: the menu's names must start in one column and its prices end in one column, read from the
-- ink whether the rows place them with CLEAR_TO or with spaces (#1239, the coin desks).
local function checkRows(tag, menu, task, aligned)
  local id = F.r16(task + S.Task.data + 7 * 2)
  local list = F.r32(S.sMultichoiceLists + id * 8)
  local count = F.r8(S.sMultichoiceLists + id * 8 + 4)
  local _, _, exitTop = inkSpan(menu, count - 1, 8, menu.w * 8 - 1)
  F.check(tag .. ": the last row holds text", exitTop ~= nil)
  local column, nameColumn, priced = nil, nil, 0
  for r = 0, count - 1 do
    local row = parseRow(F.r32(list + r * 8))
    if row then
      priced = priced + 1
      local nf, nl, nt = inkSpan(menu, r, 8, 8 + row.nameEnd - 1)
      local pf, pl, pt = inkSpan(menu, r, 8 + row.priceStart, menu.w * 8 - 1)
      F.L(string.format("  %s row %d: name ink %s..%s top %s, price ink %s..%s top %s, Exit top %s", tag, r,
          tostring(nf), tostring(nl), tostring(nt), tostring(pf), tostring(pl), tostring(pt), tostring(exitTop)))
      if F.check(tag .. " row " .. r .. ": name and price both drawn", nl and pf) then
        F.check(tag .. " row " .. r .. ": the name is normal font", exitTop and nt <= exitTop, "top " .. nt .. " vs Exit " .. tostring(exitTop))
        F.check(tag .. " row " .. r .. ": the price is normal font", exitTop and pt <= exitTop, "top " .. pt .. " vs Exit " .. tostring(exitTop))
        F.check(tag .. " row " .. r .. ": the name ends " .. MIN_GAP .. " px or more before the price",
                pf - nl - 1 >= MIN_GAP, (pf - nl - 1) .. " px")
        if row.column or aligned then
          column = column or pl
          F.check(tag .. " row " .. r .. ": the price ends in the menu's price column", pl == column, pl .. " vs " .. column)
        end
        if aligned then
          nameColumn = nameColumn or nf
          F.check(tag .. " row " .. r .. ": the name starts in the menu's name column", nf == nameColumn, nf .. " vs " .. nameColumn)
        end
      end
    end
  end
  F.check(tag .. ": the menu lists prices", priced > 0)
end

local function checkBox(tag, name, box, menu, msg, clerk, others)
  if not F.check(tag .. ": the " .. name .. " box is open", box ~= nil) then return end
  local bf, mf = frame(box), frame(menu)
  local lo, hi = tiles(box)
  F.L(string.format("  %s: %s box window %d at %d,%d %dx%d tiles %d..%d, frame %s", tag, name, box.id,
      box.left, box.top, box.w, box.h, lo, hi, rs(bf)))
  F.check(tag .. ": the " .. name .. " box frame is on screen", bf.l >= 0 and bf.r <= 29 and bf.t >= 0 and bf.b <= 19, rs(bf))
  F.check(tag .. ": the " .. name .. " box frame shares no tile with the menu frame", not meet(bf, mf), rs(bf) .. " vs " .. rs(mf))
  if not meet(bf, mf) then
    local gap = frameGap(bf, mf)
    F.check(tag .. ": the " .. name .. " box frame does not touch the menu frame", gap >= 1, gap .. " px apart")
  end
  for _, o in ipairs(others) do
    local of = frame(o)
    F.check(tag .. ": the " .. name .. " box frame shares no tile with window " .. o.id, not meet(bf, of), rs(bf) .. " vs " .. rs(of))
    if not meet(bf, of) then
      local gap = frameGap(bf, of)
      F.check(tag .. ": the " .. name .. " box frame does not touch window " .. o.id, gap >= 1, gap .. " px apart")
    end
  end
  if msg then
    local gf = { l = 0, r = 29, t = msg.top - 1, b = msg.top + msg.h }
    F.check(tag .. ": the " .. name .. " box frame clears the message box", not meet(bf, gf), rs(bf) .. " vs " .. rs(gf))
  end
  F.check(tag .. ": the " .. name .. " box clears the clerk", not meet(bf, clerk), rs(bf) .. " vs " .. rs(clerk))
  checkWhole(tag, name, box)
end

-- The clerk's tiles on screen: the player's metatile is drawn at tile columns 14-15, rows 9-10, and a
-- 16x32 person sprite reaches two tiles higher.
local function clerkRect(face)
  local dx, dy = 0, 0
  if face == "Up" then dy = -1 elseif face == "Down" then dy = 1 elseif face == "Left" then dx = -1 else dx = 1 end
  return { l = 14 + 2 * dx, r = 15 + 2 * dx, t = 7 + 2 * dy, b = 10 + 2 * dy }
end

local function visit(tag, face, want)
  if not F.check(tag .. ": free to talk", drain()) then return end
  F.face(face); F.idle(10)
  F.press("A", 2)
  if not F.check(tag .. ": the counter menu opens", untilMenu(tag)) then drain(); return end
  local menu = win(F.r8(S.sMenu + S.Menu.windowId))
  local msg = win(0)
  local mlo, mhi = tiles(menu)
  F.L(string.format("  %s: menu window at %d,%d %dx%d tiles %d..%d, frame %s, message box %s", tag, menu.left,
      menu.top, menu.w, menu.h, mlo, mhi, rs(frame(menu)),
      msg and string.format("rows %d..%d", msg.top - 1, msg.top + msg.h) or "none"))
  F.shot(tag)
  if want.w then
    F.check(tag .. ": the menu stays " .. want.w .. " tiles wide at column " .. want.left,
            menu.w == want.w and menu.left == want.left, string.format("%d tiles at %d", menu.w, menu.left))
  end
  F.check(tag .. ": the menu frame is on screen", frame(menu).l >= 0 and frame(menu).r <= 29)
  checkWhole(tag, "menu", menu)
  checkRows(tag, menu, menuTask(), want.aligned)

  -- No two live BG0 windows share a VRAM tile.
  local live = liveWindows()
  for i = 1, #live do
    for j = i + 1, #live do
      local alo, ahi = tiles(live[i])
      local blo, bhi = tiles(live[j])
      F.check(string.format("%s: windows %d and %d use their own tiles", tag, live[i].id, live[j].id),
              ahi < blo or bhi < alo, string.format("%d..%d vs %d..%d", alo, ahi, blo, bhi))
    end
  end

  local clerk = clerkRect(face)
  local coinsBox, moneyBox = findBase(COINS_BASE), findBase(MONEY_BASE)
  if want.coins then
    checkBox(tag, "coins", coinsBox, menu, msg, clerk, want.money and moneyBox and { moneyBox } or {})
    if want.coinsAt and coinsBox then
      F.check(tag .. ": the coins box stays at " .. want.coinsAt[1] .. "," .. want.coinsAt[2],
              coinsBox.left == want.coinsAt[1] and coinsBox.top == want.coinsAt[2])
    end
  end
  if want.money then checkBox(tag, "money", moneyBox, menu, msg, clerk, {}) end
  F.press("B", 2); F.idle(30)
  F.check(tag .. ": control comes back", drain())
end

-- The bike shop's money box, now at 0,7, through the clerk's answer to BIKE: up while she speaks, gone after.
local function bikeAnswer()
  if not F.check("bike answer: free to talk", drain()) then return end
  F.face("Right"); F.idle(10)
  F.press("A", 2)
  if not F.check("bike answer: the menu opens", untilMenu("bike answer")) then drain(); return end
  F.check("bike answer: the cursor is on BIKE", F.mcur() == 0, "cursor=" .. F.mcur())
  F.press("A", 2)
  for _ = 1, 120 do if not menuTask() then break end; F.idle(2) end
  F.idle(60)
  F.shot("bike answer")
  local box = findBase(MONEY_BASE)
  F.check("bike answer: the money box stays at 1,8 while the clerk answers", box and box.left == 1 and box.top == 8,
          box and string.format("%d,%d", box.left, box.top) or "no box")
  if box then checkWhole("bike answer", "money box", box) end
  F.check("bike answer: control comes back", drain())
  F.check("bike answer: the money box closes", findBase(MONEY_BASE) == nil)
end

-- A seeded mash at the clerk: A, B, Select, L and R, and Up and Down only while her menu is open, so the
-- player stays at the counter. Every path through her script shows and hides the box.
local function bikeMash()
  math.randomseed(SEED)
  local keys = { "A", "A", "B", "Select", "L", "R" }
  F.face("Right"); F.idle(10)
  local opened, boxed, wasOpen = 0, 0, false
  for _ = 1, 300 do
    local open = menuTask() ~= nil
    if open and not wasOpen then opened = opened + 1 end
    wasOpen = open
    if not open and findBase(MONEY_BASE) then boxed = boxed + 1 end
    local k = keys[math.random(#keys)]
    if open and math.random(3) == 1 then k = math.random(2) == 1 and "Up" or "Down" end
    F.press(k, 2); F.idle(math.random(0, 8))
  end
  F.check("bike mash (seed " .. SEED .. "): her menu opened and her answers kept the box up", opened >= 1 and boxed > 0,
          string.format("menu opened %d times, box up outside the menu at %d presses", opened, boxed))
  F.check("bike mash: control comes back", drain())
  F.check("bike mash: no money box is left", findBase(MONEY_BASE) == nil)
  F.check("bike mash: the player is still in the shop", F.r8(F.sb1() + 4) == 41 and F.r8(F.sb1() + 5) == 6)
  F.shot("bike mash")
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  F.idle(40)
  setSlot(4, 0, 718, 1)     -- Coin Case
  setMoney(999999); setCoins(9999)
  if FRAME then
    local o = F.sb2() + S.SaveBlock2.optionsU16
    F.w16(o, (F.r16(o) & ~(31 << 3)) | (FRAME << 3))
  end
  F.L("window frame type " .. ((F.r16(F.sb2() + S.SaveBlock2.optionsU16) >> 3) & 31))

  F.check("warp: Celadon prize room", warp(44, 15, "celprize")); F.idle(60)
  F.check("walk: Pokemon clerk", walk({ { 3, 7 }, { 4, 7 }, { 4, 4 } }))
  visit("prize Pokemon", "Up", { coins = true, coinsAt = { 1, 1 }, w = 18, left = 11 })
  F.check("walk: TM clerk", walk({ { 6, 4 } }))
  visit("TM prizes", "Up", { coins = true, coinsAt = { 1, 1 } })
  F.check("walk: item clerk", walk({ { 2, 4 } }))
  visit("held-item prizes", "Up", { coins = true, coinsAt = { 1, 1 }, w = 18, left = 11 })
  F.check("warp: Celadon Game Corner", warp(44, 14, "celgc")); F.idle(60)
  F.check("walk: coin desk", walk({ { 9, 12 }, { 9, 5 }, { 6, 5 }, { 6, 4 } }))
  visit("coin desk", "Up", { coins = true, money = true, aligned = true })
  F.check("warp: Celadon roof", warp(44, 5, "celroof")); F.idle(60)
  F.check("walk: vending machine", walk({ { 10, 6 }, { 10, 4 } }))
  visit("vending", "Up", { money = true })
  F.check("warp: Cerulean bike shop", warp(41, 6, "bike")); F.idle(60)
  F.check("walk: bike clerk", walk({ { 4, 7 }, { 7, 7 }, { 7, 3 } }))
  visit("bike shop", "Right", { money = true })
  bikeAnswer()
  bikeMash()

  -- #1239: Mauville's and Goldenrod's coin desks show the same coin list as Celadon's.
  F.check("warp: Mauville Game Corner", warp(10, 3, "mauvgc")); F.idle(60)
  F.check("walk: Mauville coin desk", walk({ { 11, 5 }, { 11, 4 } }))
  visit("Mauville coin desk", "Up", { coins = true, money = true, aligned = true })
  F.check("warp: Goldenrod Game Corner", warp(84, 12, "goldgc")); F.idle(60)
  F.check("walk: Goldenrod coin desk", walk({ { 3, 11 }, { 3, 5 }, { 3, 4 } }))
  visit("Goldenrod coin desk", "Up", { coins = true, money = true, aligned = true })

  F.check("money and coins unchanged", money() == 999999 and coins() == 9999, money() .. " " .. coins())
  F.check("no crash screen", not F.reportCrash("end"))
  F.finish()
end)

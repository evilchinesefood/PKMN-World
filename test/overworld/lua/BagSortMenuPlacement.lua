-- BagSortMenuPlacement.lua -- stress pass 21, lane bagmart2, issue #1200 (owner chose option A).
--
-- The Bag's sort menu (Start in a pocket) prints "Sort items how?" in the description box and opens
-- its choices above that box, so the prompt shows whole, and the menu never covers the selected item.
-- Every pocket is filled by the game's own debug fills and the menu is opened by real input with the
-- cursor on the first row, mid-scroll and on the last item. Each time the suite reads the screen:
--   * the prompt: the description window's own pixels hold one line of ink, BG1 shows that window,
--     and every BG0 cell over its inked tiles is blank (nothing covers it);
--   * the menu: drawn on BG0 (gWindows rectangle plus frame), wholly above the description box;
--   * the selected row: every BG0 cell over it is blank.
-- B and the Cancel entry must bring the item description back byte for byte; a real sort by name
-- ends on the list with the menu gone. A pocket of one item answers "There's nothing to sort!", and a
-- pocket of two opens the menu on either row.

local S = require("symbols")
local F = require("lib").new(S, "BagSortMenuPlacement")

local HUB = 100
local USM_ICO_BAG = 2
local CONTEXT_RUNNING = 0
local VRAM = 0x06000000
local WIN_ITEM_LIST, WIN_DESCRIPTION = 0, 1
local POCKETS = { [0] = "Items", "Poke Balls", "TMs", "Berries", "Key Items" }
local KEY_POCKET = 4

-- ---------------------------------------------------------------- the screen
local function bgcnt(bg) return F.r16(0x04000008 + bg * 2) end
local function mapEntry(bg, x, y)
  local ctrl = bgcnt(bg)
  return F.r16(VRAM + ((ctrl >> 8) & 31) * 0x800 + 2 * (y * 32 + x))
end
local function tileAddr(bg, tile) return VRAM + ((bgcnt(bg) >> 2) & 3) * 0x4000 + tile * 32 end
local function blankCell(bg, x, y)
  local a = tileAddr(bg, mapEntry(bg, x, y) & 0x3FF)
  for off = 0, 28, 4 do if F.r32(a + off) ~= 0 then return false end end
  return true
end

local function win(id)
  local b = S.gWindows + id * S.Window.stride
  return { left = F.r8(b + S.Window.tilemapLeft), top = F.r8(b + S.Window.tilemapTop),
           w = F.r8(b + S.Window.width), h = F.r8(b + S.Window.height),
           base = F.r16(b + S.Window.baseBlock), data = F.r32(b + S.Window.tileData),
           bg = F.r8(b + S.Window.bg) }
end
-- The context windows are the BG0 windows that start at baseBlock 475.
local function sortWin()
  for i = 0, 31 do
    local w = win(i)
    if w.bg == 0 and w.base == 475 and w.data ~= 0 then return w end
  end
end

-- The description window's pixel buffer: which of its tiles hold ink, and a byte copy.
local function descPixels()
  local d = win(WIN_DESCRIPTION)
  local inked, bytes = {}, {}
  for ty = 0, d.h - 1 do
    for tx = 0, d.w - 1 do
      local a = d.data + (ty * d.w + tx) * 32
      local ink = false
      for off = 0, 28, 4 do
        local v = F.r32(a + off)
        bytes[#bytes + 1] = v
        if v ~= 0 then ink = true end
      end
      if ink then inked[#inked + 1] = { tx, ty } end
    end
  end
  return d, inked, table.concat(bytes, ",")
end

local function pocket() return F.r8(S.gBagPosition + 5) end
local function selectedRow(p) return F.r16(S.gBagPosition + 8 + 2 * p) end
local function scrollPos(p) return F.r16(S.gBagPosition + 18 + 2 * p) end

-- Everything one open sort menu must show.
local function checkOpen(tag)
  local p = pocket()
  local row = selectedRow(p)
  local m = sortWin()
  if not F.check(tag .. ": the sort menu is open", m ~= nil) then F.shot(tag .. "_nomenu"); return end
  local list = win(WIN_ITEM_LIST)
  local d, inked = descPixels()
  local frameTop, frameBottom = m.top - 1, m.top + m.h
  local rowTop = list.top + 2 * row
  F.L(string.format("  %s: pocket %s row %d scroll %d, menu tiles %d,%d %dx%d (frame rows %d-%d)",
    tag, POCKETS[p], row, scrollPos(p), m.left, m.top, m.w, m.h, frameTop, frameBottom))

  -- The menu sits above the box, on screen.
  local drawn, below = 0, 0
  for y = 0, 19 do
    for x = 0, 29 do
      if not blankCell(0, x, y) then
        drawn = drawn + 1
        if y >= d.top then below = below + 1 end
      end
    end
  end
  F.check(tag .. ": the menu is drawn", drawn >= (m.w + 2) * (m.h + 2), "BG0 cells=" .. drawn)
  F.check(tag .. ": the menu is above the description box", frameBottom < d.top and below == 0,
    string.format("frame bottom row %d, box top row %d, BG0 cells in the box %d", frameBottom, d.top, below))

  -- The prompt is one line in the box, displayed, and uncovered.
  local lines, shown, covered = {}, 0, {}
  for _, t in ipairs(inked) do
    lines[t[2] // 2] = true
    local x, y = d.left + t[1], d.top + t[2]
    if (mapEntry(1, x, y) & 0x3FF) == d.base + t[2] * d.w + t[1] then shown = shown + 1 end
    if not blankCell(0, x, y) then covered[#covered + 1] = x .. "," .. y end
  end
  local nlines = 0; for _ in pairs(lines) do nlines = nlines + 1 end
  F.check(tag .. ": the prompt is one line of ink in the box", #inked > 0 and nlines == 1,
    "inked tiles=" .. #inked .. " lines=" .. nlines)
  F.check(tag .. ": BG1 shows the prompt's tiles", #inked > 0 and shown == #inked, shown .. "/" .. #inked)
  F.check(tag .. ": nothing covers the prompt", #covered == 0, table.concat(covered, " "))

  -- The selected row stays clear.
  local rowCovered = {}
  for y = rowTop, rowTop + 1 do
    for x = list.left, list.left + list.w - 1 do
      if not blankCell(0, x, y) then rowCovered[#rowCovered + 1] = x .. "," .. y end
    end
  end
  F.check(tag .. ": the selected row is not covered", #rowCovered == 0,
    "row " .. row .. " tiles " .. rowTop .. "-" .. (rowTop + 1) .. ": " .. table.concat(rowCovered, " ", 1, math.min(#rowCovered, 6)))
end

local function menuGone()
  for y = 0, 19 do for x = 0, 29 do if not blankCell(0, x, y) then return false, x .. "," .. y end end end
  return true, ""
end

-- ---------------------------------------------------------------- driving
local function inBag() return F.cb2() == (S.CB2_BagMenuRun & ~1) end
local function freeOnField()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function drainField(tries)
  for i = 1, tries or 40 do
    F.press("B", 3); F.idle(20)
    if i % 5 == 0 and freeOnField() then return true end
  end
  return freeOnField()
end
local function debugAction(path, tag)
  F.dbg(); F.idle(60)
  for i, rows in ipairs(path) do
    for _ = 1, rows do F.press("Down", 3); F.idle(16) end
    F.press("A", 3); F.idle(i == #path and 240 or 60)
  end
  return F.check("setup: " .. tag, drainField(20))
end
local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride) end
local function qtyKey() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function setSlot(p, s, id, qty)
  local ptr = pocketPtr(p)
  F.w16(ptr + s * 4, id); F.w16(ptr + s * 4 + 2, qty ~ qtyKey())
end
local function clearPocket(p)
  local ptr = pocketPtr(p)
  for s = 0, F.pocketCap(p) - 1 do F.w16(ptr + s * 4, 0); F.w16(ptr + s * 4 + 2, qtyKey()) end
end

local function onList() return F.taskLive(S.Task_BagMenu_HandleInput) end
local function onSortMenu() return F.taskLive(S.Task_ItemContext_MultipleRows) or F.taskLive(S.Task_ItemContext_SingleRow) end
local function waitFor(pred, n) for _ = 1, n or 300 do if pred() then F.idle(12); return true end; F.idle(2) end; return false end
local function k(btn, n, gap) for _ = 1, (n or 1) do F.press(btn, 2); F.idle(gap or 18) end end

local function openBag()
  for _ = 1, 60 do if freeOnField() then break end; F.idle(5) end
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_BAG) then return false end
  F.press("A", 2)
  for _ = 1, 200 do if inBag() then break end; F.idle(2) end
  return inBag() and waitFor(onList)
end
local function closeBag()
  for _ = 1, 30 do
    if not inBag() and freeOnField() then return true end
    F.press("B", 2); F.idle(30)
  end
  return freeOnField()
end
local function nextPocket()
  local before = pocket()
  k("Right", 1, 10)
  for _ = 1, 80 do if pocket() ~= before and onList() then break end; F.idle(3) end
  waitFor(onList)
  F.idle(20)
end

-- Open the menu, check it, then leave by B (or by the Cancel entry) and check the box came back.
local function openAndCancel(tag, byEntry)
  waitFor(onList)
  local _, _, before = descPixels()
  k("Start", 1, 4)
  if not F.check(tag .. ": Start opens the sort menu", waitFor(onSortMenu)) then F.shot(tag .. "_closed"); return end
  F.idle(20)
  checkOpen(tag)
  F.shot(tag)
  if byEntry then
    local last = F.r8(S.sMenu + S.Menu.maxCursorPos)
    if last == 1 then k("Down", 1, 20) else k("Right", 1, 20); k("Down", 1, 20) end
    F.check(tag .. ": the cursor is on Cancel", F.mcur() == last, "cursor=" .. F.mcur() .. " last=" .. last)
    k("A", 1, 4)
  else
    k("B", 1, 4)
  end
  local back = waitFor(onList)
  F.idle(20)
  local _, _, after = descPixels()
  local gone, at = menuGone()
  F.check(tag .. ": " .. (byEntry and "Cancel" or "B") .. " returns to the list", back)
  F.check(tag .. ": the menu is gone", gone, at)
  F.check(tag .. ": the item description is back", after == before)
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  F.idle(40)
  debugAction({ 1, 1, 3 }, "fill Items")
  debugAction({ 1, 1, 4 }, "fill Poke Balls")
  debugAction({ 1, 1, 5 }, "fill TMs and HMs")
  debugAction({ 1, 1, 6 }, "fill Berries")
  debugAction({ 1, 1, 7 }, "fill Key Items")
  if not F.check("the Bag opens", openBag()) then F.finish(); return end

  for _ = 0, 4 do
    local p = pocket()
    local nm = POCKETS[p]
    openAndCancel(nm .. " first row", p == 0)
    k("Down", 8, 14); waitFor(onList)
    openAndCancel(nm .. " mid-scroll")
    k("Up", 8, 14); waitFor(onList)
    k("Up", 1, 30); waitFor(onList)              -- wraps to the last item
    openAndCancel(nm .. " last item", p == KEY_POCKET)
    k("Down", 1, 30); waitFor(onList)            -- back to the top
    nextPocket()
  end

  -- A real sort by name, from the last item of Key Items and the first row of Items.
  for _, case in ipairs({ { KEY_POCKET, true }, { 0, false } }) do
    for _ = 1, 6 do if pocket() == case[1] then break end; nextPocket() end
    if case[2] then k("Up", 1, 30); waitFor(onList) end
    local tag = POCKETS[pocket()] .. " sort by name"
    k("Start", 1, 4)
    if F.check(tag .. ": the sort menu opens", waitFor(onSortMenu)) then
      F.idle(20); checkOpen(tag)
      F.check(tag .. ": the cursor starts on Name", F.mcur() == 0, "cursor=" .. F.mcur())
      k("A", 1, 90)
      F.shot(tag .. "_message")
      local back = false
      for _ = 1, 30 do if onList() then back = true; break end; k("A", 1, 30) end
      F.idle(20)
      local gone, at = menuGone()
      local _, inked = descPixels()
      F.check(tag .. ": the list comes back", back)
      F.check(tag .. ": no window is left on BG0", gone, at)
      F.check(tag .. ": the box shows a description", #inked > 0)
      F.shot(tag .. "_after")
    end
  end
  closeBag()

  -- One item: nothing to sort. Two items: the menu opens on either row.
  for p = 0, 4 do clearPocket(p) end
  setSlot(0, 0, 28, 1)       -- Potion
  if F.check("one item: the Bag opens", openBag()) then
    k("Start", 1, 60)
    F.check("one item: no sort menu", not onSortMenu() and sortWin() == nil)
    F.shot("one_item")
    local back = false
    for _ = 1, 20 do if onList() then back = true; break end; k("A", 1, 20) end
    F.check("one item: the message closes back to the list", back and menuGone())
    closeBag()
  end
  setSlot(0, 1, 17, 3)       -- a second item
  if F.check("two items: the Bag opens", openBag()) then
    openAndCancel("two items first row")
    k("Down", 1, 30); waitFor(onList)
    openAndCancel("two items second row")
    closeBag()
  end
  F.check("control returns on the field", freeOnField())
  F.check("no crash screen", not F.reportCrash("end"))
  F.finish()
end)

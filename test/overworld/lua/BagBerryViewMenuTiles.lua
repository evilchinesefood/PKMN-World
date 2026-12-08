-- BagBerryViewMenuTiles.lua -- stress pass 21, lane bagmart2.
--
-- In the Berries pocket's flavor view (Select once) the box shows two windows: the flavor names and,
-- under them, the berry's size and firmness. A menu opened over the list must leave those windows'
-- tiles alone. The berry info window shared its VRAM tiles with the Bag's context menus, so the menu's
-- own tiles showed up in the box as garbage. The item menu (A) keeps the flavor view up; the sort menu
-- (Start) replaces it with its prompt (stress pass 21, lane bagmart3: the owner's "hide the info, then
-- restore"), so there the window must be off BG1 while the menu is open and come back after B.
-- The Bag, the pocket, the view and both menus are real input; the Berries pocket is filled by the
-- game's own debug fill. With each menu open the suite compares the berry info window's tiles in
-- VRAM with the window's own pixel buffer, after checking that BG1 shows that window.

local S = require("symbols")
local F = require("lib").new(S, "BagBerryViewMenuTiles")

local HUB = 100
local USM_ICO_BAG = 2
local CONTEXT_RUNNING = 0
local VRAM = 0x06000000
local BERRIES = 3

local function bgcnt(bg) return F.r16(0x04000008 + bg * 2) end
local function mapEntry(bg, x, y) return F.r16(VRAM + ((bgcnt(bg) >> 8) & 31) * 0x800 + 2 * (y * 32 + x)) end
local function tileAddr(bg, tile) return VRAM + ((bgcnt(bg) >> 2) & 3) * 0x4000 + tile * 32 end

-- The berry info window: BG1, tiles 13..23 x 18..19 (found by its place, not by its tiles).
local function berryInfoWin()
  for i = 0, 31 do
    local b = S.gWindows + i * S.Window.stride
    if F.r8(b + S.Window.bg) == 1 and F.r8(b + S.Window.tilemapLeft) == 13 and F.r8(b + S.Window.tilemapTop) == 18
       and F.r8(b + S.Window.width) == 11 and F.r8(b + S.Window.height) == 2 and F.r32(b + S.Window.tileData) ~= 0 then
      return { left = 13, top = 18, w = 11, h = 2, base = F.r16(b + S.Window.baseBlock), data = F.r32(b + S.Window.tileData) }
    end
  end
end

local function berryInfoCellsShown(w)
  local shown = 0
  for ty = 0, w.h - 1 do
    for tx = 0, w.w - 1 do
      if (mapEntry(1, w.left + tx, w.top + ty) & 0x3FF) == w.base + ty * w.w + tx then shown = shown + 1 end
    end
  end
  return shown
end

local function checkBerryInfo(tag)
  local w = berryInfoWin()
  if not F.check(tag .. ": the berry info window exists", w ~= nil) then return end
  local shown, bad, ink = berryInfoCellsShown(w), {}, false
  for ty = 0, w.h - 1 do
    for tx = 0, w.w - 1 do
      local idx = ty * w.w + tx
      local same = true
      for off = 0, 28, 4 do
        local want = F.r32(w.data + idx * 32 + off)
        if want ~= 0 then ink = true end
        if F.r32(tileAddr(1, w.base + idx) + off) ~= want then same = false end
      end
      if not same then bad[#bad + 1] = tostring(idx) end
    end
  end
  F.L(string.format("  %s: berry info window tiles %d..%d", tag, w.base, w.base + w.w * w.h - 1))
  F.check(tag .. ": BG1 shows the berry info window", shown == w.w * w.h, shown .. "/" .. (w.w * w.h))
  F.check(tag .. ": the window holds the berry's size and firmness", ink)
  F.check(tag .. ": VRAM holds the window's own tiles", #bad == 0, "tiles differ: " .. table.concat(bad, " "))
end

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
local function onList() return F.taskLive(S.Task_BagMenu_HandleInput) end
local function onMenu() return F.taskLive(S.Task_ItemContext_MultipleRows) or F.taskLive(S.Task_ItemContext_SingleRow) end
local function waitFor(pred, n) for _ = 1, n or 300 do if pred() then F.idle(12); return true end; F.idle(2) end; return false end
local function k(btn, n, gap) for _ = 1, (n or 1) do F.press(btn, 2); F.idle(gap or 18) end end
local function pocket() return F.r8(S.gBagPosition + 5) end

local function openMenu(btn, tag, infoStays)
  waitFor(onList)
  k(btn, 1, 4)
  if not F.check(tag .. ": the menu opens", waitFor(onMenu)) then return false end
  F.idle(20)
  if infoStays then
    checkBerryInfo(tag)
  else
    local w = berryInfoWin()
    F.check(tag .. ": the prompt replaces the berry info window", w ~= nil and berryInfoCellsShown(w) == 0)
  end
  F.shot(tag)
  k("B", 1, 4)
  F.check(tag .. ": B returns to the list", waitFor(onList))
  F.idle(20)
  checkBerryInfo(tag .. ", closed")
  return true
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  F.idle(40)
  F.dbg(); F.idle(60)
  for i, rows in ipairs({ 1, 1, 6 }) do
    for _ = 1, rows do F.press("Down", 3); F.idle(16) end
    F.press("A", 3); F.idle(i == 3 and 240 or 60)
  end
  F.check("setup: fill Berries", drainField(20))

  for _ = 1, 60 do if freeOnField() then break end; F.idle(5) end
  F.press("Start", 2); F.idle(60)
  F.check("the start menu has the Bag", F.selectStartIcon(USM_ICO_BAG))
  F.press("A", 2)
  for _ = 1, 200 do if inBag() then break end; F.idle(2) end
  if not F.check("the Bag opens", inBag() and waitFor(onList)) then F.finish(); return end
  for _ = 1, 6 do
    if pocket() == BERRIES then break end
    k("Right", 1, 10); F.idle(60); waitFor(onList)
  end
  F.check("on the Berries pocket", pocket() == BERRIES)

  k("Select", 1, 40)
  checkBerryInfo("flavor view")
  openMenu("Start", "sort menu", false)
  k("Select", 3, 40)                -- flavor text, description, then the flavor view again
  checkBerryInfo("flavor view again")
  openMenu("A", "item menu", true)

  for _ = 1, 30 do
    if not inBag() and freeOnField() then break end
    F.press("B", 2); F.idle(30)
  end
  F.check("control returns on the field", freeOnField())
  F.check("no crash screen", not F.reportCrash("end"))
  F.finish()
end)

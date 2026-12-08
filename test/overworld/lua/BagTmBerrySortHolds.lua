-- BagTmBerrySortHolds.lua -- stress pass 21, lane bagmart4: a sort the player chose in the TMs or Berries
-- pocket holds until they sort again.
--
-- The Bag's sort menu (Start in a pocket) offers Name, Amount and Index in the TMs and Berries pockets.
-- Every list refresh (`UpdatePocketItemList`) used to sort those two pockets by index again, as Emerald's
-- Bag, which has no sort menu, does, so the player's choice was undone the next time the Bag opened or an
-- item was tossed. The other pockets keep the order the player chose.
--
-- Setup is the game's own debug fills for Items, TMs and Berries; the Bag, the sort menu, the item menu,
-- the toss and the save are real input. TMs by Name must hold through scrolling, a pocket switch and
-- closing and reopening the Bag. Berries by Name must hold through tossing one berry and reopening;
-- Berries by Amount must hold through reopening; Berries by Index must give the pocket's first order back.
-- Items by Name is the control. After a save, a soft reset and Continue the saved order is logged (the
-- choice is kept only until the game is reset: storing it needs the owner's decision).

local S = require("symbols")
local F = require("lib").new(S, "BagTmBerrySortHolds")

local HUB = 100
local USM_ICO_BAG, USM_ICO_SAVE, SENTINEL = 2, 7, 0xFFFF
local CONTEXT_RUNNING = 0
local ITEMS, TMS, BERRIES = 0, 2, 3
local NAME, AMOUNT, INDEX = 0, 1, 2     -- the sort menu's cursor positions: Name Amount / Index Cancel

local function pocket() return F.r8(S.gBagPosition + 5) end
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
local function qtyKey() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride) end
local function order(p)
  local ptr, out = pocketPtr(p), {}
  for s = 0, F.pocketCap(p) - 1 do
    local id = F.r16(ptr + s * 4)
    if id == 0 then break end
    out[#out + 1] = id
  end
  return table.concat(out, ",")
end
local function stacks(p) local n = 0; for _ in order(p):gmatch("%d+") do n = n + 1 end; return n end
local function slot(p, s) local ptr = pocketPtr(p); return F.r16(ptr + s * 4), F.r16(ptr + s * 4 + 2) ~ qtyKey() end
local function count(p, item)
  local n = 0
  for s = 0, stacks(p) - 1 do local id, q = slot(p, s); if id == item then n = n + q end end
  return n
end

local function fading() return (F.r32(S.gPaletteFade + S.PaletteFade.activeWord) & 0x80000000) ~= 0 end
-- The list takes input only once the fade is over.
local function onList() return F.taskLive(S.Task_BagMenu_HandleInput) and not fading() end
local function onMenu() return F.taskLive(S.Task_ItemContext_MultipleRows) or F.taskLive(S.Task_ItemContext_SingleRow) end
local function waitFor(pred, n) for _ = 1, n or 300 do if pred() then F.idle(12); return true end; F.idle(2) end; return false end
local function k(btn, n, gap) for _ = 1, (n or 1) do F.press(btn, 2); F.idle(gap or 18) end end
local function backToList() for _ = 1, 30 do if onList() then F.idle(20); return true end; k("A", 1, 30) end; return false end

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
local function goPocket(p)
  for _ = 1, 6 do
    if pocket() == p then return true end
    local before = pocket()
    k("Right", 1, 10)
    for _ = 1, 80 do if pocket() ~= before and onList() then break end; F.idle(3) end
    waitFor(onList); F.idle(20)
  end
  return pocket() == p
end
local function reopen(p) return closeBag() and openBag() and goPocket(p) end

-- Start, the sort, then A through "Items sorted by ...!".
local function sortBy(opt, tag)
  k("Start", 1, 4)
  if not F.check(tag .. ": Start opens the sort menu", waitFor(onMenu)) then return false end
  F.idle(20)
  if opt == AMOUNT then k("Right", 1, 16) elseif opt == INDEX then k("Down", 1, 16) end
  if not F.check(tag .. ": the cursor is on the sort", F.mcur() == opt, "cursor=" .. F.mcur()) then return false end
  k("A", 1, 90)
  return F.check(tag .. ": the list comes back", backToList())
end

-- The item menu's Toss on the selected row, one item, Yes.
local function tossOne(tag)
  k("A", 1, 4)
  if not F.check(tag .. ": A opens the item menu", waitFor(onMenu)) then return false end
  F.idle(20)
  local toss = F.r8(S.sMenu + S.Menu.maxCursorPos) == 3 and 2 or 4
  for _ = 1, 4 do if F.mcur() == toss then break end; k("Down", 1, 16) end
  if not F.check(tag .. ": the cursor is on Toss", F.mcur() == toss, "cursor=" .. F.mcur()) then return false end
  k("A", 1, 40); k("A", 1, 40); k("A", 1, 40)   -- Toss, one, Yes
  return F.check(tag .. ": the list comes back", backToList())
end

local function openStart()
  for _ = 1, 60 do
    F.press("Start", 1); F.idle(1)
    if F.r8(S.sLockFieldControls) ~= 0 then F.idle(60); return true end
  end
  return false
end
local function save()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  if not openStart() or not F.selectStartIcon(USM_ICO_SAVE) then return false end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == 1
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return false
end
local function softReset()
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  F.idle(40)
  debugAction({ 1, 1, 3 }, "fill Items")
  debugAction({ 1, 1, 5 }, "fill TMs and HMs")
  debugAction({ 1, 1, 6 }, "fill Berries")
  if not F.check("the Bag opens", openBag()) then F.finish(); return end
  local first = { [ITEMS] = order(ITEMS), [TMS] = order(TMS), [BERRIES] = order(BERRIES) }

  -- TMs by Name.
  F.check("TMs: the pocket opens", goPocket(TMS))
  if sortBy(NAME, "TMs by Name") then
    local named = order(TMS)
    F.check("TMs by Name: the order changes", named ~= first[TMS])
    F.shot("tms_by_name")
    k("Down", 8, 14); k("Up", 8, 14); waitFor(onList)
    F.check("TMs by Name: scrolling keeps it", order(TMS) == named)
    k("Right", 1, 20); waitFor(onList); F.idle(20); k("Left", 1, 20); waitFor(onList); F.idle(20)
    F.check("TMs by Name: a pocket switch keeps it", pocket() == TMS and order(TMS) == named)
    F.check("TMs: the Bag reopens", reopen(TMS))
    F.check("TMs by Name: reopening the Bag keeps it", order(TMS) == named, order(TMS):sub(1, 40))
    F.shot("tms_reopened")
  end

  -- Berries by Name, a toss, then by Amount and by Index.
  F.check("Berries: the pocket opens", goPocket(BERRIES))
  if sortBy(NAME, "Berries by Name") then
    local named = order(BERRIES)
    F.check("Berries by Name: the order changes", named ~= first[BERRIES])
    local id = slot(BERRIES, 0)
    local qty = count(BERRIES, id)
    if tossOne("Berries toss") then
      F.check("Berries toss: one berry is gone", count(BERRIES, id) == qty - 1, string.format("item %d: x%d -> x%d", id, qty, count(BERRIES, id)))
      F.check("Berries by Name: the toss keeps it", order(BERRIES) == named, order(BERRIES):sub(1, 40))
      F.shot("berries_after_toss")
    end
    F.check("Berries: the Bag reopens", reopen(BERRIES))
    F.check("Berries by Name: reopening the Bag keeps it", order(BERRIES) == named, order(BERRIES):sub(1, 40))
  end
  if sortBy(AMOUNT, "Berries by Amount") then
    local byAmount = order(BERRIES)
    local _, last = slot(BERRIES, stacks(BERRIES) - 1)
    F.check("Berries by Amount: the tossed berry goes last", last == 998, "last stack x" .. tostring(last))
    F.check("Berries: the Bag reopens", reopen(BERRIES))
    F.check("Berries by Amount: reopening the Bag keeps it", order(BERRIES) == byAmount, order(BERRIES):sub(1, 40))
  end
  if sortBy(INDEX, "Berries by Index") then
    F.check("Berries by Index: the first order is back", order(BERRIES) == first[BERRIES])
    F.check("Berries: the Bag reopens", reopen(BERRIES))
    F.check("Berries by Index: reopening the Bag keeps it", order(BERRIES) == first[BERRIES])
  end

  -- Items by Name: the control.
  F.check("Items: the pocket opens", goPocket(ITEMS))
  local itemsNamed
  if sortBy(NAME, "Items by Name") then
    itemsNamed = order(ITEMS)
    F.check("Items by Name: the order changes", itemsNamed ~= first[ITEMS])
    F.check("Items: the Bag reopens", reopen(ITEMS))
    F.check("Items by Name: reopening the Bag keeps it", order(ITEMS) == itemsNamed)
  end

  -- TMs by Name again, then a save, a soft reset and Continue.
  goPocket(TMS)
  sortBy(NAME, "TMs by Name before the save")
  local tmsNamed = order(TMS)
  F.check("the Bag closes", closeBag())
  F.check("the game saves", save())
  softReset(); F.idle(60)
  F.check("Continue reaches the field", F.boot(HUB, true))
  drainField(10)
  F.check("after Continue: the saved TMs are in name order", order(TMS) == tmsNamed)
  if F.check("after Continue: the Bag opens", openBag()) then
    F.check("after Continue: Items keep their name order", order(ITEMS) == itemsNamed)
    F.L("  after Continue and the Bag: TMs " .. (order(TMS) == tmsNamed and "by name" or
        order(TMS) == first[TMS] and "by index again (the choice is not saved)" or "in another order"))
    goPocket(TMS); F.shot("tms_after_continue")
    closeBag()
  end
  F.check("control returns on the field", freeOnField())
  F.check("no crash screen", not F.reportCrash("end"))
  F.finish()
end)

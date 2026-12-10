-- BagTmBerrySortHolds.lua -- stress pass 21, lanes bagmart4 and bagmart5: a sort the player chose in the TMs or
-- Berries pocket holds until they sort again, across a save, a reset and Continue.
--
-- The Bag's sort menu (Start in a pocket) offers Name, Amount and Index in the TMs and Berries pockets.
-- Every list refresh (`UpdatePocketItemList`) used to sort those two pockets by index again, as Emerald's
-- Bag, which has no sort menu, does, so the player's choice was undone the next time the Bag opened or an
-- item was tossed (#1235). The other pockets keep the order the player chose. The refresh now re-applies
-- the player's last choice, which the save keeps (#1236); a new game and an older save hold none, which
-- means number order.
--
-- Setup is the game's own debug fills for Items, TMs and Berries (and the debug menu's Pokemon for a gate
-- crossing); the Bag, the sort menu, the item menu, the toss, the save, the reset and Continue or New Game at
-- the title menu are real input. One file, five cases, each with its own runner row (the case name picks it):
--   BagTmBerrySortHolds       TMs by Name holds through scrolling, a pocket switch and reopening the Bag;
--                             Berries by Name through a toss and reopening; Berries by Amount and by Index
--                             through reopening; Items by Name is the control. Then TMs by Name, a save, a
--                             reset and Continue: TMs and Items keep their order after the Bag opens.
--   BagTmBerrySortSaved       Each sort on each pocket through a save, a reset and Continue: TMs by Name with
--                             Berries by Amount; TMs by Amount with Berries by Name, across a World Transit
--                             gate into Kanto as well; then both by Index. Items keep their name order.
--   BagTmBerrySortMasterSave  A save made on the frozen master ROM with TMs stored by name, Berries by amount
--                             and Items by name (fixtures/v16_bag_sorted_master.srm, row fixture) continues:
--                             the Bag shows TMs and Berries in number order, Items keep theirs; the game
--                             saves again and continues; a sort then holds through the next save.
--   BagTmBerrySortNewGame     TMs and Berries sorted by Name and saved; after a reset, New Game over that
--                             save fills the pockets again, and the Bag shows them in number order.
--   BattleBagSortSaved        A field sort saved and continued shows in the battle Bag, the first Bag opened;
--                             a sort made in the battle Bag holds there, after the battle and through Continue.

local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or BAG_SORT_CASE or "BagTmBerrySortHolds"
local F = require("lib").new(S, CASE)

local HUB = 100
local USM_ICO_BAG, USM_ICO_SAVE, SENTINEL = 2, 7, 0xFFFF
local CONTEXT_RUNNING = 0
local ITEMS, TMS, BERRIES = 0, 2, 3
local NAME, AMOUNT, INDEX = 0, 1, 2     -- the sort menu's cursor positions: Name Amount / Index Cancel
local SORT_NAMES = { [NAME] = "Name", [AMOUNT] = "Amount", [INDEX] = "Index" }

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
-- The pocket's contents as "id x qty" in id order, so two reads compare the same items whatever their order.
local function contents(p)
  local t = {}
  for s = 0, stacks(p) - 1 do local id, q = slot(p, s); t[#t + 1] = { id, q } end
  table.sort(t, function(a, b) return a[1] < b[1] end)
  for i, e in ipairs(t) do t[i] = e[1] .. "x" .. e[2] end
  return table.concat(t, ",")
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
-- A soft reset, then Continue (the title menu's first entry) back to the field.
local function resetAndContinue(tag)
  softReset(); F.idle(60)
  local ok = F.check(tag .. ": Continue reaches the field", F.boot(nil, true))
  drainField(10)
  return ok
end

-- ---- BagTmBerrySortHolds ----------------------------------------------------------------------------------
local function sortHolds()
  debugAction({ 1, 1, 3 }, "fill Items")
  debugAction({ 1, 1, 5 }, "fill TMs and HMs")
  debugAction({ 1, 1, 6 }, "fill Berries")
  if not F.check("the Bag opens", openBag()) then return end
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
    F.check("after Continue: the Bag keeps TMs in name order", order(TMS) == tmsNamed, order(TMS):sub(1, 40))
    goPocket(TMS); F.shot("tms_after_continue")
    closeBag()
  end
end

-- ---- BagTmBerrySortSaved ----------------------------------------------------------------------------------
-- Cross the hub's Kanto gate the way a player does (the crossing boxes the party).
local function scriptMenu()
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    local fn = F.r32(a + S.Task.func) & ~1
    if F.r8(a + S.Task.isActive) ~= 0 and (fn == S.Task_HandleYesNoInput or fn == S.Task_HandleMultichoiceInput
        or fn == S.Task_CallYesOrNoCallback) then return true end
  end
  return false
end
local function crossToKanto()
  F.dbg(); F.sel(3); F.sel(1); F.idle(20)           -- the debug menu's first Pokemon: the gate needs a party
  F.spin(0, 0, 1); F.idle(20); F.spin(0, 1, 0); F.idle(60); F.bOut(4)
  drainField(10)
  if not F.route({ { 16, 4 }, { 11, 4 }, { 11, 3 } }, "gate_kanto") then return false end
  F.face("Up"); k("A", 1, 12); F.idle(60)
  for _ = 1, 400 do
    if F.grp() ~= HUB then break end
    if scriptMenu() then F.idle(12) end
    k("A", 1, 12)
    if F.reportCrash("crossing") then return false end
  end
  for _ = 1, 600 do
    if F.ow() and F.ensureFree() then return F.grp() ~= HUB end
    k("B", 1, 20)
  end
  return false
end

-- Sort TMs and Berries by real input, then save, reset and Continue: the Bag must show both orders again.
local function savedRound(tag, tmSort, berrySort, expect, between)
  if not F.check(tag .. ": the Bag opens", openBag()) then return end
  goPocket(TMS); sortBy(tmSort, tag .. ": TMs by " .. SORT_NAMES[tmSort])
  local tms = order(TMS)
  goPocket(BERRIES); sortBy(berrySort, tag .. ": Berries by " .. SORT_NAMES[berrySort])
  local berries, items = order(BERRIES), order(ITEMS)
  expect(tms, berries)
  F.check(tag .. ": the Bag closes", closeBag())
  if between then between(tms, berries) end
  F.check(tag .. ": the game saves", save())
  if not resetAndContinue(tag) then return end
  F.check(tag .. ": after Continue the saved TMs are as sorted", order(TMS) == tms)
  if F.check(tag .. ": after Continue the Bag opens", openBag()) then
    F.check(tag .. ": after Continue the Bag keeps TMs by " .. SORT_NAMES[tmSort], order(TMS) == tms, order(TMS):sub(1, 40))
    F.check(tag .. ": after Continue the Bag keeps Berries by " .. SORT_NAMES[berrySort], order(BERRIES) == berries,
      order(BERRIES):sub(1, 40))
    F.check(tag .. ": after Continue Items keep their name order", order(ITEMS) == items)
    goPocket(TMS); F.shot(tag .. "_tms"); goPocket(BERRIES); F.shot(tag .. "_berries")
    closeBag()
  end
end

local function sortSaved()
  debugAction({ 1, 1, 3 }, "fill Items")
  debugAction({ 1, 1, 5 }, "fill TMs and HMs")
  debugAction({ 1, 1, 6 }, "fill Berries")
  if not F.check("the Bag opens", openBag()) then return end
  local first = { [TMS] = order(TMS), [BERRIES] = order(BERRIES) }
  -- One berry fewer, so Berries by Amount and by Name differ; Items by Name is the control throughout.
  goPocket(BERRIES)
  local tossed = slot(BERRIES, 0)
  tossOne("Berries toss")
  goPocket(ITEMS); sortBy(NAME, "Items by Name")
  local itemsNamed = order(ITEMS)
  closeBag()

  savedRound("round1", NAME, AMOUNT, function(tms, berries)
    F.check("round1: TMs by Name differ from number order", tms ~= first[TMS])
    F.check("round1: Berries by Amount put the tossed berry last", berries:match("(%d+)$") == tostring(tossed), berries:sub(-20))
  end)
  savedRound("round2", AMOUNT, NAME, function(tms, berries)
    F.check("round2: Berries by Name differ from number order", berries ~= first[BERRIES])
    F.check("round2: Berries by Name do not put the tossed berry last", berries:match("(%d+)$") ~= tostring(tossed))
  end, function(tms, berries)
    F.check("round2: crossed the Kanto gate", crossToKanto(), string.format("grp=%d map=%d", F.grp(), F.mapn()))
    if F.check("round2: in Kanto the Bag opens", openBag()) then
      F.check("round2: in Kanto the Bag keeps TMs by Amount", order(TMS) == tms, order(TMS):sub(1, 40))
      F.check("round2: in Kanto the Bag keeps Berries by Name", order(BERRIES) == berries, order(BERRIES):sub(1, 40))
      closeBag()
    end
  end)
  savedRound("round3", INDEX, INDEX, function(tms, berries)
    F.check("round3: TMs by Index give number order back", tms == first[TMS])
    F.check("round3: Berries by Index give number order back", berries == first[BERRIES])
  end)
  if F.check("end: the Bag opens", openBag()) then
    F.check("end: Items keep their name order", order(ITEMS) == itemsNamed)
    closeBag()
  end
end

-- ---- BagTmBerrySortMasterSave -----------------------------------------------------------------------------
local function masterSave()
  -- The row's fixture was booted by Continue: TMs stored by name, Berries by amount, Items by name.
  local stored = { [ITEMS] = order(ITEMS), [TMS] = order(TMS), [BERRIES] = order(BERRIES) }
  local held = { [ITEMS] = contents(ITEMS), [TMS] = contents(TMS), [BERRIES] = contents(BERRIES) }
  F.check("master: the save holds TMs, Berries and Items", stacks(TMS) > 40 and stacks(BERRIES) > 40 and stacks(ITEMS) > 40,
    string.format("%d TMs, %d Berries, %d Items", stacks(TMS), stacks(BERRIES), stacks(ITEMS)))
  if not F.check("master: the Bag opens", openBag()) then return end
  local tms, berries = order(TMS), order(BERRIES)
  F.check("master: the first open re-sorts the TMs", tms ~= stored[TMS])
  F.check("master: the first open re-sorts the Berries", berries ~= stored[BERRIES])
  F.check("master: Items keep their stored order", order(ITEMS) == stored[ITEMS])
  goPocket(TMS); F.shot("master_tms")
  sortBy(INDEX, "master: TMs by Index")
  F.check("master: the TMs were already in number order", order(TMS) == tms, order(TMS):sub(1, 40))
  goPocket(BERRIES)
  sortBy(INDEX, "master: Berries by Index")
  F.check("master: the Berries were already in number order", order(BERRIES) == berries, order(BERRIES):sub(1, 40))
  F.check("master: the Bag closes", closeBag())

  F.check("master: the game saves on this ROM", save())
  if resetAndContinue("master") then
    F.check("master: after Continue the pockets hold the same items",
      contents(ITEMS) == held[ITEMS] and contents(TMS) == held[TMS] and contents(BERRIES) == held[BERRIES])
    if F.check("master: after Continue the Bag opens", openBag()) then
      F.check("master: after Continue TMs are in number order", order(TMS) == tms)
      F.check("master: after Continue Berries are in number order", order(BERRIES) == berries)
      F.check("master: after Continue Items keep their stored order", order(ITEMS) == stored[ITEMS])
      goPocket(TMS); sortBy(NAME, "master: TMs by Name")
      local named = order(TMS)
      F.check("master: TMs by Name differ from number order", named ~= tms)
      F.check("master: the Bag closes again", closeBag())
      F.check("master: the game saves again", save())
      if resetAndContinue("master again") and F.check("master: after the second Continue the Bag opens", openBag()) then
        F.check("master: after the second Continue the Bag keeps TMs by Name", order(TMS) == named, order(TMS):sub(1, 40))
        F.check("master: after the second Continue Berries are in number order", order(BERRIES) == berries)
        goPocket(TMS); F.shot("master_tms_by_name")
        closeBag()
      end
    end
  end
end

-- ---- BagTmBerrySortNewGame --------------------------------------------------------------------------------
-- The title menu task: tCurrItem = data[1].
local function mainMenuData()
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & 0xFFFFFFFE) == S.Task_HandleMainMenuInput then
      return a + S.Task.data
    end
  end
end
local function pickNewGame()
  local d
  for f = 1, 20000 do
    d = mainMenuData()
    if d then break end
    if f % 40 == 0 then F.press("Start", 2) else F.idle(1) end
  end
  if not d then return false end
  F.idle(60)
  for _ = 1, 6 do
    if F.rs16(d + 2) == 1 then break end
    F.press("Down", 2); F.idle(20)
  end
  F.shot("title_menu_new_game")
  if F.rs16(d + 2) ~= 1 then return false end
  F.press("A", 2); F.idle(30)
  return true
end

local function newGame()
  debugAction({ 1, 1, 5 }, "fill TMs and HMs")
  debugAction({ 1, 1, 6 }, "fill Berries")
  if not F.check("the Bag opens", openBag()) then return end
  local first = { [TMS] = order(TMS), [BERRIES] = order(BERRIES) }
  goPocket(TMS); sortBy(NAME, "TMs by Name")
  F.check("TMs by Name differ from number order", order(TMS) ~= first[TMS])
  goPocket(BERRIES); sortBy(NAME, "Berries by Name")
  F.check("Berries by Name differ from number order", order(BERRIES) ~= first[BERRIES])
  F.check("the Bag closes", closeBag())
  F.check("the sorted game saves", save())

  softReset(); F.idle(90)
  if not F.check("after a reset the title menu's NEW GAME is picked", pickNewGame()) then return end
  if not F.check("the new game reaches the hub", F.boot(HUB)) then return end
  F.check("the new game's Bag has no TMs or Berries", stacks(TMS) == 0 and stacks(BERRIES) == 0)
  debugAction({ 1, 1, 5 }, "new game: fill TMs and HMs")
  debugAction({ 1, 1, 6 }, "new game: fill Berries")
  if F.check("new game: the Bag opens", openBag()) then
    F.check("new game: the Bag shows TMs in number order", order(TMS) == first[TMS], order(TMS):sub(1, 40))
    F.check("new game: the Bag shows Berries in number order", order(BERRIES) == first[BERRIES], order(BERRIES):sub(1, 40))
    goPocket(TMS); F.shot("new_game_tms")
    closeBag()
  end
end

-- ---- BattleBagSortSaved -----------------------------------------------------------------------------------
-- The battle Bag is the same SwSh Bag opened from the battle's action menu (`CB2_BagMenuFromBattle`).
local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  F.idle(30)
end
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function actionMenu()
  if not inBattle() or fading() then return false end
  local fn = F.r32(S.gBattlerControllerFuncs) & ~1
  for _, a in ipairs(S.ActionInputFunctions) do if fn == (a & ~1) then return true end end
  return false
end
-- A party Pokemon (createmon, one move), then a wild level 2 Magikarp (setwildbattle, dowildbattle).
local function startWild()
  local fn = S.ScrCmd_createmon | 1
  runScript({ 0x23, fn & 255, (fn >> 8) & 255, (fn >> 16) & 255, fn >> 24, 0, 6, 151, 0, 60, 0,
    0, 0, 2, 0, 33, 0, 0x02 })
  runScript({ 0xB6, 129, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0xB7, 0x02 })
  for i = 1, 3000 do
    if actionMenu() then F.idle(20); return true end
    if F.reportCrash("battle start") then return false end
    if i % 20 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return false
end
local function actionCursor(target)
  for _ = 1, 6 do
    local c = F.r8(S.gActionSelectionCursor)
    if c == target then return true end
    if (c & 1) ~= (target & 1) then k((target & 1) == 1 and "Right" or "Left", 1, 12)
    else k((target & 2) == 2 and "Down" or "Up", 1, 12) end
  end
  return F.r8(S.gActionSelectionCursor) == target
end
local function openBattleBag()
  if not actionMenu() or not actionCursor(1) then return false end
  k("A", 1, 4)
  return waitFor(function() return inBag() and onList() end, 900)
end
local function closeBattleBag()
  for _ = 1, 20 do
    if actionMenu() then F.idle(20); return true end
    if inBag() and onList() then F.press("B", 2) end
    F.idle(30)
  end
  return actionMenu()
end
local function runFromBattle()
  if not actionMenu() or not actionCursor(3) then return false end
  k("A", 1, 20)
  for _ = 1, 600 do
    if freeOnField() then return true end
    F.press("B", 2); F.idle(10)
  end
  return freeOnField()
end

local function battleBag()
  debugAction({ 1, 1, 5 }, "fill TMs and HMs")
  debugAction({ 1, 1, 6 }, "fill Berries")
  if not F.check("the Bag opens", openBag()) then return end
  local first = { [TMS] = order(TMS), [BERRIES] = order(BERRIES) }
  goPocket(BERRIES)
  local tossed = slot(BERRIES, 0)
  tossOne("Berries toss")
  -- A sort made in the field Bag, saved, then the battle Bag is the first Bag opened after Continue.
  goPocket(TMS); sortBy(NAME, "field: TMs by Name")
  local tmsNamed = order(TMS)
  F.check("field: TMs by Name differ from number order", tmsNamed ~= first[TMS])
  goPocket(BERRIES); sortBy(NAME, "field: Berries by Name")
  local berriesNamed = order(BERRIES)
  F.check("field: the Bag closes", closeBag())
  F.check("field: the game saves", save())
  if not resetAndContinue("field sort") then return end
  if not F.check("after Continue: a wild battle reaches the action menu", startWild()) then return end
  if not F.check("after Continue: the battle Bag opens", openBattleBag()) then return end
  F.check("battle Bag: TMs are still by Name", order(TMS) == tmsNamed, order(TMS):sub(1, 40))
  F.check("battle Bag: Berries are still by Name", order(BERRIES) == berriesNamed, order(BERRIES):sub(1, 40))
  if F.check("battle Bag: the TMs pocket opens", goPocket(TMS)) then F.shot("battle_tms_by_name") end

  -- A sort made in the battle Bag holds in battle, after the battle, and through a save and Continue.
  sortBy(INDEX, "battle Bag: TMs by Index")
  F.check("battle Bag: TMs by Index give number order back", order(TMS) == first[TMS], order(TMS):sub(1, 40))
  goPocket(BERRIES); sortBy(AMOUNT, "battle Bag: Berries by Amount")
  local berriesAmount = order(BERRIES)
  F.check("battle Bag: Berries by Amount put the tossed berry last", berriesAmount:match("(%d+)$") == tostring(tossed),
    berriesAmount:sub(-20))
  F.shot("battle_berries_by_amount")
  F.check("battle Bag: B returns to the action menu", closeBattleBag())
  if F.check("battle Bag: it opens again", openBattleBag()) then
    F.check("battle Bag again: TMs keep number order", order(TMS) == first[TMS], order(TMS):sub(1, 40))
    F.check("battle Bag again: Berries keep the Amount order", order(BERRIES) == berriesAmount, order(BERRIES):sub(1, 40))
    closeBattleBag()
  end
  if not F.check("the battle is left by RUN", runFromBattle()) then return end
  if F.check("after the battle: the field Bag opens", openBag()) then
    F.check("after the battle: TMs keep number order", order(TMS) == first[TMS], order(TMS):sub(1, 40))
    F.check("after the battle: Berries keep the Amount order", order(BERRIES) == berriesAmount, order(BERRIES):sub(1, 40))
    F.check("after the battle: the Bag closes", closeBag())
  end
  F.check("after the battle: the game saves", save())
  if resetAndContinue("battle sort") and F.check("after the second Continue: the Bag opens", openBag()) then
    F.check("after the second Continue: TMs keep number order", order(TMS) == first[TMS], order(TMS):sub(1, 40))
    F.check("after the second Continue: Berries keep the Amount order", order(BERRIES) == berriesAmount,
      order(BERRIES):sub(1, 40))
    goPocket(BERRIES); F.shot("field_berries_after_continue")
    closeBag()
  end
end

local CASES = {
  BagTmBerrySortHolds = sortHolds,
  BagTmBerrySortSaved = sortSaved,
  BagTmBerrySortMasterSave = masterSave,
  BagTmBerrySortNewGame = newGame,
  BattleBagSortSaved = battleBag,
}

F.run(function()
  local body = CASES[CASE]
  if not F.check("the case is known", body ~= nil, CASE) then F.finish(); return end
  if not F.boot(HUB, CASE == "BagTmBerrySortMasterSave") then F.check("boot", false); F.finish(); return end
  drainField(10)
  F.idle(40)
  body()
  F.check("control returns on the field", freeOnField())
  F.check("no crash screen", not F.reportCrash("end"))
  F.L(string.format("  %d frames", emu.framecount()))
  F.finish()
end)

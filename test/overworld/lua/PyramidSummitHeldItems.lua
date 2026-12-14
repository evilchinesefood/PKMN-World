-- Leaving a won Battle Pyramid with items still held. The lobby's won-challenge script moves held
-- items into the Battle Bag; when the bag is full it offers BATTLE BAG / HELD ITEM / Exit, and the
-- HELD ITEM list lets the player Take or Toss each Pokemon's item. Choosing a Pokemon there must
-- say which item it holds ("<mon> is already holding one <item>.", pokeemerald party_menu.c
-- CreateSelectionWindow), or the player picks Take or Toss blind.
--
-- Setup gives six Pokemon, takes the real Lv. 50 challenge and reaches floor 1 with real input.
-- Each entrant is given an item from the Battle Bag with real input (Hyper Potion, Ether, Dire
-- Hit), then the bag is filled to its ten slots with additem (an item ball's call) and the floor
-- number is set to the last floor. The walk to the stairs, the battles on the way, the summit
-- attendant, the lobby script, the HELD ITEM list, the bag toss and Exit are real input.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/PyramidSummitHeldItems.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "PyramidSummitHeldItems")
local PF = require("pyramid_floor")

local HUB_GROUP = 100
local FRONTIER = 26
local LOBBY, FLOOR, TOP = 25, 26, 27
local FLOOR_NUM = 0xCB2
local USM_ICO_BAG, USM_ICO_POKEMON = 2, 0
local SPECIES = { 1, 4, 7, 25, 152, 258 }
local CONTEXT_RUNNING = 0
local PYRAMID_BAG = 0xE2C                -- itemId[2][10] u16, then quantity[2][10] u8
local BAG_SLOTS = 10
local ITEM_HYPER_POTION, ITEM_ETHER, ITEM_DIRE_HIT = 30, 49, 127
local ITEM_NAME = { [ITEM_HYPER_POTION] = "Hyper Potion", [ITEM_ETHER] = "Ether", [ITEM_DIRE_HIT] = "Dire Hit" }
local WINDOWS_MAX = 32

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function onFloor() return F.grp() == FRONTIER and F.mapn() == FLOOR end

local CH = { [0x00] = " ", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xB4] = "'", [0xB8] = ",",
             [0xFE] = "|", [0xFA] = "/", [0xFB] = "/", [0xF0] = ":", [0xAE] = "-" }
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
local function decode(addr, n)
  local t = {}
  for i = 0, (n or 200) do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    t[#t + 1] = CH[c] or string.format("<%02X>", c)
  end
  return table.concat(t)
end

local function giveMon(species)
  local h, t, o = species // 100, (species // 10) % 10, species % 10
  F.dbg(); F.sel(3); F.sel(1); F.idle(20)
  F.spin(h, t, o); F.idle(20); F.spin(0, 3, 0); F.idle(60); F.bOut(4)
end
local function scriptMenuActive()
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    local fn = F.r32(a + S.Task.func) & 0xFFFFFFFE
    if F.r8(a + S.Task.isActive) ~= 0
      and (fn == S.Task_HandleYesNoInput or fn == S.Task_HandleMultichoiceInput or fn == S.Task_CallYesOrNoCallback) then
      return true
    end
  end
  return false
end
local function menu(want, tag)
  for _ = 1, 80 do
    if scriptMenuActive() then
      F.idle(12)
      for _ = 1, 10 do
        local c = F.mcur()
        if c == want then F.press("A", 2); F.idle(40); return true end
        F.press(c > want and "Up" or "Down", 2); F.idle(12)
      end
      return false
    end
    F.press("A", 2); F.idle(25)
  end
  F.L("  menu " .. tag .. ": never opened")
  return false
end
local function inPartyMenu()
  local c = F.cb2()
  return c == (S.CB2_UpdatePartyMenu & ~1) or c == (S.CB2_InitPartyMenu & ~1)
end
local function inPyramidBag() return F.cb2() == (S.CB2_PyramidBag & ~1) end
local function choose(n)
  for _ = 1, 300 do
    if inPartyMenu() then break end
    F.press("A", 2); F.idle(20)
  end
  if not inPartyMenu() then return false end
  F.idle(60)
  for i = 1, n do
    F.press("A", 2); F.idle(30)
    F.press("A", 2); F.idle(40)
    if i < n then F.press("Down", 2); F.idle(20) end
  end
  F.press("Start", 2); F.idle(40)
  for _ = 1, 8 do
    if not inPartyMenu() then break end
    F.press("A", 2); F.idle(60)
  end
  return not inPartyMenu()
end

local function runScript(bytes)
  local buf = S.gStringVar4 + 960
  for i, b in ipairs(bytes) do F.w8(buf + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, buf)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 200 do F.idle(4); if hasControl() then break end end
  F.idle(20)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function additem(id, qty)
  local b = { 0x44 }; le16(b, id); le16(b, qty); b[#b + 1] = 0x02
  runScript(b)
end

local function bagSlots()
  local t = {}
  for s = 0, BAG_SLOTS - 1 do
    local id = F.r16(F.sb2() + PYRAMID_BAG + 2 * s)
    if id ~= 0 then t[#t + 1] = id .. "x" .. F.r8(F.sb2() + PYRAMID_BAG + 2 * BAG_SLOTS * 2 + s) end
  end
  return table.concat(t, ",")
end
local function mon(i) return S.gParties + i * S.Pokemon.size end
local function hp(i) return F.r16(mon(i) + 0x56) end
local function maxhp(i) return F.r16(mon(i) + 0x58) end

local function openBag(tag)
  for _ = 1, 3 do
    F.press("Start", 2); F.idle(60)
    if F.selectStartIcon(USM_ICO_BAG) then break end
    F.press("B", 2); F.idle(40)
  end
  F.press("A", 2)
  for _ = 1, 400 do F.idle(1); if inPyramidBag() then break end end
  F.idle(90)
  F.shot(tag)
  return inPyramidBag()
end

local function waitText(budget)
  for _ = 1, budget or 400 do
    F.idle(1)
    if F.r32(S.sFirstTextPrinter) == 0 then return end
  end
end
local function waitFor(pred, budget)
  for _ = 1, budget or 400 do
    if pred() then return true end
    F.idle(1)
  end
  return pred()
end
local function slotId() return F.rs8(S.gPartyMenu + 9) end
local function idleChooser() return inPartyMenu() and F.taskLive(S.Task_HandleChooseMonInput) end
local function heldItem(i)
  local a = mon(i)
  local pers = F.r32(a)
  local key = pers ~ F.r32(a + 4)
  local s0 = F.r8(S.sSubstructOffsets + pers % 24) * 3
  return ((F.r32(a + 32 + s0 * 4) ~ key) >> 16) & 0x3FF
end
-- In the party screen, move to a slot and press A.
local function partyPick(slot, tag)
  if not waitFor(idleChooser, 900) then F.L("  " .. tag .. ": no idle party menu"); F.shot(tag .. "_noparty"); return false end
  F.idle(30)
  for _ = 1, 8 do
    if slotId() == slot then break end
    F.press(slotId() > slot and "Up" or "Down", 2); F.idle(16)
  end
  F.shot(tag .. "_party")
  F.w8(S.gStringVar4, 0xFF)
  local ok = slotId() == slot
  F.press("A", 2); F.idle(4)
  return ok
end
-- Wait for a message to print, then shoot it.
local function message(tag)
  waitFor(function() return F.r32(S.sFirstTextPrinter) ~= 0 end, 400)
  waitText(900); F.idle(30)
  F.shot(tag)
  local t = decode(S.gStringVar4)
  F.L("  " .. tag .. ": gStringVar4=\"" .. t .. "\"")
  return t
end
local function backToBag(key)
  for _ = 1, 12 do
    if inPyramidBag() and not inPartyMenu() then F.idle(30); return true end
    F.press(key or "A", 2); F.idle(40)
  end
  return inPyramidBag()
end
-- In the Pyramid bag: move to row, press A, pick an action (0 USE, 1 GIVE, 2 TOSS, 3 CANCEL).
local function bagAction(row, action, tag)
  for _ = 1, 11 do F.press("Up", 2); F.idle(10) end
  for _ = 1, row do F.press("Down", 2); F.idle(16) end
  F.press("A", 2); F.idle(40)
  local item = F.r16(S.gSpecialVar_ItemId)
  if action % 2 == 1 then F.press("Right", 2); F.idle(16) end
  if action >= 2 then F.press("Down", 2); F.idle(16) end
  F.shot(tag .. "_actions")
  F.press("A", 2); F.idle(10)
  return item
end
local function closeBag()
  for _ = 1, 10 do
    if not inPyramidBag() then break end
    F.press("B", 2); F.idle(40)
  end
  for _ = 1, 20 do if hasControl() then break end; F.press("B", 2); F.idle(30) end
  return hasControl()
end


local function cb(addr) return F.cb2() == (addr & ~1) end
local function inBattle() return cb(S.BattleMainCB2) end
local function fightItOut(tag)
  local partyKey, nextSlot = F.forcedSwitchKeys(), 0
  for f = 1, 40000 do
    -- The forced switch after a faint runs the party screen inside the battle.
    if inPartyMenu() then
      if f % 30 == 0 then F.press(partyKey(), 2) else F.idle(1) end
    elseif not inBattle() then return true end
    if f % 20 == 0 and F.reportCrash(tag) then return false end
    for b = 1, 3, 2 do
      local a = S.gBattleMons + b * S.BattlePokemon.size
      if F.r16(a + S.BattlePokemon.hp) > 1 then F.w16(a + S.BattlePokemon.hp, 1) end
    end
    for b = 0, 2, 2 do
      local a = S.gBattleMons + b * S.BattlePokemon.size
      local mx = F.r16(a + S.BattlePokemon.maxHP)
      if F.r16(a + S.BattlePokemon.hp) > 0 and mx > 0 then F.w16(a + S.BattlePokemon.hp, mx) end
      for s = 0, 3 do
        if F.r8(a + S.BattlePokemon.pp + s) < 5 then F.w8(a + S.BattlePokemon.pp + s, 5) end
      end
    end
    if not inPartyMenu() then
      if f % 30 ~= 0 then F.idle(1)
      elseif (F.r32(S.gBattlerControllerFuncs) & ~1) == (S.HandleInputChooseMove & ~1) then
        -- Slot one can be a status move, and PP is replenished above.
        -- Try each move so one harmless choice cannot stall the battle.
        local count = 0
        for i = 0, 3 do
          if F.r16(S.gBattleMons + S.BattlePokemon.moves + 2 * i) ~= 0 then count = count + 1 end
        end
        nextSlot = nextSlot % math.max(1, count)
        local cursor = F.r8(S.gMoveSelectionCursor)
        if cursor == nextSlot then
          F.press("A", 2)
          nextSlot = nextSlot + 1
        elseif (cursor & 1) ~= 0 and (nextSlot & 1) == 0 then
          -- Cross on the top row if only three moves are available.
          F.press("Left", 2)
        elseif (cursor & 2) ~= (nextSlot & 2) then
          F.press(nextSlot < 2 and "Up" or "Down", 2)
        else F.press("Right", 2) end
      else F.press("A", 2) end
    end
  end
  F.shot(tag .. "_stuck")
  return false
end
local function awaitControl(tag, budget)
  local calm = 0
  for i = 1, budget or 3000 do
    if F.reportCrash(tag) then return false end
    calm = hasControl() and calm + 1 or 0
    if calm >= 20 then return true end
    if calm == 0 and i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return hasControl()
end
local function slotCount()
  local n = 0
  for s = 0, BAG_SLOTS - 1 do if F.r16(F.sb2() + PYRAMID_BAG + 2 * s) ~= 0 then n = n + 1 end end
  return n
end
local function multichoiceUp() return F.taskLive(S.Task_HandleMultichoiceInput) end
-- A live window with the held-item message's shape (sAlreadyHoldingOneMsgWindowTemplate).
local function holdingWindowUp()
  for i = 0, WINDOWS_MAX - 1 do
    local w = S.gWindows + i * S.Window.stride
    if F.r8(w + S.Window.bg) == 0 and F.r8(w + S.Window.tilemapLeft) == 1 and F.r8(w + S.Window.tilemapTop) == 15
      and F.r8(w + S.Window.width) == 20 and F.r8(w + S.Window.height) == 4 and F.r32(w + S.Window.tileData) ~= 0 then
      return true
    end
  end
  return false
end

-- Distinct filler for a full bag, none of them the three held items.
local FILL = { 28, 29, 31, 32, 33, 43, 44, 45, 46, 47, 48, 50 }

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  for _, sp in ipairs(SPECIES) do giveMon(sp) end
  F.check("six Pokemon in the party", F.r8(S.gPartiesCount) == 6, "n=" .. F.r8(S.gPartiesCount))
  if not F.warpTo(0, 2, 6, 0, 2, 5, 0, 0, 0, FRONTIER, LOBBY, "pyramid lobby") then
    F.check("warped to the Pyramid lobby", false); F.finish(); return
  end
  if not F.ensureFree() then F.dismiss(10) end
  F.check("walked to the Pyramid attendant", F.route({ { 7, 14 }, { 7, 13 } }, "attendant"), where())
  F.face("Up")
  F.press("A", 2); F.idle(40)
  local took = menu(0, "take_challenge") and menu(0, "level_50")
  F.check("took the Lv. 50 Pyramid challenge", took)
  local chose = took and choose(3)
  F.check("chose three Pokemon", chose)
  F.check("agreed to save before the challenge", chose and menu(0, "save_before"))
  local arrived = false
  for i = 1, 8000 do
    if onFloor() and i % 60 == 0 and hasControl() then F.idle(60); arrived = true; break end
    if i % 40 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  F.check("reached the first Pyramid floor in control", arrived, where())
  if not arrived then F.finish(); return end

  -- Each entrant is given an item from the Battle Bag with real input.
  additem(ITEM_DIRE_HIT, 1)
  for i = 0, 2 do
    openBag("give" .. i .. "_bag")
    bagAction(0, 1, "give" .. i)
    partyPick(i, "give" .. i)
    message("give" .. i .. "_msg")
    backToBag("A")
    closeBag()
  end
  F.check("Bag > Give handed out the Hyper Potion, Ether and Dire Hit",
    heldItem(0) == ITEM_HYPER_POTION and heldItem(1) == ITEM_ETHER and heldItem(2) == ITEM_DIRE_HIT,
    string.format("%d,%d,%d", heldItem(0), heldItem(1), heldItem(2)))
  -- Setup: the floors' item balls fill the bag to its ten slots (additem is the item ball's call).
  for _, id in ipairs(FILL) do
    if slotCount() >= BAG_SLOTS then break end
    additem(id, 1)
  end
  F.check("the Battle Bag is full", slotCount() == BAG_SLOTS, bagSlots())

  -- Setup: the six floors below already climbed. Walk this floor's stairs to the summit.
  F.w16(F.sb2() + FLOOR_NUM, 6)
  local P = PF.new(F, S)
  local ex, ey = P.exitTile()
  local reachedTop, visits, blind = false, {}, false
  local stuckShot = false
  for it = 1, 1500 do
    if F.reportCrash("walk") or not ex then break end
    if inBattle() then
      if not fightItOut("fight") then break end
      awaitControl("afterbattle", 6000)
    end
    if F.mapn() == TOP then reachedTop = true; break end
    if F.mapn() == LOBBY then break end
    if not hasControl() then
      if inPartyMenu() and not stuckShot then stuckShot = true; F.shot("walk_party_menu") end
      for _ = 1, 200 do
        if inBattle() or hasControl() or F.mapn() ~= FLOOR then break end
        F.press(inPartyMenu() and "B" or "A", 2); F.idle(8)
      end
    else
      local px, py = F.pos()
      local k = py * 1000 + px
      visits[k] = (visits[k] or 0) + 1
      if visits[k] >= 5 then blind = true end
      local dir = P.firstStep(function(x, y) return x == ex and y == ey end, blind)
      if not dir then dir = P.firstStep(function(x, y) return x == ex and y == ey end, true) end
      if not dir then F.L("  no path to the stairs from " .. where()); break end
      if not F.step(dir) then F.idle(20) end
    end
  end
  for _ = 1, 3000 do if F.mapn() == TOP then reachedTop = true; break end; F.idle(2) end
  if not F.check("the stairs led to the Pyramid summit", reachedTop, where()) then F.finish(); return end
  awaitControl("top", 6000)
  F.check("walked to the summit attendant", F.route({ { 17, 12 } }, "summit_walk"), where())
  F.face("Up")
  F.press("A", 2); F.idle(60)
  -- B pages the attendant and the conquest, and never opens a menu on the way to the lobby.
  for i = 1, 20000 do
    if F.grp() == FRONTIER and F.mapn() == LOBBY then break end
    if i % 25 == 0 then F.press("B", 2) else F.idle(1) end
  end
  F.check("the summit sent the winner to the lobby", F.mapn() == LOBBY, where())
  -- The lobby's won-challenge script: page with A until the item choice opens.
  local n = 0
  for i = 1, 9000 do
    if multichoiceUp() then break end
    if i % 40 == 0 then
      n = n + 1
      if n % 3 == 0 then F.shot("lobby_msg" .. n) end
      F.press("A", 2)
    else F.idle(1) end
  end
  F.idle(30)
  F.shot("item_choice")
  F.check("the lobby asks which items to keep", multichoiceUp())

  -- HELD ITEM: the held item list.
  local function waitChoice()
    for i = 1, 3000 do
      if multichoiceUp() then F.idle(20); return true end
      if i % 40 == 0 then F.press("A", 2) else F.idle(1) end
    end
    return false
  end
  local function heldList(tag)
    waitChoice()
    for _ = 1, 3 do if F.mcur() == 1 then break end; F.press(F.mcur() > 1 and "Up" or "Down", 2); F.idle(15) end
    F.press("A", 2)
    local up = waitFor(idleChooser, 900)
    F.idle(60)
    F.shot(tag)
    return up
  end
  -- Choose a Pokemon (the Take / Toss / Cancel window opens), check that the screen names its
  -- item, then pick an action (0 Take, 1 Toss) and return the message that follows.
  local function heldAction(slot, action, tag)
    local item = heldItem(slot)
    partyPick(slot, tag)
    F.idle(40); F.shot(tag .. "_menu")
    local said = decode(S.gStringVar4)
    local want = "is already|holding one " .. ITEM_NAME[item] .. "."
    F.check(string.format("choosing slot %d names its %s", slot, ITEM_NAME[item]),
      holdingWindowUp() and said:find(want, 1, true) ~= nil, "gStringVar4=\"" .. said .. "\"")
    for _ = 1, action do F.press("Down", 2); F.idle(15) end
    F.press("A", 2)
    return message(tag .. "_msg")
  end
  local function leaveList()
    for _ = 1, 10 do if not inPartyMenu() then break end; F.press("B", 2); F.idle(40) end
  end

  F.check("the HELD ITEM list opens", heldList("held_list"))
  local t = heldAction(0, 0, "take_full")
  F.check("Take with the Battle Bag full keeps the item held",
    t:find("BAG is full", 1, true) ~= nil and heldItem(0) == ITEM_HYPER_POTION, t)
  F.press("A", 2); F.idle(40)
  partyPick(1, "cancel"); F.idle(40)
  F.press("B", 2); F.idle(40)
  F.shot("cancel_back")
  F.check("B on Take / Toss / Cancel closes the window and the item line", not holdingWindowUp() and idleChooser())
  t = heldAction(0, 1, "toss_held0")
  F.check("Toss asks about the Hyper Potion", t:find("Throw away this|Hyper Potion?", 1, true) ~= nil, t)
  F.idle(30); F.shot("toss_held0_yesno"); F.press("A", 2)
  t = message("toss_held0_done"); F.press("A", 2); F.idle(40)
  F.check("Yes throws the Hyper Potion away", heldItem(0) == 0 and t:find("was thrown away", 1, true) ~= nil, t)
  F.shot("held_list_after_toss0")
  leaveList()

  -- BATTLE BAG: toss one Potion to make room.
  waitChoice()
  for _ = 1, 3 do if F.mcur() == 0 then break end; F.press("Up", 2); F.idle(15) end
  F.press("A", 2)
  waitFor(inPyramidBag, 900); F.idle(90)
  F.shot("toss_bag")
  F.press("A", 2); F.idle(40); F.shot("toss_bag_actions")
  F.press("A", 2); F.idle(30); F.shot("toss_bag_count")
  F.press("A", 2); message("toss_bag_question"); F.press("A", 2); message("toss_bag_done")
  F.press("A", 2); F.idle(60); F.shot("toss_bag_after")
  F.check("the BATTLE BAG toss freed a slot", slotCount() == BAG_SLOTS - 1, bagSlots())
  for _ = 1, 10 do if not inPyramidBag() then break end; F.press("B", 2); F.idle(40) end

  -- HELD ITEM again: the Ether fits in the freed slot, the Dire Hit does not.
  heldList("held_list2")
  t = heldAction(1, 0, "take1")
  F.check("Take moves the Ether into the Battle Bag",
    heldItem(1) == 0 and t:find("Received the Ether", 1, true) ~= nil and bagSlots():find(ITEM_ETHER .. "x1", 1, true) ~= nil, t)
  F.press("A", 2); F.idle(40)
  heldAction(2, 0, "take2_full")
  F.press("A", 2); F.idle(40)
  leaveList()

  -- Exit with the Dire Hit still held: the attendant refuses and asks again.
  waitChoice()
  for _ = 1, 3 do if F.mcur() == 2 then break end; F.press("Down", 2); F.idle(15) end
  F.shot("choice_exit")
  F.press("A", 2)
  t = message("exit_still_holding")
  F.check("Exit with an item still held is refused", t:find("still|holding an item", 1, true) ~= nil, t)
  heldList("held_list3")
  heldAction(2, 1, "toss_held2")
  F.idle(30); F.press("A", 2); message("toss_held2_done"); F.press("A", 2); F.idle(40)
  F.check("no entrant holds an item", heldItem(0) == 0 and heldItem(1) == 0 and heldItem(2) == 0,
    string.format("%d,%d,%d", heldItem(0), heldItem(1), heldItem(2)))
  leaveList()
  waitChoice()
  for _ = 1, 3 do if F.mcur() == 2 then break end; F.press("Down", 2); F.idle(15) end
  F.press("A", 2)

  -- The rest of the won-challenge script: the kept bag, Battle Points, the save.
  for i = 1, 12000 do
    if hasControl() and F.mapn() == LOBBY then break end
    if i % 40 == 0 then F.press("B", 2) else F.idle(1) end
  end
  awaitControl("lobby_end", 3000)
  F.shot("lobby_end")
  F.check("control returns in the lobby with six Pokemon and the kept bag",
    hasControl() and F.mapn() == LOBBY and F.r8(S.gPartiesCount) == 6 and slotCount() == BAG_SLOTS,
    where() .. " party " .. F.r8(S.gPartiesCount) .. " bag " .. bagSlots())
  F.L("  frames used: " .. emu.framecount())
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)

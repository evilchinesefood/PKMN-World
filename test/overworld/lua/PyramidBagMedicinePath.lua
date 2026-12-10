-- The Battle Pyramid Bag's medicine path, played with real input on a Pyramid floor: USE on a
-- healthy Pokemon and on a hurt one, GIVE, GIVE to a Pokemon already holding an item (the switch
-- question), TOSS of a stack, then every other Start menu entry the floor offers, opened and backed
-- out of. Setup takes the real Lv. 50 challenge, lowers the lead's HP (the floor's battles would)
-- and adds a Dire Hit and five Full Heals with additem (an item ball's call). The bag starts with
-- the challenge's Hyper Potion and Ether. Lines are pokeemerald's party menu and Pyramid Bag ones.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/PyramidBagMedicinePath.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "PyramidBagMedicinePath")

local HUB_GROUP = 100
local FRONTIER = 26
local LOBBY, FLOOR = 25, 26
local USM_ICO_BAG, USM_ICO_POKEMON = 2, 0
local SPECIES = { 1, 4, 7, 25, 152, 258 }
local CONTEXT_RUNNING = 0
local PYRAMID_BAG = 0xE2C                -- itemId[2][10] u16, then quantity[2][10] u8
local BAG_SLOTS = 10
local ITEM_HYPER_POTION, ITEM_ETHER, ITEM_FULL_HEAL, ITEM_DIRE_HIT = 30, 49, 48, 127

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function onFloor() return F.grp() == FRONTIER and F.mapn() == FLOOR end

local CH = { [0x00] = " ", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xB4] = "'", [0xB8] = ",",
             [0x5C] = "(", [0x5D] = ")", [0xFE] = "|", [0xFA] = "/", [0xFB] = "/", [0xF0] = ":", [0xAE] = "-" }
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
  F.check("the bag holds the challenge's Hyper Potion and Ether",
    bagSlots() == ITEM_HYPER_POTION .. "x1," .. ITEM_ETHER .. "x1", bagSlots())

  -- Setup: the lead is hurt (the floor's battles would do this).
  F.w16(mon(0) + 0x56, 10)

  -- 1. USE the HYPER POTION on a healthy Pokemon, then on the hurt lead.
  openBag("bag_open")
  bagAction(0, 0, "use_potion")
  partyPick(1, "use_potion_full")
  local t = message("use_potion_full_msg")
  F.check("USE on a healthy Pokemon keeps the Hyper Potion", hp(1) == maxhp(1)
    and bagSlots():find(ITEM_HYPER_POTION .. "x1", 1, true) ~= nil, bagSlots())
  F.press("A", 2)
  partyPick(0, "use_potion_hurt")
  t = message("use_potion_hurt_msg")
  local healed = math.min(maxhp(0), 10 + 120) - 10
  F.check("USE on the hurt lead restores its HP", hp(0) == 10 + healed
    and t:find("HP was restored|by " .. healed .. " point(s).", 1, true) ~= nil, string.format("%d/%d %s", hp(0), maxhp(0), t))
  F.idle(60); F.shot("use_potion_hurt_bar")
  backToBag("A")
  F.shot("bag_after_use")
  F.check("the Hyper Potion is used up", bagSlots() == ITEM_ETHER .. "x1", bagSlots())

  -- 2. GIVE the ETHER (now row 0) to the lead.
  bagAction(0, 1, "give_ether")
  partyPick(0, "give_ether")
  t = message("give_ether_msg")
  backToBag("A")
  F.shot("bag_after_give")
  F.check("GIVE hands the Ether to the lead", heldItem(0) == ITEM_ETHER and bagSlots() == ""
    and t:find("was given the|Ether to hold.", 1, true) ~= nil, t)
  closeBag()

  -- 3. Switch: a DIRE HIT given to the lead, which holds the ETHER.
  additem(ITEM_DIRE_HIT, 1)
  additem(ITEM_FULL_HEAL, 5)
  openBag("bag_reopen")
  bagAction(0, 1, "give_dire_hit")
  partyPick(0, "give_dire_hit")
  t = message("switch_question")
  F.check("GIVE to a holder asks to switch", t:find("is already holding|one Ether.", 1, true) ~= nil, t)
  F.idle(40); F.shot("switch_yesno")
  F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2)
  t = message("switch_msg")
  backToBag("A")
  F.shot("bag_after_switch")
  local b = bagSlots()
  F.check("YES swaps the Dire Hit for the Ether", heldItem(0) == ITEM_DIRE_HIT
    and (b == ITEM_FULL_HEAL .. "x5," .. ITEM_ETHER .. "x1" or b == ITEM_ETHER .. "x1," .. ITEM_FULL_HEAL .. "x5"),
    heldItem(0) .. " " .. b)

  -- 4. TOSS three FULL HEALs.
  local tossRow
  for s = 0, BAG_SLOTS - 1 do if F.r16(F.sb2() + PYRAMID_BAG + 2 * s) == ITEM_FULL_HEAL then tossRow = s end end
  bagAction(tossRow or 1, 2, "toss_full_heal")
  F.idle(30); F.shot("toss_count_1")
  F.press("Up", 2); F.idle(10); F.press("Up", 2); F.idle(20)
  F.shot("toss_count_3")
  F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2)
  local q = message("toss_question")
  F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2)
  t = message("toss_msg")
  F.press("A", 2); F.idle(60)
  F.shot("bag_after_toss")
  F.check("TOSS of three asks about and throws away three", q:find("throw away 3|Full Heal?", 1, true) ~= nil
    and t:find("Threw away 3|Full Heal.", 1, true) ~= nil and bagSlots():find(ITEM_FULL_HEAL .. "x2", 1, true) ~= nil,
    q .. " / " .. t .. " / " .. bagSlots())
  closeBag()
  F.shot("field_after")
  F.check("control returns on the floor", hasControl() and onFloor(), where())

  -- 5. Every other Start menu entry on the floor: open it, back out, the floor comes back.
  local ICONS = { { 1, "party" }, { 5, "trainer" }, { 6, "quests" }, { 9, "options" } }
  for _, ic in ipairs(ICONS) do
    F.press("Start", 2); F.idle(60)
    local found = F.selectStartIcon(ic[1])
    F.idle(20); F.shot("menu_on_" .. ic[2])
    local opened = false
    if found then
      F.press("A", 2)
      opened = waitFor(function() return not F.ow() end, 300)
      F.idle(120)
      F.shot("open_" .. ic[2])
      for _ = 1, 12 do
        if F.ow() then break end
        F.press("B", 2); F.idle(50)
      end
      F.idle(60)
      F.shot("back_from_" .. ic[2])
    end
    for _ = 1, 6 do if hasControl() then break end; F.press("B", 2); F.idle(40) end
    F.idle(30)
    F.check(ic[2] .. " opens from the floor's Start menu and comes back to the floor",
      found and opened and hasControl() and onFloor(), where())
  end
  F.L("  frames used: " .. emu.framecount())
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)

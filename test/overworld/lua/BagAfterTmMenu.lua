-- What the player does after the TM/HM pocket's action menu (USE / CANCEL since #1078): register a
-- key item from the same Bag visit, use it with SELECT, then open the Bag in a battle.
--
-- The TM/HM menu is built in gBagMenu's shared contextMenuItemsBuffer. BagActionMenuReach covers
-- every field pocket's menu opened after it; this suite covers the two other places the player goes
-- next. In Petalburg City with a Mach Bike, a TM and Potions in the Bag:
--   field: the Bag opens on the TM pocket, A opens the TM's menu, B closes it; Right twice moves to
--     Key Items in the same visit, and REGISTER on the Mach Bike puts it on SELECT. The Bag closes,
--     SELECT mounts the bike and SELECT again dismounts. The TM menu opens and closes once more, then
--     SELECT must still mount the bike.
--   battle: a wild Magikarp; BAG opens on the pocket the field Bag was left on (TM/HM). The TM's
--     menu in battle must be the one-row CANCEL menu, and A on it must return to the list. Left twice
--     moves to Items, the Potion's menu must offer USE and CANCEL, and USE on the hurt lead must heal
--     it, spend one Potion and return to the battle. The battle is then run from.
-- Every check also asserts no crash screen and that control returns on the field.
--
-- Items, the party and the warp are setup. Every Bag key, the menus, SELECT and the battle choices
-- are real input.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/BagAfterTmMenu.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "BagAfterTmMenu")

local HUB = 100
local PETALBURG = { 0, 0 }
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local USM_ICO_BAG = 2
local PARTY_SIZE = 6
local POCKET_ITEMS, POCKET_TMS, POCKET_KEY = 0, 2, 4
local ITEM_POTION, ITEM_TM06, ITEM_MACH_BIKE = 28, 587, 707
local SPECIES_MAGIKARP, SPECIES_ZIGZAGOON = 129, 263
local MOVE_TACKLE = 33
local AVATAR_MACH_BIKE = 1 << 1
local ACTION_NAMES = { [0] = "USE", "TOSS", "REGISTER", "GIVE", "CANCEL", "BATTLE_USE", "CHECK",
  "WALK", "DESELECT", "CHECK_TAG", "CONFIRM", "SHOW", "GIVE_FAVOR", "CONFIRM_QUIZ", "BY_NAME",
  "BY_TYPE", "BY_AMOUNT", "BY_INDEX", "-" }
local ACTION_REGISTER = 2

local function waitUntil(pred, frames)
  for _ = 1, (frames or 600) // 5 do if pred() then return true end; F.idle(5) end
  return pred()
end
local function freeOnField()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function inBag() return F.cb2() == (S.CB2_BagMenuRun & ~1) end
local function onItemList() return F.taskLive(S.Task_BagMenu_HandleInput) end
local function menuOpen()
  return F.taskLive(S.Task_ItemContext_MultipleRows) or F.taskLive(S.Task_ItemContext_SingleRow)
end
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function ctrl(b) return F.r32(S.gBattlerControllerFuncs + b * 4) & ~1 end
local function isAction()
  for _, p in ipairs(S.ActionInputFunctions) do if ctrl(0) == (p & ~1) then return true end end
  return false
end
local function pocket() return F.r8(S.gBagPosition + 5) end
local function onBike() return (F.r8(S.gPlayerAvatar) & AVATAR_MACH_BIKE) ~= 0 end
local function registered() return F.r16(F.sb1() + S.SaveBlock1.registeredItem) end
local function leadHp() return F.r16(S.gParties + S.Pokemon.hp) end
-- Quantity held across every pocket (F.itemCount counts slots).
local function qty(id)
  local key = F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF
  local n = 0
  for p = 0, 4 do
    local ptr, cap = F.r32(S.gBagPockets + p * S.BagPocket.stride), F.pocketCap(p)
    if ptr >= 0x02000000 and ptr < 0x02040000 and cap > 0 and cap < 400 then
      for s = 0, cap - 1 do if F.r16(ptr + s * 4) == id then n = n + (F.r16(ptr + s * 4 + 2) ~ key) end end
    end
  end
  return n
end

local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  F.idle(20)
end
local function addItem(id, qty) local b = { 0x44 }; le16(b, id); le16(b, qty); b[#b + 1] = 0x02; runScript(b) end
local function giveMon(species, level)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for _, m in ipairs({ MOVE_TACKLE, 0, 0, 0 }) do le16(b, m) end
  b[#b + 1] = 0x02
  runScript(b)
end

-- struct BagMenu: `const u8 *contextMenuItemsPtr; u8 contextMenuItemsBuffer[4]; u8
-- contextMenuNumItems;`. Found once from a buffer-built menu (the pointer then holds the address four
-- bytes past itself), as BagActionMenuReach does.
local ctxOff
local function rows()
  local base = F.r32(S.gBagMenu)
  if not ctxOff then
    for o = 0x400, 0x1400, 4 do if F.r32(base + o) == base + o + 4 then ctxOff = o; break end end
  end
  if not ctxOff then return "?", 0, {} end
  local ptr, n = F.r32(base + ctxOff), F.r8(base + ctxOff + 8)
  local s, t = {}, {}
  for i = 0, n - 1 do t[i] = F.r8(ptr + i); s[#s + 1] = ACTION_NAMES[t[i]] or tostring(t[i]) end
  return table.concat(s, " "), n, t
end

local function openBag(p)
  F.w8(S.gBagPosition + 5, p)
  for q = 0, 4 do F.w16(S.gBagPosition + 8 + q * 2, 0); F.w16(S.gBagPosition + 18 + q * 2, 0) end
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_BAG) then return false end
  F.press("A", 2)
  if not waitUntil(inBag, 300) then return false end
  local ok = waitUntil(onItemList, 300)
  F.idle(60)
  return ok
end
local function leaveBag(tag)
  for _ = 1, 40 do
    if freeOnField() then return true end
    F.press("B", 2); F.idle(25)
  end
  F.shot(tag .. "_stuck")
  return freeOnField()
end
local function toPocket(want, key)
  for _ = 1, 6 do
    if pocket() == want then break end
    F.press(key, 2); F.idle(40)
  end
  waitUntil(onItemList, 120); F.idle(20)
  return pocket() == want
end
-- A on the list's first row, then B: the TM's menu opens and closes.
local function tmMenu(tag)
  F.press("A", 2)
  local opened = waitUntil(menuOpen, 200)
  F.idle(20)
  local desc = rows()
  F.L("    " .. tag .. " TM rows: " .. desc)
  F.shot(tag .. "_tm_menu")
  F.check(tag .. ": the TM's menu opens", opened and F.r16(S.gSpecialVar_ItemId) == ITEM_TM06,
    "item=" .. F.r16(S.gSpecialVar_ItemId))
  F.press("B", 2)
  F.check(tag .. ": B closes it to the list", waitUntil(onItemList, 200))
end
local function selectMounts(tag)
  F.press("Select", 2)
  local mounted = waitUntil(onBike, 200)
  F.idle(30)
  F.shot(tag .. "_select")
  F.check(tag .. ": SELECT mounts the registered Mach Bike", mounted)
  F.check(tag .. ": no crash", not F.reportCrash(tag))
  F.press("Select", 2)
  F.check(tag .. ": SELECT again dismounts", waitUntil(function() return not onBike() end, 200))
  F.check(tag .. ": control on the field", waitUntil(freeOnField, 200))
end

local function field()
  F.L("== field")
  if not F.check("field: the Bag opens on the TM pocket", openBag(POCKET_TMS)) then leaveBag("field"); return end
  tmMenu("field")
  F.check("field: Right twice reaches Key Items", toPocket(POCKET_KEY, "Right"), "pocket " .. pocket())
  F.press("A", 2)
  F.check("field: the Mach Bike's menu opens", waitUntil(menuOpen, 200) and F.r16(S.gSpecialVar_ItemId) == ITEM_MACH_BIKE,
    "item=" .. F.r16(S.gSpecialVar_ItemId))
  F.idle(20)
  local desc, n, t = rows()
  F.L("    field key rows: " .. desc)
  F.shot("field_key_menu")
  local regAt
  for i = 0, n - 1 do if t[i] == ACTION_REGISTER then regAt = i end end
  if not F.check("field: the Mach Bike's menu offers REGISTER", regAt ~= nil, desc) then leaveBag("field"); return end
  for _ = 1, 6 do
    if F.mcur() == regAt then break end
    F.press(F.mcur() < regAt and (regAt - F.mcur() >= 2 and "Down" or "Right") or (F.mcur() - regAt >= 2 and "Up" or "Left"), 2)
    F.idle(10)
  end
  F.check("field: the cursor is on REGISTER", F.mcur() == regAt, "cursor " .. F.mcur())
  F.press("A", 2); F.idle(60)
  for _ = 1, 10 do
    if onItemList() then break end
    F.press("A", 2); F.idle(30)
  end
  F.check("field: REGISTER put the Mach Bike on SELECT", registered() == ITEM_MACH_BIKE, "registered=" .. registered())
  F.check("field: the Bag closes to a free field", leaveBag("field"))
  selectMounts("field_first")

  if F.check("field: the Bag reopens on the TM pocket", openBag(POCKET_TMS)) then tmMenu("field_again") end
  F.check("field: the Bag closes again", leaveBag("field_again"))
  selectMounts("field_second")
end

local function finishBattle()
  for _ = 1, 2400 do
    if F.ow() then return true end
    if isAction() then
      for _ = 1, 4 do
        if F.r8(S.gActionSelectionCursor) == 3 then break end
        F.press(F.r8(S.gActionSelectionCursor) & 1 == 0 and "Right" or "Down", 2); F.idle(10)
      end
    end
    F.press("A", 2); F.idle(6)
  end
  return F.ow()
end

local function battle()
  F.L("== battle")
  F.w16(S.gParties + S.Pokemon.hp, 10)
  local hp0, potions0 = leadHp(), qty(ITEM_POTION)
  local b = { 0xB6 }; le16(b, SPECIES_MAGIKARP); b[#b + 1] = 5; le16(b, 0)
  le16(b, 0); b[#b + 1] = 0; le16(b, 0)
  b[#b + 1] = 0xB7; b[#b + 1] = 0x02
  runScript(b)
  if not F.check("battle: a wild battle starts", waitUntil(function() return inBattle() and F.battlers() >= 2 end, 1500)) then return end
  local acting = false
  for _ = 1, 600 do
    if isAction() then acting = true; break end
    F.press("A", 2); F.idle(6)
  end
  if not F.check("battle: the action menu", acting) then return end
  F.idle(20)
  for _ = 1, 4 do
    if F.r8(S.gActionSelectionCursor) == 1 then break end
    F.press(F.r8(S.gActionSelectionCursor) & 1 == 0 and "Right" or "Up", 2); F.idle(10)
  end
  F.press("A", 2)
  local opened = waitUntil(function() return inBag() and onItemList() end, 400)
  F.idle(60)
  F.shot("battle_bag")
  F.check("battle: BAG opens the Bag", opened)
  F.check("battle: the Bag opens on the TM pocket the field Bag was left on", pocket() == POCKET_TMS, "pocket " .. pocket())
  F.press("A", 2)
  F.check("battle: A opens the TM's menu", waitUntil(menuOpen, 200))
  F.idle(20)
  local desc, n = rows()
  F.L("    battle TM rows: " .. desc)
  F.shot("battle_tm_menu")
  F.check("battle: the TM's menu is the one-row CANCEL menu", desc == "CANCEL" and n == 1, desc)
  F.press("A", 2)
  F.check("battle: A on CANCEL returns to the list", waitUntil(onItemList, 200) and inBag())
  F.check("battle: Left twice reaches Items", toPocket(POCKET_ITEMS, "Left"), "pocket " .. pocket())
  F.press("A", 2)
  F.check("battle: the Potion's menu opens", waitUntil(menuOpen, 200) and F.r16(S.gSpecialVar_ItemId) == ITEM_POTION,
    "item=" .. F.r16(S.gSpecialVar_ItemId))
  F.idle(20)
  desc, n = rows()
  F.L("    battle Potion rows: " .. desc)
  F.shot("battle_potion_menu")
  -- ACTION_BATTLE_USE draws as USE.
  F.check("battle: the Potion's menu offers USE and CANCEL", desc == "BATTLE_USE CANCEL", desc)
  F.press("A", 2); F.idle(120)
  F.shot("battle_party")
  F.press("A", 2)
  local healed = waitUntil(function() return leadHp() > hp0 end, 600)
  F.check("battle: USE on the lead heals it", healed, string.format("hp %d -> %d", hp0, leadHp()))
  for _ = 1, 60 do
    if inBattle() then break end
    F.press("A", 2); F.idle(20)
  end
  F.check("battle: back in the battle", waitUntil(inBattle, 300))
  F.check("battle: one Potion spent", qty(ITEM_POTION) == potions0 - 1,
    string.format("%d -> %d", potions0, qty(ITEM_POTION)))
  F.check("battle: no crash", not F.reportCrash("battle"))
  F.check("battle: the battle ends on the field", finishBattle())
  F.check("battle: control on the field", F.ensureFree())
end

F.run(function()
  if not F.check("boots to the hub", F.boot(HUB)) then F.finish(); return end
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
  if not F.check("warp to Petalburg City", F.warpTo(0, 0, 0, 0, 0, 0, 0, 0, 0, PETALBURG[1], PETALBURG[2], "petalburg")) then
    F.finish(); return
  end
  F.w32(S.gParties, 0); F.w8(S.gPartiesCount, 0)
  for off = 0, PARTY_SIZE * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  giveMon(SPECIES_ZIGZAGOON, 30)
  addItem(ITEM_MACH_BIKE, 1); addItem(ITEM_TM06, 1); addItem(ITEM_POTION, 3)
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, 0)
  F.check("setup: the bike, the TM, Potions and one party Pokemon",
    qty(ITEM_MACH_BIKE) == 1 and qty(ITEM_TM06) >= 1 and qty(ITEM_POTION) >= 3 and F.r8(S.gPartiesCount) == 1,
    string.format("bike=%d tm=%d potion=%d party=%d", qty(ITEM_MACH_BIKE), qty(ITEM_TM06),
      qty(ITEM_POTION), F.r8(S.gPartiesCount)))
  field()
  battle()
  F.check("the field is walkable at the end", F.ensureFree())
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)

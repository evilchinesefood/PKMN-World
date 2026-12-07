-- Medicine used from the battle Bag must land on the Pokemon and the move the player picked in the
-- Bag's party column, and nowhere else.
--
-- The SwSh Bag picks the target in its own party column (BagMenu_BattleApplyItem in
-- src/swsh_item_menu.c) and hands the battle a party index, a partner flag and a move index
-- (gBattleStruct->itemPartyIndex / itemTargetPartner / itemMoveIndex). The column lists the party
-- in battle order (gBattlePartyCurrentOrder), so in a double the right-hand battler is the second
-- entry even when it is not second in the party. Nothing else drives that hand-off by input.
--
-- Wild single, party Pikachu (hurt and paralysed, Tail Whip + Growl), Spearow (fainted), Mewtwo,
-- Magikarp, against a wild Magikarp (Splash only):
--   1. Full Restore on the first entry: Pikachu's HP is full and its paralysis gone, in the party
--      and on the field.
--   2. Revive on the second entry: Spearow comes back at half HP; Pikachu is untouched.
--   3. Growl spends one PP of the second move.
--   4. Ether on Pikachu's second move: that move's PP is full again and the first move's is not
--      touched. An Ether on the first move, whose PP is full, is refused in the Bag and kept.
-- Wild double, party Pikachu (hurt and paralysed), Spearow (fainted), Mewtwo (hurt), Magikarp,
-- so Pikachu and Mewtwo go out:
--   5. Pikachu's turn: Full Restore on the second entry, which is Mewtwo on the right.
--   6. Mewtwo's turn: Revive on the third entry, which is Spearow on the bench.
--   Mewtwo is healed in the party and on the field, Spearow is revived, Pikachu stays hurt.
-- Every use takes exactly one item and names its target in the battle text.
--
-- Setup in RAM: the party (createmon), the HP, status and the five items; the battle starts from
-- a setwildbattle/dowildbattle script. The action menu, the Bag, the item, the target, the move
-- and every message are real input.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/BattleBagMedicineTargets.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "BattleBagMedicineTargets")

local HUB_GROUP = 100
local CONTEXT_RUNNING = 0
local BP = S.BattlePokemon
local POCKET_ITEMS = 0
local STATUS1_PARALYSIS = 0x40
local SPECIES_PIKACHU, SPECIES_SPEAROW, SPECIES_MEWTWO, SPECIES_MAGIKARP = 25, 21, 150, 129
local MOVE_TAIL_WHIP, MOVE_GROWL, MOVE_PECK, MOVE_CONFUSION = 39, 45, 64, 93
local ITEM_FULL_RESTORE, ITEM_REVIVE, ITEM_ETHER = 32, 33, 49
local ROW = { [ITEM_FULL_RESTORE] = 0, [ITEM_REVIVE] = 1, [ITEM_ETHER] = 2 }
local GROWL_MAX_PP, TAIL_WHIP_MAX_PP = 40, 30
local ACTION_FIGHT, ACTION_BAG = 0, 1

local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  F.idle(20)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end

local function party(slot) return S.gParties + slot * S.Pokemon.size end
local function hp(slot) return F.r16(party(slot) + S.Pokemon.hp) end
local function maxHp(slot) return F.r16(party(slot) + S.Pokemon.maxHP) end
local function status(slot) return F.r32(party(slot) + S.Pokemon.status) end
local function bmon(b) return S.gBattleMons + b * BP.size end
local function bHp(b) return F.r16(bmon(b) + BP.hp) end
local function bStatus(b) return F.r32(bmon(b) + BP.status1) end
local function bPP(b, m) return F.r8(bmon(b) + BP.pp + m) end

local function key() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride) end
local function stockItems()
  local ptr = pocketPtr(POCKET_ITEMS)
  for s = 0, F.pocketCap(POCKET_ITEMS) - 1 do F.w16(ptr + s * 4, 0); F.w16(ptr + s * 4 + 2, key()) end
  for item, row in pairs(ROW) do F.w16(ptr + row * 4, item); F.w16(ptr + row * 4 + 2, 5 ~ key()) end
  F.w8(S.gBagPosition + 5, POCKET_ITEMS)
  F.w16(S.gBagPosition + 8 + POCKET_ITEMS * 2, 0)
  F.w16(S.gBagPosition + 18 + POCKET_ITEMS * 2, 0)
end
local function itemCount(item)
  local ptr = pocketPtr(POCKET_ITEMS)
  return F.r16(ptr + ROW[item] * 4 + 2) ~ key()
end

-- battle text, read from gDisplayedStringBattle (English letters, digits and punctuation only).
local CHARS = { [0x00] = " ", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xAE] = "-", [0xB3] = "'", [0xB4] = "'",
                [0xB8] = ",", [0xFE] = " ", [0xFA] = " ", [0xFB] = " " }
local function decode(addr, max)
  local t = {}
  for i = 0, (max or 300) - 1 do
    local b = F.r8(addr + i)
    if b == 0xFF then break end
    if b >= 161 and b <= 170 then t[#t + 1] = string.char(48 + b - 161)
    elseif b >= 187 and b <= 212 then t[#t + 1] = string.char(65 + b - 187)
    elseif b >= 213 and b <= 238 then t[#t + 1] = string.char(97 + b - 213)
    elseif CHARS[b] then t[#t + 1] = CHARS[b] end
  end
  return (table.concat(t):gsub("%s+", " "))
end
local seen, lastText = {}, ""
local function logText(tag)
  local t = decode(S.gDisplayedStringBattle, 400)
  if t ~= lastText then
    lastText = t
    if t ~= "" then seen[#seen + 1] = t; F.L("  [" .. tag .. "] " .. t) end
  end
end
local function saw(fragment)
  for _, t in ipairs(seen) do if t:find(fragment, 1, true) then return true end end
  return false
end

local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function inBag() return F.cb2() == (S.CB2_BagMenuRun & ~1) end
local function bagList() return F.taskLive(S.Task_BagMenu_HandleInput) end
local function ctl(b) return F.r32(S.gBattlerControllerFuncs + 4 * b) & ~1 end
local function actionReady(b)
  local fn = ctl(b)
  for _, p in ipairs(S.ActionInputFunctions) do if fn == (p & ~1) then return true end end
  return false
end
local function readyBattler()
  if actionReady(0) then return 0 end
  if actionReady(2) then return 2 end
  return nil
end
local function waitUntil(pred, frames, tag)
  for _ = 1, (frames or 600) // 2 do
    if pred() then return true end
    if tag then logText(tag) end
    F.idle(2)
  end
  return pred()
end
-- Press A through battle text until an action menu is up. Returns the battler whose menu it is.
local function toAction(tag)
  for i = 1, 2400 do
    local b = readyBattler()
    if b then F.idle(10); return b end
    logText(tag)
    if F.reportCrash(tag) then return nil end
    if i % 12 == 0 then F.press("A", 2) else F.idle(1) end
  end
  return readyBattler()
end
local function cursorTo(b, idx)
  for _ = 1, 6 do
    local c = F.r8(S.gActionSelectionCursor + b)
    if c == idx then return true end
    if (c & 1) ~= (idx & 1) then F.press((idx & 1) == 1 and "Right" or "Left", 2)
    else F.press(idx >= 2 and "Down" or "Up", 2) end
    F.idle(10)
  end
  return F.r8(S.gActionSelectionCursor + b) == idx
end
local function curRow()
  local p = F.r8(S.gBagPosition + 5)
  return F.r16(S.gBagPosition + 8 + p * 2) + F.r16(S.gBagPosition + 18 + p * 2)
end
-- From battler b's action menu: BAG, the item, USE, the column entry, the move if any.
local function pickInBag(tag, b, item, entry, moveSlot)
  if not cursorTo(b, ACTION_BAG) then return false end
  F.press("A", 2)
  if not waitUntil(function() return inBag() and bagList() end, 900) then return false end
  F.idle(40)
  for _ = 1, 8 do
    local r = curRow()
    if r == ROW[item] then break end
    F.press(r < ROW[item] and "Down" or "Up", 2); F.idle(14)
  end
  if curRow() ~= ROW[item] then return false end
  F.press("A", 2); F.idle(50)
  F.press("A", 2); F.idle(70)
  for _ = 1, entry do F.press("Down", 2); F.idle(16) end
  F.idle(20); F.shot(tag .. "_target")
  F.press("A", 2); F.idle(40)
  if moveSlot then
    for _ = 1, moveSlot do F.press("Down", 2); F.idle(14) end
    F.idle(20); F.shot(tag .. "_move")
    F.press("A", 2); F.idle(20)
  end
  return true
end
local function useFromBag(tag, b, item, entry, moveSlot)
  return pickInBag(tag, b, item, entry, moveSlot) and waitUntil(inBattle, 900)
end
-- The same, for a use the Bag must refuse: it stays open, says so, and keeps the item. B goes back.
local function refusedInBag(tag, b, item, entry, moveSlot)
  if not pickInBag(tag, b, item, entry, moveSlot) then return false, "never reached the target" end
  F.idle(120); F.shot(tag .. "_refused")
  local stayed, said = inBag(), decode(S.gStringVar4, 200):find("have any effect", 1, true) ~= nil
  for _ = 1, 8 do
    if inBattle() and readyBattler() then break end
    F.press("B", 2); F.idle(40)
  end
  return stayed and said, string.format("in bag %s, message %q", tostring(stayed), decode(S.gStringVar4, 200))
end
-- The move menu is a 2x2 grid: slot 1 is to the right of slot 0.
local function fight(b, moveSlot)
  if not cursorTo(b, ACTION_FIGHT) then return false end
  F.press("A", 2); F.idle(40)
  if moveSlot & 1 == 1 then F.press("Right", 2); F.idle(14) end
  if moveSlot >= 2 then F.press("Down", 2); F.idle(14) end
  F.press("A", 2); F.idle(30)
  F.press("A", 2)  -- a target prompt in a double; ignored in a single
  return true
end

local function startWild(double)
  local b = { 0xB6 }
  le16(b, SPECIES_MAGIKARP); b[#b + 1] = 5; le16(b, 0)
  if double then le16(b, SPECIES_MAGIKARP); b[#b + 1] = 5; le16(b, 0) else le16(b, 0); b[#b + 1] = 0; le16(b, 0) end
  b[#b + 1] = 0xB7; b[#b + 1] = 0x02
  runScript(b)
  return waitUntil(function() return inBattle() and F.battlers() >= 2 end, 1500)
end
local function buildParty(mewtwoHurt)
  createMon(SPECIES_PIKACHU, 10, { MOVE_TAIL_WHIP, MOVE_GROWL })
  createMon(SPECIES_SPEAROW, 20, { MOVE_PECK })
  createMon(SPECIES_MEWTWO, 10, { MOVE_CONFUSION })
  createMon(SPECIES_MAGIKARP, 5, { 150 })
  stockItems()
  F.w16(party(0) + S.Pokemon.hp, 5)
  F.w32(party(0) + S.Pokemon.status, STATUS1_PARALYSIS)
  F.w16(party(1) + S.Pokemon.hp, 0)
  if mewtwoHurt then F.w16(party(2) + S.Pokemon.hp, 5) end
  return F.r8(S.gPartiesCount) == 4
end

local function single()
  if not F.check("single: party of four", buildParty(false), tostring(F.r8(S.gPartiesCount))) then return end
  if not F.check("single: a wild single starts", startWild(false)) then return end
  if not F.check("single: Pikachu's action menu", toAction("intro") == 0) then return end

  F.check("1: Full Restore through the Bag", useFromBag("fullrestore", 0, ITEM_FULL_RESTORE, 0))
  F.check("1: back to the action menu", toAction("t1") == 0)
  F.check("1: Pikachu's HP is full in the party", hp(0) == maxHp(0), string.format("%d/%d", hp(0), maxHp(0)))
  F.check("1: Pikachu's HP is full on the field", bHp(0) == maxHp(0), string.format("%d/%d", bHp(0), maxHp(0)))
  F.check("1: paralysis is gone in the party and on the field", status(0) == 0 and bStatus(0) == 0,
    string.format("party=%x field=%x", status(0), bStatus(0)))
  F.check("1: the text names Pikachu", saw("Pikachu had its HP restored") and saw("Pikachu was cured of paralysis"))
  F.check("1: one Full Restore used", itemCount(ITEM_FULL_RESTORE) == 4, tostring(itemCount(ITEM_FULL_RESTORE)))

  local pikaHp = hp(0)
  F.check("2: Revive through the Bag", useFromBag("revive", 0, ITEM_REVIVE, 1))
  F.check("2: back to the action menu", toAction("t2") == 0)
  F.check("2: Spearow is back at half HP", hp(1) == maxHp(1) // 2, string.format("%d/%d", hp(1), maxHp(1)))
  F.check("2: Pikachu is untouched", hp(0) == pikaHp, string.format("%d -> %d", pikaHp, hp(0)))
  F.check("2: the text names Spearow", saw("Spearow had its HP restored"))
  F.check("2: one Revive used", itemCount(ITEM_REVIVE) == 4, tostring(itemCount(ITEM_REVIVE)))

  fight(0, 1)
  F.check("3: back to the action menu", toAction("t3") == 0)
  F.check("3: Growl spent one PP", bPP(0, 1) == GROWL_MAX_PP - 1, tostring(bPP(0, 1)))

  F.check("4: Ether through the Bag", useFromBag("ether", 0, ITEM_ETHER, 0, 1))
  F.check("4: back to the action menu", toAction("t4") == 0)
  F.check("4: Growl's PP is full again", bPP(0, 1) == GROWL_MAX_PP, tostring(bPP(0, 1)))
  F.check("4: Tail Whip's PP is untouched", bPP(0, 0) == TAIL_WHIP_MAX_PP, tostring(bPP(0, 0)))
  F.check("4: the text names Growl", saw("The PP of Pikachu's Growl was restored"))
  F.check("4: one Ether used", itemCount(ITEM_ETHER) == 4, tostring(itemCount(ITEM_ETHER)))

  F.check("4b: the Bag refuses an Ether on Tail Whip, whose PP is full", refusedInBag("ether_full", 0, ITEM_ETHER, 0, 0))
  F.check("4b: the Ether is kept", itemCount(ITEM_ETHER) == 4, tostring(itemCount(ITEM_ETHER)))
  F.check("4b: back at Pikachu's action menu without a turn", readyBattler() == 0)
end

local function double()
  if not F.check("double: party of four", buildParty(true), tostring(F.r8(S.gPartiesCount))) then return end
  if not F.check("double: a wild double starts", startWild(true)) then return end
  if not F.check("double: Pikachu's action menu", toAction("intro") == 0) then return end
  F.check("double: Mewtwo is the right-hand battler", F.r16(S.gBattlerPartyIndexes + 2 * 2) == 2,
    tostring(F.r16(S.gBattlerPartyIndexes + 4)))

  F.check("5: Pikachu uses a Full Restore on the second entry", useFromBag("partner", 0, ITEM_FULL_RESTORE, 1))
  F.check("5: Mewtwo's action menu", toAction("t5") == 2)
  F.check("6: Mewtwo uses a Revive on the third entry", useFromBag("bench", 2, ITEM_REVIVE, 2))
  F.check("6: back to Pikachu's action menu", toAction("t6") == 0)
  F.check("5: Mewtwo's HP is full in the party", hp(2) == maxHp(2), string.format("%d/%d", hp(2), maxHp(2)))
  F.check("5: Mewtwo's HP is full on the field", bHp(2) == maxHp(2), string.format("%d/%d", bHp(2), maxHp(2)))
  F.check("5: Pikachu is still hurt and paralysed", hp(0) == 5 and status(0) == STATUS1_PARALYSIS,
    string.format("hp=%d status=%x", hp(0), status(0)))
  F.check("5: the text names Mewtwo", saw("Mewtwo had its HP restored"))
  F.check("6: Spearow is back at half HP", hp(1) == maxHp(1) // 2, string.format("%d/%d", hp(1), maxHp(1)))
  F.check("6: the text names Spearow", saw("Spearow had its HP restored"))
  F.check("5-6: one of each item used", itemCount(ITEM_FULL_RESTORE) == 4 and itemCount(ITEM_REVIVE) == 4,
    string.format("full restore %d, revive %d", itemCount(ITEM_FULL_RESTORE), itemCount(ITEM_REVIVE)))
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.idle(40)
  local base = F.out .. "BattleBagMedicineTargets_base.ss"
  client.savestate(base)
  for _, c in ipairs({ { "single", single }, { "double", double } }) do
    client.loadstate(base); F.idle(10)
    seen, lastText = {}, ""
    local ok, err = pcall(c[2])
    if not ok then F.check(c[1] .. ": ran without a Lua error", false, tostring(err)) end
  end
  F.check("no crash screen", not F.reportCrash("end"))
  F.L("frames used: " .. emu.framecount())
  F.finish()
end)

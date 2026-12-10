-- BagSortedBerryGiveCursor.lua -- stress pass 22, lane teach: after a Give or a Use from a Berries pocket
-- sorted by Amount, the Bag's cursor stays on the berry the party column is handing out.
--
-- A Give or a Use from the Bag keeps the party column open while the Bag still holds the item
-- (`Task_BagMenu_PartyAfterItemUse`, src/swsh_item_menu.c) and refreshes the list. Since #1235 the
-- refresh re-applies the player's sort to the Berries pocket. Sorted by Amount, the stack that just lost
-- a berry moves down the list, but the cursor stayed on its row number, so the list highlighted and
-- described another berry while the column's item icon and the next A were still the first one.
--
-- Setup: the game's own debug fill for Berries (x999 each) and three Bulbasaur made with `createmon`, the
-- third at 1 HP. Everything else is real input: the Bag, the sort menu, the item menu, Give and Use, the
-- party column, the messages and B. Oracles per step: the item the party column hands out
-- (gSpecialVar_ItemId), the berry the list's cursor is on (its scroll and cursor in gBagPosition, read
-- against the pocket), the berry each Bulbasaur holds, the pocket's counts and the third Bulbasaur's HP; a
-- screenshot after each message closes. Berries by Name is the control, where a Give moves nothing.

local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "BagSortedBerryGiveCursor"
local F = require("lib").new(S, CASE)

local HUB = 100
local MON = S.Pokemon.size
local USM_ICO_BAG = 2
local CONTEXT_RUNNING = 0
local BERRIES = 3
local NAME, AMOUNT = 0, 1
local ITEM_ORAN_BERRY = 520
local SPECIES_BULBASAUR, MOVE_TACKLE = 1, 33
local MENU_USE, MENU_GIVE = 0, 1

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
local function slot(p, s) local ptr = pocketPtr(p); return F.r16(ptr + s * 4), F.r16(ptr + s * 4 + 2) ~ qtyKey() end
local function stacks(p) local n = 0; for s = 0, F.pocketCap(p) - 1 do if slot(p, s) == 0 then break end; n = n + 1 end; return n end
local function count(item)
  local n = 0
  for s = 0, stacks(BERRIES) - 1 do local id, q = slot(BERRIES, s); if id == item then n = n + q end end
  return n
end
local function indexOf(item) for s = 0, stacks(BERRIES) - 1 do if slot(BERRIES, s) == item then return s end end end
local function listIndex() return F.r16(S.gBagPosition + 8 + BERRIES * 2) + F.r16(S.gBagPosition + 18 + BERRIES * 2) end
local function hovered() return (slot(BERRIES, listIndex())) end
local function inUse() return F.r16(S.gSpecialVar_ItemId) end
-- The hovered item's icon beside the list: the visible sprite the Bag places at x2 = 102. Its y2.
local function itemIconY()
  for id = 0, S.Sprite.count - 1 do
    local spr = S.gSprites + id * S.Sprite.stride
    local flags = F.r16(spr + S.Sprite.inUse)
    if flags & 1 ~= 0 and flags & 4 == 0 and F.rs16(spr + 0x24) == 102 then return F.rs16(spr + 0x26) end
  end
end

-- party decode: species and held item from the growth substructure
local function substructOrder(p)
  local o = {}
  for i = 0, 3 do o[i] = F.r8(S.sSubstructOffsets + i * 24 + p % 24) * 3 end
  return o
end
local function held(s)
  local a = S.gParties + s * MON
  local key = F.r32(a) ~ F.r32(a + 4)
  local o = substructOrder(F.r32(a))
  return ((F.r32(a + 32 + o[0] * 4) ~ key) >> 16) & 0x3FF
end
local function hp(s) return F.r16(S.gParties + s * MON + S.Pokemon.hp) end

local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 200 do F.idle(4); if freeOnField() then break end end
  F.idle(20)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
-- createmon with one move (Tackle); the other three bits set to MOVE_NONE keep it from the learnset.
local function createBulbasaur()
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, SPECIES_BULBASAUR); le16(b, 20)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  le16(b, MOVE_TACKLE); le16(b, 0); le16(b, 0); le16(b, 0)
  b[#b + 1] = 0x02
  runScript(b)
end

local function fading() return (F.r32(S.gPaletteFade + S.PaletteFade.activeWord) & 0x80000000) ~= 0 end
local function onList() return F.taskLive(S.Task_BagMenu_HandleInput) and not fading() end
local function onMenu() return F.taskLive(S.Task_ItemContext_MultipleRows) or F.taskLive(S.Task_ItemContext_SingleRow) end
local function onColumn() return F.taskLive(S.Task_BagMenu_PartyInput) end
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
-- Items, then Left twice: Key Items, Berries.
local function goBerries()
  for _ = 1, 4 do
    if pocket() == BERRIES then return true end
    local before = pocket()
    k("Left", 1, 10)
    for _ = 1, 80 do if pocket() ~= before then break end; F.idle(3) end
    waitFor(onList); F.idle(20)
  end
  return pocket() == BERRIES
end
local function sortBy(opt, tag)
  k("Start", 1, 4)
  if not F.check(tag .. ": Start opens the sort menu", waitFor(onMenu)) then return false end
  F.idle(20)
  if opt == AMOUNT then k("Right", 1, 16) end
  k("A", 1, 90)
  for _ = 1, 30 do if onList() then break end; k("A", 1, 30) end
  return F.check(tag .. ": the list comes back", onList())
end
-- Down or Up until the list's cursor is on `index`.
local function moveCursorTo(index)
  for _ = 1, 80 do
    local at = listIndex()
    if at == index then break end
    k(at < index and "Down" or "Up", 1, 14)
  end
  waitFor(onList)
  return listIndex() == index
end
-- A on the hovered berry, the item menu's row, A: the party column opens.
local function openColumn(row, tag)
  k("A", 1, 4)
  if not F.check(tag .. ": A opens the item menu", waitFor(onMenu)) then return false end
  F.idle(20)
  if row == MENU_GIVE then k("Right", 1, 16) end
  if not F.check(tag .. ": the cursor is on the row", F.mcur() == row, "cursor=" .. F.mcur()) then return false end
  k("A", 1, 4)
  return F.check(tag .. ": the party column opens", waitFor(onColumn))
end
-- A on the column's Pokemon, then A through the message until the column takes input again.
local function pickAndRead(tag)
  k("A", 1, 30)
  for _ = 1, 30 do
    F.idle(30)
    if onColumn() or onList() then break end
    k("A", 1, 4)
  end
  F.idle(30)
  return F.check(tag .. ": the message closes back to the party column", onColumn())
end
-- The list's cursor and the column must both be on `item`.
local function sameBerry(item, tag)
  F.check(tag .. ": the party column still hands out the berry", inUse() == item,
    string.format("in use %d, want %d", inUse(), item))
  F.check(tag .. ": the list's cursor is on that berry", hovered() == item,
    string.format("cursor row %d holds %d, want %d (now at row %s)", listIndex(), hovered(), item, tostring(indexOf(item))))
end

local function amountGive()
  if not F.check("Berries: the pocket opens", goBerries()) then return end
  if not sortBy(AMOUNT, "Berries by Amount") then return end
  k("Down", 2, 16); waitFor(onList)
  local item = hovered()
  local before = count(item)
  F.L(string.format("  giving item %d (x%d) from row %d", item, before, listIndex()))
  if not openColumn(MENU_GIVE, "give") then return end
  F.check("give: the column hands out the hovered berry", inUse() == item, string.format("in use %d", inUse()))

  if pickAndRead("give 1") then
    F.check("give 1: the first Bulbasaur holds the berry", held(0) == item, "held " .. held(0))
    F.check("give 1: one berry left the pocket", count(item) == before - 1, string.format("x%d", count(item)))
    sameBerry(item, "give 1")
    F.shot("give1")
  end
  k("Down", 1, 30)
  if pickAndRead("give 2") then
    F.check("give 2: the second Bulbasaur holds the same berry", held(1) == item, "held " .. held(1))
    F.check("give 2: two berries left the pocket", count(item) == before - 2, string.format("x%d", count(item)))
    sameBerry(item, "give 2")
    F.shot("give2")
  end
  k("B", 1, 30)
  F.check("give: B closes the party column", waitFor(onList))
  F.check("give: after B the list's cursor is on the given berry", hovered() == item,
    string.format("cursor row %d holds %d, want %d", listIndex(), hovered(), item))
  F.shot("give_closed")
  -- The berry's icon goes back beside the cursor: where the Bag draws it after Up and Down to this row.
  local closedY = itemIconY()
  k("Up", 1, 20); k("Down", 1, 30); waitFor(onList)
  F.check("give: after B the berry's icon is beside the cursor's row", closedY ~= nil and closedY == itemIconY(),
    string.format("icon y2 %s after B, %s on the row", tostring(closedY), tostring(itemIconY())))
end

local function amountUse()
  local idx = indexOf(ITEM_ORAN_BERRY)
  if not F.check("use: the cursor reaches the Oran Berry", idx ~= nil and moveCursorTo(idx), tostring(idx)) then return end
  local before, hpBefore = count(ITEM_ORAN_BERRY), hp(2)
  if not openColumn(MENU_USE, "use") then return end
  k("Down", 2, 30)
  if pickAndRead("use") then
    F.check("use: the third Bulbasaur gets HP back", hp(2) > hpBefore, string.format("hp %d -> %d", hpBefore, hp(2)))
    F.check("use: one Oran Berry left the pocket", count(ITEM_ORAN_BERRY) == before - 1, string.format("x%d", count(ITEM_ORAN_BERRY)))
    sameBerry(ITEM_ORAN_BERRY, "use")
    F.shot("use")
  end
  k("B", 1, 30)
  F.check("use: B closes the party column", waitFor(onList))
  local closedY = itemIconY()
  k("Up", 1, 20); k("Down", 1, 30); waitFor(onList)
  F.check("use: after B the berry's icon is beside the cursor's row", closedY ~= nil and closedY == itemIconY(),
    string.format("icon y2 %s after B, %s on the row", tostring(closedY), tostring(itemIconY())))
end

-- The control: by Name a Give moves nothing, so the cursor stays on its row and its berry.
local function nameGive()
  if not sortBy(NAME, "Berries by Name") then return end
  local row = listIndex()
  local item = hovered()
  if not openColumn(MENU_GIVE, "name give") then return end
  k("Down", 2, 30)
  if pickAndRead("name give") then
    F.check("name give: the third Bulbasaur holds the berry", held(2) == item, "held " .. held(2))
    F.check("name give: the cursor keeps its row", listIndex() == row, string.format("row %d -> %d", row, listIndex()))
    sameBerry(item, "name give")
    F.shot("name_give")
  end
  k("B", 1, 30)
  F.check("name give: B closes the party column", waitFor(onList))
end

local function body()
  debugAction({ 1, 1, 6 }, "fill Berries")
  for off = 0, 6 * MON - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
  for _ = 1, 3 do createBulbasaur() end
  F.w16(S.gParties + 2 * MON + S.Pokemon.hp, 1)
  F.check("setup: three Bulbasaur holding nothing, the third at 1 HP",
    F.r8(S.gPartiesCount) == 3 and held(0) == 0 and held(1) == 0 and held(2) == 0 and hp(2) == 1,
    string.format("party=%d hp=%d", F.r8(S.gPartiesCount), hp(2)))
  if not F.check("the Bag opens", openBag()) then return end
  amountGive()
  amountUse()
  nameGive()
  F.check("the Bag closes", closeBag())
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  drainField(10)
  F.idle(40)
  body()
  F.check("control returns on the field", freeOnField() or closeBag())
  F.check("the field is walkable", F.ensureFree())
  F.check("no crash screen", not F.reportCrash("end"))
  F.L(string.format("  %d frames", emu.framecount()))
  F.finish()
end)

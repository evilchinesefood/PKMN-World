-- The TM/HM pocket's USE / CANCEL action menu (#1078) in the two places BagActionMenuReach and
-- BagAfterTmMenu do not reach: a TM pocket holding every machine in the game, and the Bag the PC's
-- ITEM STORAGE opens.
--
-- The TM/HM menu is the only one built by shrinking the shared contextMenuItemsBuffer to two rows
-- (`contextMenuItemsBuffer[1] = ACTION_CANCEL; contextMenuNumItems = 2`), so it is also the only
-- one that can leave the next pocket's menu short. A full pocket puts the menu over a long list
-- and over the deepest rows, and the PC's deposit Bag is the one other place a TM's own menu could
-- open.
--
-- Scenarios (`PW_TMPC_ONLY=<name>` runs one):
--   full_pocket - all 58 TMs and HMs in the pocket, loaded by the game's own Fill Pocket TMHM
--                 debug action so every row is a real machine. The menu on the first row, on row 30
--                 and on the last machine's row must be exactly USE / CANCEL, the cursor must reach
--                 CANCEL with Down, and A on it must return to the list with the pocket untouched.
--   pockets     - straight after that menu, each of the four other pockets in the same Bag visit
--                 must draw its own full row list, not the two rows the TM menu left behind.
--   pc_deposit  - Brendan's bedroom PC, ITEM STORAGE, DEPOSIT ITEM. A TM and an HM must both be
--                 refused ("important items") and stay in the Bag, so no TM can ever reach the
--                 withdraw list, which is the only list that could show one.
--
-- The pockets are filled in RAM; the Bag keys, the walk, the PC menus and every A are real input.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/BagTmMenuPcDeposit.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "BagTmMenuPcDeposit")

local HUB = 100
local BRENDANS_2F = { 1, 1 }
local CONTEXT_SHUTDOWN = 2
local USM_ICO_BAG = 2
local POCKET_ITEMS, POCKET_BALLS, POCKET_TMS, POCKET_BERRIES, POCKET_KEY = 0, 1, 2, 3, 4
local ITEM_POTION, ITEM_POKE_BALL, ITEM_ORAN_BERRY = 28, 1, 149
local ITEM_MACH_BIKE = 707
local ACTION_USE, ACTION_CANCEL = 0, 4
-- FOREACH_TM has 50 entries and FOREACH_HM 8, so 58 distinct machines exist. The pocket's 64 slots
-- can never all be used: 58 rows IS the longest TM list the game can show.
local NUM_ALL_MACHINES = 58
local ACTION_NAMES = { [0] = "USE", "TOSS", "REGISTER", "GIVE", "CANCEL", "BATTLE_USE", "CHECK",
  "WALK", "DESELECT", "CHECK_TAG", "CONFIRM", "SHOW", "GIVE_FAVOR", "CONFIRM_QUIZ", "BY_NAME",
  "BY_TYPE", "BY_AMOUNT", "BY_INDEX", "-" }
local ONLY = os.getenv("PW_TMPC_ONLY")

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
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
local function pocket() return F.r8(S.gBagPosition + 5) end
-- struct BagPosition: exitCallback 0, location 4, pocket 5, pocketSwitchArrowPos 6,
-- cursorPosition[5] 8, scrollPosition[5] 18. The row the player is on is their sum.
local function listRow(p)
  return F.r16(S.gBagPosition + 8 + p * 2) + F.r16(S.gBagPosition + 18 + p * 2)
end
local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride) end
local function qtyKey() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function clearPocket(p)
  local ptr, cap = pocketPtr(p), F.pocketCap(p)
  for s = 0, cap - 1 do F.w16(ptr + s * 4, 0); F.w16(ptr + s * 4 + 2, qtyKey()) end
end
local function setSlot(p, s, id, qty)
  local ptr = pocketPtr(p)
  F.w16(ptr + s * 4, id)
  F.w16(ptr + s * 4 + 2, qty ~ qtyKey())
end
local function pocketIds(p)
  local ptr, cap, t = pocketPtr(p), F.pocketCap(p), {}
  for s = 0, cap - 1 do t[s] = F.r16(ptr + s * 4) end
  return t
end
local function sameIds(a, b)
  for k, v in pairs(a) do if b[k] ~= v then return false end end
  return true
end
local function usedSlots(p)
  local n = 0
  for _, id in pairs(pocketIds(p)) do if id ~= 0 then n = n + 1 end end
  return n
end

local function tapDown(n) for _ = 1, n do F.press("Down", 3); F.idle(16) end end
local function drainField(tries)
  for i = 1, tries or 40 do
    F.press("B", 3); F.idle(20)
    if i % 5 == 0 and F.ensureFree() then return true end
  end
  return F.ensureFree()
end
-- The game's own fill, so the pocket holds exactly the TMs and HMs it recognises (raw item ids
-- around ITEM_TM01 are not all real machines here: the Bag draws those "No00 -").
local function debugAction(path, tag)
  F.dbg(); F.idle(60)
  for i, row in ipairs(path) do
    tapDown(row); F.press("A", 3); F.idle(i == #path and 240 or 60)
  end
  if not drainField(20) then F.L("  debug action " .. tag .. " did not return to the field") return false end
  return true
end

-- struct BagMenu holds `const u8 *contextMenuItemsPtr; u8 contextMenuItemsBuffer[4]; u8
-- contextMenuNumItems;`. Find the pointer's offset from a menu built in the buffer (the pointer
-- then holds the address four bytes past itself), as BagActionMenuReach does.
local ctxOff
local function bagMenu() return F.r32(S.gBagMenu) end
local function probeCtxOff()
  local base = bagMenu()
  for o = 0x400, 0x1400, 4 do
    if F.r32(base + o) == base + o + 4 then return o end
  end
end
local function rows()
  local base = bagMenu()
  local ptr, n = F.r32(base + ctxOff), F.r8(base + ctxOff + 8)
  local t = {}
  for i = 0, n - 1 do t[i] = F.r8(ptr + i) end
  return t, n
end
local function describe(t, n)
  local s = {}
  for i = 0, n - 1 do s[#s + 1] = ACTION_NAMES[t[i]] or tostring(t[i]) end
  return table.concat(s, " ")
end

local function openBag(p)
  F.w8(S.gBagPosition + 5, p)
  for i = 0, 4 do
    F.w16(S.gBagPosition + 8 + i * 2, 0)
    F.w16(S.gBagPosition + 18 + i * 2, 0)
  end
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_BAG) then return false end
  F.press("A", 2)
  if not waitUntil(inBag, 300) then return false end
  local ok = waitUntil(onItemList, 300)
  F.idle(60)
  return ok
end
local function leaveBag()
  for _ = 1, 40 do
    if freeOnField() then return true end
    F.press("B", 2); F.idle(25)
  end
  return freeOnField()
end
local function openMenu()
  F.press("A", 2)
  return waitUntil(menuOpen, 240)
end
local function closeMenu()
  for _ = 1, 10 do
    if onItemList() and not menuOpen() then return true end
    F.press("B", 2); F.idle(20)
  end
  return onItemList() and not menuOpen()
end

-- Open the TM/HM menu on the row the cursor sits on and check it is the two-row USE / CANCEL menu
-- the cursor can actually walk.
local function tmMenuAt(tag)
  if not F.check(tag .. ": the TM's action menu opens", openMenu(), "") then return false end
  local t, n = rows()
  F.L(string.format("  %s rows: %s (n=%d)", tag, describe(t, n), n))
  F.check(tag .. ": the TM menu is USE / CANCEL and nothing else",
    n == 2 and t[0] == ACTION_USE and t[1] == ACTION_CANCEL, describe(t, n))
  F.check(tag .. ": it is drawn as one row high", F.taskLive(S.Task_ItemContext_SingleRow), "")
  local start = F.mcur()
  F.press("Down", 2); F.idle(20)
  F.check(tag .. ": Down reaches CANCEL from USE", start == 0 and F.mcur() == 1,
    string.format("start=%d now=%d", start, F.mcur()))
  F.shot(tag)
  F.press("A", 2); F.idle(40)
  F.check(tag .. ": CANCEL returns to the list", waitUntil(function() return onItemList() and not menuOpen() end, 240), "")
  return true
end

local function fullPocket()
  if not F.check("full_pocket: the Bag opens on a full TM pocket", openBag(POCKET_TMS) and pocket() == POCKET_TMS,
    "pocket=" .. pocket()) then return end
  -- after the Bag's own compaction, so the question is only what the menus do
  local before = pocketIds(POCKET_TMS)
  ctxOff = ctxOff or (openMenu() and probeCtxOff() or nil)
  if not F.check("full_pocket: the action menu's row list was found in gBagMenu", ctxOff ~= nil, "") then
    leaveBag(); return
  end
  closeMenu()
  F.check("full_pocket_row0: the list starts on the first machine", listRow(POCKET_TMS) == 0,
    "row=" .. listRow(POCKET_TMS))
  tmMenuAt("full_pocket_row0")
  for _ = 1, 30 do F.press("Down", 2); F.idle(6) end
  F.idle(30)
  F.check("full_pocket_row30: the list is 30 rows down", listRow(POCKET_TMS) == 30,
    "row=" .. listRow(POCKET_TMS))
  tmMenuAt("full_pocket_row30")
  -- 30 + 27 lands on row 57, the last machine in the list (the CANCEL row is 58)
  for _ = 1, 27 do F.press("Down", 2); F.idle(6) end
  F.idle(30)
  F.check("full_pocket_last: the list is on the last machine",
    listRow(POCKET_TMS) == NUM_ALL_MACHINES - 1, "row=" .. listRow(POCKET_TMS))
  tmMenuAt("full_pocket_last")
  F.check("full_pocket: the pocket is unchanged by opening and cancelling its menus",
    sameIds(before, pocketIds(POCKET_TMS)), "")
  -- pockets straight after the two-row TM menu, in the same Bag visit
  if not ONLY or ONLY == "pockets" then
    local want = { [POCKET_BERRIES] = "berries", [POCKET_KEY] = "key", [POCKET_ITEMS] = "items",
                   [POCKET_BALLS] = "balls" }
    for _ = 1, 4 do
      F.press("Right", 2); F.idle(40)
      local p = pocket()
      if not waitUntil(onItemList, 240) then break end
      if openMenu() then
        local t, n = rows()
        F.L(string.format("  pockets: %s rows: %s (n=%d)", want[p] or tostring(p), describe(t, n), n))
        F.check(string.format("pockets: the %s menu after the TM menu is its own full list",
          want[p] or tostring(p)), n >= 4, describe(t, n))
        F.check(string.format("pockets: the %s menu can reach CANCEL", want[p] or tostring(p)),
          (function() for i = 0, n - 1 do if t[i] == ACTION_CANCEL then return true end end return false end)(),
          describe(t, n))
        F.shot("pockets_" .. (want[p] or tostring(p)))
        closeMenu()
      end
    end
  end
  F.check("full_pocket: the Bag closes", leaveBag(), where())
end

-- --------------------------------------------------------------- the PC's ITEM STORAGE deposit

local function cursorTo(row, budget)
  for _ = 1, (budget or 10) do
    if F.mcur() == row then return true end
    F.press("Down", 2); F.idle(12)
  end
  return F.mcur() == row
end
local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end

-- sMenu and sTopMenu* are statics that keep the last menu's values, and the PC's boot message runs
-- before its menu exists, so a fixed delay presses A into nothing (see VerifyBedroomPC). Poison,
-- then press-and-poll.
local POISON = 0x7F
local function poison()
  F.w8(S.sTopMenuNumOptions, 0)
  F.w32(S.sTopMenuOptionOrder, 0)
  F.w8(S.sMenu + S.Menu.maxCursorPos, POISON)
  F.w8(S.sMenu + S.Menu.windowId, 0xFF)
end
local function menuReady() return F.rs8(S.sMenu + S.Menu.maxCursorPos) ~= POISON end
local function openMenuByA(tries)
  poison()
  for _ = 1, (tries or 6) do
    F.press("A", 2)
    for _ = 1, 150 do
      if menuReady() then F.idle(20); return true end
      F.idle(1)
    end
  end
  return false
end

local function pcDeposit()
  local tag = "pc_deposit"
  local gh, gt, go = d(BRENDANS_2F[1]); local mh, mt, mo = d(BRENDANS_2F[2])
  F.w8(F.sb2() + S.SaveBlock2.playerGender, 0)
  if not F.check(tag .. ": warped to the bedroom", F.warpTo(gh, gt, go, mh, mt, mo, 0, 0, 0,
    BRENDANS_2F[1], BRENDANS_2F[2], tag), where()) then return end
  F.idle(120)
  for _ = 1, 7 do F.step("Left"); F.idle(6) end
  local x, y = F.pos()
  if not F.check(tag .. ": walked to the PC", x == 0 and y == 2, where()) then return end
  F.face("Up"); F.idle(20)
  if not F.check(tag .. ": the PC menu opens", openMenuByA(), "rows=" .. tostring(F.r8(S.sTopMenuNumOptions))) then
    F.shot(tag .. "_openfail"); return
  end
  F.shot(tag .. "_pcmenu")
  -- ITEM STORAGE is row 0 and the menu clamps, so never drive it upward.
  F.check(tag .. ": the PC menu opens on ITEM STORAGE", F.mcur() == 0, "cursor=" .. tostring(F.mcur()))
  -- A on ITEM STORAGE; the storage menu is five rows (WITHDRAW DEPOSIT TOSS SORT CANCEL) where
  -- the PC's own was four, so wait for that instead of poisoning a menu that is already live.
  F.press("A", 2)
  if not F.check(tag .. ": ITEM STORAGE opens its own menu",
    waitUntil(function() return F.rs8(S.sMenu + S.Menu.maxCursorPos) == 4 end, 600),
    "maxCursorPos=" .. tostring(F.rs8(S.sMenu + S.Menu.maxCursorPos))) then
    F.shot(tag .. "_storagefail"); return
  end
  F.idle(30)
  F.shot(tag .. "_storagemenu")
  -- WITHDRAW(0) DEPOSIT(1) TOSS(2) SORT(3) CANCEL(4)
  F.check(tag .. ": the storage menu reaches DEPOSIT ITEM", cursorTo(1), "cursor=" .. tostring(F.mcur()))
  F.press("A", 2)
  if not F.check(tag .. ": the deposit Bag opens", waitUntil(inBag, 600), "") then
    for _ = 1, 40 do F.press("B", 2); F.idle(20) end
    return
  end
  waitUntil(onItemList, 300); F.idle(40)
  for _ = 1, 6 do
    if pocket() == POCKET_TMS then break end
    F.press("Right", 2); F.idle(40); waitUntil(onItemList, 240)
  end
  if not F.check(tag .. ": the deposit Bag reaches the TM pocket", pocket() == POCKET_TMS,
    "pocket=" .. pocket()) then
    for _ = 1, 40 do F.press("B", 2); F.idle(20) end
    return
  end
  local before = pocketIds(POCKET_TMS)
  -- gBagPosition keeps the row the earlier Bag visit left the cursor on, so drive to the top first:
  -- the list clamps, and row 0 is TM01, a technical machine.
  for _ = 1, 80 do
    if listRow(POCKET_TMS) == 0 then break end
    F.press("Up", 2); F.idle(6)
  end
  F.idle(30)
  if not F.check(tag .. ": the deposit list is on the first TM", listRow(POCKET_TMS) == 0,
    "row=" .. listRow(POCKET_TMS)) then
    for _ = 1, 40 do F.press("B", 2); F.idle(20) end
    return
  end
  F.press("A", 2); F.idle(120)
  F.shot(tag .. "_tm_refused")
  F.check(tag .. ": depositing a TM leaves it in the Bag", sameIds(before, pocketIds(POCKET_TMS)), "")
  F.check(tag .. ": the refusal keeps the player in the deposit Bag", inBag(), "")
  F.press("B", 2); F.idle(60)
  -- the HM rows sit at the end of the pocket: row 57 is the last of the 58 machines
  for _ = 1, 57 do F.press("Down", 2); F.idle(5) end
  F.idle(30)
  F.check(tag .. ": the deposit list reaches the last HM", listRow(POCKET_TMS) == NUM_ALL_MACHINES - 1,
    "row=" .. listRow(POCKET_TMS))
  F.press("A", 2); F.idle(120)
  F.shot(tag .. "_hm_refused")
  F.check(tag .. ": depositing an HM leaves it in the Bag", sameIds(before, pocketIds(POCKET_TMS)), "")
  for _ = 1, 60 do
    if freeOnField() then break end
    F.press("B", 2); F.idle(20)
  end
  F.check(tag .. ": control returns to the bedroom", freeOnField(), where())
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  clearPocket(POCKET_TMS)
  F.check("setup: the debug fill loaded every machine in the game", debugAction({ 1, 1, 5 }, "fill_tmhm")
    and usedSlots(POCKET_TMS) == NUM_ALL_MACHINES,
    string.format("used=%d machines=%d cap=%d", usedSlots(POCKET_TMS), NUM_ALL_MACHINES,
      F.pocketCap(POCKET_TMS)))
  setSlot(POCKET_ITEMS, 0, ITEM_POTION, 5)
  setSlot(POCKET_BALLS, 0, ITEM_POKE_BALL, 5)
  setSlot(POCKET_BERRIES, 0, ITEM_ORAN_BERRY, 5)
  setSlot(POCKET_KEY, 0, ITEM_MACH_BIKE, 1)
  if not ONLY or ONLY == "full_pocket" or ONLY == "pockets" then fullPocket() end
  if not ONLY or ONLY == "pc_deposit" then pcDeposit() end
  F.check("no crash", not F.crashScreen())
  F.finish()
end)

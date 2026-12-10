-- BagEmptyTmPocketBlend.lua -- stress pass 22, lane teach: an empty TM pocket fades no party Pokemon
-- and reads no item.
--
-- In the TM pocket the Bag fades the party icons of the Pokemon that cannot learn the hovered TM
-- (`BagMenu_UpdateTMHMPartyBlend`, src/swsh_item_menu.c). The list's cursor callback ran that fade
-- for every TM pocket list, an empty one too. An empty pocket's list has no rows, so `ListMenuInit`
-- hands the callback the first row of whatever the list buffer last held: a row of another pocket,
-- or nothing ever written. The fade then read that number as a TM pocket slot. Reached by switching
-- pockets, an empty TM pocket faded a Pokemon that knows four moves, which the same pocket opened
-- straight from the field does not; and with the Berries pocket filled the read left the pocket
-- and stopped the game on `SRC/ITEM.C:858: INVALID ITEM`.
--
-- Setup: the game's own debug fill for Berries (the TMs later), and a party made with `createmon`
-- (Bulbasaur with four moves, Magikarp with one). The Bag, the pocket switches, Select, Start and
-- closing are real input. Oracles: no crash screen; the blend register BLDCNT, which the fade sets to
-- BLDCNT_TGT2_ALL (0x3F00) and the Bag otherwise leaves 0; a screenshot of each state. The control:
-- with the TMs filled, the Bag opens on Focus Punch, which Bulbasaur cannot learn, and the fade is on.

local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "BagEmptyTmPocketBlend"
local F = require("lib").new(S, CASE)

local HUB = 100
local MON = S.Pokemon.size
local USM_ICO_BAG = 2
local CONTEXT_RUNNING = 0
local ITEMS, BALLS, TMS, BERRIES = 0, 1, 2, 3
local REG_BLDCNT = 0x04000050
local BLDCNT_TGT2_ALL = 0x3F00
local SPECIES_BULBASAUR, SPECIES_MAGIKARP = 1, 129
local MOVE_TACKLE, MOVE_GROWL, MOVE_VINE_WHIP, MOVE_LEECH_SEED, MOVE_SPLASH = 33, 45, 22, 73, 150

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
local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride) end
local function stacks(p)
  local ptr, n = pocketPtr(p), 0
  for s = 0, F.pocketCap(p) - 1 do if F.r16(ptr + s * 4) == 0 then break end; n = n + 1 end
  return n
end

local function fading() return (F.r32(S.gPaletteFade + S.PaletteFade.activeWord) & 0x80000000) ~= 0 end
local function onList() return F.taskLive(S.Task_BagMenu_HandleInput) and not fading() end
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
-- One pocket to the left or right; the list is redrawn and takes input again.
local function switchPocket(dir)
  local before = pocket()
  k(dir, 1, 10)
  for _ = 1, 80 do if pocket() ~= before then break end; F.idle(3) end
  waitFor(onList); F.idle(30)
  return pocket()
end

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
-- createmon with all four moves given (an unset move bit would fill the slot from the learnset).
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for i = 1, 4 do le16(b, moves[i] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end

local function bldcnt() return F.r16(REG_BLDCNT) end
local function crashed(tag) return F.reportCrash(tag) end

-- The empty TM pocket on screen: no crash, no party fade.
local function emptyPocketRight(tag)
  local crash = crashed(tag)
  F.check(tag .. ": no crash screen", not crash)
  F.check(tag .. ": the TM pocket is open", pocket() == TMS, "pocket=" .. pocket())
  F.check(tag .. ": no party Pokemon is faded in the empty pocket", bldcnt() == 0, string.format("BLDCNT=%04X", bldcnt()))
  F.shot(tag)
  return not crash
end

local function body()
  debugAction({ 1, 1, 6 }, "fill Berries")
  for off = 0, 6 * MON - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
  createMon(SPECIES_BULBASAUR, 20, { MOVE_TACKLE, MOVE_GROWL, MOVE_VINE_WHIP, MOVE_LEECH_SEED })
  createMon(SPECIES_MAGIKARP, 20, { MOVE_SPLASH })
  F.check("setup: two Pokemon, no TMs, the Berries pocket full",
    F.r8(S.gPartiesCount) == 2 and stacks(TMS) == 0 and stacks(BERRIES) > 40,
    string.format("party=%d tms=%d berries=%d items=%d balls=%d", F.r8(S.gPartiesCount), stacks(TMS),
      stacks(BERRIES), stacks(ITEMS), stacks(BALLS)))

  -- 1. The Bag opens on Items; Right, Right reaches the TMs through the Poke Balls.
  if not F.check("the Bag opens", openBag()) then return end
  F.check("the Bag opens on Items", pocket() == ITEMS, "pocket=" .. pocket())
  F.check("the Poke Balls pocket opens", switchPocket("Right") == BALLS and not crashed("balls"))
  switchPocket("Right")
  if not emptyPocketRight("switched_right") then return end

  -- 2. Select does nothing in an empty pocket; Start answers "There's nothing to sort!", A closes it.
  k("Select", 1, 40)
  F.check("Select in the empty pocket: still on the list, no fade", onList() and bldcnt() == 0,
    string.format("list=%s BLDCNT=%04X", tostring(onList()), bldcnt()))
  k("Start", 1, 60)
  F.check("Start in the empty pocket: a message, not the list", not onList())
  F.shot("nothing_to_sort")
  F.idle(90)
  for _ = 1, 10 do if onList() then break end; k("A", 1, 40) end
  waitFor(onList)
  F.check("Select and Start in the empty pocket: no crash screen", not crashed("select_start"))
  F.check("Start in the empty pocket: A gives the list back, no fade", onList() and bldcnt() == 0,
    string.format("list=%s BLDCNT=%04X", tostring(onList()), bldcnt()))

  -- 3. Closed in the TM pocket, the Bag reopens there.
  F.check("the Bag closes", closeBag())
  if not F.check("the Bag reopens", openBag()) then return end
  if not emptyPocketRight("reopened") then return end

  -- 4. Left to the Poke Balls and back from the left side.
  switchPocket("Left")
  switchPocket("Right")
  if not emptyPocketRight("back_from_balls") then return end
  -- 5. From the Berries side.
  switchPocket("Right")
  switchPocket("Left")
  if not emptyPocketRight("back_from_berries") then return end
  F.check("the Bag closes before the TMs are filled", closeBag())

  -- 6. The control: with TMs the Bag opens on Focus Punch, which Bulbasaur cannot learn, so it fades.
  debugAction({ 1, 1, 5 }, "fill TMs")
  if F.check("the Bag opens on the filled TM pocket", openBag() and pocket() == TMS) then
    F.check("control: a TM Bulbasaur cannot learn fades the party", bldcnt() == BLDCNT_TGT2_ALL,
      string.format("BLDCNT=%04X", bldcnt()))
    F.shot("tms_filled")
    F.check("the Bag closes after the control", closeBag())
  end
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  drainField(10)
  F.idle(40)
  body()
  if not F.crashScreen() then
    F.check("control returns on the field", freeOnField() or closeBag())
    F.check("the field is walkable", F.ensureFree())
  end
  F.check("no crash screen at the end", not F.reportCrash("end"))
  F.L(string.format("  %d frames", emu.framecount()))
  F.finish()
end)

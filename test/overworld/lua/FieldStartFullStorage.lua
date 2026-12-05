-- The field's own ways of starting a wild battle, each played with a full party, and a catch
-- attempted from inside that battle with the PC full and then with exactly one slot free.
--
-- Fishing already has this ground (FishingChainStress casts with a full party and full boxes),
-- so this suite takes the four starts that did not: SWEET SCENT from the party menu, HONEY from
-- the Bag, a smashed rock and a Headbutt tree.
--
--   scent     Route 114's grass. SWEET SCENT is picked off the field party menu.
--   honey     The same tile, with HONEY used from the Bag (both run StartSweetScentFieldEffect,
--             but Honey is removed from the Bag before the encounter roll, so the suite also
--             reads the Bag count).
--   smash     Route 114's breakable rock at (12,43), faced from (12,44). Route 114 is one of the
--             maps that carries rock_smash_mons, so the smash can roll a Geodude.
--   headbutt  Azalea Town's tree at (28,12), faced from (28,13); Azalea's only wild table is its
--             Headbutt one.
--
-- Each case throws a MASTER BALL with the party at six and every box slot taken: the throw must
-- be refused with "The BOX is full." and the action menu must come back with the ball unspent.
-- One box slot is then freed and the same throw must catch, land the Pokemon in that slot and
-- leave the party at six. After each battle the field must come back on the same tile.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/FieldStartFullStorage.lua
-- (PW_FSFS_CASE=name,name runs a subset.)

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "FieldStartFullStorage")

local HUB_GROUP = 100
local GRP_HOENN, MAP_ROUTE114, MAP_OLDALE = 0, 29, 10
local GRP_AZALEA, MAP_AZALEA = 80, 0

local GRASS = { 20, 43 }
local ROCK, ROCK_STAND = { 12, 43 }, { 12, 44 }
local TREE, TREE_STAND = { 28, 12 }, { 28, 13 }

local SPECIES_ODDISH = 43
local MOVE_SWEET_SCENT, MOVE_ROCK_SMASH, MOVE_HEADBUTT, MOVE_TACKLE = 230, 249, 29, 33
local ITEM_MASTER_BALL, ITEM_HONEY = 4, 153
-- Field moves are gated behind Bag tools here (QOL_FIELD_MOVES_ITEM_GATE): ITEM_POKEVIAL is 874
-- and the six tools follow it, so ROCK SMASH is 877.
local ITEM_ROCK_SMASH_TOOL = 877
local POCKET_ITEMS, POCKET_BALLS = 0, 1
local PARTY_SIZE, BOXES, PER_BOX = 6, 14, 30
local FLAG_SYS_POKEMON_GET, FLAG_BADGE01_GET = 0x860, 0x867
local FLAG_SYS_PC_LANETTE = 0x8AB
local FLAG_JOHTO_BASE, FLAG_GET_HEADBUTT = 0x6000, 0x6000 + 0x8A
local GRNG_VALUE = 0x03006AEC
-- A smashed rock is recorded in SaveBlock3's cleared-obstacle bits and never comes back, so
-- reloading the map is not enough to smash again: clear them, which is the state of a save that
-- has not smashed that rock.
local CLEARED_OBSTACLE_BYTES = 64
local VAR_REPEL_STEP_COUNT, REPEL_LURE_MASK = 0x4021, 0x8000
local VARS_START = 0x4000
local CONTEXT_RUNNING = 0
local SCRIPT_BUF = 0x02020000
local USM_ICO_PARTY, USM_ICO_BAG = 1, 2
local B_OUTCOME_RAN, B_OUTCOME_CAUGHT = 4, 7

-- ---- readers ---------------------------------------------------------------------------------
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function where()
  local x, y = F.pos()
  return string.format("grp=%d map=%d (%d,%d)", F.grp(), F.mapn(), x, y)
end
local function storage() return F.r32(S.gPokemonStoragePtr) end
local function boxSlot(k) return storage() + 4 + k * S.BoxPokemon.size end
local function boxUsed()
  local n = 0
  for k = 0, BOXES * PER_BOX - 1 do
    local a = boxSlot(k)
    if F.r32(a) ~= 0 or F.r32(a + 4) ~= 0 then n = n + 1 end
  end
  return n
end
local function slotFilled(k)
  local a = boxSlot(k)
  return F.r32(a) ~= 0 or F.r32(a + 4) ~= 0
end
local function clearSlot(k)
  local a = boxSlot(k)
  for off = 0, S.BoxPokemon.size - 4, 4 do F.w32(a + off, 0) end
end
local function itemQty(pocket, id)
  local ptr = F.r32(S.gBagPockets + pocket * S.BagPocket.stride)
  local key = F.r16(F.sb2() + S.SaveBlock2.encryptionKey)
  local q = 0
  for i = 0, F.pocketCap(pocket) - 1 do
    if F.r16(ptr + i * 4) == id then q = q + (F.r16(ptr + i * 4 + 2) ~ key) end
  end
  return q
end
local function decode(addr, max)
  local map = {}
  for i = 0, 9 do map[0xA1 + i] = string.char(48 + i) end
  for i = 0, 25 do map[0xBB + i] = string.char(65 + i); map[0xD5 + i] = string.char(97 + i) end
  map[0x00] = " "; map[0xAD] = "."; map[0xAE] = "-"; map[0xB8] = ","; map[0xAB] = "!"
  map[0xAC] = "?"; map[0xBA] = "/"; map[0xB0] = "."; map[0xFE] = "\n"
  local out = {}
  for i = 0, (max or 200) - 1 do
    local b = F.r8(addr + i)
    if b == 0xFF then break end
    out[#out + 1] = map[b] or ""
  end
  return table.concat(out)
end
local function battleText() return decode(S.gDisplayedStringBattle, 300) end

-- ---- setup -----------------------------------------------------------------------------------
local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
  F.idle(20)
end
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b); F.idle(20)
  return F.r8(S.gPartiesCount)
end
local function addItem(id, qty)
  runScript({ 0x44, id & 0xFF, id >> 8, qty & 0xFF, qty >> 8, 0x02 }); F.idle(10)
end
local function clearPocket(pocket)
  local ptr, key = F.r32(S.gBagPockets + pocket * S.BagPocket.stride),
                   F.r16(F.sb2() + S.SaveBlock2.encryptionKey)
  for i = 0, F.pocketCap(pocket) - 1 do F.w16(ptr + i * 4, 0); F.w16(ptr + i * 4 + 2, key) end
end
local function clearParty()
  for off = 0, PARTY_SIZE * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
end
local function flagAddr(id)
  if id >= FLAG_JOHTO_BASE then return F.sb3() + S.SaveBlock3.johtoFlags + ((id - FLAG_JOHTO_BASE) // 8) end
  return F.sb1() + S.SaveBlock1.flags + (id // 8)
end
local function setFlag(id, on)
  local a, m = flagAddr(id), 1 << (id % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function setVar(id, v) F.w16(F.sb1() + S.SaveBlock1.vars + (id - VARS_START) * 2, v) end
local function options() return F.sb2() + S.SaveBlock2.optionsU16 end
local function instantText() F.w16(options(), (F.r16(options()) & ~7) | 3) end
local function tapDown(n) for _ = 1, n do F.press("Down", 3); F.idle(16) end end

local function waitFree(frames)
  for _ = 1, (frames or 120) do
    if hasControl() then return true end
    F.press("B", 2); F.idle(10)
  end
  return hasControl()
end

-- Warping to the map the player is already on leaves the debug menu open, so step off it first.
local function warpAway(grp, map)
  if not (F.grp() == grp and F.mapn() == map) then return end
  for _ = 1, 4 do
    F.dbg(); F.sel(0); F.sel(1); F.idle(20)
    F.spin(d(GRP_HOENN)); F.spin(d(MAP_OLDALE))
    F.press("A", 2)
    for _ = 1, 400 do
      F.idle(1)
      if F.ow() and F.grp() == GRP_HOENN and F.mapn() == MAP_OLDALE then F.idle(90); return end
    end
    F.bOut(5)
  end
end
local function warpToCoords(grp, map, x, y, tag)
  waitFree(200)
  warpAway(grp, map)
  for _ = 1, 4 do
    F.dbg(); F.sel(0); F.sel(1); F.idle(20)
    F.spin(d(grp)); F.spin(d(map))
    F.press("A", 2)
    for _ = 1, 600 do
      F.w8(S.sWarpDestination + 2, 0xFF)
      F.w16(S.sWarpDestination + 4, x)
      F.w16(S.sWarpDestination + 6, y)
      F.idle(1)
      local px, py = F.pos()
      if F.ow() and F.grp() == grp and F.mapn() == map and px == x and py == y then
        F.idle(120); waitFree(120); return true
      end
    end
    F.bOut(5)
  end
  F.L(string.format("  warpfail %s: ow=%s cb2=%08X %s", tag, tostring(F.ow()), F.cb2(), where()))
  F.shot(tag .. "_warpfail")
  return false
end

-- Debug menu PC/Bag -> Fill... -> Fill PC Boxes Fast.
local function fillBoxes(tag)
  if boxUsed() >= BOXES * PER_BOX then return true end
  F.dbg(); F.idle(60)
  for i, row in ipairs({ 1, 1, 0 }) do
    tapDown(row); F.press("A", 3); F.idle(i == 3 and 300 or 60)
  end
  waitFree(60)
  local n = boxUsed()
  F.L(string.format("  %s: box slots used %d/%d", tag, n, BOXES * PER_BOX))
  return n == BOXES * PER_BOX
end

-- Six Pokemon, the lead knowing every field move the suite uses.
local function fillParty()
  clearParty()
  createMon(SPECIES_ODDISH, 30, { MOVE_SWEET_SCENT, MOVE_ROCK_SMASH, MOVE_HEADBUTT, MOVE_TACKLE })
  for _ = 2, PARTY_SIZE do createMon(SPECIES_ODDISH, 5, { MOVE_TACKLE }) end
  return F.r8(S.gPartiesCount)
end

local function contextMenu()
  return F.taskLive(S.Task_ItemContext_SingleRow) or F.taskLive(S.Task_ItemContext_MultipleRows)
end
local function inBag()
  local c = F.cb2()
  return c == (S.CB2_BagMenuRun & ~1) or c == (S.CB2_Bag & ~1)
end

-- ---- field starts ----------------------------------------------------------------------------
local function inPartyMenu()
  local c = F.cb2()
  return c == S.CB2_UpdatePartyMenu or c == S.CB2_InitPartyMenu or c == S.CB2_PartyMenuFromStartMenu
end
local function openParty(tag)
  setFlag(FLAG_SYS_POKEMON_GET, true)
  for _ = 1, 4 do
    waitFree(40)
    F.press("Start", 2); F.idle(90)
    if F.selectStartIcon(USM_ICO_PARTY) then
      F.press("A", 3)
      for _ = 1, 240 do
        F.idle(4)
        if inPartyMenu() then F.idle(40); return true end
      end
    end
    for _ = 1, 6 do F.press("B", 3); F.idle(20) end
  end
  F.shot(tag .. "_noparty")
  return false
end
-- A on the lead opens its menu; SWEET SCENT is the row after SUMMARY.
local function useSweetScent(tag)
  if not openParty(tag) then return false end
  F.press("A", 3); F.idle(50)
  F.press("Down", 2); F.idle(16)
  F.shot(tag .. "_fieldmove")
  F.press("A", 3)
  for i = 1, 2000 do
    if inBattle() then return true end
    F.idle(1)
    if i > 600 and i % 30 == 0 then F.press("B", 2) end
    if F.reportCrash(tag .. "_scent") then return false end
  end
  return inBattle()
end
-- Honey is an ordinary Items-pocket item, so it can only be used through the Bag: SELECT is for
-- registered key items and ItemUseOutOfBattle_Honey writes through gBagMenu, which only exists
-- while the Bag is open. The pocket is emptied first so HONEY is the only row in it.
local function useHoney(tag)
  for attempt = 1, 3 do
    waitFree(60)
    F.press("Start", 2); F.idle(90)
    if F.selectStartIcon(USM_ICO_BAG) then
      F.press("A", 3)
      local ready
      for i = 1, 900 do
        if inBag() then
          if F.r8(S.gBagPosition + 5) == POCKET_ITEMS then ready = true; break end
          F.press("Right", 2); F.idle(30)
        else
          F.idle(1)
        end
      end
      if ready then
        F.idle(40)
        F.shot(tag .. "_bag")
        local qty0 = itemQty(POCKET_ITEMS, ITEM_HONEY)
        for i = 1, 1800 do
          if inBattle() then return true end
          if itemQty(POCKET_ITEMS, ITEM_HONEY) < qty0 and not inBag() then break end
          if i % 20 == 0 then F.press("A", 2) else F.idle(1) end
          if F.reportCrash(tag .. "_honey") then return false end
        end
        for i = 1, 2400 do
          if inBattle() then return true end
          if i % 12 == 0 then F.press("A", 2) else F.idle(1) end
          if F.reportCrash(tag .. "_honey") then return false end
        end
      end
    end
    for _ = 1, 8 do F.press("B", 3); F.idle(20) end
  end
  return inBattle()
end

-- A in front of the rock or the tree, answering YES, until the roll gives a battle.
local function interactFor(tag, face, tries)
  for n = 1, tries or 30 do
    if inBattle() then return true end
    waitFree(60)
    F.face(face)
    F.press("A", 2)
    if n == 1 then F.idle(40); F.shot(tag .. "_firstA") end
    for i = 1, 900 do
      if inBattle() then return true end
      F.idle(1)
      if i % 12 == 0 then F.press("A", 2) end
      if i > 240 and hasControl() then break end
      if F.reportCrash(tag .. "_interact") then return false end
    end
    if F.reportCrash(tag .. "_interact") then return false end
  end
  return inBattle()
end

-- ---- battle --------------------------------------------------------------------------------
local function ctrl(b) return F.r32(S.gBattlerControllerFuncs + b * 4) & ~1 end
local function isAction()
  for _, p in ipairs(S.ActionInputFunctions) do if ctrl(0) == (p & ~1) then return true end end
  return false
end
local function steer(want)
  for _ = 1, 8 do
    local cur = F.r8(S.gActionSelectionCursor)
    if cur == want then return true end
    local key
    if (cur & 1) ~= (want & 1) then key = (cur & 1) < (want & 1) and "Right" or "Left"
    else key = (cur & 2) < (want & 2) and "Down" or "Up" end
    F.press(key, 2); F.idle(10)
  end
  return F.r8(S.gActionSelectionCursor) == want
end
-- The battle's own main callback is up before the controllers are, and the intro text waits on
-- A, so this presses through it rather than treating a non-battle frame as the end.
local function waitAction(frames)
  local gone = 0
  for i = 1, (frames or 2000) do
    if isAction() then return true end
    if inBattle() then gone = 0 else gone = gone + 1 end
    if gone > 120 then return false end
    if i % 12 == 0 then F.press("A", 2) else F.idle(1) end
  end
  return isAction()
end

-- Open BAG from the action menu, walk to the BALLS pocket and pick the first ball.
-- Returns thrown=true when the Bag closed behind the throw, refused=true when it stayed open on
-- the refusal message, plus the state of the R shortcut, which reads CanThrowBall directly.
local function throwBall(tag)
  local r = { shortcut = F.r8(S.gLastUsedBallMenuPresent) }
  if not waitAction(4000) then
    F.L(string.format("  %s: no action menu, cb2=%08X ctl=%08X", tag, F.cb2(), ctrl(0)))
    return r
  end
  F.idle(20)
  r.shortcut = F.r8(S.gLastUsedBallMenuPresent)
  steer(1)
  F.press("A", 2)
  -- Into the Bag and onto the BALLS pocket.
  local inBagAt
  for i = 1, 1200 do
    if inBag() then
      if F.r8(S.gBagPosition + 5) == POCKET_BALLS then inBagAt = i; break end
      F.press("Right", 2); F.idle(30)
    else
      F.idle(1)
    end
    if F.reportCrash(tag .. "_bag") then return r end
  end
  if not inBagAt then
    F.L(string.format("  %s: the BALLS pocket never opened, cb2=%08X", tag, F.cb2()))
    return r
  end
  F.idle(30)
  F.shot(tag .. "_ballpocket")
  -- One A on the ball. A throw takes the ball out of the Bag and closes it (the fade takes a
  -- while); a refusal spends nothing and keeps the Bag open on its message.
  local qty0 = itemQty(POCKET_BALLS, ITEM_MASTER_BALL)
  -- A on the ball, then A again for the pocket's USE menu. With no room the Bag answers with its
  -- own message instead and nothing is ever spent, so the ball count is the oracle, not the menu.
  for i = 1, 900 do
    if not inBag() or itemQty(POCKET_BALLS, ITEM_MASTER_BALL) < qty0 then break end
    if i % 20 == 0 then F.press("A", 2) else F.idle(1) end
    if i == 1 then F.shot(tag .. "_picked") end
    if F.reportCrash(tag .. "_pick") then return r end
  end
  r.refused = inBag() and itemQty(POCKET_BALLS, ITEM_MASTER_BALL) == qty0
  if r.refused then
    F.shot(tag .. "_refusal")
    for i = 1, 1800 do
      if isAction() then break end
      if i % 15 == 0 then F.press("B", 2) else F.idle(1) end
      if F.reportCrash(tag .. "_refusal") then return r end
    end
    r.backAtMenu = isAction()
  else
    r.thrown = true
    for i = 1, 6000 do
      if not inBattle() or isAction() then break end
      if i % 15 == 0 then F.press("A", 2) else F.idle(1) end
      if F.reportCrash(tag .. "_throw") then return r end
    end
  end
  return r
end
local function runAway(tag)
  for _ = 1, 10 do
    if not inBattle() then break end
    if waitAction(1200) then
      F.w16(S.gBattleMons + 32, 50)          -- Run Away, so the escape cannot fail
      if steer(3) then F.press("A", 2) end
    end
    for i = 1, 600 do
      if not inBattle() or (i > 60 and isAction()) then break end
      F.idle(1)
      if i % 20 == 0 then F.press("B", 2) end
    end
  end
  for i = 1, 3000 do
    if hasControl() then break end
    F.idle(1)
    if i % 15 == 0 then F.press("B", 2) end
    if i % 97 == 0 then F.press("A", 2) end
  end
  F.idle(60)
end
local function settle(tag, budget)
  for i = 1, budget or 6000 do
    if hasControl() then return true end
    F.idle(1)
    if i % 12 == 0 then F.press("A", 2) end
    if i % 97 == 0 then F.press("B", 2) end
    if F.reportCrash(tag .. "_settle") then return false end
  end
  return hasControl()
end

-- ---- one case ---------------------------------------------------------------------------------
-- o: tag, grp, map, stand = {x,y}, start(tag) -> bool, face (optional, for the A-button starts)
local function playCase(o)
  local tag = o.tag
  if not F.check(tag .. ": reaches the encounter tile",
    warpToCoords(o.grp, o.map, o.stand[1], o.stand[2], tag)) then return end
  instantText()
  F.check(tag .. ": the party is full", fillParty() == PARTY_SIZE, "n=" .. F.r8(S.gPartiesCount))
  if not F.check(tag .. ": every box slot is taken", fillBoxes(tag), "used=" .. boxUsed()) then return end
  if not F.check(tag .. ": still on the encounter tile after the setup",
    warpToCoords(o.grp, o.map, o.stand[1], o.stand[2], tag .. "_re")) then return end
  addItem(ITEM_MASTER_BALL, 5)
  local balls0 = itemQty(POCKET_BALLS, ITEM_MASTER_BALL)
  F.check(tag .. ": MASTER BALLs are in the Bag", balls0 >= 5, "qty=" .. balls0)
  if o.prepare then o.prepare() end
  local sx, sy = F.pos()
  F.L(string.format("%s: ready %s party=%d boxes=%d balls=%d", tag, where(), F.r8(S.gPartiesCount),
    boxUsed(), balls0))
  local objs = {}
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1 then
      objs[#objs + 1] = string.format("%d:(%d,%d)", F.r8(b + S.ObjectEvent.localId),
        F.rs16(b + S.ObjectEvent.x) - 7, F.rs16(b + S.ObjectEvent.y) - 7)
    end
  end
  F.L("  " .. tag .. " objects: " .. table.concat(objs, " "))
  F.shot(tag .. "_ready")

  -- 1. full party, full boxes: the throw must be refused and the battle must carry on.
  if not F.check(tag .. ": the field start opens a wild battle", o.start(tag), where()) then
    F.shot(tag .. "_nostart"); return
  end
  F.L(string.format("%s: battle flags=0x%08X", tag, F.battleFlags()))
  F.shot(tag .. "_battle")
  local r1 = throwBall(tag)
  F.L(string.format("%s: full-storage throw refused=%s thrown=%s shortcut=%d backAtMenu=%s", tag,
    tostring(r1.refused), tostring(r1.thrown), r1.shortcut, tostring(r1.backAtMenu)))
  F.check(tag .. ": the last-ball shortcut is hidden with no room", r1.shortcut == 0,
    "gLastUsedBallMenuPresent=" .. r1.shortcut)
  F.check(tag .. ": the full PC refuses the ball", r1.refused == true, tostring(r1.refused))
  F.check(tag .. ": the refused ball is not spent",
    itemQty(POCKET_BALLS, ITEM_MASTER_BALL) == balls0,
    balls0 .. " -> " .. itemQty(POCKET_BALLS, ITEM_MASTER_BALL))
  F.check(tag .. ": the action menu comes back after the refusal", r1.backAtMenu == true,
    string.format("cb2=%08X", F.cb2()))
  F.check(tag .. ": the battle is still running after the refusal", inBattle(), string.format("cb2=%08X", F.cb2()))
  runAway(tag)
  local x, y = F.pos()
  F.check(tag .. ": the field comes back on the same tile",
    hasControl() and x == sx and y == sy, string.format("%s want (%d,%d)", where(), sx, sy))

  -- 2. one box slot free: the same throw must catch and fill exactly that slot.
  clearSlot(0)
  F.check(tag .. ": exactly one box slot is free", boxUsed() == BOXES * PER_BOX - 1 and not slotFilled(0),
    "used=" .. boxUsed())
  if o.prepare then o.prepare() end
  if not F.check(tag .. ": the field start opens a second wild battle", o.start(tag .. "_2"), where()) then
    F.shot(tag .. "_nostart2"); return
  end
  local balls1 = itemQty(POCKET_BALLS, ITEM_MASTER_BALL)
  local r2 = throwBall(tag .. "_2")
  F.L(string.format("%s: one-slot throw refused=%s thrown=%s shortcut=%d", tag,
    tostring(r2.refused), tostring(r2.thrown), r2.shortcut))
  F.check(tag .. ": the last-ball shortcut is offered with one slot free", r2.shortcut ~= 0,
    "gLastUsedBallMenuPresent=" .. r2.shortcut)
  F.check(tag .. ": the ball is thrown with one slot free", r2.thrown == true, tostring(r2.refused))
  settle(tag .. "_2", 9000)
  F.shot(tag .. "_caught")
  F.L(string.format("%s: after the catch %s outcome=%d party=%d boxes=%d balls=%d", tag, where(),
    F.outcome(), F.r8(S.gPartiesCount), boxUsed(), itemQty(POCKET_BALLS, ITEM_MASTER_BALL)))
  F.check(tag .. ": the catch succeeds", F.outcome() == B_OUTCOME_CAUGHT, "outcome=" .. F.outcome())
  F.check(tag .. ": the ball is spent", itemQty(POCKET_BALLS, ITEM_MASTER_BALL) == balls1 - 1,
    balls1 .. " -> " .. itemQty(POCKET_BALLS, ITEM_MASTER_BALL))
  F.check(tag .. ": the catch fills the one free box slot", slotFilled(0) and boxUsed() == BOXES * PER_BOX,
    "used=" .. boxUsed())
  F.check(tag .. ": the party is still six", F.r8(S.gPartiesCount) == PARTY_SIZE,
    "n=" .. F.r8(S.gPartiesCount))
  local ax, ay = F.pos()
  F.check(tag .. ": the field comes back on the same tile after the catch",
    hasControl() and ax == sx and ay == sy, string.format("%s want (%d,%d)", where(), sx, sy))
end

-- ---- cases -----------------------------------------------------------------------------------
local function caseScent()
  playCase({ tag = "scent", grp = GRP_HOENN, map = MAP_ROUTE114, stand = GRASS,
             start = function(tag) return useSweetScent(tag) end })
end
local function caseHoney()
  playCase({ tag = "honey", grp = GRP_HOENN, map = MAP_ROUTE114, stand = GRASS,
             prepare = function() clearPocket(POCKET_ITEMS); addItem(ITEM_HONEY, 5) end,
             start = function(tag)
               local before = itemQty(POCKET_ITEMS, ITEM_HONEY)
               local ok = useHoney(tag)
               local after = itemQty(POCKET_ITEMS, ITEM_HONEY)
               F.check(tag .. ": one HONEY is spent", after == before - 1, before .. " -> " .. after)
               return ok
             end })
end
-- A smashed rock is gone until the map reloads, so each roll needs its own map load. The rock's
-- table rolls at 20, which WildEncounterCheck turns into roughly one chance in nine; a Lure in
-- effect (the live VAR_REPEL_STEP_COUNT state, lure bit set) doubles that.
local function smashUntilBattle(tag, tries)
  local smashed = 0
  for n = 1, tries or 30 do
    if inBattle() then return true end
    for o = 0, CLEARED_OBSTACLE_BYTES - 1 do
      F.w8(F.sb3() + S.SaveBlock3.clearedObstacleBits + o, 0)
    end
    if not warpToCoords(GRP_HOENN, MAP_ROUTE114, ROCK_STAND[1], ROCK_STAND[2], tag) then return false end
    -- Every attempt is the same two warps and the same keys, and Random() only advances when it
    -- is called, so the generator stands in the same place at every roll and the same roll comes
    -- back forever. Reseed it, the way the seeded-mash suites do.
    F.w32(GRNG_VALUE, (0x5D588B65 * n + 0x269EC3) & 0xFFFFFFFF)
    F.idle(13 + (n * 17) % 61)
    F.face("Up"); F.idle(10)
    F.press("A", 2)
    if n == 1 then F.idle(40); F.shot(tag .. "_prompt") end
    for i = 1, 900 do
      if inBattle() then
        F.L(string.format("  %s: a rock rolled a battle on smash %d (%d broke)", tag, n, smashed + 1))
        return true
      end
      if i % 12 == 0 then F.press("A", 2) else F.idle(1) end
      if i > 300 and hasControl() then break end
      if F.reportCrash(tag .. "_smash") then return false end
    end
    local rock = false
    for k = 0, 15 do
      local b = S.gObjectEvents + k * S.ObjectEvent.stride
      if (F.r8(b) & 1) == 1 and F.r8(b + S.ObjectEvent.localId) == 11 then rock = true end
    end
    if not rock then smashed = smashed + 1 else F.L(string.format("  %s smash %d: the rock did not break, %s", tag, n, where())) end
    if n == 1 then F.shot(tag .. "_aftersmash") end
  end
  F.L(string.format("  %s: %d of %d attempts broke the rock, none rolled a battle", tag, smashed,
    tries or 30))
  return inBattle()
end

local function caseSmash()
  playCase({ tag = "smash", grp = GRP_HOENN, map = MAP_ROUTE114, stand = ROCK_STAND,
             prepare = function()
               for i = 0, 7 do setFlag(FLAG_BADGE01_GET + i, true) end
               if F.keyItemSlot(ITEM_ROCK_SMASH_TOOL) < 0 then addItem(ITEM_ROCK_SMASH_TOOL, 1) end
             end,
             start = function(tag) return smashUntilBattle(tag, 40) end })
end
local function caseHeadbutt()
  playCase({ tag = "headbutt", grp = GRP_AZALEA, map = MAP_AZALEA, stand = TREE_STAND,
             prepare = function() setFlag(FLAG_GET_HEADBUTT, true) end,
             start = function(tag) return interactFor(tag, "Up", 40) end })
end

local CASES = { scent = caseScent, honey = caseHoney, smash = caseSmash, headbutt = caseHeadbutt }
local ORDER = { "scent", "honey", "smash", "headbutt" }

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot", false); F.finish(); return end
  if F.reportCrash("post_boot") then F.check("boot survived", false); F.finish(); return end
  instantText()
  setFlag(FLAG_SYS_PC_LANETTE, true)

  local pick = os.getenv and (os.getenv("PW_FSFS_CASE") or os.getenv("PW_CASE_NAME")) or nil
  local run = {}
  if pick and CASES[pick] then
    run = { pick }
  elseif pick and pick ~= "" and pick:find(",") then
    for name in pick:gmatch("[^,]+") do run[#run + 1] = name end
  else
    run = ORDER
  end
  for _, name in ipairs(run) do
    if CASES[name] then
      F.L("== case " .. name .. " ==")
      CASES[name]()
      if F.reportCrash(name .. "_end") then break end
    end
  end
  F.finish()
end)

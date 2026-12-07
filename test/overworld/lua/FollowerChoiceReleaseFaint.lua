-- A Pokemon chosen with the party menu's Follow keeps the follow through a PC release of the Pokemon
-- ahead of it, and through fainting and a Revive.
--
-- The choice is a party slot plus an in-memory identity (src/event_object_movement.c). A release
-- compacts the party, so the chosen Pokemon moves up a slot; a soft reset before the next save must
-- bring back the old party with the chosen Pokemon still following. A fainted chosen Pokemon cannot
-- walk, so the lead walks in its place; the choice must survive that, a save and Continue included,
-- and the chosen Pokemon must walk again as soon as a Revive from the Bag brings it round.
--
-- Party: Caterpie, Pidgey, Spearow, Rattata, Abra; Spearow is chosen. Party building, the HP the
-- faint leaves behind (0) and the Revive in the Bag are setup; Follow, the PC (debug Access PC),
-- Move Pokemon, the release, the Bag, the saves and the soft resets are real input.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/FollowerChoiceReleaseFaint.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "FollowerChoiceReleaseFaint")

local HUB = { 100, 0 }
local USM_ICO_PARTY, USM_ICO_BAG, USM_ICO_SAVE = 1, 2, 7
local SENTINEL = 0xFFFF
local CONTEXT_RUNNING = 0
local FOLLOWER = 0xFE
local OBJ_EVENT_MON = 0x4000
local SPECIES_CATERPIE, SPECIES_PIDGEY, SPECIES_SPEAROW, SPECIES_RATTATA, SPECIES_ABRA = 10, 16, 21, 19, 63
local ITEM_REVIVE = 33
local POCKET_ITEMS = 0
local PC_MENU_ROWS, PC_MOVE_MONS = 5, 0
local AREA_PARTY, AREA_TITLE = 1, 2

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function count() return F.r8(S.gPartiesCount) end
local function party(slot) return S.gParties + (slot or 0) * S.Pokemon.size end
local function pid(address) return F.r32(address) end
local function hp(slot) return F.r16(party(slot) + S.Pokemon.hp) end
local function followerSlot() return F.r8(F.sb2() + S.SaveBlock2.followerSlot) end
local function flag(id)
  local a = F.sb1() + S.SaveBlock1.flags + id // 8
  F.w8(a, F.r8(a) | (1 << (id % 8)))
end

local function species(address)
  local p = F.r32(address)
  local key = p ~ F.r32(address + 4)
  local s0 = F.r8(S.sSubstructOffsets + p % 24) * 3
  return (F.r32(address + 32 + s0 * 4) ~ key) & 0x7FF
end
local function partyList()
  local t = {}
  for i = 0, count() - 1 do t[#t + 1] = string.format("%d:%d", species(party(i)), hp(i)) end
  return table.concat(t, ",")
end
local function slotOfPid(p)
  for i = 0, count() - 1 do if pid(party(i)) == p then return i end end
  return -1
end
local function followerSpecies()
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1 and F.r8(b + S.ObjectEvent.localId) == FOLLOWER then
      local gfx = F.r16(b + S.ObjectEvent.graphicsId)
      if gfx & OBJ_EVENT_MON == 0 then return -1 end
      return gfx & 0x0FFF
    end
  end
  return -1
end

local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function createMon(sp, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, sp); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b); F.idle(20)
end

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0
    and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function awaitControl(budget)
  for i = 1, budget or 600 do
    if hasControl() then return true end
    if i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return hasControl()
end
local function drain()
  for _ = 1, 30 do
    F.press("B", 2); F.idle(16)
    if F.ensureFree() then return true end
  end
  return false
end
local function instantText()
  F.w16(F.sb2() + S.SaveBlock2.optionsU16, (F.r16(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | 3)
end
local function reload()
  F.warpTo(1, 0, 0, 0, 0, 0, 0, 0, 0, HUB[1], HUB[2], "hub")
  awaitControl(300)
  F.idle(30)
end

-- ---- Follow, the PC, the Bag, saves ----------------------------------------------------------------
local function menuMax() return F.rs8(S.sMenu + S.Menu.maxCursorPos) end
local function partyFollow(slot, tag)
  awaitControl(300)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_PARTY) then return false end
  F.press("A", 2); F.idle(90)
  if F.cb2() ~= (S.CB2_UpdatePartyMenu & ~1) then return false end
  for _ = 1, slot do F.press("Down", 2); F.idle(12) end
  F.press("A", 2); F.idle(40)
  for _ = 1, menuMax() - 2 do F.press("Down", 2); F.idle(12) end
  F.shot(tag .. "_follow_row")
  F.press("A", 2); F.idle(60)
  F.press("A", 2); F.idle(40)
  for _ = 1, 4 do
    F.press("B", 2); F.idle(60)
    if F.ow() then break end
  end
  return drain()
end

local function pcMenuLive() return F.ow() and menuMax() == PC_MENU_ROWS - 1 end
local function cursorTo(row)
  for _ = 1, 8 do
    if F.mcur() == row then return true end
    F.press(F.mcur() < row and "Down" or "Up", 2); F.idle(12)
  end
  return F.mcur() == row
end
local function openMoveMons()
  F.w8(S.sMenu + 2, 0); F.w8(S.sMenu + S.Menu.maxCursorPos, 0)
  F.dbg(); F.idle(60)
  F.press("Down", 3); F.idle(16); F.press("A", 3); F.idle(60)
  F.press("A", 3); F.idle(60)
  for _ = 1, 200 do
    if pcMenuLive() then break end
    F.press("A", 2); F.idle(18)
  end
  if not pcMenuLive() then return false end
  F.idle(30)
  cursorTo(PC_MOVE_MONS); F.press("A", 2); F.idle(150)
  return not F.ow()
end
local function tap(k) F.press(k, 2); F.idle(14) end
local function area() return F.r8(S.sCursorArea) end
local function cursor() return F.r8(S.sCursorPosition) end
local function releasePromptUp()
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & ~1) == (S.Task_ReleaseMon & ~1) then return true end
  end
  return false
end
local function toPartySlot(slot)
  for _ = 1, 30 do
    if area() == AREA_PARTY and cursor() == slot then return true end
    if area() == AREA_TITLE then tap("Down")
    elseif area() ~= AREA_PARTY then tap("Left")
    else tap(cursor() < slot and "Down" or "Up") end
  end
  return area() == AREA_PARTY and cursor() == slot
end
-- Release the party Pokemon at `slot`, then B out of storage and the PC to the field.
local function release(slot, tag)
  if not openMoveMons() then F.shot(tag .. "_nopc"); return false end
  if not toPartySlot(slot) then F.shot(tag .. "_nocursor"); return false end
  tap("A"); F.idle(10)
  cursorTo(menuMax())
  F.shot(tag .. "_menu")
  tap("A"); F.idle(30)
  if not releasePromptUp() then F.shot(tag .. "_noprompt"); return false end
  tap("Up"); tap("A"); F.idle(150)
  F.shot(tag .. "_released")
  for _ = 1, 2 do tap("A"); F.idle(30) end
  for _ = 1, 60 do
    if not releasePromptUp() then break end
    F.idle(5)
  end
  for _ = 1, 30 do
    if F.ow() then break end
    F.press("B", 2); F.idle(30)
    F.press("Down", 2); F.idle(12); F.press("A", 2); F.idle(60)
  end
  for _ = 1, 6 do
    if F.ow() and not pcMenuLive() then break end
    F.press("B", 2); F.idle(60)
  end
  return drain() and awaitControl(300)
end

local function setBag(item, n)
  local ptr = F.r32(S.gBagPockets + POCKET_ITEMS * S.BagPocket.stride)
  local key = F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF
  for s = 0, F.pocketCap(POCKET_ITEMS) - 1 do F.w16(ptr + s * 4, 0); F.w16(ptr + s * 4 + 2, key) end
  F.w16(ptr, item); F.w16(ptr + 2, n ~ key)
  F.w8(S.gBagPosition + 5, POCKET_ITEMS)
  F.w16(S.gBagPosition + 8 + POCKET_ITEMS * 2, 0)
  F.w16(S.gBagPosition + 18 + POCKET_ITEMS * 2, 0)
end
-- The SwSh Bag picks the target in its own party column: actions, Use, then the slot.
local function useFirstItemOn(slot, tag)
  awaitControl(300)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_BAG) then return false end
  F.press("A", 2)
  for _ = 1, 150 do if F.cb2() == (S.CB2_BagMenuRun & ~1) then break end; F.idle(2) end
  F.idle(40)
  F.press("A", 2); F.idle(40)
  F.press("A", 2); F.idle(60)
  for _ = 1, slot do F.press("Down", 2); F.idle(14) end
  F.shot(tag .. "_target")
  F.press("A", 2); F.idle(90)
  F.shot(tag .. "_used")
  for i = 1, 600 do
    if i > 60 and hasControl() then break end
    if i % 15 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return awaitControl(300)
end

local function driveSave()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  awaitControl(300)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == 1 and "done" or "failed"
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout"
end
local function softResetContinue(tag)
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
  F.idle(60)
  local ok = F.boot(nil, true)
  awaitControl(300)
  F.idle(30)
  F.shot(tag .. "_continued")
  return ok
end

local chosenPid
local function walker(what, want, chosenSlotWant)
  return F.check(what, followerSpecies() == want and followerSlot() == chosenSlotWant,
    string.format("follower=%d want=%d slot=%d want slot=%d party=%s %s",
      followerSpecies(), want, followerSlot(), chosenSlotWant, partyList(), where()))
end
local function chosenFollows(what)
  return walker(what, SPECIES_SPEAROW, slotOfPid(chosenPid) + 1)
end

F.run(function()
  if not F.boot(HUB[1]) then F.check("boot to the hub", false); F.finish(); return end
  instantText()
  flag(0x948) -- FLAG_SYS_POKEMON_GET
  createMon(SPECIES_CATERPIE, 6, { 33 })
  createMon(SPECIES_PIDGEY, 10, { 33 })
  createMon(SPECIES_SPEAROW, 10, { 64 })
  createMon(SPECIES_RATTATA, 10, { 33 })
  createMon(SPECIES_ABRA, 10, { 100 })
  drain()
  local want = { SPECIES_CATERPIE, SPECIES_PIDGEY, SPECIES_SPEAROW, SPECIES_RATTATA, SPECIES_ABRA }
  local ok = count() == 5
  for i = 1, 5 do ok = ok and species(party(i - 1)) == want[i] end
  F.check("setup: Caterpie, Pidgey, Spearow, Rattata and Abra", ok, "party=" .. partyList())
  if not ok then F.finish(); return end
  chosenPid = pid(party(2))
  local pidgey = pid(party(1))

  F.check("Follow chosen on Spearow with the party menu", partyFollow(2, "choose") and followerSlot() == 3,
    "slot=" .. followerSlot())
  reload()
  chosenFollows("setup: Spearow follows")
  F.check("saved with Spearow third", driveSave() == "done")

  -- A release ahead of Spearow, then a soft reset before any save.
  F.check("release: Pidgey released from the PC", release(1, "release1") and slotOfPid(pidgey) == -1 and count() == 4,
    "party=" .. partyList())
  F.shot("release1_field")
  chosenFollows("release: Spearow follows from its new slot after the PC closes")
  reload()
  chosenFollows("release: Spearow follows (after a map reload)")
  F.check("release: soft reset and Continue before saving", softResetContinue("release_reset"), where())
  F.check("release: the reset brings Pidgey back", slotOfPid(pidgey) == 1 and count() == 5, "party=" .. partyList())
  chosenFollows("release: after the reset Spearow follows from its saved slot")

  -- The release again, kept by a save.
  F.check("release: Pidgey released again", release(1, "release2") and slotOfPid(pidgey) == -1, "party=" .. partyList())
  F.check("release: saved after the release", driveSave() == "done")
  F.check("release: soft reset and Continue", softResetContinue("release_saved"), where())
  chosenFollows("release: after a save and Continue Spearow follows")

  -- Spearow faints (the HP a knockout leaves); the lead walks for it.
  local s = slotOfPid(chosenPid)
  F.w16(party(s) + S.Pokemon.hp, 0)
  reload()
  F.shot("fainted")
  walker("faint: with Spearow fainted the lead walks", SPECIES_CATERPIE, s + 1)
  F.check("faint: saved with Spearow fainted", driveSave() == "done")
  F.check("faint: soft reset and Continue", softResetContinue("fainted"), where())
  walker("faint: after a save and Continue the lead walks and Spearow is still chosen", SPECIES_CATERPIE, s + 1)

  setBag(ITEM_REVIVE, 1)
  F.check("faint: Revive used on Spearow from the Bag", useFirstItemOn(s, "revive") and hp(s) > 0, "party=" .. partyList())
  F.shot("revived")
  chosenFollows("faint: Spearow walks again right after the Revive")
  reload()
  chosenFollows("faint: Spearow walks again (after a map reload)")

  F.L("frames used: " .. emu.framecount())
  F.check("no crash", not F.crashScreen())
  F.finish()
end)

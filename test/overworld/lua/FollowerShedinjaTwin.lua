-- A chosen follower that evolves into Ninjask and leaves a Shedinja must stay the one that follows.
--
-- GetFollowerSlot tracks the chosen Pokemon by personality and OT ID, and Shedinja is a copy of the
-- Nincada it came from, so after the evolution two party members share that identity.
--
-- Setup gives a Pidgey and a level 19 Nincada through the debug menu, one Rare Candy and Poke Balls.
-- Follow, the Rare Candy from the Bag, the evolution, the party-menu Switch, the PC deposit and the
-- save use real input; a warp to the hub respawns the follower before each read.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/FollowerShedinjaTwin.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "FollowerShedinjaTwin")

local FLAG_SYS_POKEMON_GET = 0x948
local FOLLOWER = 0xFE
local OBJ_EVENT_MON = 0x4000
local USM_ICO_PARTY, USM_ICO_BAG, USM_ICO_SAVE = 1, 2, 7
local POCKET_ITEMS, POCKET_POKE_BALLS = 0, 1
local ITEM_POKE_BALL, ITEM_RARE_CANDY = 1, 102
local SPECIES_PIDGEY, SPECIES_NINCADA, SPECIES_NINJASK, SPECIES_SHEDINJA = 16, 290, 291, 292
local PC_MENU_ROWS, PC_DEPOSIT = 5, 1
local PARTY_SIZE = 6
local MON = S.Pokemon.size
local SENTINEL = 0xFFFF

local function count() return F.r8(S.gPartiesCount) end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function sb1Flag(id)
  local a = F.sb1() + S.SaveBlock1.flags + (id // 8)
  F.w8(a, F.r8(a) | (1 << (id % 8)))
end
local function followerSlot() return F.r8(F.sb2() + S.SaveBlock2.followerSlot) end

local function species(i)
  local a = S.gParties + i * MON
  local pers = F.r32(a)
  local s0 = F.r8(S.sSubstructOffsets + pers % 24) * 3
  return (F.r32(a + 32 + s0 * 4) ~ pers ~ F.r32(a + 4)) & 0x7FF
end
local function partyList()
  local t = {}
  for i = 0, count() - 1 do t[#t + 1] = tostring(species(i)) end
  return table.concat(t, ",")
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

local function drain(tries)
  for i = 1, tries or 40 do
    F.press("B", 3); F.idle(20)
    if i % 5 == 0 and F.ensureFree() then return true end
  end
  return F.ensureFree()
end
local function backToField()
  for _ = 1, 40 do
    if F.ow() then break end
    F.press("B", 2); F.idle(20)
  end
  F.idle(30)
  return F.ow() and drain(10)
end

local function zeroParty()
  for off = 0, PARTY_SIZE * MON - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
end
local function digits(n) n = n - 1; return n // 100, (n // 10) % 10, n % 10 end
local function giveMon(slot, sp, level)
  for _ = 1, 3 do
    for off = slot * MON, PARTY_SIZE * MON - 4, 4 do F.w32(S.gParties + off, 0) end
    F.w8(S.gPartiesCount, slot)
    F.dbg(); F.idle(30); F.bOut(4)
    F.dbg(); F.sel(3); F.sel(1); F.idle(20)
    F.spin(digits(sp)); F.idle(20)
    F.spin(digits(level)); F.idle(60); F.bOut(4)
    if count() == slot + 1 and species(slot) == sp then return true end
    F.idle(60)
  end
  return false
end

local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride) end
local function qtyKey() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function setPocket(p, id, qty)
  local ptr, cap = pocketPtr(p), F.pocketCap(p)
  for s = 0, cap - 1 do F.w16(ptr + s * 4, 0); F.w16(ptr + s * 4 + 2, qtyKey()) end
  if qty > 0 then F.w16(ptr, id); F.w16(ptr + 2, qty ~ qtyKey()) end
end
local function inBag() return F.cb2() == (S.CB2_BagMenuRun & ~1) end

-- Re-entering the map respawns the follower from the current choice.
local function refresh(tag)
  if not F.warpTo(1, 0, 0, 0, 0, 0, 0, 0, 0, 100, 0, "hub_" .. tag) then F.L("  refresh warp failed") end
  drain(10)
  F.idle(40)
end

local function menuMax() return F.rs8(S.sMenu + S.Menu.maxCursorPos) end
local function openParty()
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_PARTY) then F.L("  party icon not found"); return false end
  F.press("A", 2); F.idle(90)
  if F.cb2() ~= (S.CB2_UpdatePartyMenu & ~1) then F.L("  party menu did not open"); return false end
  return true
end
local function closeParty()
  for _ = 1, 4 do
    F.press("B", 2); F.idle(60)
    if F.ow() then break end
  end
  drain(20)
end
local function partyFollow(slot, tag)
  if not openParty() then return false end
  for _ = 1, slot do F.press("Down", 2); F.idle(12) end
  F.press("A", 2); F.idle(40)
  for _ = 1, menuMax() - 2 do F.press("Down", 2); F.idle(12) end
  F.shot(tag .. "_follow_row")
  F.press("A", 2); F.idle(60)
  F.press("A", 2); F.idle(40)
  closeParty()
  return true
end
local function partySwitch(a, b, tag)
  if not openParty() then return false end
  for _ = 1, a do F.press("Down", 2); F.idle(12) end
  F.press("L", 2); F.idle(40)
  for _ = 1, b - a do F.press("Down", 2); F.idle(12) end
  F.press("A", 2); F.idle(90)
  F.shot(tag .. "_switched")
  closeParty()
  return true
end

local function clearMenu() F.w8(S.sMenu + 2, 0); F.w8(S.sMenu + S.Menu.maxCursorPos, 0) end
local function pcMenuLive() return F.ow() and menuMax() == PC_MENU_ROWS - 1 end
local function cursorTo(row)
  for _ = 1, 8 do
    if F.mcur() == row then return true end
    F.press(F.mcur() < row and "Down" or "Up", 2); F.idle(12)
  end
  return F.mcur() == row
end
local function openPC()
  clearMenu()
  F.dbg(); F.idle(60)
  F.press("Down", 3); F.idle(16); F.press("A", 3); F.idle(60)
  F.press("A", 3); F.idle(60)
  for _ = 1, 200 do
    if pcMenuLive() then F.idle(30); return true end
    F.press("A", 2); F.idle(18)
  end
  return false
end
local function closePC()
  for _ = 1, 6 do
    if F.ow() and not pcMenuLive() then break end
    F.press("B", 2); F.idle(60)
  end
  drain(20)
end
local function deposit(slot, tag)
  if not openPC() then F.shot(tag .. "_nopc"); return false end
  cursorTo(PC_DEPOSIT); F.press("A", 2); F.idle(150)
  for _ = 1, slot do F.press("Down", 2); F.idle(16) end
  F.press("A", 2); F.idle(40)
  F.press("A", 2); F.idle(60)
  F.press("A", 2); F.idle(90)
  F.shot(tag .. "_done")
  for _ = 1, 4 do
    F.press("B", 2); F.idle(60)
    if F.ow() then break end
  end
  F.idle(60)
  closePC()
  return true
end

local function driveSave()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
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

-- The Rare Candy from the Bag on party slot `slot`, through the level-up and the evolution scene.
local function candyEvolve(slot, tag)
  F.w8(S.gBagPosition + 5, POCKET_ITEMS)
  F.w16(S.gBagPosition + 8 + POCKET_ITEMS * 2, 0)
  F.w16(S.gBagPosition + 18 + POCKET_ITEMS * 2, 0)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_BAG) then return false end
  F.press("A", 2)
  for _ = 1, 150 do if inBag() then break end; F.idle(2) end
  if not inBag() then return false end
  F.idle(30)
  F.press("A", 2); F.idle(40)   -- the action menu (Use first)
  F.press("A", 2); F.idle(60)   -- Use, then the party select
  for _ = 1, slot do F.press("Down", 2); F.idle(12) end
  F.shot(tag .. "_candy_target")
  -- The scene adds the Shedinja as it ends, after the Ninjask's move prompts.
  local evolved, done = false, false
  for i = 1, 9000 do
    if i % 8 == 0 and F.reportCrash(tag) then break end
    if F.r32(S.sEvoStructPtr) ~= 0 then evolved = true
    elseif evolved and (inBag() or F.ow()) then
      F.L(string.format("  evolution scene ended after %d frames", i))
      done = true
      break
    end
    joypad.set((i % 20 < 2) and { A = true } or {})
    emu.frameadvance()
  end
  joypad.set({})
  backToField()
  return done
end

local function follows(tag, want, what)
  refresh(tag)
  F.shot(tag)
  return F.check(what, followerSpecies() == want,
    string.format("follower=%d want=%d slot=%d party=%s", followerSpecies(), want, followerSlot(), partyList()))
end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  sb1Flag(FLAG_SYS_POKEMON_GET)
  zeroParty()
  F.check("setup: a Pidgey and a level 19 Nincada", giveMon(0, SPECIES_PIDGEY, 30) and giveMon(1, SPECIES_NINCADA, 19)
    and count() == 2, "party=" .. partyList())
  drain(10)
  setPocket(POCKET_ITEMS, ITEM_RARE_CANDY, 1)
  setPocket(POCKET_POKE_BALLS, ITEM_POKE_BALL, 5)

  F.check("Follow chosen on the Nincada", partyFollow(1, "nincada") and followerSlot() == 2, "slot=" .. followerSlot())
  follows("nincada_follows", SPECIES_NINCADA, "setup: the Nincada follows")

  F.check("the Rare Candy evolves the Nincada and leaves a Shedinja", candyEvolve(1, "evolve")
    and count() == 3 and species(1) == SPECIES_NINJASK and species(2) == SPECIES_SHEDINJA, "party=" .. partyList())
  follows("evolved", SPECIES_NINJASK, "after the evolution the Ninjask follows")

  F.check("party-menu Switch of the Ninjask and the Shedinja ran", partySwitch(1, 2, "twins")
    and species(1) == SPECIES_SHEDINJA and species(2) == SPECIES_NINJASK, "party=" .. partyList())
  follows("after_switch", SPECIES_NINJASK, "after a Switch with its Shedinja the Ninjask still follows")

  F.check("party-menu Switch back ran", partySwitch(1, 2, "back")
    and species(1) == SPECIES_NINJASK and species(2) == SPECIES_SHEDINJA, "party=" .. partyList())
  follows("switched_back", SPECIES_NINJASK, "switched back the Ninjask follows")

  F.check("PC deposit of the lead ran", deposit(0, "deposit_lead") and count() == 2
    and species(0) == SPECIES_NINJASK and species(1) == SPECIES_SHEDINJA, "party=" .. partyList())
  follows("after_deposit", SPECIES_NINJASK, "after depositing the lead the Ninjask still follows")

  F.check("saved", driveSave() == "done")
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
  F.idle(60)
  F.check("continued to the hub", F.boot(100, true), where())
  follows("continued", SPECIES_NINJASK, "after a save and Continue the Ninjask follows")
  F.L("frames used: " .. emu.framecount())
  F.check("no crash", not F.crashScreen())
  F.finish()
end)

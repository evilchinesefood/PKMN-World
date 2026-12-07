-- Handing a named Pokemon back must not take the follow from a chosen Pokemon that stays.
--
-- removenamedmon takes back a loaned Pokemon (Kirk's SHUCKIE in Cianwood, Kenya on Route 31) and
-- compacts the party. A Pokemon chosen with the party menu's Follow is tracked by identity, so it
-- keeps following from its new slot; only the returned Pokemon itself loses the follow.
--
-- Cases:
--   behind - Spearow chosen, SHUCKIE received behind it and handed back; then a save and Continue.
--   ahead  - SHUCKIE switched ahead of the chosen Spearow before it is handed back.
--   itself - SHUCKIE itself chosen and handed back; the lead follows.
--
-- Setup gives Wobbuffet, Rattata and Spearow through the debug menu, the first Johto badge (Kirk
-- asks for SHUCKIE back once the player has it), and warps into Kirk's house; between cases it
-- puts Kirk back to lending. Follow, the Switch, Kirk's offer, the loan, the return and the save
-- are real input.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/NamedMonReturnKeepsFollower.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "NamedMonReturnKeepsFollower")

local REGION_JOHTO = 2
local HOUSE_G, HOUSE_M = 90, 3               -- MAP_CIANWOOD_HOUSE3, Kirk at (4,4)
local FLAG_SYS_POKEMON_GET = 0x948
local FLAG_JOHTO_BADGE_1 = 0x63F8
local VAR_SHUCKIE_INDEX = 0xAA               -- VAR_JOHTO_SLICE(0x2A) - REGION_VARS_START
local SHUCKIE_LENDING, SHUCKIE_LOANED, SHUCKIE_RETURNED = 0, 1, 3
local SPECIES_SHUCKLE = 213
local FOLLOWER = 0xFE
local OBJ_EVENT_MON = 0x4000
local USM_ICO_PARTY, USM_ICO_SAVE = 1, 7
local MON = S.Pokemon.size
local SENTINEL = 0xFFFF

local function count() return F.r8(S.gPartiesCount) end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function sb1Flag(id)
  local a = F.sb1() + S.SaveBlock1.flags + (id // 8)
  F.w8(a, F.r8(a) | (1 << (id % 8)))
end
local function johtoFlag(id)
  local a = F.sb3() + S.SaveBlock3.johtoFlags + (id - 0x6000) // 8
  F.w8(a, F.r8(a) | (1 << (id % 8)))
end
local function shuckieVar(v)
  local a = F.sb3() + S.SaveBlock3.regionVars + VAR_SHUCKIE_INDEX * 2
  if v == nil then return F.r16(a) end
  F.w16(a, v)
end
local function setJohto()
  F.w32(S.gCurrentRegion, REGION_JOHTO)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_JOHTO)
end
local function followerSlot() return F.r8(F.sb2() + S.SaveBlock2.followerSlot) end
local function locked() return F.r8(S.sLockFieldControls) ~= 0 end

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
local function slotOf(sp)
  for i = 0, count() - 1 do if species(i) == sp then return i end end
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

local function tapDown(n) for _ = 1, n do F.press("Down", 3); F.idle(16) end end
local function drain(tries)
  for i = 1, tries or 40 do
    F.press("B", 3); F.idle(20)
    if i % 5 == 0 and F.ensureFree() then return true end
  end
  return F.ensureFree()
end
local function debugAction(path, tag)
  F.dbg(); F.idle(60)
  for i, row in ipairs(path) do
    tapDown(row); F.press("A", 3); F.idle(i == #path and 240 or 60)
  end
  if not drain(20) then F.L("  debug action " .. tag .. " did not return to the field") return false end
  return true
end
local function give(sp)
  F.dbg(); F.idle(60)
  tapDown(3); F.press("A", 3); F.idle(50)
  tapDown(1); F.press("A", 3); F.idle(40)
  F.press("Right", 2); F.idle(10)
  for _ = 1, (sp // 10) % 10 do F.press("Up", 2); F.idle(8) end
  F.press("Left", 2); F.idle(10)
  for _ = 1, sp % 10 - 1 do F.press("Up", 2); F.idle(8) end
  F.press("A", 3); F.idle(30)
  F.press("A", 3); F.idle(80)
  for _ = 1, 10 do F.press("B", 3); F.idle(20) end
  drain(20)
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
-- The field action list ends Follow, Nickname, Cancel (src/swsh_party_menu.c).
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

-- Into Kirk's house at the door, which respawns the follower from the current choice.
local function toHouse(tag)
  local ok = F.warpTo(0, 9, 0, 0, 0, 3, 0, 0, 0, HOUSE_G, HOUSE_M, "house_" .. tag)
  setJohto()
  drain(10)
  F.idle(40)
  return ok
end

-- Talk to Kirk and say YES until VAR_SHUCKIE reads `want` and the script has let go; no A after
-- that, which would start the next exchange.
local function kirk(want, tag)
  F.route({ { 4, 5 } }, "to_kirk_" .. tag); F.face("Up")
  F.press("A", 3); F.idle(30)
  for _ = 1, 400 do
    if shuckieVar() == want and not locked() and F.ow() then break end
    F.press("A", 2); F.idle(16)
  end
  F.idle(40)
  F.shot(tag)
  return shuckieVar() == want and not locked()
end

local function follows(tag, want, what)
  return F.check(what, followerSpecies() == want,
    string.format("follower=%d want=%d slot=%d party=%s", followerSpecies(), want, followerSlot(), partyList()))
end

local A, B, C

local function lend(tag)
  shuckieVar(SHUCKIE_LENDING)
  F.check(tag .. ": in Kirk's house", toHouse(tag), where())
  return F.check(tag .. ": Kirk lends SHUCKIE", kirk(SHUCKIE_LOANED, tag .. "_lent")
    and count() == 4 and species(3) == SPECIES_SHUCKLE, "party=" .. partyList())
end
local function handBack(tag)
  return F.check(tag .. ": SHUCKIE handed back to Kirk", kirk(SHUCKIE_RETURNED, tag .. "_returned")
    and count() == 3 and slotOf(SPECIES_SHUCKLE) == -1, "party=" .. partyList())
end

local function caseBehind()
  local tag = "behind"
  if not lend(tag) then return end
  F.check(tag .. ": Follow chosen on Spearow", partyFollow(2, tag) and followerSlot() == 3, "slot=" .. followerSlot())
  toHouse(tag .. "_chosen")
  follows(tag, C, tag .. ": setup: Spearow follows with SHUCKIE behind it")
  if not handBack(tag) then return end
  follows(tag, C, tag .. ": right after the return Spearow still follows")
  toHouse(tag .. "_after")
  follows(tag, C, tag .. ": after the return Spearow follows on the next map load")
  F.check(tag .. ": saved", driveSave() == "done")
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
  F.idle(60)
  F.check(tag .. ": continued in Kirk's house", F.boot(HOUSE_G, true), where())
  setJohto()
  drain(10)
  F.idle(40)
  follows(tag, C, tag .. ": after a save and Continue Spearow follows")
end

local function caseAhead()
  local tag = "ahead"
  if not lend(tag) then return end
  -- Follow on the Pokemon already chosen stops it, so choose only when it is not.
  F.check(tag .. ": Follow chosen on Spearow", (followerSlot() == 3 or partyFollow(2, tag))
    and followerSlot() == 3, "slot=" .. followerSlot())
  F.check(tag .. ": party-menu Switch puts SHUCKIE ahead of Spearow", partySwitch(1, 3, tag)
    and species(1) == SPECIES_SHUCKLE and species(2) == C and species(3) == B, "party=" .. partyList())
  toHouse(tag .. "_switched")
  follows(tag, C, tag .. ": setup: Spearow follows from behind SHUCKIE")
  if not handBack(tag) then return end
  follows(tag, C, tag .. ": right after the return Spearow still follows")
  toHouse(tag .. "_after")
  follows(tag, C, tag .. ": after the return Spearow follows on the next map load")
end

local function caseItself()
  local tag = "itself"
  if not lend(tag) then return end
  F.check(tag .. ": Follow chosen on SHUCKIE", partyFollow(3, tag) and followerSlot() == 4, "slot=" .. followerSlot())
  toHouse(tag .. "_chosen")
  follows(tag, SPECIES_SHUCKLE, tag .. ": setup: SHUCKIE follows")
  if not handBack(tag) then return end
  toHouse(tag .. "_after")
  follows(tag, A, tag .. ": with SHUCKIE handed back the lead follows")
end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  sb1Flag(FLAG_SYS_POKEMON_GET)
  johtoFlag(FLAG_JOHTO_BADGE_1)
  F.check("setup: debug Set Party ran", debugAction({ 2, 9 }, "set_party") and count() >= 1, "count=" .. count())
  for _, sp in ipairs({ 19, 21 }) do give(sp) end
  A, B, C = species(0), species(1), species(2)
  F.check("setup: three different species in the party", count() == 3 and A ~= B and B ~= C and A ~= C,
    "party=" .. partyList())
  caseBehind()
  caseAhead()
  caseItself()
  F.L("frames used: " .. emu.framecount())
  F.check("no crash", not F.crashScreen())
  F.finish()
end)

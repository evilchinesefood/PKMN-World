-- Prof. Oak must call a complete Kanto Pokedex complete.
--
-- GetProfOaksRatingMessageByCount (src/birch_pc.c) is pokefirered's rating ladder: it drops a
-- caught Mew from the count and then answers "Your POKeDEX is entirely complete!" with the
-- MUS_EVOLVED fanfare once the count reaches pokefirered's 150, every Kanto entry but Mew. Here
-- that literal became `KANTO_DEX_COUNT - 1`, but this game's KantoDexOrder enum opens with a
-- KANTO_DEX_NONE slot, so KANTO_DEX_COUNT is the entry count plus one (KANTO_DEX_MEW + 1) and
-- `KANTO_DEX_COUNT - 1` is every entry, Mew included. A count that has already had Mew taken
-- out can never reach it: the complete branch is dead, and a player with every Kanto species
-- caught is told "I have nothing left to say!" with the ordinary rating jingle.
--
-- Setup puts Oak's lab in its post-National-Dex state (VAR_MAP_SCENE_PALLET_TOWN_PROFESSOR_OAKS_LAB
-- 9, where talking to him rates the Pokedex) and marks Pokedex flags. Walking up to Oak and every
-- page of his speech are real input; each page is read from gStringVar4, where the field message
-- box expands it.
--
--   complete   every species seen and caught: the Kanto line must be the complete one.
--   one_short  every Kanto entry but Mew: still complete (the ladder never asks for Mew).
--   two_short  Mew and one other entry missing: not complete. The control that keeps the oracle
--              from passing on a ladder that calls everything complete.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/OakDexRatingComplete.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "OakDexRatingComplete")

local HUB = 100
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local FLAG_SYS_POKEMON_GET, FLAG_SYS_POKEDEX_GET = 0x948, 0x949
local REGION_VARS_START = 0xA000
local VAR_OAKS_LAB_SCENE = REGION_VARS_START + 0x2E   -- VAR_KANTO_SLICE(0x2E)
local NATIONAL_DEX_MEW, NATIONAL_DEX_PIKACHU = 151, 25
local OAK = { x = 6, y = 3 }
local FLAG_HIDE_OAK_IN_HIS_LAB = 0xA40 + 0x2B
-- FOREACH_SPECIES_IN_KANTO_DEX_ORDER: the 151 Kanto natives plus their cross-generation relatives.
local KANTO_ENTRIES = 188

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0
    and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function setFlag(n)
  local a = F.sb1() + S.SaveBlock1.flags + n // 8
  F.w8(a, F.r8(a) | (1 << (n % 8)))
end
local function clearFlag(n)
  local a = F.sb1() + S.SaveBlock1.flags + n // 8
  F.w8(a, F.r8(a) & ~(1 << (n % 8)))
end
local function dexBit(base, n, on)
  local a, m = F.sb1() + base + (n - 1) // 8, 1 << ((n - 1) % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m))
end
local function setDex(except)
  for n = 1, 1025 do
    local on = not except[n]
    dexBit(S.SaveBlock1.dexSeen, n, on)
    dexBit(S.SaveBlock1.dexCaught, n, on)
  end
end
local function regionVarSet(id, v)
  F.w16(F.sb3() + S.SaveBlock3.regionVars + (id - REGION_VARS_START) * 2, v)
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end

-- gStringVar4 as upper-case ASCII; Gen 3 A = 0xBB, a = 0xD5, 0 = 0xA1, ! = 0xAB.
local function message()
  local s = {}
  for i = 0, 299 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF then break end
    if c >= 0xBB and c <= 0xD4 then s[#s + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then s[#s + 1] = string.char(65 + c - 0xD5)
    elseif c >= 0xA1 and c <= 0xAA then s[#s + 1] = string.char(48 + c - 0xA1)
    elseif c == 0xAB then s[#s + 1] = "!"
    else s[#s + 1] = " " end
  end
  return (table.concat(s):gsub("%s+", " "))
end

local function awaitControl(tag, budget)
  local calm = 0
  for i = 1, budget or 2400 do
    calm = hasControl() and calm + 1 or 0
    if calm >= 20 then return true end
    if calm == 0 and i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  F.shot(tag .. "_nocontrol")
  return hasControl()
end

-- Talk to Oak and collect every distinct page until control returns. A is pressed in short taps
-- every 30 frames (instant text), and control is only trusted once the script has had time to start.
local function talkToOak(tag)
  F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2)
  local pages, last = {}, ""
  for i = 1, 3000 do
    local m = message()
    if m ~= last and m ~= "" then pages[#pages + 1] = m; last = m end
    if i > 60 and hasControl() then break end
    joypad.set((i % 30 < 2) and { A = true } or {})
    emu.frameadvance()
  end
  joypad.set({})
  awaitControl(tag)
  return table.concat(pages, " | ")
end

-- The text Oak's first rating page prints the Kanto counts into: "...IS <seen> POKeMON SEEN AND
-- <caught> POKeMON CAUGHT" (OWNED before #1309); only the counts are read.
local function kantoOwned(said)
  local n = said:match("YOUR POK DEX IS (%d+) POK MON SEEN AND %d+ POK MON %a+")
  local o = said:match("YOUR POK DEX IS %d+ POK MON SEEN AND (%d+) POK MON %a+")
  return tonumber(n), tonumber(o)
end

-- Find Route 10's hidden CHERI BERRY with real input. Picking a hidden item up leaves its flag
-- id in VAR_0x8004 (field_control_avatar.c GetInteractedBackgroundEventScript; the item goes in
-- VAR_0x8005), and nothing clears that special var on the way to Pallet Town.
local CHERI = { x = 6, y = 26 }
local function hiddenItem(tag)
  if not F.check(tag .. ": on Route 10", F.warpTo(0, 3, 7, 0, 2, 8, 0, 0, 0, 37, 28, tag .. "_route10")) then return false end
  awaitControl(tag .. "_route10")
  -- West along row 20, down the open column, then east to stand north of the berry.
  local walked = F.leg(3, 20) and F.leg(3, 25) and F.leg(CHERI.x, CHERI.y - 1)
  if not F.check(tag .. ": walked to the hidden item", walked) then return false end
  F.face("Down")
  F.w16(S.gSpecialVar_0x8005, 0)
  F.press("A", 2)
  for i = 1, 600 do
    if i > 60 and hasControl() then break end
    joypad.set((i % 30 < 2) and { A = true } or {})
    emu.frameadvance()
  end
  joypad.set({})
  awaitControl(tag .. "_found")
  local item = F.r16(S.gSpecialVar_0x8005)
  F.L(string.format("  %s: VAR_0x8004 = %d, item %d after the pickup", tag, F.r16(S.gSpecialVar_0x8004), item))
  return F.check(tag .. ": found the hidden berry", item ~= 0 and F.itemCount(item) == 1,
    string.format("item %d, count %d", item, item ~= 0 and F.itemCount(item) or -1))
end

local function rate(tag, except, before)
  F.L("== " .. tag)
  setDex(except)
  if before and not before(tag) then return end
  -- Through Pallet Town: warpTo onto the map the player is already on warps nobody.
  if not F.check(tag .. ": in Pallet Town", F.warpTo(0, 3, 7, 0, 0, 0, 0, 0, 0, 37, 0, tag .. "_pallet")) then return end
  awaitControl(tag .. "_pallet")
  -- Before the lab loads, so its ON_TRANSITION script places Oak for this state.
  regionVarSet(VAR_OAKS_LAB_SCENE, 9)
  clearFlag(FLAG_HIDE_OAK_IN_HIS_LAB)     -- a new game starts with Oak out of his lab
  if not F.check(tag .. ": in Oak's lab", F.warpTo(0, 3, 8, 0, 0, 3, 0, 0, 0, 38, 3, tag)) then return end
  awaitControl(tag .. "_arrive")
  if not F.check(tag .. ": walked up to Oak", F.leg(OAK.x, OAK.y + 1)) then return end
  F.face("Up")
  local said = talkToOak(tag)
  F.L("  " .. tag .. ": " .. said)
  F.shot(tag)
  local seen, owned = kantoOwned(said)
  F.check(tag .. ": Oak rated the Pokedex", owned ~= nil, said)
  return said, owned
end

local function noStaleVar() F.w16(S.gSpecialVar_0x8004, 0); return true end

F.run(function()
  if not F.check("boots to the hub", F.boot(HUB)) then F.finish(); return end
  instantText()
  setFlag(FLAG_SYS_POKEMON_GET); setFlag(FLAG_SYS_POKEDEX_GET)
  awaitControl("setup")
  local twoShort = { [NATIONAL_DEX_MEW] = true, [NATIONAL_DEX_PIKACHU] = true }

  -- Control: VAR_0x8004 happens to be 0, the only state the script works in today.
  local said, owned = rate("two_short", twoShort, noStaleVar)
  if said then
    F.check("two_short: the first line counts the Kanto dex", owned == KANTO_ENTRIES - 2, tostring(owned))
    F.check("two_short: a Kanto dex missing Pikachu is not called complete",
      said:find("ENTIRELY COMPLETE", 1, true) == nil, said)
  end

  -- The same Pokedex after a hidden item. The rating must not change.
  said, owned = rate("after_item", twoShort, hiddenItem)
  if said then
    F.check("after_item: the first line still counts the Kanto dex", owned == KANTO_ENTRIES - 2, tostring(owned))
    F.check("after_item: a Kanto dex missing Pikachu is still not called complete",
      said:find("ENTIRELY COMPLETE", 1, true) == nil, said)
  end

  said, owned = rate("one_short", { [NATIONAL_DEX_MEW] = true }, noStaleVar)
  if said then
    F.check("one_short: the first line counts the Kanto dex", owned == KANTO_ENTRIES - 1, tostring(owned))
    F.check("one_short: every Kanto entry but Mew is called entirely complete",
      said:find("ENTIRELY COMPLETE", 1, true) ~= nil, said)
  end

  said, owned = rate("complete", {}, noStaleVar)
  if said then
    F.check("complete: the first line counts the Kanto dex", owned == KANTO_ENTRIES, tostring(owned))
    F.check("complete: every Kanto species caught is called entirely complete",
      said:find("ENTIRELY COMPLETE", 1, true) ~= nil, said)
  end

  F.check("the field is walkable at the end", F.ensureFree())
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)

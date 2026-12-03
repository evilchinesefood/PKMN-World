-- REGION DEX mode must list the region the player is standing in.
--
-- The Pokedex list page prints the active region's own SEEN/CAUGHT readout (GetRegionDexCount:
-- Kanto = national 1-151, Johto = 152-251, Hoenn = the Hoenn dex), but the list itself was built
-- through NationalToRegionalOrder/RegionalToNationalOrder, which only branched on Kanto and let
-- every other region fall through to the Hoenn order. In Johto that put the whole HOENN dex under
-- the REGION DEX heading: the first row read "001 TREECKO" while the panel beside it said
-- "JOHTO SEEN 100". Every Johto native was missing from its own regional dex.
--
-- The same builder also walked REGIONAL_DEX_COUNT (Hoenn's 387) rows in every region and relied on
-- the order lookup returning dex number 0 past the shorter region's end; 0 reaches
-- GetSetPokedexFlag, which decrements it and indexes dexSeen/dexCaught far out of bounds.
-- GetRegionalDexCount() ends each region's walk at its own last entry instead.
--
-- johto:      Cherrygrove City. REGION DEX lists exactly the Gen 2 natives, CHIKORITA to CELEBI.
-- hoenn:      Oldale Town control. REGION DEX still opens on TREECKO and holds the Hoenn dex.
-- kanto:      Pallet Town control. REGION DEX still runs BULBASAUR to MEW.
-- johto_abc:  Cherrygrove City again, this time through the ORDER list as well, so the same 100
--             natives have to come back in A TO Z order. A fix that only renumbered one builder's
--             rows would still fail here, because this reads which species are in the list.
--
-- The dex, the National Dex and the seen/caught flags are setup. Opening the Pokedex, the search
-- menu, the SHIFT page, the ORDER and MODE choices and OK are all real player input, and each
-- scenario resets the stored mode to NATIONAL through the game's own EnableNationalPokedex first,
-- so the single Up on the MODE list always lands on REGION DEX.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/PokedexJohtoRegionDex.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "PokedexJohtoRegionDex")

local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local FLAG_SYS_POKEDEX_GET = 0x949
local USM_ICO_POKEDEX = 0
local NATIONAL_DEX_COUNT = 1025
-- struct PokedexView: pokedexList[NATIONAL_DEX_COUNT + 1] of 8 byte items (dexNum u16, then a
-- u16 of bits: seen 1, owned 2, collapsed 4), then pokemonListCount, selectedPokemon (both u16).
local ITEM = 8
local COUNT_AT = (NATIONAL_DEX_COUNT + 1) * ITEM

local DEX_CHIKORITA, DEX_CELEBI = 152, 251
local DEX_TREECKO, DEX_BULBASAUR, DEX_MEW = 252, 1, 151

-- F.warpTo digits: (group h,t,o) (map h,t,o) (warp h,t,o) then the group/map to assert.
local MAP_OLDALE      = { 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1 }   -- group 0, map 1
local MAP_PALLET      = { 0, 3, 7, 0, 0, 0, 0, 0, 0, 37, 0 }  -- group 37, map 0
local MAP_CHERRYGROVE = { 0, 7, 5, 0, 0, 1, 0, 0, 0, 75, 1 }  -- group 75, map 1

local function inDex() return F.cb2() == (S.CB2_Pokedex & ~1) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0
    and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function runScript(bytes)
  local buf = S.gStringVar4 + 960
  for i, b in ipairs(bytes) do F.w8(buf + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, buf)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function enableNationalDex()
  local fn = S.EnableNationalPokedex | 1
  runScript({ 0x23, fn & 0xFF, (fn >> 8) & 0xFF, (fn >> 16) & 0xFF, fn >> 24, 0x02 })
  F.idle(60)
end
local function setBit(base, n, on)
  local a, m = F.sb1() + base + (n - 1) // 8, 1 << ((n - 1) % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m))
end

local function view() return F.r32(S.sPokedexView) end
local function count() return F.r16(view() + COUNT_AT) end
local function rowNum(i) return F.r16(view() + i * ITEM) end
local function headText(n)
  local t = {}
  for i = 0, math.min(count(), n) - 1 do t[#t + 1] = rowNum(i) end
  return table.concat(t, " ")
end
-- lowest and highest national dex number anywhere in the built list
local function listRange()
  local lo, hi = 99999, -1
  for i = 0, count() - 1 do
    local v = rowNum(i)
    if v < lo then lo = v end
    if v > hi then hi = v end
  end
  return lo, hi
end
local function contains(n)
  for i = 0, count() - 1 do if rowNum(i) == n then return true end end
  return false
end

local function openDex()
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_POKEDEX) then return false end
  F.press("A", 2)
  for _ = 1, 300 do F.idle(1); if inDex() then F.idle(150); return true end end
  return false
end
local function awaitControl(tag)
  for _ = 1, 60 do
    if hasControl() then F.idle(10); return F.check(tag .. ": control returns on the field", true) end
    F.press("B", 2); F.idle(30)
  end
  return F.check(tag .. ": control returns on the field", false, string.format("cb2=%08X", F.cb2()))
end
local function closeDex(tag)
  for _ = 1, 10 do
    if not inDex() then break end
    F.press("B", 2); F.idle(80)
  end
  awaitControl(tag)
end

-- SELECT opens the search menu; SHIFT, MODE, REGION DEX, OK - all through the drawn menus.
local function switchToRegionDex()
  F.press("Select", 2); F.idle(120)
  F.press("Right", 2); F.idle(40)
  F.press("A", 2); F.idle(60)
  F.press("Down", 2); F.idle(30)
  F.press("A", 2); F.idle(60)
  F.press("Up", 2); F.idle(30)
  F.press("A", 2); F.idle(60)
  F.press("Down", 2); F.idle(30)
  F.press("A", 2); F.idle(300)
end

-- Same path, but it also walks the ORDER row down to A TO Z first. The alphabetical, weight and
-- height builders filter by NationalToRegionalOrder(num) != 0 instead of walking the region's own
-- row count, so they are a second, independent reader of the region's order.
local function switchToRegionDexAlphabetical()
  F.press("Select", 2); F.idle(120)
  F.press("Right", 2); F.idle(40)
  F.press("A", 2); F.idle(60)
  F.press("A", 2); F.idle(60)   -- ORDER row
  F.press("Down", 2); F.idle(30)
  F.press("A", 2); F.idle(60)   -- A TO Z
  F.press("Down", 2); F.idle(30)
  F.press("A", 2); F.idle(60)   -- MODE row
  F.press("Up", 2); F.idle(30)
  F.press("A", 2); F.idle(60)   -- REGION DEX
  F.press("Down", 2); F.idle(30)
  F.press("A", 2); F.idle(300)  -- OK
end

-- Reach the region, reset the stored mode to NATIONAL, then switch to REGION DEX with real input
-- and hand the built list to the caller's own checks.
local function regionList(tag, warp, body, switch)
  F.L("== " .. tag)
  F.check(tag .. ": warped in", F.warpTo(warp[1], warp[2], warp[3], warp[4], warp[5], warp[6],
    warp[7], warp[8], warp[9], warp[10], warp[11], tag))
  awaitControl(tag .. " arrival")
  enableNationalDex() -- resets the stored dex mode to NATIONAL for a deterministic switch
  if not F.check(tag .. ": the Pokedex opens", openDex()) then closeDex(tag); return end
  (switch or switchToRegionDex)()
  if not F.check(tag .. ": the Pokedex is still up after the mode switch", inDex()) then closeDex(tag); return end
  F.shot(tag .. "_regiondex_list")
  local lo, hi = listRange()
  F.L(string.format("  %s REGION DEX rows=%d lo=%d hi=%d head: %s", tag, count(), lo, hi, headText(8)))
  body()
  F.press("A", 2); F.idle(300)
  F.check(tag .. ": the first entry opens", inDex())
  F.shot(tag .. "_first_entry")
  closeDex(tag)
end

F.run(function()
  if not F.check("boots to the hub", F.boot(100)) then F.finish(); return end
  local a = F.sb1() + S.SaveBlock1.flags + FLAG_SYS_POKEDEX_GET // 8
  F.w8(a, F.r8(a) | (1 << (FLAG_SYS_POKEDEX_GET % 8)))
  enableNationalDex()
  -- Every Gen 1-3 species seen and caught, so each region's dex is complete and no gap-collapse
  -- row can stand in for a missing entry.
  for n = 1, 386 do setBit(S.SaveBlock1.dexSeen, n, true); setBit(S.SaveBlock1.dexCaught, n, true) end
  awaitControl("setup")

  regionList("johto", MAP_CHERRYGROVE, function()
    local lo, hi = listRange()
    F.check("johto: REGION DEX opens on CHIKORITA", rowNum(0) == DEX_CHIKORITA,
      "row 0 is " .. rowNum(0))
    F.check("johto: REGION DEX ends on CELEBI", rowNum(count() - 1) == DEX_CELEBI,
      "last row is " .. rowNum(count() - 1))
    F.check("johto: REGION DEX holds only the Gen 2 natives", lo >= DEX_CHIKORITA and hi <= DEX_CELEBI,
      "range " .. lo .. ".." .. hi)
    F.check("johto: REGION DEX is as long as the JOHTO readout counts",
      count() == DEX_CELEBI - DEX_CHIKORITA + 1, count() .. " rows")
    F.check("johto: REGION DEX does not list TREECKO", not contains(DEX_TREECKO))
  end)

  regionList("kanto", MAP_PALLET, function()
    F.check("kanto: REGION DEX opens on BULBASAUR", rowNum(0) == DEX_BULBASAUR, "row 0 is " .. rowNum(0))
    F.check("kanto: REGION DEX ends on MEW", rowNum(count() - 1) == DEX_MEW,
      "last row is " .. rowNum(count() - 1))
    F.check("kanto: REGION DEX does not list TREECKO", not contains(DEX_TREECKO))
  end)

  regionList("hoenn", MAP_OLDALE, function()
    F.check("hoenn: REGION DEX opens on TREECKO", rowNum(0) == DEX_TREECKO, "row 0 is " .. rowNum(0))
    F.check("hoenn: REGION DEX does not list CHIKORITA", not contains(DEX_CHIKORITA))
    F.check("hoenn: REGION DEX does not list BULBASAUR", not contains(DEX_BULBASAUR))
  end)

  regionList("johto_abc", MAP_CHERRYGROVE, function()
    local lo, hi = listRange()
    F.check("johto_abc: A TO Z in Johto holds only the Gen 2 natives",
      lo >= DEX_CHIKORITA and hi <= DEX_CELEBI, "range " .. lo .. ".." .. hi)
    F.check("johto_abc: A TO Z lists all 100 of them", count() == DEX_CELEBI - DEX_CHIKORITA + 1,
      count() .. " rows")
    F.check("johto_abc: A TO Z starts on AIPOM", rowNum(0) == 190, "row 0 is " .. rowNum(0))
  end, switchToRegionDexAlphabetical)

  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)

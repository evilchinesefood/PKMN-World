-- The Pokedex list must open on a real row after the player changes region.
--
-- The Pokedex remembers the row of the last entry the player viewed and reopens the list there.
-- In REGION DEX mode the list is the current region's own dex, so the same row number means a
-- different thing in each region, and a region's list can be shorter than the row remembered
-- from another one. The list then opened past its own end: every row blank, no Pokemon picture,
-- and nothing on screen until the player scrolled all the way back up.
--
-- collapse: with six scattered species seen the numerical list keeps each seen entry, one row
--   for each run of unseen entries behind it, and nothing after the last seen entry. Down walks
--   to the last row and stops, and A on a collapsed row opens nothing.
-- travel: with the first 386 species seen, the player switches to REGION DEX through the real
--   search menu, pages to the end of the Hoenn list, views the last entry, closes the Pokedex,
--   arrives in Pallet Town and opens the Pokedex again. The selected row must be inside the
--   Kanto list and A on it must open an entry.
--
-- Seen flags, the Pokedex itself and the warp are setup. The mode switch, the scrolling, the
-- entry view and both opens are real input.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/PokedexRegionCursor.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "PokedexRegionCursor")

local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local FLAG_SYS_POKEDEX_GET = 0x949
local USM_ICO_POKEDEX = 0
local NATIONAL_DEX_COUNT = 1025
-- struct PokedexView: pokedexList[NATIONAL_DEX_COUNT + 1] of 8 byte items (dexNum u16, then a
-- u16 of bits: seen 1, owned 2, collapsed 4), then pokemonListCount, selectedPokemon (both u16).
local ITEM = 8
local COUNT_AT = (NATIONAL_DEX_COUNT + 1) * ITEM
local MAP_PALLET_TOWN = { 37, 0, 5, 5 }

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
local function setSeen(n, on)
  local a, m = F.sb1() + S.SaveBlock1.dexSeen + (n - 1) // 8, 1 << ((n - 1) % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m))
end
local function seeOnly(list)
  for n = 1, NATIONAL_DEX_COUNT do setSeen(n, false) end
  for _, n in ipairs(list) do setSeen(n, true) end
end

local function view() return F.r32(S.sPokedexView) end
local function count() return F.r16(view() + COUNT_AT) end
local function selected() return F.r16(view() + COUNT_AT + 2) end
local function rowBits(i) return F.r16(view() + i * ITEM + 2) end
local function listText()
  local t = {}
  for i = 0, math.min(count(), 40) - 1 do
    local bits = rowBits(i)
    t[#t + 1] = F.r16(view() + i * ITEM) .. ((bits & 1) == 1 and "s" or "") .. ((bits & 4) == 4 and "c" or "")
  end
  return table.concat(t, " ")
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
-- A on the selected row, then B. True when the entry page took over from the list in between.
local function viewEntry()
  local listFunc = F.r32(S.gTasks + 0)
  F.press("A", 2); F.idle(240)
  local opened = inDex() and F.r32(S.gTasks + 0) ~= listFunc
  if opened then F.press("B", 2); F.idle(240) end
  return opened
end

local function collapse()
  F.L("== collapse")
  seeOnly({ 252, 255, 256, 261, 25, 386 })
  if not F.check("collapse: the Pokedex opens", openDex()) then awaitControl("collapse"); return end
  F.check("collapse: seen entries, one row per unseen run, nothing after the last seen entry",
    listText() == "25s 26c 252s 253c 255s 256s 257c 261s 262c 386s", listText())
  F.shot("collapse_top")
  F.press("Down", 2); F.idle(40)
  F.check("collapse: Down lands on the collapsed row", selected() == 1 and (rowBits(1) & 4) == 4, "row " .. selected())
  F.check("collapse: A on a collapsed row opens nothing", not viewEntry() and inDex() and selected() == 1, "row " .. selected())
  for _ = 1, 12 do F.press("Down", 2); F.idle(40) end
  F.check("collapse: Down stops on the last seen entry", selected() == count() - 1, selected() .. " of " .. count())
  F.shot("collapse_bottom")
  F.check("collapse: A on the last entry opens it", viewEntry() and selected() == count() - 1, "row " .. selected())
  awaitControl("collapse")
end

local function travel()
  F.L("== travel")
  local all = {}
  for n = 1, 386 do all[n] = n end
  seeOnly(all)
  if not F.check("travel: the Pokedex opens", openDex()) then awaitControl("travel"); return end
  -- SELECT opens the search menu; Shift, Mode, REGION DEX, OK.
  F.press("Select", 2); F.idle(120)
  F.press("Right", 2); F.idle(40)
  F.press("A", 2); F.idle(60)
  F.press("Down", 2); F.idle(30)
  F.press("A", 2); F.idle(60)
  F.press("Up", 2); F.idle(30)
  F.press("A", 2); F.idle(60)
  F.press("Down", 2); F.idle(30)
  F.press("A", 2); F.idle(300)
  local hoenn = count()
  F.check("travel: REGION DEX lists the Hoenn dex", inDex() and hoenn > 0 and hoenn < 386, hoenn .. " rows")
  for _ = 1, 40 do F.press("Right", 2); F.idle(40) end
  for _ = 1, 10 do
    if (rowBits(selected()) & 1) == 1 then break end
    F.press("Up", 2); F.idle(60)
  end
  local row = selected()
  F.check("travel: the last Hoenn entry opens", viewEntry(), "row " .. row .. " of " .. hoenn)
  F.shot("travel_hoenn_end")
  awaitControl("travel leaving Hoenn")

  local w = MAP_PALLET_TOWN
  runScript({ 0x39, w[1], w[2], 0xFF, w[3], 0, w[4], 0, 0x27, 0x02 }); F.idle(500)
  awaitControl("travel arriving in Kanto")
  F.check("travel: the player is in Pallet Town", F.r8(F.sb1() + 4) == w[1] and F.r8(F.sb1() + 5) == w[2])

  if not F.check("travel: the Pokedex opens in Kanto", openDex()) then awaitControl("travel"); return end
  F.shot("travel_kanto_open")
  local kanto = count()
  F.L(string.format("  Hoenn list %d rows, row %d viewed; Kanto list %d rows, row %d selected", hoenn, row, kanto, selected()))
  F.check("travel: the remembered Hoenn row is past the Kanto list", row >= kanto, row .. " vs " .. kanto)
  F.check("travel: the list opens on a row it has", selected() < kanto, "row " .. selected() .. " of " .. kanto)
  F.check("travel: A opens the selected entry", viewEntry(), "row " .. selected())
  awaitControl("travel")
end

F.run(function()
  if not F.check("boots to the hub", F.boot(100)) then F.finish(); return end
  local a = F.sb1() + S.SaveBlock1.flags + FLAG_SYS_POKEDEX_GET // 8
  F.w8(a, F.r8(a) | (1 << (FLAG_SYS_POKEDEX_GET % 8)))
  local fn = S.EnableNationalPokedex | 1
  runScript({ 0x23, fn & 0xFF, (fn >> 8) & 0xFF, (fn >> 16) & 0xFF, fn >> 24, 0x02 }); F.idle(30)

  collapse()
  travel()
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)

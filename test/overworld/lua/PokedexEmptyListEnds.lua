-- The Pokedex list's ends when the list is empty or holds one row.
--
-- REGION DEX lists only the region's own dex, so a player who has seen nothing from it (a Johto
-- starter's team arriving in Hoenn, a Hoenn team arriving in Johto or Kanto) gets an empty list.
-- The list menu's LIST BOTTOM puts the cursor on row pokemonListCount - 1, which for an empty list
-- is not a row. The suite sees and catches only Chikorita (not in the Hoenn dex), switches to
-- REGION DEX through the real search menu in Oldale Town and checks the empty list: the cursor on
-- row 0, Up, Down and A doing nothing. Then Start, LIST BOTTOM: the cursor must stay inside the list
-- (row 0), the list must still answer Up, Down and A without a crash screen, and B must close the
-- Pokedex with control back on the field. A second pass sees Treecko too (one row) and repeats LIST
-- BOTTOM and LIST TOP, which must both land on that row and open its entry.
--
-- Seen and caught flags, the Pokedex itself and the warp are setup. The search menu, the list menu
-- and every key on the list are real input.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/PokedexEmptyListEnds.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "PokedexEmptyListEnds")

local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local FLAG_SYS_POKEDEX_GET = 0x949
local USM_ICO_POKEDEX = 0
local NATIONAL_DEX_COUNT = 1025
local NAT_TREECKO, NAT_CHIKORITA = 252, 152
local DEX_MODE_HOENN = 0
-- struct PokedexView: pokedexList[NATIONAL_DEX_COUNT + 1] of 8-byte items, then pokemonListCount,
-- selectedPokemon, selectedPokemonBackup, dexMode (u16 each).
local ITEM = 8
local COUNT_AT = (NATIONAL_DEX_COUNT + 1) * ITEM
local OLDALE_TOWN_CENTER = { 2, 2, 7, 5 }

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
local function setFlagBit(base, n, on)
  local a, m = F.sb1() + base + (n - 1) // 8, 1 << ((n - 1) % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m))
end
local function only(list)
  for n = 1, NATIONAL_DEX_COUNT do setFlagBit(S.SaveBlock1.dexSeen, n, false); setFlagBit(S.SaveBlock1.dexCaught, n, false) end
  for _, n in ipairs(list) do setFlagBit(S.SaveBlock1.dexSeen, n, true); setFlagBit(S.SaveBlock1.dexCaught, n, true) end
end

local function view() return F.r32(S.sPokedexView) end
local function count() return F.r16(view() + COUNT_AT) end
local function selected() return F.r16(view() + COUNT_AT + 2) end
local function dexMode() return F.r16(view() + COUNT_AT + 6) end
local function frozen()
  local v = F.r32(S.gMain + 0x20)
  F.idle(30)
  return F.r32(S.gMain + 0x20) == v
end
local function crashed(tag)
  if F.reportCrash(tag) then return true end
  if frozen() then F.L("  " .. tag .. ": the main loop stopped"); F.shot(tag .. "_frozen"); return true end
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
-- SELECT opens the search menu; SHIFT, MODE, REGION DEX, OK (as PokedexRegionCursor drives it).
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
-- The list menu (Start): rows BACK TO LIST, LIST TOP, LIST BOTTOM, ...
local function listMenu(row)
  F.press("Start", 2); F.idle(60)
  for _ = 1, row do F.press("Down", 2); F.idle(20) end
  F.press("A", 2); F.idle(90)
end
local function entryOpens()
  local listFunc = F.r32(S.gTasks + 0)
  F.press("A", 2); F.idle(240)
  local opened = inDex() and F.r32(S.gTasks + 0) ~= listFunc
  if opened then F.press("B", 2); F.idle(240) end
  return opened
end

local function emptyList()
  F.L("== empty")
  only({ NAT_CHIKORITA })
  if not F.check("empty: the Pokedex opens", openDex()) then awaitControl("empty"); return end
  switchToRegionDex()
  F.L(string.format("  mode=%d rows=%d selected=%d", dexMode(), count(), selected()))
  F.check("empty: REGION DEX is chosen and its list is empty", inDex() and dexMode() == DEX_MODE_HOENN and count() == 0,
    string.format("mode=%d rows=%d", dexMode(), count()))
  F.check("empty: the cursor starts on row 0", selected() == 0, "row " .. selected())
  F.shot("empty_list")
  for _, k in ipairs({ "Up", "Down", "Right", "Left" }) do F.press(k, 2); F.idle(40) end
  F.check("empty: the D-pad leaves the cursor on row 0", selected() == 0 and not crashed("empty_dpad"), "row " .. selected())
  F.check("empty: A opens nothing", not entryOpens() and inDex())

  listMenu(2)
  F.L(string.format("  after LIST BOTTOM: rows=%d selected=%d", count(), selected()))
  F.shot("empty_list_bottom")
  F.check("empty: no crash after LIST BOTTOM", not crashed("empty_bottom"))
  F.check("empty: LIST BOTTOM keeps the cursor inside the list", selected() == 0, "row " .. selected())
  for _, k in ipairs({ "Up", "Down", "Up" }) do F.press(k, 2); F.idle(40) end
  F.check("empty: Up and Down after LIST BOTTOM", not crashed("empty_bottom_dpad") and selected() == 0, "row " .. selected())
  F.shot("empty_after_dpad")
  F.check("empty: A after LIST BOTTOM opens nothing", not entryOpens() and inDex())
  listMenu(1)
  F.check("empty: LIST TOP lands on row 0", not crashed("empty_top") and selected() == 0, "row " .. selected())
  F.press("B", 2); F.idle(200)
  awaitControl("empty")
  F.check("empty: no crash screen", not F.crashScreen())
end

local function oneRow()
  F.L("== one")
  only({ NAT_CHIKORITA, NAT_TREECKO })
  if not F.check("one: the Pokedex opens", openDex()) then awaitControl("one"); return end
  F.check("one: REGION DEX kept, one row", dexMode() == DEX_MODE_HOENN and count() == 1, string.format("mode=%d rows=%d", dexMode(), count()))
  listMenu(2)
  F.check("one: LIST BOTTOM lands on the row", not crashed("one_bottom") and selected() == 0, "row " .. selected())
  F.shot("one_bottom")
  F.check("one: A opens Treecko's entry", entryOpens())
  listMenu(1)
  F.check("one: LIST TOP lands on the row", not crashed("one_top") and selected() == 0, "row " .. selected())
  F.press("B", 2); F.idle(200)
  awaitControl("one")
end

F.run(function()
  if not F.check("boots to the hub", F.boot(100)) then F.finish(); return end
  local a = F.sb1() + S.SaveBlock1.flags + FLAG_SYS_POKEDEX_GET // 8
  F.w8(a, F.r8(a) | (1 << (FLAG_SYS_POKEDEX_GET % 8)))
  local fn = S.EnableNationalPokedex | 1
  runScript({ 0x23, fn & 0xFF, (fn >> 8) & 0xFF, (fn >> 16) & 0xFF, fn >> 24, 0x02 }); F.idle(30)
  local w = OLDALE_TOWN_CENTER
  runScript({ 0x39, w[1], w[2], 0xFF, w[3], 0, w[4], 0, 0x27, 0x02 }); F.idle(400)
  awaitControl("arrive")
  F.check("in the Oldale Pokemon Center", F.grp() == w[1] and F.mapn() == w[2], F.grp() .. "." .. F.mapn())

  emptyList()
  oneRow()
  F.finish()
end)

-- In the World Transit hub the Pokedex's REGION DEX must list the dex its readout names.
--
-- The Pokedex list page prints a SEEN/CAUGHT readout for the campaign region, GetActiveRegion()
-- (SaveBlock2.currentRegion, set only when the player crosses a hub gate), while the REGION DEX
-- list is built through NationalToRegionalOrder/RegionalToNationalOrder/GetRegionalDexCount in
-- src/pokemon.c. Stress pass 14 (#1068) gave those a Johto arm but keyed them on GetCurrentRegion(),
-- the region of the map underfoot. The two agree everywhere but on maps that belong to no
-- campaign: the hub itself (MAPSEC_DYNAMIC, which GetRegionForSectionId reports as Hoenn) and the
-- Battle Frontier, which its hub gate enters without changing the campaign. Every trip between
-- regions passes through the hub, so a Johto or Kanto player opening REGION DEX there gets the
-- Hoenn dex under a JOHTO or KANTO readout, which is #1068's symptom in a new place.
--
-- Each case crosses into a region through its hub attendant with real input (talk, YES), which
-- is what sets the campaign region; opens REGION DEX there as the control; then returns to the
-- hub. The return is a debug warp standing in for the Goldenrod train and the other ways home,
-- which `warp MAP_REGION_HUB` and leave the campaign region alone. In the hub the Pokedex, the
-- search menu and the MODE choice are real input again, and the built list is read out of
-- sPokedexView. Hoenn is the control that passes either way.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/PokedexHubRegionDex.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "PokedexHubRegionDex")

local HUB = 100
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local FLAG_SYS_POKEMON_GET, FLAG_SYS_POKEDEX_GET = 0x948, 0x949
local USM_ICO_POKEDEX = 0
local NATIONAL_DEX_COUNT = 1025
local ITEM = 8
local COUNT_AT = (NATIONAL_DEX_COUNT + 1) * ITEM
local SPECIES_ZIGZAGOON, MOVE_TACKLE = 288, 33

-- Region ids (include/constants/regions.h), each region's dex as the readout counts it, and the
-- hub attendant who crosses to it (RegionHub, stand on the tile below and face Up).
local REGIONS = {
  { tag = "johto", id = 2, x = 16, first = 152, last = 251, rows = 100 },
  { tag = "kanto", id = 1, x = 11, first = 1 },
  { tag = "hoenn", id = 3, x = 21, first = 252 },
}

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
  for _ = 1, 200 do F.idle(4); if hasControl() then break end end
  F.idle(20)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function callnative(fn)
  local b = { 0x23 }; le32(b, fn | 1); b[#b + 1] = 0x02
  runScript(b)
end
local function createMon(species, level)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  le16(b, MOVE_TACKLE); le16(b, 0); le16(b, 0); le16(b, 0)
  b[#b + 1] = 0x02
  runScript(b)
end
local function setFlag(n)
  local a = F.sb1() + S.SaveBlock1.flags + n // 8
  F.w8(a, F.r8(a) | (1 << (n % 8)))
end
local function setBit(base, n)
  local a = F.sb1() + base + (n - 1) // 8
  F.w8(a, F.r8(a) | (1 << ((n - 1) % 8)))
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function campaign() return F.r8(F.sb2() + S.SaveBlock2.currentRegion) end

local function view() return F.r32(S.sPokedexView) end
local function count() return F.r16(view() + COUNT_AT) end
local function rowNum(i) return F.r16(view() + i * ITEM) end
local function listRange()
  local lo, hi = 99999, -1
  for i = 0, count() - 1 do
    local v = rowNum(i)
    if v < lo then lo = v end
    if v > hi then hi = v end
  end
  return lo, hi
end

local function awaitControl(tag, budget)
  local calm = 0
  for i = 1, budget or 3000 do
    calm = hasControl() and calm + 1 or 0
    if calm >= 20 then return true end
    if calm == 0 and i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  F.shot(tag .. "_nocontrol")
  return hasControl()
end
local function openDex()
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_POKEDEX) then return false end
  F.press("A", 2)
  for _ = 1, 300 do F.idle(1); if inDex() then F.idle(150); return true end end
  return false
end
local function closeDex(tag)
  for _ = 1, 10 do
    if not inDex() then break end
    F.press("B", 2); F.idle(80)
  end
  F.check(tag .. ": control returns after the Pokedex", awaitControl(tag))
end
-- SELECT opens the search menu; SHIFT, MODE, REGION DEX, OK - all through the drawn menus. The
-- stored mode is reset to NATIONAL first (EnableNationalPokedex), so one Up lands on REGION DEX.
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

-- Open REGION DEX where the player stands and check it is region `r`'s dex.
local function regionDex(tag, r, want)
  callnative(S.EnableNationalPokedex)
  if not F.check(tag .. ": the Pokedex opens", openDex()) then closeDex(tag); return end
  switchToRegionDex()
  if not F.check(tag .. ": the Pokedex is still up after the mode switch", inDex()) then closeDex(tag); return end
  F.idle(30)
  F.shot(tag .. "_regiondex")
  local lo, hi = listRange()
  local head = {}
  for i = 0, math.min(count(), 6) - 1 do head[#head + 1] = rowNum(i) end
  F.L(string.format("  %s: campaign=%d map region list rows=%d lo=%d hi=%d head: %s", tag, campaign(),
    count(), lo, hi, table.concat(head, " ")))
  F.check(string.format("%s: REGION DEX opens on the %s dex's first entry", tag, r.tag), rowNum(0) == r.first,
    "row 0 is " .. rowNum(0))
  if r.last then
    F.check(string.format("%s: REGION DEX holds only the %s dex", tag, r.tag), lo >= r.first and hi <= r.last,
      "range " .. lo .. ".." .. hi)
  end
  if r.rows then
    F.check(string.format("%s: REGION DEX is as long as the %s readout counts", tag, r.tag), count() == r.rows,
      count() .. " rows")
  end
  local rows = {}
  for i = 0, count() - 1 do rows[#rows + 1] = rowNum(i) end
  local list = table.concat(rows, ",")
  if want then
    F.check(string.format("%s: REGION DEX is the list it showed in %s", tag, r.tag), list == want,
      string.format("%d rows here, %d there", #rows, select(2, want:gsub(",", "")) + 1))
  end
  closeDex(tag)
  return list
end

local function toHub(tag)
  if F.grp() == HUB and F.mapn() == 0 then return true end
  return F.check(tag .. ": back in the hub", F.warpTo(1, 0, 0, 0, 0, 0, 0, 0, 0, HUB, 0, tag .. "_hub"))
end

-- Talk to the attendant and board with YES; returns once the player has left the hub.
local function cross(r)
  if not toHub(r.tag .. "_go") then return false end
  awaitControl(r.tag .. "_hub")
  if not F.check(r.tag .. ": walked to the attendant", F.leg(r.x, 3)) then return false end
  F.face("Up")
  F.press("A", 2)
  -- Page the offer up to its YES/NO box, which rests on YES, then take it and page on to the warp.
  local asked = false
  for i = 1, 1200 do
    if F.grp() ~= HUB then break end
    if not asked and F.taskLive(S.Task_HandleYesNoInput) then
      asked = true; F.idle(10); F.press("A", 2)
    elseif i % 30 == 0 then F.press("A", 2) else F.idle(1) end
  end
  F.check(r.tag .. ": the attendant asked to board", asked)
  for _ = 1, 600 do if F.grp() ~= HUB then break end; F.idle(5) end
  if not F.check(r.tag .. ": the attendant sent the player across", F.grp() ~= HUB,
    string.format("at %d/%d", F.grp(), F.mapn())) then return false end
  F.check(r.tag .. ": control after the crossing", awaitControl(r.tag .. "_arrive", 6000))
  F.L(string.format("  %s: landed at %d/%d", r.tag, F.grp(), F.mapn()))
  return F.check(r.tag .. ": the crossing set the campaign region", campaign() == r.id,
    "currentRegion=" .. campaign())
end

F.run(function()
  if not F.check("boots to the hub", F.boot(HUB)) then F.finish(); return end
  instantText()
  setFlag(FLAG_SYS_POKEMON_GET); setFlag(FLAG_SYS_POKEDEX_GET)
  callnative(S.EnableNationalPokedex)
  createMon(SPECIES_ZIGZAGOON, 30)
  -- Every Gen 1-3 species seen and caught, so each region's list is complete and its first and
  -- last rows are the dex's own first and last entries.
  for n = 1, 386 do setBit(S.SaveBlock1.dexSeen, n); setBit(S.SaveBlock1.dexCaught, n) end
  awaitControl("setup")

  for _, r in ipairs(REGIONS) do
    F.L("== " .. r.tag)
    if cross(r) then
      local there = regionDex(r.tag .. "_in_region", r)
      if toHub(r.tag) then
        awaitControl(r.tag .. "_hub_arrive")
        F.check(r.tag .. ": the hub keeps the campaign region", campaign() == r.id, "currentRegion=" .. campaign())
        regionDex(r.tag .. "_in_hub", r, there)
      end
    end
  end

  F.check("the field is walkable at the end", F.ensureFree())
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)

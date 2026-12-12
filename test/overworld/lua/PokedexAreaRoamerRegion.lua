-- A roaming Pokemon's Pokedex area page must follow the same region rule as every other entry.
--
-- The area page draws the map of the region the player stands in and marks only that region's
-- wild areas (FindMapsWithMon walks the headers of currentRegionMapType). A Pokemon found nowhere
-- in this region gets AREA UNKNOWN. Roamers are added after that walk from the roamer's current
-- map, with no region check. Upstream has one region, so the roamer was always on the map drawn.
-- Here Latios or Latias roams Hoenn and Entei and Raikou roam Johto, and both can be active at
-- once. Viewed from any other region the roamer's route counts as an area but has no place on the
-- map drawn, so the page shows a bare map: no mark and no AREA UNKNOWN.
--
-- Setup uses the game's own code: InitRoamer with VAR_0x8004 = 1 (Latios, the post-League TV
-- choice) and InitJohtoBeastRoamers (the Burned Tower release), which leaves Latios in slot 0 and
-- Entei in slot 1 (ROAMER_COUNT is 2, so Raikou is parked). The suite then opens each entry's
-- area page from the Start menu in Oldale Town, Pallet Town and Cherrygrove City with real input
-- and reads sPokedexAreaScreen (species, overworld areas, special areas) and the AREA UNKNOWN
-- sprites (created at x 160 and 192, y 140 when the page has no area).
--
--   control   Castform (a gift, in no wild table) shows AREA UNKNOWN in all three regions, which
--             proves the label reader.
--   home      Latios in Hoenn and Entei in Johto: the roamer's current route is among the page's
--             areas and there is no AREA UNKNOWN.
--   away      Latios in Kanto and Johto, Entei in Hoenn and Kanto: no area and AREA UNKNOWN.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/PokedexAreaRoamerRegion.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "PokedexAreaRoamerRegion")

local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local HUB_GROUP = 100
local FLAG_SYS_POKEDEX_GET = 0x949
local USM_ICO_POKEDEX = 0
local NATIONAL_DEX_COUNT = 1025
local ITEM = 8
local SEL_AT = (NATIONAL_DEX_COUNT + 1) * ITEM + 2
local SPECIES_LATIOS, SPECIES_ENTEI, SPECIES_CASTFORM = 381, 244, 351
local ROAMER_SIZE = 0x1C
local AREA_SPECIES, AREA_LIST, AREA_NUM_OVERWORLD, AREA_NUM_SPECIAL = 0x0E, 0x10, 0x110, 0x112

local REGIONS = {
  { tag = "hoenn", g = 0, m = 10, x = 10, y = 10 },   -- Oldale Town
  { tag = "kanto", g = 37, m = 0, x = 6, y = 8 },     -- Pallet Town
  { tag = "johto", g = 75, m = 1, x = 10, y = 8 },    -- Cherrygrove City
}
-- The roamer's home region, by the location table InitRoamer/InitJohtoBeastRoamers pick from.
local HOME = { [SPECIES_LATIOS] = "hoenn", [SPECIES_ENTEI] = "johto" }

local function inDex() return F.cb2() == (S.CB2_Pokedex & ~1) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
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
local function callnative(fn)
  fn = fn | 1
  runScript({ 0x23, fn & 0xFF, (fn >> 8) & 0xFF, (fn >> 16) & 0xFF, fn >> 24, 0x02 })
  F.idle(60)
end
local function flag(id, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + id // 8, 1 << (id % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function setBit(base, n)
  local a = F.sb1() + base + (n - 1) // 8
  F.w8(a, F.r8(a) | (1 << ((n - 1) % 8)))
end
local function awaitControl()
  for _ = 1, 80 do
    if hasControl() then F.idle(10); return true end
    F.press("B", 2); F.idle(30)
  end
  return false
end
local function warp(r)
  runScript({ 0x39, r.g, r.m, 0xFF, r.x & 0xFF, r.x >> 8, r.y & 0xFF, r.y >> 8, 0x27, 0x02 })
  for _ = 1, 900 do F.idle(1); if F.grp() == r.g and F.mapn() == r.m and hasControl() then break end end
  F.idle(60)
  return F.grp() == r.g and F.mapn() == r.m and awaitControl()
end
local function roamer(i)
  local r = F.sb1() + S.SaveBlock1.roamer + i * ROAMER_SIZE
  return F.r16(r + 0x08), F.r8(r + 0x13) ~= 0
end

local function view() return F.r32(S.sPokedexView) end
local function openDex()
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_POKEDEX) then return false end
  F.press("A", 2)
  for _ = 1, 400 do F.idle(1); if F.taskLive(S.Task_HandlePokedexInput) then F.idle(60); return true end end
  return false
end
local function closeDex()
  for _ = 1, 14 do
    if not inDex() then break end
    F.press("B", 2); F.idle(90)
  end
  return awaitControl()
end
-- NATIONAL DEX with everything seen lists every number, so the list row is the dex number - 1.
local function toEntry(want)
  for _ = 1, 1100 do
    local n = F.r16(view() + F.r16(view() + SEL_AT) * ITEM)
    if n == want then return true end
    F.press(n < want and "Down" or "Up", 2); F.idle(4)
  end
  return false
end
local function areaUnknownShown()
  local n = 0
  for i = 0, S.Sprite.count - 1 do
    local a = S.gSprites + i * S.Sprite.stride
    local bits = F.r16(a + S.Sprite.inUse)
    if (bits & 1) ~= 0 and (bits & 4) == 0 and F.rs16(a + 0x22) == 140
      and (F.rs16(a + 0x20) == 160 or F.rs16(a + 0x20) == 192) then
      n = n + 1
    end
  end
  return n == 2
end
-- Opens species' entry and its area page; returns what the page holds.
local function areaPage(species, tag)
  if not openDex() then F.shot(tag .. "_nodex"); return nil end
  local res
  if toEntry(species) then
    F.idle(20)
    F.press("A", 2); F.idle(120)
    F.press("Right", 2)
    local p
    for _ = 1, 150 do
      F.idle(4)
      p = F.r32(S.sPokedexAreaScreen)
      if p >= 0x02000000 and p < 0x02040000 and F.r16(p + AREA_SPECIES) == species then break end
    end
    F.idle(90)
    p = F.r32(S.sPokedexAreaScreen)
    if p >= 0x02000000 and p < 0x02040000 then
      res = { species = F.r16(p + AREA_SPECIES), overworld = F.r16(p + AREA_NUM_OVERWORLD),
              special = F.r16(p + AREA_NUM_SPECIAL), unknown = areaUnknownShown(), secs = {} }
      for i = 0, math.min(res.overworld, 64) - 1 do
        local o = p + AREA_LIST + i * 4
        res.secs[#res.secs + 1] = { g = F.r8(o), m = F.r8(o + 1), sec = F.r16(o + 2) }
      end
    end
    F.shot(tag)
  end
  F.check(tag .. ": control returns", closeDex())
  return res
end
local function fmt(a)
  if not a then return "no area page" end
  local s = {}
  for _, e in ipairs(a.secs) do s[#s + 1] = string.format("%d.%d", e.g, e.m) end
  return string.format("species %d, %d areas {%s}, %d special, AREA UNKNOWN %s", a.species, a.overworld,
    table.concat(s, " "), a.special, a.unknown and "shown" or "not shown")
end
local function hasMap(a, g, m)
  for _, e in ipairs(a.secs) do if e.g == g and e.m == m then return true end end
  return false
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  flag(FLAG_SYS_POKEDEX_GET, true)
  for n = 1, NATIONAL_DEX_COUNT do setBit(S.SaveBlock1.dexSeen, n); setBit(S.SaveBlock1.dexCaught, n) end
  callnative(S.EnableNationalPokedex)
  F.w16(S.gSpecialVar_0x8004, 1)
  callnative(S.InitRoamer)
  callnative(S.InitJohtoBeastRoamers)
  awaitControl()
  local s0, a0 = roamer(0)
  local s1, a1 = roamer(1)
  F.check("setup: Latios and Entei roam at once", s0 == SPECIES_LATIOS and a0 and s1 == SPECIES_ENTEI and a1,
    string.format("slot 0 %d %s, slot 1 %d %s", s0, tostring(a0), s1, tostring(a1)))

  local control, home, away = {}, {}, {}
  for _, r in ipairs(REGIONS) do
    if F.check(r.tag .. ": warped in", warp(r)) then
      local c = areaPage(SPECIES_CASTFORM, r.tag .. "_castform")
      F.L(string.format("  %s Castform: %s", r.tag, fmt(c)))
      control[#control + 1] = c and c.species == SPECIES_CASTFORM and c.unknown and c.overworld == 0
      for slot, sp in ipairs({ SPECIES_LATIOS, SPECIES_ENTEI }) do
        local a = areaPage(sp, string.format("%s_roamer_%d", r.tag, sp))
        local g, m = F.r8(S.sRoamerLocation + (slot - 1) * 2), F.r8(S.sRoamerLocation + (slot - 1) * 2 + 1)
        F.L(string.format("  %s roamer %d at %d.%d: %s", r.tag, sp, g, m, fmt(a)))
        if HOME[sp] == r.tag then
          home[#home + 1] = { ok = a and a.species == sp and hasMap(a, g, m) and not a.unknown,
                              why = string.format("%s %d: %s", r.tag, sp, fmt(a)) }
        else
          away[#away + 1] = { ok = a and a.species == sp and a.overworld == 0 and a.unknown,
                              why = string.format("%s %d: %s", r.tag, sp, fmt(a)) }
        end
      end
    end
  end
  local function all(t, key)
    local bad = {}
    for _, v in ipairs(t) do
      if key then if not v.ok then bad[#bad + 1] = v.why end elseif not v then bad[#bad + 1] = "x" end
    end
    return #t > 0 and #bad == 0, table.concat(bad, "; ")
  end
  F.check("control: Castform, a gift, shows AREA UNKNOWN in all three regions", #control == 3 and all(control))
  local ok, why = all(home, true)
  F.check("home: a roamer's page in its own region marks its route and has no AREA UNKNOWN", #home == 2 and ok, why)
  ok, why = all(away, true)
  F.check("away: a roamer roaming another region shows AREA UNKNOWN, like any Pokemon not found here", #away == 4 and ok, why)
  F.check("no crash screen", not F.crashScreen())
  F.L(string.format("frames: %d", emu.framecount()))
  F.finish()
end)

-- Prof. Birch's PokeNav rating of the Hoenn Pokedex must not depend on the region of the caller.
--
-- Birch's Match Call (MatchCall_GetMessage_Birch -> BufferPokedexRatingForMatchCall) rates the
-- HOENN count (GetRegionalPokedexCount is Hoenn's in every region) through GetPokedexRatingText in
-- src/birch_pc.c, which walks the regional dex to take the mythicals out of both the count and the
-- total. That walk used RegionalToNationalOrder and REGIONAL_DEX_COUNT, which follow the region of
-- the map underfoot. Birch's contact is gated on FLAG_ENABLE_PROF_BIRCH_MATCH_CALL alone, so a
-- Hoenn veteran can call him from Johto or Kanto, where the walk read the Johto order (Celebi)
-- or the Kanto order (Mew) instead of Hoenn's (Jirachi, Deoxys). Johto read the Hoenn order by
-- accident until stress pass 14 (#1068) gave it its own.
--
-- Setup: the PokeNav with Match Call and Birch's contact, and every species seen and caught but
-- Jirachi and Deoxys, which the rating does not ask for. That is a complete Hoenn dex, and in
-- Hoenn Birch says so. Opening the PokeNav, the Match Call list and the call itself are real
-- input, and the call text is read from gStringVar4. Oldale (Hoenn) is the control; Cherrygrove
-- (Johto) and Pallet (Kanto) must give the same rating.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/BirchRatingRegions.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "BirchRatingRegions")

local FLAG_SYS_POKEMON_GET, FLAG_SYS_POKEDEX_GET, FLAG_SYS_POKENAV_GET = 0x948, 0x949, 0x94A
local FLAG_ADDED_MATCH_CALL_TO_POKENAV, FLAG_ENABLE_MOM_MATCH_CALL = 0x130, 0xD8
local FLAG_ENABLE_PROF_BIRCH_MATCH_CALL = 0x119
local USM_ICO_POKENAV = 3
local SUBSTRUCT_MATCH_CALL_MAIN = 5
local MC = { numRegistered = 10, initFinished = 16, callback = 24, entries = 28, entrySize = 8, headerId = 4 }
local CONTEXT_SHUTDOWN = 2
local NATIONAL_DEX_JIRACHI, NATIONAL_DEX_DEOXYS = 385, 386

local STOPS = {
  { tag = "hoenn", warp = { 0, 0, 0, 0, 0, 1 }, grp = 0, map = 1 },     -- Oldale Town
  { tag = "johto", warp = { 0, 7, 5, 0, 0, 1 }, grp = 75, map = 1 },    -- Cherrygrove City
  { tag = "kanto", warp = { 0, 3, 7, 0, 0, 0 }, grp = 37, map = 0 },    -- Pallet Town
}

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function setFlag(id)
  local a = F.sb1() + S.SaveBlock1.flags + id // 8
  F.w8(a, F.r8(a) | (1 << (id % 8)))
end
local function dexBit(base, n, on)
  local a, m = F.sb1() + base + (n - 1) // 8, 1 << ((n - 1) % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m))
end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end

local function decode(addr, max)
  local out = {}
  for i = 0, (max or 400) - 1 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c == 0x00 or c == 0xFE or c == 0xFA or c == 0xFB then out[#out + 1] = " "
    elseif c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c >= 0xA1 and c <= 0xAA then out[#out + 1] = string.char(48 + c - 0xA1)
    elseif c == 0xAB then out[#out + 1] = "!"
    elseif c == 0xAD then out[#out + 1] = "."
    elseif c == 0xB4 then out[#out + 1] = "'"
    elseif c == 0xB8 then out[#out + 1] = ","
    else out[#out + 1] = "?" end
  end
  return (table.concat(out):gsub("%s+", " "))
end

local function matchCallMenu()
  local res = F.r32(S.gPokenavResources)
  if res < 0x02000000 or res >= 0x02040000 then return nil end
  local p = F.r32(res + 16 + SUBSTRUCT_MATCH_CALL_MAIN * 4)
  if p < 0x02000000 or p >= 0x02040000 then return nil end
  return p
end
local function listReady()
  local p = matchCallMenu()
  return p and F.r32(p + MC.initFinished) ~= 0 and (F.r32(p + MC.callback) & ~1) == (S.CB2_HandleMatchCallInput & ~1)
end

local function openMatchCall(tag)
  for _ = 1, 10 do if hasControl() then break end F.press("B", 2); F.idle(20) end
  F.press("Start", 2); F.idle(60)
  if not F.check(tag .. ": the Start menu offers the PokeNav", F.selectStartIcon(USM_ICO_POKENAV)) then return false end
  F.press("A", 2); F.idle(240)
  F.press("Down", 2); F.idle(20); F.press("Down", 2); F.idle(20)
  F.press("A", 2)
  for _ = 1, 300 do if listReady() then break end F.idle(1) end
  F.idle(60)
  return F.check(tag .. ": the Match Call list opened", listReady(), where())
end

-- Call each contact top to bottom and return Birch's call text.
local function callBirch(tag)
  local p = matchCallMenu()
  local n = F.r16(p + MC.numRegistered)
  local birch
  for i = 0, n - 1 do
    F.w8(S.gStringVar4, 0xFF)
    F.press("A", 2); F.idle(30)
    F.press("A", 2)
    for t = 1, 900 do
      if F.r8(S.gStringVar4) ~= 0xFF then break end
      if t % 40 == 0 then F.press("A", 2) else F.idle(1) end
    end
    local text = decode(S.gStringVar4)
    F.idle(60)
    F.L(string.format("  %s #%d: %s", tag, i, text))
    if text:find("POK.DEX", 1) and text:find("seen", 1, true) then birch = text; F.shot(tag .. "_birch") end
    for _ = 1, 60 do
      if listReady() then break end
      F.press("A", 2); F.idle(40)
    end
    F.press("Down", 2); F.idle(30)
  end
  return birch
end

local function closePokenav(tag)
  for _ = 1, 10 do if F.ow() then break end F.press("B", 2); F.idle(90) end
  for _ = 1, 10 do if F.ensureFree() then break end F.press("B", 2); F.idle(20) end
  F.check(tag .. ": back on the field and walkable", F.ow() and F.ensureFree(), where())
end

F.run(function()
  assert(F.boot(100), "boot")
  for _, id in ipairs({ FLAG_SYS_POKEMON_GET, FLAG_SYS_POKEDEX_GET, FLAG_SYS_POKENAV_GET,
                        FLAG_ADDED_MATCH_CALL_TO_POKENAV, FLAG_ENABLE_MOM_MATCH_CALL,
                        FLAG_ENABLE_PROF_BIRCH_MATCH_CALL }) do setFlag(id) end
  for n = 1, 1025 do
    local on = n ~= NATIONAL_DEX_JIRACHI and n ~= NATIONAL_DEX_DEOXYS
    dexBit(S.SaveBlock1.dexSeen, n, on); dexBit(S.SaveBlock1.dexCaught, n, on)
  end

  local said = {}
  for _, stop in ipairs(STOPS) do
    F.L("== " .. stop.tag)
    local w = stop.warp
    if F.check(stop.tag .. ": warped in", F.warpTo(w[1], w[2], w[3], w[4], w[5], w[6], 0, 0, 0,
        stop.grp, stop.map, stop.tag)) then
      for _ = 1, 30 do if hasControl() then break end F.press("B", 2); F.idle(30) end
      if openMatchCall(stop.tag) then
        said[stop.tag] = callBirch(stop.tag)
        F.check(stop.tag .. ": PROF. BIRCH answered with a Pokedex rating", said[stop.tag] ~= nil)
        closePokenav(stop.tag)
      end
    end
  end

  local hoenn = said.hoenn or ""
  F.check("hoenn: a complete Hoenn dex is called complete", hoenn:find("is complete!", 1, true) ~= nil, hoenn)
  for _, r in ipairs({ "johto", "kanto" }) do
    F.check(r .. ": Birch rates the same Hoenn dex the same way as in Hoenn", said[r] == said.hoenn,
      tostring(said[r]))
  end
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)

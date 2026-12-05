-- Every gym's statue, read after that gym's badge is won.
--
-- The post-win ("certified") statue plaque names the gym's own town and its Leader. Hoenn and
-- Johto spell the settlement out ("RUSTBORO CITY POKeMON GYM"), Kanto uses FRLG's bare form
-- ("PEWTER POKeMON GYM" + "LEADER: BROCK"). The oracle is the game's own name for the place:
-- src/data/region_map/region_map_entries.h and src/regional_centers.c both call Whitney's town
-- GOLDENROD CITY, and so do the Route 34 sign, the gym guide and the pre-win plaque in the same
-- room, so a plaque that calls it a TOWN is wrong wherever it came from.
--
-- Debug setup only reaches the scene: the badge / gym-defeated flag each statue branches on is
-- written, then the plaque is read with real input (walk up to it, press A) and the text is read
-- out of gStringVar4, where the field message system expands it.
--
-- PW_GYM=<substring> runs one gym.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "GymStatueCertifiedNames")

local HUB_GROUP = 100
local CONTEXT_SHUTDOWN = 2
local FLAG_BADGE01_GET = 0x94F
local FLAG_KANTO_BADGE_1 = 0xA4B
local JOHTO_BASE = 0x6000
local ONLY = os.getenv("PW_GYM")

-- name, group, map, statue route (from the entry warp), gating flag, settlement, leader
local GYMS = {
  { "rustboro",   11,  3, { { 2, 19 } },                              FLAG_BADGE01_GET + 0, "RUSTBORO CITY",   "ROXANNE" },
  { "dewford",     3,  3, { { 5, 25 }, { 4, 25 } },                   FLAG_BADGE01_GET + 1, "DEWFORD TOWN",    "BRAWLY" },
  { "mauville",   10,  0, { { 4, 19 }, { 3, 19 } },                   FLAG_BADGE01_GET + 2, "MAUVILLE CITY",   "WATTSON" },
  { "lavaridge",   4,  1, { { 13, 16 }, { 16, 16 } },                 FLAG_BADGE01_GET + 3, "LAVARIDGE TOWN",  "FLANNERY" },
  { "petalburg",   8,  1, { { 1, 111 } },                             FLAG_BADGE01_GET + 4, "PETALBURG CITY",  "NORMAN" },
  { "fortree",    12,  1, { { 15, 22 }, { 14, 22 } },                 FLAG_BADGE01_GET + 5, "FORTREE CITY",    "WINONA" },
  { "mossdeep",   14,  0, { { 4, 35 } },                              FLAG_BADGE01_GET + 6, "MOSSDEEP CITY",   "LIZA AND TATE" },
  { "sootopolis", 15,  0, { { 6, 25 } },                              FLAG_BADGE01_GET + 7, "SOOTOPOLIS CITY", "JUAN" },

  { "violet",     78,  0, { { 9, 18 }, { 6, 18 } },                   JOHTO_BASE + 0x02D,   "VIOLET CITY",     "FALKNER" },
  { "azalea",     81,  0, { { 11, 43 }, { 9, 43 } },                  JOHTO_BASE + 0x089,   "AZALEA TOWN",     "BUGSY" },
  { "goldenrod",  84, 13, { { 9, 21 }, { 11, 21 } },                  JOHTO_BASE + 0x0C4,   "GOLDENROD CITY",  "WHITNEY" },
  { "ecruteak",   86,  0, { { 10, 45 }, { 7, 45 } },                  JOHTO_BASE + 0x0EF,   "ECRUTEAK CITY",   "MORTY" },
  { "cianwood",   90,  0, { { 13, 15 } },                             JOHTO_BASE + 0x12C,   "CIANWOOD CITY",   "CHUCK" },
  { "olivine",    88,  1, { { 8, 19 }, { 11, 19 } },                  JOHTO_BASE + 0x12E,   "OLIVINE CITY",    "JASMINE" },
  { "mahogany",   92,  0, { { 12, 27 }, { 10, 27 } },                 JOHTO_BASE + 0x12D,   "MAHOGANY TOWN",   "PRYCE" },
  { "blackthorn", 94,  0, { { 20, 56 }, { 17, 56 } },                 JOHTO_BASE + 0x1B2,   "BLACKTHORN CITY", "CLAIR" },

  { "pewter",     40,  2, { { 5, 13 }, { 4, 13 } },                   FLAG_KANTO_BADGE_1 + 0, "PEWTER",    "BROCK" },
  { "cerulean",   41,  5, { { 6, 18 } },                              FLAG_KANTO_BADGE_1 + 1, "CERULEAN",  "MISTY" },
  { "vermilion",  43,  6, { { 4, 18 }, { 3, 18 } },                   FLAG_KANTO_BADGE_1 + 2, "VERMILION", "LT. SURGE" },
  { "celadon",    44, 16, { { 5, 17 }, { 4, 17 } },                   FLAG_KANTO_BADGE_1 + 3, "CELADON",   "ERIKA" },
  { "fuchsia",    45,  3, { { 6, 20 }, { 4, 20 } },                   FLAG_KANTO_BADGE_1 + 4, "FUCHSIA",   "KOGA" },
  { "saffron",    48,  3, { { 13, 21 }, { 12, 21 } },                 FLAG_KANTO_BADGE_1 + 5, "SAFFRON",   "SABRINA" },
  { "cinnabar",   46,  0, { { 24, 21 }, { 23, 21 } },                 FLAG_KANTO_BADGE_1 + 6, "CINNABAR",  "BLAINE" },
  { "viridian",   39,  1, { { 16, 21 }, { 15, 21 } },                 FLAG_KANTO_BADGE_1 + 7, "VIRIDIAN",  "GIOVANNI" },
}

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function setFlag(n)
  local a
  if n >= JOHTO_BASE then a = F.sb3() + S.SaveBlock3.johtoFlags + (n - JOHTO_BASE) // 8; n = n - JOHTO_BASE
  else a = F.sb1() + S.SaveBlock1.flags + n // 8 end
  F.w8(a, F.r8(a) | (1 << (n % 8)))
end

local function decode(addr, max)
  local out = {}
  for i = 0, (max or 400) - 1 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c == 0x00 then out[#out + 1] = " "
    elseif c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c >= 0xA1 and c <= 0xAA then out[#out + 1] = string.char(48 + c - 0xA1)
    elseif c == 0xAB then out[#out + 1] = "!"
    elseif c == 0xAC then out[#out + 1] = "?"
    elseif c == 0xAD then out[#out + 1] = "."
    elseif c == 0xAE then out[#out + 1] = "-"
    elseif c == 0xB8 then out[#out + 1] = ","
    elseif c == 0xB4 then out[#out + 1] = "'"
    elseif c == 0xFE or c == 0xFA or c == 0xFB then out[#out + 1] = "|"
    else out[#out + 1] = "?" end
  end
  return table.concat(out)
end

local function readPlaque(tag)
  local seen, best = {}, ""
  for i = 1, 900 do
    if i % 8 == 0 and F.reportCrash(tag) then break end
    local t = decode(S.gStringVar4)
    if not seen[t] then
      seen[t] = true
      if t:find("CERTIFIED", 1, true) or t:find("WINNING TRAINERS", 1, true) then best = t end
      F.L("  " .. tag .. ": " .. t)
    end
    if best ~= "" then break end
    joypad.set(i % 50 < 2 and { A = true } or {})
    emu.frameadvance()
  end
  joypad.set({})
  return best
end

local function backToControl()
  for _ = 1, 100 do
    if hasControl() then return true end
    F.press("B", 2); F.idle(20)
  end
  return hasControl()
end

local function digits(n) return n // 100, (n // 10) % 10, n % 10 end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  instantText()
  for _, g in ipairs(GYMS) do setFlag(g[5]) end

  for _, g in ipairs(GYMS) do
    local name, grp, map, route, _, town, leader = g[1], g[2], g[3], g[4], g[5], g[6], g[7]
    if not ONLY or name:find(ONLY, 1, true) then
      F.L("== " .. name)
      local a, b, c = digits(grp); local d, e, f = digits(map)
      if F.check(name .. ": warp to the gym", F.warpTo(a, b, c, d, e, f, 0, 0, 0, grp, map, name)) then
        instantText()
        F.check(name .. ": walk to the statue", F.route(route, name .. "_statue"), where())
        F.face("Up")
        F.press("A", 2)
        local text = readPlaque(name)
        F.idle(20); F.shot(name .. "_statue")
        F.check(name .. ": the certified plaque was read", text ~= "", where())
        F.check(name .. ": the plaque names " .. town, text:find(town .. " POK", 1, true) ~= nil, text)
        F.check(name .. ": the plaque names " .. leader, text:find(leader, 1, true) ~= nil, text)
        backToControl()
      end
    end
  end
  F.check("no crash", not F.crashScreen())
  F.finish()
end)

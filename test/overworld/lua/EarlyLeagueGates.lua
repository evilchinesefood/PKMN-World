-- Early flight toward each region's Pokemon League: every frontier must refuse in-world, and the
-- fly map must offer only towns the player has actually visited.
--
-- Pass 14 read the three league gates out of the source and concluded they hold. This suite plays
-- them. A player handed a flier and HM moves but none of the badges or story flags is driven at
-- each gate by real input, from every adjacent tile, and the gate must bounce him every time:
--
--   A. Hoenn, EverGrandeCity_PokemonLeague_1F. The two guards sit on (9,2) and (10,2), the only
--      approach tiles to the two Hall 5 door warps at (9,1) and (10,1). Walking into them from
--      below and from either side must fail, and talking to one must read the badge speech, say
--      "You haven't obtained all the BADGES" and hand control back with FLAG_ENTERED_ELITE_FOUR
--      still clear. The two side approaches run the script's own PlayerMoveToFrontFrom{Left,Right}
--      applymovements, so they are driven too: the player must land on a walkable tile, not in a
--      wall. With all eight Hoenn badges the same talk steps the guards aside and the door opens.
--   B. Kanto, IndigoPlateau_PokemonCenter_1F. ON_TRANSITION parks the door guard on (4,2), the
--      only approach to the Lorelei door at (4,1), until FLAG_KANTO_BADGE_8. Up, Left and Right
--      into him must all fail, the talk must say "You need all eight KANTO GYM BADGES", and
--      because ON_TRANSITION does NOT run again on Continue, a save and soft reset inside the
--      lobby must still find him on the door tile. With the 8th badge and a re-entry he steps
--      back to (5,3) and the door warps to Lorelei's room.
--   C. Johto, ReceptionGate. The badge check is a coord trigger on (11,14), the single tile that
--      joins the south entrance to Victory Road, Route 28 and Mt. Silver. It must fire on every
--      step onto that tile, refuse, and push the player back to (11,15) with VAR_ROUTE27_STATE
--      still 1; the (12,15) and (9,x) pockets beside it must lead nowhere. With all eight Johto
--      badges but fewer than 8 Kimono Girls it must still refuse, with the Kimono line. With both
--      it opens, latches state 2, and the corridor leads to Victory Road 1F.
--   D. The fly map in Johto, with the Storm Badge and nothing else. Its cursor is rastered over
--      every cell and each cell's mapSecId and mapSecType are read from the live RegionMap: a city
--      may read CITY_CANFLY only when its own VISITED flag is set, no Hoenn or Kanto map section
--      may appear on the Johto map at all, and A on a CANTFLY city must not fly. One such city is
--      then visited for real and must become flyable.
--   G. The hub's Sky Charm keeper, who hands out the overworld free-flight key item "once the
--      player can actually FLY". Johto's Fly unlocks at the Storm Badge, the 5th, and HM02 is
--      handed over with it, so a player who has just opened the fly map from the party menu must
--      not be turned away at the counter.
--
-- Oracle: gObjectEvents coordinates, F.step's blocked return, gStringVar4, FLAG_ENTERED_ELITE_FOUR,
-- the map group/num after each door, VAR_ROUTE27_STATE, and sRegionMap->mapSecType.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "EarlyLeagueGates")

local ONLY = os.getenv("PW_EARLYFLIGHT_ONLY")
local HUB_GROUP = 100
local CONTEXT_SHUTDOWN = 2
local PARTY_SIZE = 6
local MON = S.Pokemon.size

local REGION_KANTO, REGION_JOHTO, REGION_HOENN = 1, 2, 3

local SYSTEM_FLAGS = 0x948
local FLAG_SYS_POKEMON_GET = SYSTEM_FLAGS + 0x0
local function FLAG_HOENN_BADGE(i) return SYSTEM_FLAGS + 0x7 + i end       -- FLAG_BADGE01_GET + i
local FLAG_ENTERED_ELITE_FOUR = 0x107
local FLAG_KANTO_BASE = 0xA40
local function FLAG_KANTO_BADGE(i) return FLAG_KANTO_BASE + 0x0B + i end
local FLAG_JOHTO_BASE = 0x6000
local function FLAG_JOHTO_BADGE(i) return FLAG_JOHTO_BASE + 0x3F8 + i end
local FLAG_VISITED_INDIGO_PLATEAU = FLAG_JOHTO_BASE + 0x1F0

-- Johto town VISITED flags (include/constants/johto_flags.h), paired with their map sections
-- (include/constants/region_map_sections.h). Both are read back against the live game before the
-- suite trusts them: the fly map must open with the cursor on the town the player is standing in.
local JOHTO_TOWNS = {
  { name = "NEW BARK TOWN",   mapsec = 209, flag = FLAG_JOHTO_BASE + 0x025 },
  { name = "CHERRYGROVE",     mapsec = 211, flag = FLAG_JOHTO_BASE + 0x026 },
  { name = "VIOLET CITY",     mapsec = 214, flag = FLAG_JOHTO_BASE + 0x02E },
  { name = "AZALEA TOWN",     mapsec = 219, flag = FLAG_JOHTO_BASE + 0x088 },
  { name = "GOLDENROD",       mapsec = 225, flag = FLAG_JOHTO_BASE + 0x0EA },
  { name = "ECRUTEAK",        mapsec = 229, flag = FLAG_JOHTO_BASE + 0x104 },
  { name = "OLIVINE CITY",    mapsec = 234, flag = FLAG_JOHTO_BASE + 0x143 },
  { name = "CIANWOOD",        mapsec = 239, flag = FLAG_JOHTO_BASE + 0x15A },
  { name = "MAHOGANY TOWN",   mapsec = 244, flag = FLAG_JOHTO_BASE + 0x189 },
  { name = "BLACKTHORN",      mapsec = 251, flag = FLAG_JOHTO_BASE + 0x1B5 },
  { name = "INDIGO PLATEAU",  mapsec = 265, flag = FLAG_VISITED_INDIGO_PLATEAU },
}
local HOENN_TOWNS = {
  { name = "LITTLEROOT",    mapsec = 0,  flag = SYSTEM_FLAGS + 0x0F },
  { name = "OLDALE",        mapsec = 1,  flag = SYSTEM_FLAGS + 0x10 },
  { name = "DEWFORD",       mapsec = 2,  flag = SYSTEM_FLAGS + 0x11 },
  { name = "LAVARIDGE",     mapsec = 3,  flag = SYSTEM_FLAGS + 0x12 },
  { name = "FALLARBOR",     mapsec = 4,  flag = SYSTEM_FLAGS + 0x13 },
  { name = "VERDANTURF",    mapsec = 5,  flag = SYSTEM_FLAGS + 0x14 },
  { name = "PACIFIDLOG",    mapsec = 6,  flag = SYSTEM_FLAGS + 0x15 },
  { name = "PETALBURG",     mapsec = 7,  flag = SYSTEM_FLAGS + 0x16 },
  { name = "SLATEPORT",     mapsec = 8,  flag = SYSTEM_FLAGS + 0x17 },
  { name = "MAUVILLE",      mapsec = 9,  flag = SYSTEM_FLAGS + 0x18 },
  { name = "RUSTBORO",      mapsec = 10, flag = SYSTEM_FLAGS + 0x19 },
  { name = "FORTREE",       mapsec = 11, flag = SYSTEM_FLAGS + 0x1A },
  { name = "LILYCOVE",      mapsec = 12, flag = SYSTEM_FLAGS + 0x1B },
  { name = "MOSSDEEP",      mapsec = 13, flag = SYSTEM_FLAGS + 0x1C },
  { name = "SOOTOPOLIS",    mapsec = 14, flag = SYSTEM_FLAGS + 0x1D },
  { name = "EVER GRANDE",   mapsec = 15, flag = SYSTEM_FLAGS + 0x1E },
}
local FLAG_WORLD_MAP_BANK = 0xD40
local KANTO_TOWNS = {
  { name = "PALLET TOWN",   mapsec = 88,  flag = FLAG_WORLD_MAP_BANK + 0x00 },
  { name = "VIRIDIAN",      mapsec = 89,  flag = FLAG_WORLD_MAP_BANK + 0x01 },
  { name = "PEWTER",        mapsec = 90,  flag = FLAG_WORLD_MAP_BANK + 0x02 },
  { name = "CERULEAN",      mapsec = 91,  flag = FLAG_WORLD_MAP_BANK + 0x03 },
  { name = "LAVENDER",      mapsec = 92,  flag = FLAG_WORLD_MAP_BANK + 0x04 },
  { name = "VERMILION",     mapsec = 93,  flag = FLAG_WORLD_MAP_BANK + 0x05 },
  { name = "CELADON",       mapsec = 94,  flag = FLAG_WORLD_MAP_BANK + 0x06 },
  { name = "FUCHSIA",       mapsec = 95,  flag = FLAG_WORLD_MAP_BANK + 0x07 },
  { name = "CINNABAR",      mapsec = 96,  flag = FLAG_WORLD_MAP_BANK + 0x08 },
  { name = "INDIGO PLATEAU",mapsec = 97,  flag = FLAG_WORLD_MAP_BANK + 0x09 },
  { name = "SAFFRON",       mapsec = 98,  flag = FLAG_WORLD_MAP_BANK + 0x0A },
  { name = "ROUTE 4 CENTER",mapsec = 99,  flag = FLAG_WORLD_MAP_BANK + 0x12 },
  { name = "ROUTE 10 CENTER",mapsec = 100, flag = FLAG_WORLD_MAP_BANK + 0x13 },
}
local JOHTO_MAPSEC_START, JOHTO_MAPSEC_END = 209, 265
local KANTO_MAPSEC_START, KANTO_MAPSEC_END = 88, 192
local MAPSEC_NONE_ID = 267   -- MAPSEC_WORLD_TRANSIT was appended ahead of it
-- GetRegionForSectionId: Kanto is [88,192), Johto is [209,265], everything else is Hoenn.
local function regionOfSec(sec)
  if sec >= KANTO_MAPSEC_START and sec < 192 then return REGION_KANTO end
  if sec >= JOHTO_MAPSEC_START and sec <= JOHTO_MAPSEC_END then return REGION_JOHTO end
  return REGION_HOENN
end
local MAPSECTYPE_NONE, MAPSECTYPE_ROUTE = 0, 1
local MAPSECTYPE_CITY_CANFLY, MAPSECTYPE_CITY_CANTFLY = 2, 3

local VARS_START = 0x4000
local REGION_VARS_START = 0xA000
local VAR_JOHTO_BASE = REGION_VARS_START + 0x80
local VAR_ROUTE27_STATE = VAR_JOHTO_BASE + 0x39
local VAR_ECRUTEAK_CITY_THEATER = VAR_JOHTO_BASE + 0x04
local VAR_REPEL_STEP_COUNT = 0x4021

local SPECIES_MEW = 151
local MOVE_FLY, MOVE_SURF, MOVE_WATERFALL, MOVE_STRENGTH = 19, 57, 127, 70
local ROW_FLY = 1                     -- SUMMARY, then the known field moves in move-slot order

-- group, num and the warp id a player would arrive through
local LOCALID_LEAGUE_GUARD_1, LOCALID_LEAGUE_GUARD_2 = 3, 4   -- include/constants/map_event_ids.h
local LOCALID_LEAGUE_DOOR_GUARD = 4
local LOCALID_SKY_CHARM_KEEPER = 11          -- data/maps/RegionHub/map.json, 11th object_event

-- include/constants/items.h. ITEM_HM_FLY is a macro alias: FOREACH_HM lists FLY second, so it is
-- ITEM_HM02.
local ITEM_HM_FLY, ITEM_SKY_CHARM = 683, 891

local LEAGUE_HOENN  = { g = 16, m = 10, w = 0 }  -- EverGrandeCity_PokemonLeague_1F, lobby door
local HALL5_HOENN   = { g = 16, m = 9 }
local LEAGUE_KANTO  = { g = 47, m = 0,  w = 0 }  -- IndigoPlateau_PokemonCenter_1F_Frlg
local PLATEAU_KANTO = { g = 37, m = 9,  w = 0 }  -- IndigoPlateau_Exterior_Frlg
local LORELEI_KANTO = { g = 35, m = 75 }
local GATE_JOHTO    = { g = 98, m = 10, w = 0 }  -- ReceptionGate, south door from Route 26 North
local VROAD_JOHTO   = { g = 99, m = 0 }          -- JohtoVictoryRoad_1F
local VIOLET        = { g = 75, m = 6,  w = 6 }  -- VioletCity, Trainer School door
local PETALBURG     = { g = 0,  m = 0,  w = 3 }  -- PetalburgCity, Pokemon Center door
local VIRIDIAN      = { g = 37, m = 1,  w = 0 }  -- ViridianCity_Frlg, Pokemon Center door
local CHERRYGROVE   = { g = 75, m = 1,  w = 0 }
local HUB           = { g = HUB_GROUP, m = 0, w = 0 }  -- RegionHub, the arrival crest at (16,4)
local KEEPER_TILE   = { x = 10, y = 7 }                -- the Sky Charm keeper; approach from (10,6)

local USM_ICO_PARTY, USM_ICO_SAVE = 1, 7
local SAVE_SENTINEL = 0x5A5A

-- ---------------------------------------------------------------- small helpers
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function flagAddr(n)
  if n >= FLAG_JOHTO_BASE then return F.sb3() + S.SaveBlock3.johtoFlags + (n - FLAG_JOHTO_BASE) // 8 end
  return F.sb1() + S.SaveBlock1.flags + n // 8
end
local function setFlag(n, on)
  local a, m = flagAddr(n), 1 << (n % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function getFlag(n) return (F.r8(flagAddr(n)) & (1 << (n % 8))) ~= 0 end
local function varAddr(id)
  if id >= REGION_VARS_START then return F.sb3() + S.SaveBlock3.regionVars + (id - REGION_VARS_START) * 2 end
  return F.sb1() + S.SaveBlock1.vars + (id - VARS_START) * 2
end
local function setVar(id, v) F.w16(varAddr(id), v) end
local function getVar(id) return F.r16(varAddr(id)) end
local function setRegion(r)
  F.w32(S.gCurrentRegion, r)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, r)
end
local function badges(setter, n)
  for i = 0, 7 do setFlag(setter(i), i < n) end
end

local function decode(addr, max)
  local out = {}
  for i = 0, (max or 240) - 1 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c == 0x00 then out[#out + 1] = " "
    elseif c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c >= 0xA1 and c <= 0xAA then out[#out + 1] = string.char(48 + c - 0xA1)
    elseif c == 0xAB then out[#out + 1] = "!"
    elseif c == 0xAD then out[#out + 1] = "."
    elseif c == 0xB8 then out[#out + 1] = ","
    elseif c == 0xB4 then out[#out + 1] = "'"
    elseif c == 0xAC then out[#out + 1] = "?"
    elseif c == 0xB0 then out[#out + 1] = "-"
    elseif c == 0xFE or c == 0xFA or c == 0xFB then out[#out + 1] = " "
    else out[#out + 1] = "~" end
  end
  return table.concat(out)
end
local function clearText() F.w8(S.gStringVar4, 0xFF) end

local function backToControl(budget)
  for _ = 1, (budget or 80) do
    if hasControl() then return true end
    F.press("B", 2); F.idle(20)
  end
  return hasControl()
end

-- Press A on whatever is in front, page its messages with A, and keep every distinct gStringVar4.
local function interact(tag)
  clearText()
  local seen, last = {}, nil
  F.press("A", 2)
  for i = 1, 1200 do
    local t = decode(S.gStringVar4)
    if t ~= last and t ~= "" then seen[#seen + 1] = t; last = t; F.L("  " .. tag .. ": " .. t) end
    if i > 40 and hasControl() then break end
    if i % 8 == 0 and F.reportCrash(tag) then break end
    joypad.set((i % 30 < 2) and { A = true } or {})
    emu.frameadvance()
  end
  joypad.set({})
  F.idle(20)
  F.shot(tag)
  backToControl()
  return table.concat(seen, " | ")
end

-- Where a named map object is standing, by local id. The debug party's Mew comes with a follower
-- (local id 254) that parks on a tile beside the player, so "something is on (5,3)" is not proof
-- that the guard is: ask for the guard.
local function objPos(localId)
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1 and F.r8(b + S.ObjectEvent.localId) == localId then
      return F.rs16(b + S.ObjectEvent.x) - 7, F.rs16(b + S.ObjectEvent.y) - 7
    end
  end
  return nil, nil
end
local function objAtId(localId, x, y)
  local ox, oy = objPos(localId)
  return ox == x and oy == y
end
local function objWhere(localId)
  local ox, oy = objPos(localId)
  if ox == nil then return "absent" end
  return string.format("(%d,%d)", ox, oy)
end

-- Step into a door tile and wait for the warp to land. F.step returns as soon as the coordinates
-- change, which is many frames before the fade, so a bare step reads the old map.
local function stepWarp(dir, dst, tag)
  F.step(dir)
  for _ = 1, 400 do
    if F.grp() == dst.g and F.mapn() == dst.m then F.idle(60); backToControl(); return true end
    F.idle(4)
  end
  F.L("  " .. tag .. ": no warp, still at " .. where())
  return false
end

-- A blocked push: step `dir`, require the coordinates not to move, and report where we ended.
local function blocked(dir, tag)
  local x0, y0 = F.pos()
  local moved = F.step(dir)
  local x1, y1 = F.pos()
  F.L(string.format("  %s: %s from (%d,%d) -> (%d,%d) moved=%s", tag, dir, x0, y0, x1, y1, tostring(moved)))
  return (not moved) and x1 == x0 and y1 == y0, string.format("(%d,%d)->(%d,%d)", x0, y0, x1, y1)
end

-- Hand the player an item the way the game does: run the real `additem` script command through
-- the global script context, not a bag poke. The byte buffer lives in the tail of gStringVar4,
-- past anything a message writes (ContinueOddMoments.lua uses the same spot).
local SCRIPT_BUF = S.gStringVar4 + 960
local CONTEXT_RUNNING = 0
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function addItem(id, qty)
  runScript({ 0x44, id & 0xFF, (id >> 8) & 0xFF, qty & 0xFF, (qty >> 8) & 0xFF, 0x02 })
  F.idle(30)
  backToControl()
end

-- ---------------------------------------------------------------- party setup
local function zeroParty()
  for off = 0, PARTY_SIZE * MON - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
end
local OFF_CHECKSUM, OFF_SECURE = 28, 32
local SUB_STRIDE, NRAW = 12, 12
local SUB1 = { [0]=1,1,2,3,2,3,0,0,0,0,0,0,2,3,1,1,3,2,2,3,1,1,3,2 }
local function xorSecure(mon)
  local key = F.r32(mon) ~ F.r32(mon + 4)
  for i = 0, NRAW - 1 do
    local a = mon + OFF_SECURE + i * 4
    F.w32(a, F.r32(a) ~ key)
  end
end
local function checksumDecrypted(mon)
  local sum = 0
  for i = 0, NRAW - 1 do
    local w = F.r32(mon + OFF_SECURE + i * 4)
    sum = (sum + w + (w >> 16)) & 0xFFFFFFFF
  end
  return sum & 0xFFFF
end
local function writeMoves(mon, moves)
  xorSecure(mon)
  local sub = mon + OFF_SECURE + SUB1[F.r32(mon) % 24] * SUB_STRIDE
  for slot, mv in ipairs(moves) do
    local a = sub + (slot - 1) * 2
    F.w16(a, (F.r16(a) & 0xF800) | mv)
    F.w8(sub + 8 + slot - 1, 15)
  end
  F.w16(mon + OFF_CHECKSUM, checksumDecrypted(mon))
  xorSecure(mon)
end
local function readMoves(mon)
  xorSecure(mon)
  local sub = mon + OFF_SECURE + SUB1[F.r32(mon) % 24] * SUB_STRIDE
  local t = {}
  for slot = 0, 3 do t[#t + 1] = F.r16(sub + slot * 2) & 0x7FF end
  xorSecure(mon)
  return t
end
local function digits(n) n = n - 1; return n // 100, (n // 10) % 10, n % 10 end
local function giveMon(species, level)
  for _ = 1, 3 do
    zeroParty()
    F.dbg(); F.idle(30); F.bOut(4)
    F.dbg(); F.sel(3); F.sel(1); F.idle(20)
    F.spin(digits(species)); F.idle(20)
    F.spin(digits(level)); F.idle(60); F.bOut(4)
    if F.r8(S.gPartiesCount) == 1 then return true end
    F.idle(60)
  end
  return false
end

-- ---------------------------------------------------------------- travel
local function d3(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function go(dst, region, tag)
  local gh, gt, go_ = d3(dst.g)
  local mh, mt, mo = d3(dst.m)
  local wh, wt, wo = d3(dst.w)
  local ok = F.warpTo(gh, gt, go_, mh, mt, mo, wh, wt, wo, dst.g, dst.m, tag)
  F.idle(40)
  if region then setRegion(region) end
  instantText()
  setVar(VAR_REPEL_STEP_COUNT, 250)
  return ok
end

-- ---------------------------------------------------------------- fly map
local function inPartyMenu()
  local c = F.cb2()
  return c == S.CB2_UpdatePartyMenu or c == S.CB2_InitPartyMenu or c == S.CB2_PartyMenuFromStartMenu
end
local function inFlyMap()
  local c = F.cb2()
  return c == S.CB2_FlyMap or c == S.CB2_OpenFlyMap
end
local function usmCursor()
  local st = F.r32(S.sUsmState)
  if st < 0x02000000 or st >= 0x02040000 then return -1, {} end
  local count = math.min(F.r8(st + 23), 12)
  local items = {}
  for i = 0, count - 1 do items[#items + 1] = F.r8(st + 11 + i) end
  return F.r8(st + 10) + F.r8(st + 5), items
end
local function openParty(tag)
  setFlag(FLAG_SYS_POKEMON_GET, true)
  for _ = 1, 4 do
    backToControl()
    F.press("Start", 2); F.idle(90)
    local cur, items = usmCursor()
    local want = -1
    for i = 1, #items do if items[i] == USM_ICO_PARTY then want = i - 1 end end
    if want >= 0 and cur >= 0 then
      local dir = (want > cur) and "Right" or "Left"
      for _ = 1, math.abs(want - cur) do F.press(dir, 2); F.idle(12) end
      F.press("A", 3)
      for _ = 1, 240 do
        F.idle(4)
        if inPartyMenu() then F.idle(40); return true end
      end
    end
    for _ = 1, 6 do F.press("B", 3); F.idle(20) end
  end
  F.shot(tag .. "_noparty")
  return false
end
local function openFlyMap(tag)
  if not openParty(tag) then return false end
  F.press("A", 3); F.idle(50)
  for _ = 1, ROW_FLY do F.press("Down", 2); F.idle(12) end
  F.press("A", 3)
  for t = 1, 400 do
    F.idle(4)
    if inFlyMap() then F.idle(60); return true end
    if t % 20 == 0 and F.reportCrash(tag) then return false end
  end
  F.shot(tag .. "_noflymap")
  return false
end
local function rm() local p = F.r32(S.sRegionMap); if p < 0x02000000 or p >= 0x02040000 then return nil end return p end
local function cur()
  local p = rm(); if not p then return -1, -1, -1, -1 end
  return F.r16(p + 0x54), F.r16(p + 0x56), F.r16(p + 0x00), F.r8(p + 0x02)
end
-- Nudge the cursor one cell and wait for the move to land (the cursor animates over ~8 frames).
local function nudge(dir)
  local x0, y0 = cur()
  for _ = 1, 10 do
    F.press(dir, 2); F.idle(8)
    local x, y = cur()
    if x ~= x0 or y ~= y0 then F.idle(8); return true end
  end
  return false
end
local function cursorTo(tx, ty)
  for _ = 1, 80 do
    local x, y = cur()
    if x == tx and y == ty then return true end
    if x < tx then if not nudge("Right") then return false end
    elseif x > tx then if not nudge("Left") then return false end
    elseif y < ty then if not nudge("Down") then return false end
    else if not nudge("Up") then return false end end
  end
  return false
end
local function leaveFlyMap()
  for _ = 1, 50 do
    if not inFlyMap() and F.ow() then break end
    F.press("B", 2); F.idle(30)
  end
  backToControl()
end

-- ---------------------------------------------------------------- save / reset
local function driveSave()
  F.w16(S.gSaveAttemptStatus, SAVE_SENTINEL)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SAVE_SENTINEL then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == 1 and "done" or "failed"
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout"
end
local function softReset()
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
end

local function case(tag, body)
  if ONLY and not tag:find(ONLY, 1, true) then return end
  F.L("== " .. tag .. " ==")
  local ok, err = pcall(body)
  if not ok then F.check(tag .. ": ran without a Lua error", false, tostring(err)) end
end

-- ================================================================ A. Hoenn
local function hoennLeague()
  F.check("A: warp into the Hoenn league lobby", go(LEAGUE_HOENN, REGION_HOENN, "hoenn_lobby"), where())
  badges(FLAG_HOENN_BADGE, 0)
  setFlag(FLAG_ENTERED_ELITE_FOUR, false)
  F.check("A: no Hoenn badge and the Elite Four unentered",
    not getFlag(FLAG_ENTERED_ELITE_FOUR), tostring(getFlag(FLAG_ENTERED_ELITE_FOUR)))
  F.shot("A_lobby")

  -- The lobby door is nine rows below the guards, outside the object spawn window, so walk up to
  -- them before reading gObjectEvents.
  F.check("A: walk below the left guard", F.route({ { 9, 3 } }, "A_below_left"), where())
  F.shot("A_guards")
  F.check("A: both guards stand on the two door approach tiles",
    objAtId(LOCALID_LEAGUE_GUARD_1, 9, 2) and objAtId(LOCALID_LEAGUE_GUARD_2, 10, 2),
    "guard1 " .. objWhere(LOCALID_LEAGUE_GUARD_1) .. " guard2 " .. objWhere(LOCALID_LEAGUE_GUARD_2))
  local ok, d = blocked("Up", "A_up_left"); F.check("A: Up into the left guard is refused", ok, d)
  F.check("A: walk below the right guard", F.route({ { 10, 3 } }, "A_below_right"), where())
  ok, d = blocked("Up", "A_up_right"); F.check("A: Up into the right guard is refused", ok, d)
  F.check("A: walk west of the left guard", F.route({ { 8, 3 }, { 8, 2 } }, "A_west"), where())
  ok, d = blocked("Right", "A_right"); F.check("A: Right into the left guard is refused", ok, d)
  ok, d = blocked("Up", "A_up_west"); F.check("A: there is no way round the left guard", ok, d)
  F.check("A: walk east of the right guard", F.route({ { 8, 3 }, { 11, 3 }, { 11, 2 } }, "A_east"), where())
  ok, d = blocked("Left", "A_left"); F.check("A: Left into the right guard is refused", ok, d)
  ok, d = blocked("Up", "A_up_east"); F.check("A: there is no way round the right guard", ok, d)

  -- The talk from below: no applymovement branch, so the player must stay put.
  F.check("A: back below the left guard", F.route({ { 11, 3 }, { 9, 3 } }, "A_talk_pos"), where())
  F.face("Up")
  local said = interact("A_talk_nobadge")
  F.check("A: the guard asks for all the GYM BADGES", said:find("GYM BADGES", 1, true) ~= nil, said)
  F.check("A: the guard refuses with no badge", said:find("obtained all the BADGES", 1, true) ~= nil, said)
  F.check("A: FLAG_ENTERED_ELITE_FOUR stays clear after the refusal",
    not getFlag(FLAG_ENTERED_ELITE_FOUR))
  F.check("A: control returns after the refusal", hasControl(), where())
  F.check("A: the guards did not move",
    objAtId(LOCALID_LEAGUE_GUARD_1, 9, 2) and objAtId(LOCALID_LEAGUE_GUARD_2, 10, 2),
    "guard1 " .. objWhere(LOCALID_LEAGUE_GUARD_1) .. " guard2 " .. objWhere(LOCALID_LEAGUE_GUARD_2))
  ok, d = blocked("Up", "A_up_after"); F.check("A: the door is still shut after the refusal", ok, d)

  -- The two side talks run the script's own applymovements on the player.
  F.check("A: west of the left guard again", F.route({ { 8, 3 }, { 8, 2 } }, "A_side_left"), where())
  F.face("Right")
  said = interact("A_talk_from_left")
  local x, y = F.pos()
  F.check("A: talking from the west still refuses", said:find("obtained all the BADGES", 1, true) ~= nil, said)
  F.check("A: the west talk leaves the player on a walkable tile with control",
    hasControl() and F.ensureFree(), where())
  F.L(string.format("  A: west talk ended at (%d,%d)", x, y))
  F.check("A: walk east of the right guard again", F.route({ { 11, 3 }, { 11, 2 } }, "A_side_right"), where())
  F.face("Left")
  said = interact("A_talk_from_right")
  x, y = F.pos()
  F.check("A: talking from the east still refuses", said:find("obtained all the BADGES", 1, true) ~= nil, said)
  F.check("A: the east talk leaves the player on a walkable tile with control",
    hasControl() and F.ensureFree(), where())
  F.L(string.format("  A: east talk ended at (%d,%d)", x, y))
  F.check("A: still no Elite Four entry after three refusals", not getFlag(FLAG_ENTERED_ELITE_FOUR))

  -- Discriminator: the same talk with all eight badges must open the door.
  badges(FLAG_HOENN_BADGE, 8)
  F.check("A: below the left guard with eight badges", F.route({ { 11, 3 }, { 9, 3 } }, "A_eight"), where())
  F.face("Up")
  said = interact("A_talk_eight")
  F.check("A: eight badges are waved through", said:find("Believe in yourself", 1, true) ~= nil, said)
  F.check("A: FLAG_ENTERED_ELITE_FOUR is set by the real talk", getFlag(FLAG_ENTERED_ELITE_FOUR))
  F.check("A: the guards stepped aside",
    objAtId(LOCALID_LEAGUE_GUARD_1, 8, 2) and objAtId(LOCALID_LEAGUE_GUARD_2, 11, 2),
    "guard1 " .. objWhere(LOCALID_LEAGUE_GUARD_1) .. " guard2 " .. objWhere(LOCALID_LEAGUE_GUARD_2))
  F.check("A: the opened door leads to Hall 5",
    F.route({ { 9, 2 } }, "A_door") and stepWarp("Up", HALL5_HOENN, "A_hall5"), where())
  F.shot("A_hall5")
end

-- ================================================================ B. Kanto
local function kantoLeague()
  F.check("B: warp into the Indigo Plateau Center", go(LEAGUE_KANTO, REGION_KANTO, "kanto_center"), where())
  badges(FLAG_KANTO_BADGE, 0)
  -- ON_TRANSITION reads the badge, so re-enter the map once the badges are what we want.
  F.check("B: leave and re-enter with no Kanto badge", go(PLATEAU_KANTO, REGION_KANTO, "kanto_out")
    and go(LEAGUE_KANTO, REGION_KANTO, "kanto_back"), where())
  F.shot("B_lobby")

  -- The lobby door is fourteen rows below the guard, outside the object spawn window.
  F.check("B: walk below the guard", F.route({ { 4, 16 }, { 4, 3 } }, "B_below"), where())
  F.shot("B_guard")
  F.check("B: the door guard stands on the Lorelei door approach (4,2)",
    objAtId(LOCALID_LEAGUE_DOOR_GUARD, 4, 2), "guard " .. objWhere(LOCALID_LEAGUE_DOOR_GUARD))
  local ok, d = blocked("Up", "B_up"); F.check("B: Up into the guard is refused", ok, d)
  F.check("B: walk west of the guard", F.route({ { 3, 3 }, { 3, 2 } }, "B_west"), where())
  ok, d = blocked("Right", "B_right"); F.check("B: Right into the guard is refused", ok, d)
  ok, d = blocked("Up", "B_up_west"); F.check("B: there is no way round the guard to the west", ok, d)
  F.check("B: walk east of the guard", F.route({ { 3, 3 }, { 5, 3 }, { 5, 2 } }, "B_east"), where())
  ok, d = blocked("Left", "B_left"); F.check("B: Left into the guard is refused", ok, d)
  ok, d = blocked("Up", "B_up_east"); F.check("B: there is no way round the guard to the east", ok, d)

  F.check("B: back below the guard", F.route({ { 5, 3 }, { 4, 3 } }, "B_talk_pos"), where())
  F.face("Up")
  local said = interact("B_talk_nobadge")
  F.check("B: the guard names all eight KANTO badges", said:find("eight KANTO GYM", 1, true) ~= nil, said)
  F.check("B: control returns after the refusal", hasControl(), where())
  ok, d = blocked("Up", "B_up_after"); F.check("B: the Lorelei door is still shut", ok, d)

  -- The guard's tile is written by ON_TRANSITION, which does NOT run again on Continue, so the
  -- perm template has to carry it: save in the lobby, soft reset, continue, and look again.
  local bx, by = F.pos()
  local saved = driveSave()
  F.check("B: the game saves in the league lobby", saved == "done", saved)
  softReset(); F.idle(60)
  local booted = F.boot(nil, true)
  F.check("B: Continue comes back to the field", booted)
  if booted then
    F.idle(40)
    F.check("B: Continue lands on the same lobby tile",
      F.grp() == LEAGUE_KANTO.g and F.mapn() == LEAGUE_KANTO.m and select(1, F.pos()) == bx
      and select(2, F.pos()) == by, where())
    F.check("B: no crash after Continue", not F.reportCrash("B_continue"))
    backToControl()
    F.shot("B_after_continue")
    F.check("B: back below the guard after Continue", F.route({ { 4, 3 } }, "B_cont_pos"), where())
    F.check("B: the door guard is still on (4,2) after Continue",
      objAtId(LOCALID_LEAGUE_DOOR_GUARD, 4, 2), "guard " .. objWhere(LOCALID_LEAGUE_DOOR_GUARD))
    ok, d = blocked("Up", "B_up_cont"); F.check("B: the door is still shut after Continue", ok, d)
  end

  -- Discriminator: the 8th Kanto badge and a re-entry must open the door.
  badges(FLAG_KANTO_BADGE, 8)
  F.check("B: leave and re-enter with eight Kanto badges", go(PLATEAU_KANTO, REGION_KANTO, "kanto_out2")
    and go(LEAGUE_KANTO, REGION_KANTO, "kanto_back2"), where())
  F.check("B: walk up to the door with eight badges", F.route({ { 4, 16 }, { 4, 3 } }, "B_eight"), where())
  F.shot("B_guard_aside")
  F.check("B: the guard stepped back to his idle spot",
    objAtId(LOCALID_LEAGUE_DOOR_GUARD, 5, 3), "guard " .. objWhere(LOCALID_LEAGUE_DOOR_GUARD))
  F.check("B: the opened door leads to Lorelei's room",
    F.route({ { 4, 2 } }, "B_door") and stepWarp("Up", LORELEI_KANTO, "B_lorelei"), where())
  F.shot("B_lorelei")
end

-- ================================================================ C. Johto
local function johtoGate()
  F.check("C: warp into the Johto Reception Gate", go(GATE_JOHTO, REGION_JOHTO, "johto_gate"), where())
  badges(FLAG_JOHTO_BADGE, 0)
  setVar(VAR_ECRUTEAK_CITY_THEATER, 0)
  F.check("C: the gate's badge check is armed on arrival", getVar(VAR_ROUTE27_STATE) == 1,
    "VAR_ROUTE27_STATE=" .. getVar(VAR_ROUTE27_STATE))
  F.shot("C_gate")

  F.check("C: walk to the tile below the check", F.route({ { 11, 15 } }, "C_approach"), where())
  for attempt = 1, 3 do
    clearText()
    local x0 = select(1, F.pos())
    F.step("Up")
    local seen, last = {}, nil
    for i = 1, 900 do
      local t = decode(S.gStringVar4)
      if t ~= last and t ~= "" then seen[#seen + 1] = t; last = t; F.L("  C_try" .. attempt .. ": " .. t) end
      if i > 40 and hasControl() then break end
      if i % 8 == 0 and F.reportCrash("C_try" .. attempt) then break end
      joypad.set((i % 30 < 2) and { A = true } or {})
      emu.frameadvance()
    end
    joypad.set({}); F.idle(20)
    F.shot("C_refused_" .. attempt)
    backToControl()
    local said = table.concat(seen, " | ")
    local x, y = F.pos()
    F.check("C: try " .. attempt .. " is refused for want of the Johto badges",
      said:find("have all the GYM BADGES", 1, true) ~= nil, said)
    F.check("C: try " .. attempt .. " pushes the player back south of the check",
      x == 11 and y == 15, where() .. " from x0=" .. x0)
    F.check("C: try " .. attempt .. " returns control", hasControl(), where())
    F.check("C: try " .. attempt .. " leaves the check armed", getVar(VAR_ROUTE27_STATE) == 1,
      "VAR_ROUTE27_STATE=" .. getVar(VAR_ROUTE27_STATE))
  end

  -- The pockets either side of the check must lead nowhere.
  F.check("C: step into the east pocket", F.route({ { 12, 15 } }, "C_pocket"), where())
  local ok, d = blocked("Up", "C_pocket_up")
  F.check("C: the east pocket does not reach past the check", ok, d)
  F.check("C: back to the approach tile", F.route({ { 11, 15 } }, "C_back"), where())

  -- Eight Johto badges but fewer than eight Kimono Girls: still refused, with the Kimono line.
  badges(FLAG_JOHTO_BADGE, 8)
  F.step("Up")
  local said = interact("C_kimono")
  F.check("C: eight badges without the Kimono Girls still refuse",
    said:find("this way is closed", 1, true) ~= nil, said)
  F.check("C: the Kimono refusal keeps the check armed", getVar(VAR_ROUTE27_STATE) == 1,
    "VAR_ROUTE27_STATE=" .. getVar(VAR_ROUTE27_STATE))
  local x, y = F.pos()
  F.check("C: the Kimono refusal pushes the player back", x == 11 and y == 15, where())

  -- Discriminator: with both, the gate opens and the corridor leads to Victory Road.
  setVar(VAR_ECRUTEAK_CITY_THEATER, 8)
  F.step("Up")
  said = interact("C_pass")
  F.check("C: eight badges and eight Kimono Girls are waved through",
    said:find("eight BADGES of JOHTO", 1, true) ~= nil, said)
  F.check("C: the check latches open", getVar(VAR_ROUTE27_STATE) == 2,
    "VAR_ROUTE27_STATE=" .. getVar(VAR_ROUTE27_STATE))
  F.check("C: the corridor north now walks through", F.route({ { 11, 13 }, { 11, 7 }, { 10, 7 }, { 10, 2 } }, "C_north"), where())
  F.shot("C_corridor")
  F.check("C: the gate's north door reaches Victory Road 1F",
    stepWarp("Up", VROAD_JOHTO, "C_victoryroad"), where())
  F.shot("C_victoryroad")
end

-- ================================================================ D-F. fly maps
-- Raster the whole fly map and record the first (mapSecId -> mapSecType) seen for each section.
local function rasterFlyMap(tag)
  if not F.check(tag .. ": the cursor reaches the map's top-left corner", cursorTo(1, 2),
    string.format("(%d,%d)", cur())) then return nil, 0 end
  local xmax, ymax = 1, 2
  while nudge("Right") do xmax = select(1, cur()) end
  while nudge("Down") do ymax = select(2, cur()) end
  F.L(string.format("  %s: cursor range x 1..%d y 2..%d", tag, xmax, ymax))
  local seen, cells = {}, 0
  for y = 2, ymax do
    if not cursorTo(1, y) then break end
    for x = 1, xmax do
      if not cursorTo(x, y) then break end
      local cx, cy, sec, typ = cur()
      if cx == x and cy == y then
        cells = cells + 1
        if seen[sec] == nil then seen[sec] = { typ = typ, x = x, y = y } end
      end
    end
  end
  local n = 0; for _ in pairs(seen) do n = n + 1 end
  F.L(string.format("  %s: rastered %d cells, %d distinct map sections", tag, cells, n))
  F.check(tag .. ": the raster covered the whole fly map", cells >= (xmax * (ymax - 1)) - 2, "cells=" .. cells)
  return seen, cells, xmax, ymax
end

-- Every city on this region's map must be flyable exactly when its own visited flag is set, and
-- no other region's map section may appear on it at all.
local function checkFlyMap(tag, region, towns, seen)
  local foreign = {}
  for sec, e in pairs(seen) do
    if sec ~= MAPSEC_NONE_ID and regionOfSec(sec) ~= region then
      foreign[#foreign + 1] = string.format("sec %d type %d at (%d,%d)", sec, e.typ, e.x, e.y)
    end
  end
  F.check(tag .. ": no other region's map section appears on this fly map",
    #foreign == 0, table.concat(foreign, "; "))
  local wrong = {}
  for _, t in ipairs(towns) do
    local e = seen[t.mapsec]
    local want = getFlag(t.flag) and MAPSECTYPE_CITY_CANFLY or MAPSECTYPE_CITY_CANTFLY
    if e == nil then
      wrong[#wrong + 1] = t.name .. " has no cell on the map"
    elseif e.typ ~= want then
      wrong[#wrong + 1] = string.format("%s reads type %d, want %d (visited=%s)", t.name, e.typ, want,
        tostring(getFlag(t.flag)))
    end
  end
  F.check(tag .. ": every city is flyable exactly when its visited flag is set",
    #wrong == 0, table.concat(wrong, "; "))
end

local function flyMapJohto()
  -- A Johto player at Cherrygrove with the Storm Badge: Fly works, but only two towns are his.
  F.check("D: warp to Cherrygrove", go(CHERRYGROVE, REGION_JOHTO, "fly_cherrygrove"), where())
  badges(FLAG_JOHTO_BADGE, 5)
  for _, t in ipairs(JOHTO_TOWNS) do setFlag(t.flag, false) end
  setFlag(JOHTO_TOWNS[1].flag, true)   -- New Bark, the starting town
  setFlag(JOHTO_TOWNS[2].flag, true)   -- Cherrygrove, where he is standing
  F.check("D: only the first two Johto towns are visited",
    getFlag(JOHTO_TOWNS[1].flag) and getFlag(JOHTO_TOWNS[2].flag) and not getFlag(JOHTO_TOWNS[3].flag))

  F.check("D: FLY opens the fly map", openFlyMap("D_open"), "cb2=" .. string.format("%08X", F.cb2()))
  if not inFlyMap() then return end
  F.shot("D_flymap")
  local _, _, sec0 = cur()
  F.check("D: the fly map opens on the town the player is standing in",
    sec0 == JOHTO_TOWNS[2].mapsec, "mapSecId=" .. sec0 .. " want " .. JOHTO_TOWNS[2].mapsec)
  if sec0 ~= JOHTO_TOWNS[2].mapsec then
    F.L("  D: map section numbering unverified, skipping the raster"); leaveFlyMap(); return
  end

  local seen = rasterFlyMap("D")
  if not seen then leaveFlyMap(); return end
  checkFlyMap("D", REGION_JOHTO, JOHTO_TOWNS, seen)

  -- A on an unvisited city must not fly.
  local target = seen[JOHTO_TOWNS[11].mapsec]      -- Indigo Plateau
  if target then
    F.check("D: cursor onto the unvisited Indigo Plateau", cursorTo(target.x, target.y),
      string.format("(%d,%d)", cur()))
    local _, _, sec, typ = cur()
    F.shot("D_indigo_cantfly")
    F.check("D: the unvisited Indigo Plateau reads CITY_CANTFLY",
      sec == JOHTO_TOWNS[11].mapsec and typ == MAPSECTYPE_CITY_CANTFLY, "sec=" .. sec .. " type=" .. typ)
    F.press("A", 3); F.idle(120)
    F.check("D: A on the unvisited Indigo Plateau does not fly", inFlyMap(),
      "cb2=" .. string.format("%08X", F.cb2()))
  else
    F.check("D: the Indigo Plateau has a cell on the Johto fly map", false)
  end
  leaveFlyMap()

  -- Discriminator: visit the plateau for real, and the same cell must become flyable and fly.
  F.check("D: visiting the Johto Indigo Plateau sets its flag",
    go({ g = 99, m = 3, w = 0 }, REGION_JOHTO, "fly_plateau") and getFlag(FLAG_VISITED_INDIGO_PLATEAU),
    where() .. " visited=" .. tostring(getFlag(FLAG_VISITED_INDIGO_PLATEAU)))
  F.check("D: back to Cherrygrove", go(CHERRYGROVE, REGION_JOHTO, "fly_cherrygrove2"), where())
  if openFlyMap("D_open2") and target then
    if cursorTo(target.x, target.y) then
      local _, _, sec, typ = cur()
      F.shot("D_indigo_canfly")
      F.check("D: the visited Indigo Plateau reads CITY_CANFLY",
        sec == JOHTO_TOWNS[11].mapsec and typ == MAPSECTYPE_CITY_CANFLY, "sec=" .. sec .. " type=" .. typ)
      F.press("A", 3)
      local landed = false
      for _ = 1, 600 do
        F.idle(4)
        if F.ow() and F.grp() == 99 and F.mapn() == 3 then landed = true; break end
      end
      backToControl()
      F.check("D: FLY to the visited Indigo Plateau lands there", landed, where())
      F.shot("D_flew")
    else
      F.check("D: cursor back onto the Indigo Plateau", false)
    end
  end
  leaveFlyMap()
end

local function flyMapHoenn()
  -- Petalburg with the Feather Badge: Fly works. Only Littleroot, Oldale and Petalburg are his.
  F.check("E: warp to Petalburg", go(PETALBURG, REGION_HOENN, "fly_petalburg"), where())
  badges(FLAG_HOENN_BADGE, 6)
  for _, t in ipairs(HOENN_TOWNS) do setFlag(t.flag, false) end
  setFlag(HOENN_TOWNS[1].flag, true)   -- Littleroot
  setFlag(HOENN_TOWNS[2].flag, true)   -- Oldale
  setFlag(HOENN_TOWNS[8].flag, true)   -- Petalburg, where he is standing
  F.check("E: FLY opens the Hoenn fly map", openFlyMap("E_open"), "cb2=" .. string.format("%08X", F.cb2()))
  if not inFlyMap() then return end
  F.shot("E_flymap")
  local _, _, sec0 = cur()
  F.check("E: the Hoenn fly map opens on Petalburg", sec0 == HOENN_TOWNS[8].mapsec,
    "mapSecId=" .. sec0 .. " want " .. HOENN_TOWNS[8].mapsec)
  if sec0 ~= HOENN_TOWNS[8].mapsec then leaveFlyMap(); return end
  local seen = rasterFlyMap("E")
  if not seen then leaveFlyMap(); return end
  checkFlyMap("E", REGION_HOENN, HOENN_TOWNS, seen)
  local target = seen[HOENN_TOWNS[16].mapsec]   -- Ever Grande, the league island
  if target and cursorTo(target.x, target.y) then
    local _, _, sec, typ = cur()
    F.shot("E_evergrande_cantfly")
    F.check("E: the unvisited Ever Grande City reads CITY_CANTFLY",
      sec == HOENN_TOWNS[16].mapsec and typ == MAPSECTYPE_CITY_CANTFLY, "sec=" .. sec .. " type=" .. typ)
    F.press("A", 3); F.idle(120)
    F.check("E: A on the unvisited Ever Grande City does not fly", inFlyMap(),
      "cb2=" .. string.format("%08X", F.cb2()))
  else
    F.check("E: Ever Grande City has a cell on the Hoenn fly map", target ~= nil)
  end
  leaveFlyMap()
end

local function flyMapKanto()
  -- Viridian with the Thunder Badge: Fly works. Only Pallet and Viridian are his.
  F.check("F: warp to Viridian", go(VIRIDIAN, REGION_KANTO, "fly_viridian"), where())
  badges(FLAG_KANTO_BADGE, 3)
  for _, t in ipairs(KANTO_TOWNS) do setFlag(t.flag, false) end
  setFlag(KANTO_TOWNS[1].flag, true)   -- Pallet
  setFlag(KANTO_TOWNS[2].flag, true)   -- Viridian, where he is standing
  F.check("F: FLY opens the Kanto fly map", openFlyMap("F_open"), "cb2=" .. string.format("%08X", F.cb2()))
  if not inFlyMap() then return end
  F.shot("F_flymap")
  local _, _, sec0 = cur()
  F.check("F: the Kanto fly map opens on Viridian", sec0 == KANTO_TOWNS[2].mapsec,
    "mapSecId=" .. sec0 .. " want " .. KANTO_TOWNS[2].mapsec)
  if sec0 ~= KANTO_TOWNS[2].mapsec then leaveFlyMap(); return end
  local seen = rasterFlyMap("F")
  if not seen then leaveFlyMap(); return end
  checkFlyMap("F", REGION_KANTO, KANTO_TOWNS, seen)
  local target = seen[KANTO_TOWNS[10].mapsec]   -- Indigo Plateau
  if target and cursorTo(target.x, target.y) then
    local _, _, sec, typ = cur()
    F.shot("F_indigo_cantfly")
    F.check("F: the unvisited Kanto Indigo Plateau reads CITY_CANTFLY",
      sec == KANTO_TOWNS[10].mapsec and typ == MAPSECTYPE_CITY_CANTFLY, "sec=" .. sec .. " type=" .. typ)
    F.press("A", 3); F.idle(120)
    F.check("F: A on the unvisited Kanto Indigo Plateau does not fly", inFlyMap(),
      "cb2=" .. string.format("%08X", F.cb2()))
  else
    F.check("F: the Kanto Indigo Plateau has a cell on the Kanto fly map", target ~= nil)
  end
  leaveFlyMap()
end

-- ================================================================ G. Sky Charm keeper
-- Walk the hub to the Sky Charm keeper and talk to him. Returns every page of his speech.
local function hubTalk(tag)
  if not go(HUB, nil, tag) then F.check(tag .. ": warp to the hub", false, where()); return "" end
  if not backToControl() then F.check(tag .. ": control in the hub", false, where()); return "" end
  if not F.route({ { KEEPER_TILE.x, 4 }, { KEEPER_TILE.x, KEEPER_TILE.y - 1 } }, tag) then
    F.check(tag .. ": walk to the Sky Charm keeper", false, where()); return ""
  end
  F.check(tag .. ": the keeper stands on his tile",
    objAtId(LOCALID_SKY_CHARM_KEEPER, KEEPER_TILE.x, KEEPER_TILE.y),
    objWhere(LOCALID_SKY_CHARM_KEEPER))
  F.face("Down")
  local said = interact(tag)
  F.check(tag .. ": control comes back on a walkable tile", hasControl() and F.ensureFree(), where())
  return said
end

local function skyCharmKeeper()
  -- The hub's Sky Charm keeper hands over the overworld free-flight key item "once the player can
  -- actually FLY" (data/maps/RegionHub/scripts.inc F1, RegionHub_ScrCanFly in src/region_switch.c),
  -- and its comment says the badge half of that check mirrors IsFieldMoveUnlocked_Fly. Play the
  -- claim in Johto, where Fly unlocks at the Storm Badge, the 5th
  -- (sFieldMoveBadges[REGION_JOHTO][FIELD_MOVE_FLY] = 4), and where Chuck's wife hands HM02 over
  -- the moment that badge is won.
  badges(FLAG_KANTO_BADGE, 0)
  badges(FLAG_HOENN_BADGE, 0)
  badges(FLAG_JOHTO_BADGE, 4)
  F.check("G: four Johto badges and nothing from Kanto or Hoenn",
    getFlag(FLAG_JOHTO_BADGE(3)) and not getFlag(FLAG_JOHTO_BADGE(4))
    and not getFlag(FLAG_KANTO_BADGE(2)) and not getFlag(FLAG_HOENN_BADGE(5)))

  F.check("G: warp to Cherrygrove", go(CHERRYGROVE, REGION_JOHTO, "G_cherrygrove"), where())
  addItem(ITEM_HM_FLY, 1)
  F.check("G: the Fly HM is in the bag", F.itemCount(ITEM_HM_FLY) == 1,
    "count " .. F.itemCount(ITEM_HM_FLY))
  F.check("G: the player holds no SKY CHARM yet", F.keyItemSlot(ITEM_SKY_CHARM) < 0)

  -- G1. One badge short of Storm: Fly really is locked, so a refusal is correct.
  local said1 = hubTalk("G1_fourbadges")
  F.check("G: one badge short of Storm, the keeper refuses",
    said1:find("heed you yet", 1, true) ~= nil, said1)
  F.check("G: and hands over nothing", F.keyItemSlot(ITEM_SKY_CHARM) < 0)

  -- G2. The Storm Badge. Prove by real input that the player can now FLY, then ask the keeper.
  badges(FLAG_JOHTO_BADGE, 5)
  F.check("G: back to Cherrygrove with the Storm Badge",
    go(CHERRYGROVE, REGION_JOHTO, "G_cherrygrove2"), where())
  F.check("G: with the Storm Badge FLY opens the fly map", openFlyMap("G_storm_fly"),
    "cb2=" .. string.format("%08X", F.cb2()))
  leaveFlyMap()
  local said2 = hubTalk("G2_storm")
  F.check("G: the keeper hands the charm to a player who can already FLY",
    F.keyItemSlot(ITEM_SKY_CHARM) >= 0, said2)
  F.check("G: and names it", said2:find("SKY CHARM", 1, true) ~= nil, said2)

  -- G3. Control. One badge further the charm must be in hand whichever page he reads: this is the
  -- leg that proves the walk, the HM and the give path itself all work.
  badges(FLAG_JOHTO_BADGE, 6)
  local said3 = hubTalk("G3_mineral")
  F.check("G: with the Mineral Badge the player holds the charm",
    F.keyItemSlot(ITEM_SKY_CHARM) >= 0, said3)
end

-- ================================================================
F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  instantText()
  F.check("a Mew joins the party", giveMon(SPECIES_MEW, 50), "count " .. F.r8(S.gPartiesCount))
  writeMoves(S.gParties, { MOVE_FLY, MOVE_SURF, MOVE_WATERFALL, MOVE_STRENGTH })
  local mv = readMoves(S.gParties)
  F.check("the Mew knows FLY, SURF, WATERFALL and STRENGTH",
    mv[1] == MOVE_FLY and mv[2] == MOVE_SURF and mv[3] == MOVE_WATERFALL and mv[4] == MOVE_STRENGTH,
    table.concat(mv, ","))
  setFlag(FLAG_SYS_POKEMON_GET, true)

  case("A Hoenn league door", hoennLeague)
  case("B Kanto league door", kantoLeague)
  case("C Johto reception gate", johtoGate)
  case("D Johto fly map", flyMapJohto)
  case("E Hoenn fly map", flyMapHoenn)
  case("F Kanto fly map", flyMapKanto)
  case("G hub sky charm keeper", skyCharmKeeper)
  F.finish()
end)

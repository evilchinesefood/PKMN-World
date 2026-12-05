-- The Hall of Fame PC must show the player's own campaign's Hall of Fame, wherever the PC stands.
--
-- One cartridge holds two Hall of Fame viewers over one saved record: FireRed's (CB2_InitHofPC) and
-- Emerald's (CB2_DoHallOfFamePC). AccessHallOfFamePC (src/hof_pc.c) picks between them by
-- GetCurrentRegion(), the region of the map underfoot. Every Battle Frontier map is
-- MAPSEC_BATTLE_FRONTIER, which reads as Hoenn, so a Kanto champion who opens the PC in the
-- Frontier's Pokemon Center is shown Emerald's Hall of Fame instead of the FireRed one their
-- campaign uses everywhere else. The record is the same `gHoFSaveBuffer` either way, so nothing is
-- lost, but the screen is the wrong game's. #1087 (save window), #1089 (PC owner) and #1090
-- (Trainer Card page) settled that what belongs to the player follows GetActiveRegion().
--
-- Each case crosses into its region through the hub attendant with real input (talk, YES), which is
-- what sets the campaign, sets its own league's champion flag and FLAG_SYS_GAME_CLEAR so the PC
-- lists HALL OF FAME at all and the hub's Frontier attendant travels, rides the
-- hub's Frontier attendant to the reception gate, and opens the Frontier Pokemon Center's PC with
-- real input: A at the PC, the cursor moved down to HALL OF FAME, A again. The viewer that comes up
-- must be the campaign's own, and B must hand the field back.
--
-- Each case also opens the TOWN MAP at the Frontier on SELECT, which no suite had: the island is
-- Hoenn's, so Hoenn's map is the right one for every campaign, and the player must be placed on the
-- Frontier's own section with their icon drawn.
--
-- The kanto case then does the same at the Viridian City Pokemon Center's PC, the same campaign on
-- its own map: that one must show FireRed's viewer, which is what makes the Frontier the odd one
-- out rather than the campaign. Johto and Hoenn are controls that pass either way, since both use
-- Emerald's viewer at home.
--
-- A fresh save has no Hall of Fame record, so every viewer here reports its own game's "data is
-- corrupted" page. That is the harness, not a defect: AccessHallOfFamePC picks the viewer before
-- either of them reads the record, and the two pages are drawn by different games, which is what
-- the screenshots show.
--
-- PW_CASE_NAME (or --case-name) FrontierHofPcRegionKanto / ...Johto / ...Hoenn runs one campaign.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/FrontierHofPcRegion.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "FrontierHofPcRegion"
local F = require("lib").new(S, CASE)

local HUB = 100
local FRONTIER = 26
local MAP_RECEPTION, MAP_POKECENTER = 50, 53
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2

local FLAG_SYS_POKEMON_GET = 0x948
local FLAG_SYS_GAME_CLEAR = 0x94C
local FLAG_KANTO_CHAMPION, FLAG_JOHTO_CHAMPION, FLAG_HOENN_CHAMPION = 0xA48, 0xA49, 0xA4A
local SPECIES_ZIGZAGOON, MOVE_TACKLE = 288, 33

-- The tile a player stands on to use each PC, facing up. Every Pokemon Center 1F shares
-- LAYOUT_POKEMON_CENTER_1F, so the Frontier's PC is where Oldale's is.
local FRONTIER_PC = { FRONTIER, MAP_POKECENTER, 10, 2 }
local VIRIDIAN_PC = { 39, 4, 11, 2 }

local PC_ROW_HALL_OF_FAME = 2   -- storage, the player's PC, HALL OF FAME, LOG OFF
local PC_ROWS_WITH_HOF = 4

-- The region map, read as HubMapSection and TownMapScreenStress read it: struct RegionMap at
-- sRegionMap, and enum RegionMapType (include/region_map.h).
local ITEM_TOWN_MAP = 713
local RM_HOENN = 0
local RM_SEC_ID, RM_SEC_NAME, RM_PLAYER_ICON, RM_MAP_TYPE = 0x00, 0x04, 0x20, 0x84
local MAPSEC_BATTLE_FRONTIER = 58

-- The hub attendant for each region stands on row 3; the campaign id is SaveBlock2.currentRegion.
-- `frlg` is the viewer that campaign uses on its own maps.
local REGIONS = {
  kanto = { tag = "kanto", id = 1, x = 11, frlg = true, home = VIRIDIAN_PC, champion = FLAG_KANTO_CHAMPION },
  johto = { tag = "johto", id = 2, x = 16, frlg = false, champion = FLAG_JOHTO_CHAMPION },
  hoenn = { tag = "hoenn", id = 3, x = 21, frlg = false, champion = FLAG_HOENN_CHAMPION },
}
local ORDER = { "kanto", "johto", "hoenn" }

-- ------------------------------------------------------------------ helpers

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function campaign() return F.r8(F.sb2() + S.SaveBlock2.currentRegion) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0
    and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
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

local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 200 do F.idle(4); if hasControl() then break end end
  F.idle(20)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end

local function setFlag(id)
  local b = { 0x29 }; le16(b, id); b[#b + 1] = 0x02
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
local function warpTo(p, tag)
  local b = { 0x39, p[1], p[2], 0xFF }
  le16(b, p[3]); le16(b, p[4]); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 500 do
    F.idle(4)
    if F.reportCrash("warp_" .. (tag or "")) then return false end
    if F.grp() == p[1] and F.mapn() == p[2] and F.ow() then return true end
  end
  F.L(string.format("  warp to %d.%d failed: at %s cb2=%08X", p[1], p[2], where(), F.cb2()))
  return false
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function scriptMenuActive()
  return F.taskLive(S.Task_HandleYesNoInput) or F.taskLive(S.Task_HandleMultichoiceInput)
end
local function cb(addr) return F.cb2() == (addr & ~1) end

local function toHub(tag)
  local ok = F.check(tag .. ": back on the hub crest", warpTo({ HUB, 0, 16, 4 }, tag))
  awaitControl(tag .. "_hub")
  return ok
end

-- Talk to the region's hub attendant and board with YES; this is what sets the campaign.
local function cross(r)
  if not toHub(r.tag .. "_go") then return false end
  if not F.check(r.tag .. ": walked to the attendant", F.leg(r.x, 3)) then return false end
  F.face("Up")
  F.press("A", 2)
  local asked = false
  for i = 1, 1200 do
    if F.grp() ~= HUB then break end
    if not asked and F.taskLive(S.Task_HandleYesNoInput) then
      asked = true; F.idle(10); F.press("A", 2)
    elseif i % 30 == 0 then F.press("A", 2) else F.idle(1) end
  end
  F.check(r.tag .. ": the attendant asked to board", asked)
  for _ = 1, 600 do if F.grp() ~= HUB then break end; F.idle(5) end
  if not F.check(r.tag .. ": the attendant sent the player across", F.grp() ~= HUB, where()) then return false end
  awaitControl(r.tag .. "_arrive", 6000)
  return F.check(r.tag .. ": the crossing set the campaign region", campaign() == r.id, "currentRegion=" .. campaign())
end

-- The hub's Frontier attendant at (4,3): it warps to the reception gate and makes no region claim.
local function toFrontier(tag)
  if not toHub(tag .. "_frontier") then return false end
  if not F.check(tag .. ": walked to the Frontier attendant",
      F.route({ { 16, 4 }, { 4, 4 }, { 4, 3 } }, tag .. "_frontier_walk")) then return false end
  F.face("Up"); F.press("A", 2)
  local asked = false
  for i = 1, 1500 do
    if F.grp() == FRONTIER and F.mapn() == MAP_RECEPTION then break end
    if not asked and scriptMenuActive() then asked = true; F.idle(10); F.press("A", 2)
    elseif i % 30 == 0 then F.press("A", 2) else F.idle(1) end
  end
  if not F.check(tag .. ": the attendant sent the player to the reception gate",
      F.grp() == FRONTIER and F.mapn() == MAP_RECEPTION, where()) then return false end
  awaitControl(tag .. "_gate", 6000)
  return true
end

-- Open the PC in front of the player, pick HALL OF FAME, and report the viewer that came up.
local function hofViewer(pc, tag)
  if not F.check(tag .. ": at the PC", warpTo(pc, tag), where()) then return nil end
  awaitControl(tag .. "_pc")
  instantText()
  F.face("Up")
  F.w8(S.sMenu + S.Menu.maxCursorPos, 0)
  F.press("A", 2)
  local live = false
  for _ = 1, 150 do
    F.idle(10)
    if F.r8(S.sMenu + S.Menu.maxCursorPos) >= 2 and F.mcur() == 0 then live = true; break end
    F.press("A", 2)
  end
  if not F.check(tag .. ": the PC menu opened", live, where()) then
    F.shot(tag .. "_no_pc_menu"); awaitControl(tag .. "_pcfail"); return nil
  end
  F.idle(20)
  F.shot(tag .. "_pc_menu")
  F.check(tag .. ": the PC lists HALL OF FAME for a champion",
    F.r8(S.sMenu + S.Menu.maxCursorPos) + 1 == PC_ROWS_WITH_HOF,
    "rows=" .. (F.r8(S.sMenu + S.Menu.maxCursorPos) + 1))

  -- Move the cursor down to HALL OF FAME the way a player does, then choose it.
  for _ = 1, 8 do
    if F.mcur() == PC_ROW_HALL_OF_FAME then break end
    F.press("Down", 2); F.idle(12)
  end
  if not F.check(tag .. ": the cursor is on HALL OF FAME", F.mcur() == PC_ROW_HALL_OF_FAME,
      "cursor=" .. F.mcur()) then awaitControl(tag .. "_cursor"); return nil end
  F.press("A", 2)

  local viewer
  for _ = 1, 400 do
    F.idle(4)
    if F.reportCrash(tag .. "_hof") then return nil end
    if cb(S.CB2_InitHofPC) then viewer = "frlg"; break end
    if cb(S.CB2_DoHallOfFamePC) then viewer = "emerald"; break end
  end
  if not F.check(tag .. ": the Hall of Fame PC opened", viewer ~= nil,
      string.format("cb2=%08X at %s", F.cb2(), where())) then awaitControl(tag .. "_hoffail"); return nil end
  F.idle(240)
  F.shot(tag .. "_hall_of_fame")

  -- Leave the viewer (both spell out A to exit) and then the PC menu it returns to.
  for _ = 1, 80 do
    if F.ow() then break end
    F.press("A", 2); F.idle(30)
  end
  F.check(tag .. ": the Hall of Fame PC hands the field back", awaitControl(tag .. "_leave"), where())
  F.check(tag .. ": no crash screen at the Hall of Fame PC", not F.crashScreen())
  F.check(tag .. ": the field is walkable afterwards", F.ensureFree())
  return viewer
end

-- The region map the Frontier shows. The island is Hoenn's, so Hoenn's map is the right one for
-- every campaign; what matters is that the title over it agrees, which the screenshot shows, and
-- that the player is placed on the island rather than nowhere.
local function rmap()
  local p = F.r32(S.sRegionMap)
  if p < 0x02000000 or p >= 0x02040000 then return nil end
  return p
end
local function secName(p)
  local out = {}
  for i = 0, 19 do
    local c = F.r8(p + RM_SEC_NAME + i)
    if c == 0xFF then break end
    out[#out + 1] = (c >= 0xBB and c <= 0xD4) and string.char(65 + c - 0xBB)
      or (c == 0x00 and " ") or (c >= 0xA1 and c <= 0xAA) and string.char(48 + c - 0xA1) or "."
  end
  return (table.concat(out):gsub("%s+$", ""))
end
local function townMap(tag)
  local b = { 0x44 }; le16(b, ITEM_TOWN_MAP); le16(b, 1); b[#b + 1] = 0x02
  runScript(b)
  awaitControl(tag .. "_item")
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_TOWN_MAP)
  F.press("Select", 2)
  local p
  for _ = 1, 200 do
    p = rmap()
    if p and F.r8(p + RM_MAP_TYPE) <= 5 and not F.ow() then break end
    p = nil
    if F.reportCrash(tag .. "_townmap") then break end
    if F.ow() then F.press("A", 2) end
    F.idle(4)
  end
  if not F.check(tag .. ": the TOWN MAP opens at the Frontier", p ~= nil, where()) then
    awaitControl(tag .. "_nomap"); return
  end
  F.idle(90)
  p = rmap()
  local kind, sec = F.r8(p + RM_MAP_TYPE), F.r16(p + RM_SEC_ID)
  F.shot(tag .. "_townmap")
  F.L(string.format("  %s: map type %d, section %d '%s'", tag, kind, sec, secName(p)))
  F.check(tag .. ": the Frontier's map is Hoenn's, whatever the campaign", kind == RM_HOENN,
    "map type " .. kind)
  F.check(tag .. ": the map places the player on the Frontier", sec == MAPSEC_BATTLE_FRONTIER,
    string.format("section %d '%s'", sec, secName(p)))
  F.check(tag .. ": the player's icon is drawn", F.r32(p + RM_PLAYER_ICON) ~= 0)
  for _ = 1, 20 do
    if F.ow() then break end
    F.press("B", 2); F.idle(30)
  end
  F.check(tag .. ": control returns after the TOWN MAP", awaitControl(tag .. "_map"), where())
end

-- --------------------------------------------------------------------- case

local function play(r)
  local tag = r.tag
  F.L("== " .. tag)
  if not cross(r) then return end
  -- A champion of this campaign's own league: FLAG_SYS_GAME_CLEAR is what the PC menu looks for,
  -- and the hub's Frontier attendant only travels for a region champion.
  setFlag(r.champion)
  setFlag(FLAG_SYS_GAME_CLEAR)
  awaitControl(tag .. "_flags")

  if not toFrontier(tag) then return end
  F.check(tag .. ": the Frontier keeps the campaign region", campaign() == r.id, "currentRegion=" .. campaign())

  townMap(tag)

  local want = r.frlg and "frlg" or "emerald"
  local got = hofViewer(FRONTIER_PC, tag .. "_frontier")
  if got then F.L(string.format("  %s: the Frontier PC showed the %s Hall of Fame", tag, got)) end
  F.check(string.format("%s: the Frontier PC shows the %s campaign's own Hall of Fame", tag, tag),
    got == want, string.format("want %s, got %s", want, tostring(got)))
  F.check(tag .. ": the campaign survives the Hall of Fame PC", campaign() == r.id, "currentRegion=" .. campaign())

  -- The same campaign at its own region's PC: the viewer the player knows.
  if r.home then
    local home = hofViewer(r.home, tag .. "_home")
    F.check(string.format("%s: its own region's PC shows the %s Hall of Fame", tag, want), home == want,
      string.format("want %s, got %s", want, tostring(home)))
  end
end

F.run(function()
  if not F.check("boots to the hub", F.boot(HUB)) then F.finish(); return end
  F.w8(F.sb2() + S.SaveBlock2.introDoneBits, 7)
  instantText()
  setFlag(FLAG_SYS_POKEMON_GET)
  createMon(SPECIES_ZIGZAGOON, 30)
  awaitControl("setup")
  F.check("a party to carry", F.r8(S.gPartiesCount) > 0, "n=" .. F.r8(S.gPartiesCount))

  local only = CASE:match("^FrontierHofPcRegion(%u%l+)$")
  only = only and only:lower()
  if only and not REGIONS[only] then only = nil end
  for _, k in ipairs(ORDER) do
    if not only or only == k then play(REGIONS[k]) end
  end

  F.check("no crash screen", not F.crashScreen())
  F.L("frames " .. emu.framecount())
  F.finish()
end)

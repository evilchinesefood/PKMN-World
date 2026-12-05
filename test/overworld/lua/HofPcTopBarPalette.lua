-- The Hall of Fame PC's top bar must be painted in the palette of the viewer that drew it.
--
-- HofPCTopBar_AddWindow (src/menu.c) loads one of two palettes into the window's slot: FireRed's
-- text-window palette, or Emerald's graphics/interface/hof_pc_topbar.pal. It picks between them
-- with GetCurrentRegion(), the region of the map underfoot, while the viewer above it is picked by
-- GetActiveRegion() (src/hof_pc.c, #1111). The two disagree on every Battle Frontier map, which is
-- MAPSEC_BATTLE_FRONTIER and so reads as Hoenn: a Kanto champion is shown FireRed's Hall of Fame
-- PC with Emerald's green bar over it, instead of the blue one the same screen has in Kanto.
--
-- The check needs no palette constants. It opens the SAME viewer twice with real input, once at the
-- Battle Frontier Pokemon Center's PC and once at the campaign's own home Pokemon Center, and the
-- bar's palette slot must hold the same sixteen colours both times. The map underfoot is the only
-- thing that differs, so an inequality is the map deciding how the campaign's own screen is painted.
--
-- Each arm crosses into its region through the hub attendant with real input, becomes its league's
-- champion, rides the hub's Frontier attendant, and opens the PC with real input: A at the PC, the
-- cursor down to HALL OF FAME, A again. A fresh save has no record, so the viewer reports its own
-- "data is corrupted" page; the bar is drawn before it reads the record.
--
-- kanto is the arm that caught #1116: the FireRed viewer under Emerald's green bar. johto is the
-- other branch of the same two-way choice, and it was missing until stress 17 because New Bark Town
-- has no Pokemon Center to compare the Frontier's against. Cherrygrove City's is the first one a
-- Johto player ever uses, and both PCs there and at the Frontier must draw Emerald's viewer with
-- Emerald's bar. The arm fails if either stop picks FireRed's.
--
-- PW_CASE_NAME (or --case-name) HofPcTopBarPaletteKanto / ...Johto runs one arm.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/HofPcTopBarPalette.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "HofPcTopBarPalette"
local F = require("lib").new(S, CASE)

local HUB = 100
local FRONTIER = 26
local MAP_RECEPTION, MAP_POKECENTER = 50, 53
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2

local FLAG_SYS_POKEMON_GET = 0x948
local FLAG_SYS_GAME_CLEAR = 0x94C
local FLAG_KANTO_CHAMPION, FLAG_JOHTO_CHAMPION = 0xA48, 0xA49
local SPECIES_ZIGZAGOON, MOVE_TACKLE = 288, 33

-- The Frontier's Pokemon Center and Viridian's both use LAYOUT_POKEMON_CENTER_1F, so the tile the
-- player stands on to face the PC is the same in each.
local FRONTIER_PC = { FRONTIER, MAP_POKECENTER, 10, 2 }
local VIRIDIAN_PC = { 39, 4, 11, 2 }
-- Johto's home PC. New Bark Town has no Pokemon Center, so the nearest one a Johto player ever
-- uses is Cherrygrove's; its MB_PC metatile is at (11,1) in LAYOUT_CHERRYGROVE_CITY_POKEMON_CENTER,
-- read from (11,2) facing Up.
local CHERRYGROVE_PC = { 77, 0, 11, 2 }

local PC_ROW_HALL_OF_FAME = 2   -- storage, the player's PC, HALL OF FAME, LOG OFF
local PC_ROWS_WITH_HOF = 4

-- The bar window is built on palette slot 12 by both viewers (hall_of_fame.c, hall_of_fame_frlg.c).
local HOF_BAR_PALETTE_SLOT = 12
local COLORS_PER_PALETTE = 16

local REGIONS = {
  kanto = { tag = "kanto", id = 1, x = 11, viewer = "frlg", home = VIRIDIAN_PC,
            champion = FLAG_KANTO_CHAMPION, homeName = "Viridian City" },
  johto = { tag = "johto", id = 2, x = 16, viewer = "emerald", home = CHERRYGROVE_PC,
            champion = FLAG_JOHTO_CHAMPION, homeName = "Cherrygrove City" },
}
local ORDER = { "kanto", "johto" }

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

-- The sixteen colours the bar's window palette slot holds, read from the unfaded buffer so a
-- screen fade in flight cannot change the answer.
local function barPalette()
  local base = S.gPlttBufferUnfaded + HOF_BAR_PALETTE_SLOT * COLORS_PER_PALETTE * 2
  local out = {}
  for i = 0, COLORS_PER_PALETTE - 1 do out[i + 1] = F.r16(base + i * 2) end
  return out
end
local function palText(p)
  local out = {}
  for i = 1, #p do out[i] = string.format("%04X", p[i]) end
  return table.concat(out, " ")
end
local function palEqual(a, b)
  for i = 1, COLORS_PER_PALETTE do if a[i] ~= b[i] then return false, i - 1 end end
  return true
end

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

-- Open the PC in front of the player, pick HALL OF FAME, and report { viewer, palette }.
local function hofBar(pc, tag)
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
  F.check(tag .. ": the PC lists HALL OF FAME for a champion",
    F.r8(S.sMenu + S.Menu.maxCursorPos) + 1 == PC_ROWS_WITH_HOF,
    "rows=" .. (F.r8(S.sMenu + S.Menu.maxCursorPos) + 1))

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
  local pal = barPalette()
  F.shot(tag .. "_hall_of_fame")
  F.L(string.format("  %s: %s viewer, bar palette %s", tag, viewer, palText(pal)))

  for _ = 1, 80 do
    if F.ow() then break end
    F.press("A", 2); F.idle(30)
  end
  F.check(tag .. ": the Hall of Fame PC hands the field back", awaitControl(tag .. "_leave"), where())
  F.check(tag .. ": no crash screen at the Hall of Fame PC", not F.crashScreen())
  return { viewer = viewer, pal = pal }
end

-- --------------------------------------------------------------------- case

local function play(r)
  local tag = r.tag
  F.L("== " .. tag)
  -- A gate trip needs a usable party, and the previous arm's crossing may have left the party with
  -- the region it was remembered for. Carry one Pokemon into every crossing.
  createMon(SPECIES_ZIGZAGOON, 30)
  awaitControl(tag .. "_party")
  F.check(tag .. ": a party to cross with", F.r8(S.gPartiesCount) > 0, "n=" .. F.r8(S.gPartiesCount))
  if not cross(r) then return end
  setFlag(r.champion)
  setFlag(FLAG_SYS_GAME_CLEAR)
  awaitControl(tag .. "_flags")

  if not toFrontier(tag) then return end
  F.check(tag .. ": the Frontier keeps the campaign region", campaign() == r.id, "currentRegion=" .. campaign())

  local atFrontier = hofBar(FRONTIER_PC, tag .. "_frontier")
  if not atFrontier then return end
  F.check(string.format("%s: the Frontier PC shows the %s viewer", tag, r.viewer),
    atFrontier.viewer == r.viewer, "got " .. tostring(atFrontier.viewer))

  local atHome = hofBar(r.home, tag .. "_home")
  if not atHome then return end
  F.check(string.format("%s: %s's PC shows the %s viewer", tag, r.homeName, r.viewer),
    atHome.viewer == r.viewer, "got " .. tostring(atHome.viewer))

  local same, idx = palEqual(atFrontier.pal, atHome.pal)
  F.check(string.format("%s: the Frontier bar is painted like %s's, the same viewer's own", tag, r.homeName),
    same, same and "" or string.format("colour %d is %04X at the Frontier, %04X at %s",
      idx, atFrontier.pal[idx + 1], atHome.pal[idx + 1], r.homeName))
  F.check(tag .. ": the field is walkable afterwards", F.ensureFree())
end

F.run(function()
  if not F.check("boots to the hub", F.boot(HUB)) then F.finish(); return end
  F.w8(F.sb2() + S.SaveBlock2.introDoneBits, 7)
  instantText()
  setFlag(FLAG_SYS_POKEMON_GET)
  createMon(SPECIES_ZIGZAGOON, 30)
  awaitControl("setup")
  F.check("a party to carry", F.r8(S.gPartiesCount) > 0, "n=" .. F.r8(S.gPartiesCount))

  local only = CASE:match("^HofPcTopBarPalette(%u%l+)$")
  only = only and only:lower()
  if only and not REGIONS[only] then only = nil end
  for _, k in ipairs(ORDER) do
    if not only or only == k then play(REGIONS[k]) end
  end

  F.check("no crash screen", not F.crashScreen())
  F.L("frames " .. emu.framecount())
  F.finish()
end)

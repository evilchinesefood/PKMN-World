-- The Fly map in Kanto and the Sevii Islands, by real input from the party menu. From Vermilion
-- the Kanto map opens on Vermilion; holding each direction stops the cursor at every edge; A on
-- Lavender (not visited) stays on the map; A and B pressed on the same frame on Cerulean fly
-- there, because the full-map input reads A before B (as pokeemerald's ProcessRegionMapInput_Full
-- does); B alone backs out to the party menu and then the field. From One Island the Sevii 1-2-3
-- map opens on One Island, its edges hold, and B and A on the same frame fly to Two Island.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "KantoFlyMapInput")

local HUB = 100
local KANTO = 37
local PALLET, CERULEAN, LAVENDER, VERMILION, ONE_ISLAND, TWO_ISLAND = 0, 3, 4, 5, 12, 13
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local PARTY_SIZE, MON = 6, 100
local REGION_KANTO = 1
local FLAG_KANTO_BASE = 0xA40
local FLAG_SYS_POKEMON_GET = 0x948
local FLAG_WORLD_MAP = 0xD40
local WM = { PALLET = 0x0, CERULEAN = 0x3, LAVENDER = 0x4, VERMILION = 0x5, ONE = 0xB, TWO = 0xC }
local MAPSEC = { PALLET = 88, CERULEAN = 91, LAVENDER = 92, VERMILION = 93, ONE = 143, TWO = 144 }
local MAPTYPE = { HOENN = 0, KANTO = 1, SEVII123 = 2 }
local CANFLY, CANTFLY = 2, 3
local X_MIN, Y_MIN, X_MAX, Y_MAX = 1, 2, 28, 16
local SPECIES_PIDGEOT, MOVE_FLY = 18, 19
local USM_ICO_PARTY = 1

local SCRIPT_BUF = S.gStringVar4 + 960
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 300 do F.idle(2); if hasControl() then break end end
  F.idle(10)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function setFlag(n, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + n // 8, 1 << (n % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function setKanto()
  F.w32(S.gCurrentRegion, REGION_KANTO)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_KANTO)
  for i = 0, 7 do setFlag(FLAG_KANTO_BASE + 0x0B + i, true) end
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function onMap(g, m) return F.grp() == g and F.mapn() == m end
local function where()
  local x, y = F.pos()
  return string.format("%d/%d (%d,%d) cb2=0x%08X", F.grp(), F.mapn(), x, y, F.cb2())
end
local function warpXY(g, m, x, y)
  local b = { 0x39, g, m, 0xFF }; le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 900 do
    F.idle(2)
    local px, py = F.pos()
    if onMap(g, m) and px == x and py == y and hasControl() then F.idle(60); return true end
  end
  return false
end

local function inPartyMenu()
  local c = F.cb2()
  return c == S.CB2_UpdatePartyMenu or c == S.CB2_InitPartyMenu or c == S.CB2_PartyMenuFromStartMenu
end
local function inFlyMap()
  local c = F.cb2()
  return c == S.CB2_FlyMap or c == S.CB2_OpenFlyMap
end
local function flyMap()
  local p = F.r32(S.sRegionMap)
  if p < 0x02000000 or p >= 0x02040000 then return { sec = -1, typ = -1, cx = -1, cy = -1, mt = -1 } end
  return { sec = F.r16(p), typ = F.r8(p + 2), cx = F.r16(p + 0x54), cy = F.r16(p + 0x56), mt = F.r8(p + 0x84) }
end
local function fmtMap(i) return string.format("sec=%d type=%d cursor=(%d,%d)", i.sec, i.typ, i.cx, i.cy) end

-- Start menu -> PARTY -> slot 0 -> FLY.
local function usmCursor()
  local st = F.r32(S.sUsmState)
  if st < 0x02000000 or st >= 0x02040000 then return -1, {} end
  local count = math.min(F.r8(st + 23), 12)
  local items = {}
  for i = 0, count - 1 do items[#items + 1] = F.r8(st + 11 + i) end
  return F.r8(st + 10) + F.r8(st + 5), items
end
local function openParty(tag)
  for _ = 1, 4 do
    F.idle(30)
    F.press("Start", 2); F.idle(90)
    local cur, items = usmCursor()
    local want = -1
    for i = 1, #items do if items[i] == USM_ICO_PARTY then want = i - 1 end end
    if want >= 0 and cur >= 0 then
      local dir = want > cur and "Right" or "Left"
      for _ = 1, math.abs(want - cur) do F.press(dir, 2); F.idle(12) end
      F.press("A", 3)
      for _ = 1, 240 do
        F.idle(4)
        if inPartyMenu() then F.idle(40); return true end
      end
    end
    F.L("  " .. tag .. ": party did not open, " .. where())
    for _ = 1, 6 do F.press("B", 3); F.idle(20) end
  end
  return false
end
local function openFlyMap(tag)
  if not openParty(tag) then return false end
  F.press("A", 3); F.idle(50)
  F.press("Down", 2); F.idle(12)
  F.press("A", 3)
  for _ = 1, 300 do
    F.idle(4)
    if inFlyMap() and flyMap().sec >= 0 then F.idle(60); F.shot(tag .. "_open"); return true end
  end
  F.L("  " .. tag .. ": fly map did not open, " .. where())
  return false
end
-- Hold a direction for a long time: the cursor must stop at the edge.
local function hold(dir, frames)
  for _ = 1, frames do joypad.set({ [dir] = true }); emu.frameadvance() end
  F.idle(20)
  return flyMap()
end
-- Tap toward a cursor cell one tile at a time.
local function tapTo(cx, cy)
  for _ = 1, 60 do
    local i = flyMap()
    if i.cx == cx and i.cy == cy then return true end
    local dir = i.cx < cx and "Right" or i.cx > cx and "Left" or i.cy < cy and "Down" or "Up"
    F.press(dir, 2); F.idle(24)
  end
  local i = flyMap()
  return i.cx == cx and i.cy == cy
end
local function press(keys, frames)
  for _ = 1, frames or 2 do joypad.set(keys); emu.frameadvance() end
  joypad.set({}); emu.frameadvance()
end
local function waitField(g, m, budget)
  for _ = 1, budget or 900 do
    F.idle(2)
    if onMap(g, m) and hasControl() then F.idle(30); return true end
    if F.reportCrash("land") then return false end
  end
  return false
end
local function clearParty()
  for off = 0, PARTY_SIZE * MON - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  setKanto(); instantText()
  setFlag(FLAG_SYS_POKEMON_GET, true)
  clearParty()
  createMon(SPECIES_PIDGEOT, 50, { MOVE_FLY })
  F.check("a Pidgeot with Fly leads the party", F.r8(S.gPartiesCount) == 1)
  for _, k in ipairs({ "PALLET", "CERULEAN", "VERMILION", "ONE", "TWO" }) do setFlag(FLAG_WORLD_MAP + WM[k], true) end
  setFlag(FLAG_WORLD_MAP + WM.LAVENDER, false)

  -- 1. Kanto, from Vermilion.
  F.check("stand in Vermilion", warpXY(KANTO, VERMILION, 15, 8), where())
  if not F.check("vermilion: the Fly map opens", openFlyMap("vermilion"), where()) then F.finish(); return end
  local i = flyMap()
  F.L("  open: " .. fmtMap(i) .. " mapType=" .. i.mt)
  F.check("vermilion: the Kanto map, cursor on Vermilion", i.mt == MAPTYPE.KANTO and i.sec == MAPSEC.VERMILION and i.cx == 15 and i.cy == 11, fmtMap(i))
  i = hold("Up", 240)
  F.check("hold Up stops at the top edge", i.cy == Y_MIN and inFlyMap(), fmtMap(i))
  i = hold("Left", 300)
  F.check("hold Left stops at the left edge", i.cx == X_MIN and inFlyMap(), fmtMap(i))
  F.shot("corner_top_left")
  i = hold("Down", 240)
  F.check("hold Down stops at the bottom edge", i.cy == Y_MAX and inFlyMap(), fmtMap(i))
  i = hold("Right", 300)
  F.check("hold Right stops at the right edge", i.cx == X_MAX and inFlyMap(), fmtMap(i))
  F.shot("corner_bottom_right")
  F.check("the cursor reaches Pallet", tapTo(5, 13), fmtMap(flyMap()))
  i = flyMap()
  F.check("Pallet is visited and can be flown to", i.sec == MAPSEC.PALLET and i.typ == CANFLY, fmtMap(i))
  F.check("the cursor reaches Lavender", tapTo(19, 8), fmtMap(flyMap()))
  i = flyMap()
  F.check("Lavender is not visited yet", i.sec == MAPSEC.LAVENDER and i.typ == CANTFLY, fmtMap(i))
  F.shot("lavender_unvisited")
  press({ A = true }, 2); F.idle(90)
  F.check("A on unvisited Lavender stays on the Fly map", inFlyMap() and flyMap().sec == MAPSEC.LAVENDER, where())
  F.check("the cursor reaches Cerulean", tapTo(15, 5), fmtMap(flyMap()))
  i = flyMap()
  F.check("Cerulean is visited", i.sec == MAPSEC.CERULEAN and i.typ == CANFLY, fmtMap(i))
  F.shot("cerulean_cursor")
  press({ A = true, B = true }, 2)
  F.check("A and B on the same frame fly to Cerulean", waitField(KANTO, CERULEAN, 1200), where())
  F.shot("cerulean_landed")
  F.check("cerulean: walk after landing", F.step("Down"), where())

  -- 2. B backs out to the party menu and then to the field, nothing flown.
  if F.check("cerulean: the Fly map opens again", openFlyMap("cerulean"), where()) then
    press({ B = true }, 2)
    local back = false
    for _ = 1, 200 do F.idle(4); if inPartyMenu() then back = true; break end end
    F.check("B returns to the party menu", back, where())
    for _ = 1, 6 do F.press("B", 3); F.idle(30); if hasControl() then break end end
    F.check("B again returns to the field in Cerulean", hasControl() and onMap(KANTO, CERULEAN), where())
  end

  -- 3. The Sevii Islands map, from One Island to Two Island.
  F.check("stand on One Island", warpXY(KANTO, ONE_ISLAND, 14, 7), where())
  if F.check("one island: the Fly map opens", openFlyMap("one_island"), where()) then
    i = flyMap()
    F.L("  open: " .. fmtMap(i) .. " mapType=" .. i.mt)
    F.check("one island: the Sevii 1-2-3 map, cursor on One Island", i.mt == MAPTYPE.SEVII123 and i.sec == MAPSEC.ONE, fmtMap(i))
    i = hold("Up", 240); F.check("sevii: hold Up stops at the top edge", i.cy == Y_MIN and inFlyMap(), fmtMap(i))
    i = hold("Right", 300); F.check("sevii: hold Right stops at the right edge", i.cx == X_MAX and inFlyMap(), fmtMap(i))
    F.check("the cursor reaches Two Island", tapTo(10, 11), fmtMap(flyMap()))
    i = flyMap()
    F.check("Two Island is visited", i.sec == MAPSEC.TWO and i.typ == CANFLY, fmtMap(i))
    F.shot("two_island_cursor")
    press({ B = true, A = true }, 2)
    F.check("B and A on the same frame fly to Two Island", waitField(KANTO, TWO_ISLAND, 1200), where())
    F.shot("two_island_landed")
    F.check("still in Kanto", F.r32(S.gCurrentRegion) == REGION_KANTO, tostring(F.r32(S.gCurrentRegion)))
  end
  F.L("  frames " .. emu.framecount())
  F.finish()
end)

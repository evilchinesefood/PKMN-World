-- SURF from the party menu, A at the water and the Old Rod, played at each kind of water edge.
--
-- Stress pass 19, lane headbutt2. #1141 gave the rods their own check (IsPlayerFacingFishableWater,
-- which also takes fast water) and left IsPlayerFacingSurfableFishableWater to SURF. This suite plays
-- the SURF callers against the same tiles by real input: the party menu's SURF row, A at the water
-- (GetInteractedWaterScript) and an Old Rod cast through SELECT.
--
-- PartySurfWaterEdges (default) stands at one edge of each kind:
--   fast water   Seafoam Islands B3F (both stairs) and B4F with the current running, and Four Island's
--                beach, whose current carries the collision bit. The rod casts from the stairs and
--                gets Oak's refusal on the beach, A says the current is too fast, and the party menu
--                must refuse SURF with the same line. pokefirered's DisplayCantUseSurfMessage
--                (src/party_menu.c) prints "The current is much too fast!" for a fast-water tile ahead;
--                ours printed "You can't SURF here." (#1148).
--   Cycling Road Route 17 and 18 facing a wall: FireRed's party menu answers SURF with "Let's enjoy
--                cycling!" there (the same function), ours with "You can't SURF here." (#1148).
--   ordinary     Seafoam B3F with the current stopped, Route 119 below its falls, New Bark's shore:
--                the rod casts, A asks the SURF question and the party menu starts SURF.
--   current      Route 134's sandbar facing a westward current: the same, and SURF lands on the current.
--   waterfall    surfing at the foot of Route 119's falls: the rod gets the adviser's refusal, A reads
--                the waterfall, the party menu says "You're already SURFING."
--   bridge       on foot on Route 12's and Route 44's bridges facing the water: rod, question and SURF
--                all work (pokeemerald's rule: any shore tile above water). On top of Route 120's
--                elevation-15 bridge all three refuse, as in Emerald.
-- Every probe also asserts control comes back and the player stands where the probe left them.
--
-- PartySurfFastWaterShores and PartySurfFastWaterShoresSevii stand on every shore tile beside fast
-- water, found at run time from the live map grid (a walkable, non-water tile with an MB_FAST_WATER
-- cell next to it), and face the current: the rod casts where the current is open water (Seafoam) and
-- is refused where it carries the collision bit (the Sevii seas), and the party menu refuses SURF
-- with the current line everywhere. The player must not move.
--
-- PartySurfWaterEdgesDexNav runs eight water searches (R, with a water species registered) on foot
-- at Seafoam B4F's stairs facing the current and on Route 12's, 44's and 120's bridges, and surfing
-- in Seafoam B4F with the current stopped, at the foot of Route 119's falls and on Route 134 beside
-- the currents. Every hidden Pokemon must be on open water with no collision at the player's
-- elevation; on foot the water is below the player, so no search finds one. Surfing, it then
-- watches the overworld wild Pokemon for 1800 frames: each must stand on encounter water, never on
-- a current, a waterfall or fast water. DexNav does place hidden Pokemon on Route 119's waterfall
-- and Route 134's currents (any surfable tile, as in pokeemerald-expansion); the log names them.
--
-- PW_PSWE_ONLY=<text> runs only the spots or maps whose tag contains it.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local ROW = os.getenv("PW_CASE_NAME") or "PartySurfWaterEdges"
local F = require("lib").new(S, ROW)

local HUB_GROUP = 100
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local PARTY_SIZE = 6
local MON = S.Pokemon.size
local USM_ICO_PARTY = 1
local SPECIES_LAPRAS = 131
local MOVE_SURF = 57
local ITEM_OLD_ROD = 709
local ITEM_SURF_TOOL = 876
local FISHING_WAIT_FOR_A, FISHING_A_PRESS_NO_MINIGAME = 8, 9
local AVATAR_SURFING = 1 << 3
local VAR_REPEL_STEP_COUNT = 0x4021
local VAR_MAP_SCENE_FOUR_ISLAND = 0xA000 + 0x5F
local FLAG_SYS_POKEMON_GET = 0x948
local REGION = { kanto = 1, johto = 2, hoenn = 3 }
local MB_FAST_WATER = 44
local WATER = { [16] = true, [17] = true, [18] = true, [19] = true, [20] = true, [21] = true, [23] = true,
  [44] = true, [80] = true, [81] = true, [82] = true, [83] = true }
local MB_SHALLOW_WATER = 23
-- Water with TILE_FLAG_HAS_ENCOUNTERS: no current, waterfall, fast water or Sootopolis deep water.
local ENCOUNTER_WATER = { [16] = true, [17] = true, [18] = true, [21] = true }
local ONLY = os.getenv("PW_PSWE_ONLY")

-- ---- script lever --------------------------------------------------------------------------
local SCRIPT_BUF = S.gStringVar4 + 960
local function scriptRunning() return F.r8(S.sGlobalScriptContextStatus) == CONTEXT_RUNNING end
local function hasControl() return F.ow() and F.r8(S.sLockFieldControls) == 0 and not scriptRunning() end
local function freeOnField()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 200 do F.idle(4); if hasControl() then break end end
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
local function addItem(id, qty) runScript({ 0x44, id & 0xFF, id >> 8, qty & 0xFF, qty >> 8, 0x02 }) end
local function clearParty()
  for off = 0, PARTY_SIZE * MON - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
end
local function setFlag(id, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + (id // 8), 1 << (id % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function setRegion(r)
  F.w32(S.gCurrentRegion, REGION[r])
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION[r])
end
local function textSpeed(v)
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | v)
end
local function repel() F.w16(F.sb1() + S.SaveBlock1.vars + (VAR_REPEL_STEP_COUNT - 0x4000) * 2, 250) end
local function surfing() return (F.r8(S.gPlayerAvatar) & AVATAR_SURFING) ~= 0 end
local function where()
  local x, y = F.pos()
  return string.format("grp=%d map=%d (%d,%d) surfing=%s", F.grp(), F.mapn(), x, y, tostring(surfing()))
end
local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function playerObj() return S.gObjectEvents + F.r8(S.gPlayerAvatar + 5) * S.ObjectEvent.stride end
local DIRS = { Down = { 1, 0, 1 }, Up = { 2, 0, -1 }, Left = { 3, -1, 0 }, Right = { 4, 1, 0 } }
-- Turn toward dir without stepping: F.face walks when the player already faces that way.
local function face(dir)
  if F.r8(playerObj() + S.ObjectEvent.facing) & 0xF ~= DIRS[dir][1] then F.face(dir) end
  F.idle(10)
end

-- ---- the live map grid ---------------------------------------------------------------------
local function gridAt(x, y)
  local w = F.r32(S.gBackupMapLayout + S.BackupMapLayout.width)
  local map = F.r32(S.gBackupMapLayout + S.BackupMapLayout.map)
  return F.r16(map + ((x + 7) + (y + 7) * w) * 2)
end
local function behaviorAt(x, y)
  local id = gridAt(x, y) & S.Metatiles.idMask
  local layout = F.r32(S.gMapHeader + S.MapHeader.mapLayout)
  local split = (F.r8(layout + S.MapLayout.isFrlg) ~= 0 or F.r8(layout + S.MapLayout.isJohto) ~= 0)
    and S.Metatiles.inPrimaryFrlg or S.Metatiles.inPrimary
  local ts, idx = F.r32(layout + S.MapLayout.primaryTileset), id
  if id >= split then ts, idx = F.r32(layout + S.MapLayout.secondaryTileset), id - split end
  local attrs = F.r32(ts + S.Tileset.metatileAttributes)
  if (F.r8(ts + S.Tileset.flags1) & S.Tileset.hasFrlgAttributesBit) ~= 0 then
    return F.r32(attrs + idx * 4) & S.Metatiles.behaviorMaskFrlg
  end
  return F.r16(attrs + idx * 2) & S.Metatiles.behaviorMask
end
local function collisionAt(x, y) return (gridAt(x, y) >> 10) & 3 end
-- Every walkable, non-water tile beside an MB_FAST_WATER cell, with the way to face it.
local function fastWaterShores()
  local w = F.r32(S.gBackupMapLayout + S.BackupMapLayout.width) - 15
  local h = F.r32(S.gBackupMapLayout + S.BackupMapLayout.height) - 14
  local out = {}
  for y = 0, h - 1 do
    for x = 0, w - 1 do
      if collisionAt(x, y) == 0 and not WATER[behaviorAt(x, y)] then
        for _, dir in ipairs({ "Down", "Up", "Left", "Right" }) do
          local nx, ny = x + DIRS[dir][2], y + DIRS[dir][3]
          if nx >= 0 and ny >= 0 and nx < w and ny < h and behaviorAt(nx, ny) == MB_FAST_WATER then
            out[#out + 1] = { x = x, y = y, dir = dir, open = collisionAt(nx, ny) == 0 }
          end
        end
      end
    end
  end
  return out
end

-- ---- what is on screen ---------------------------------------------------------------------
local LINES = {
  { "cant surf here", S.gText_CantSurfHere },
  { "already surfing", S.gText_AlreadySurfing },
  { "current too fast", S.gText_CurrentIsTooFast },
  { "enjoy cycling", S.gText_EnjoyCycling },
}
for _, l in ipairs(LINES) do
  local n = 0
  while F.r8(l[2] + n) ~= 0xFF and n < 200 do n = n + 1 end
  l[3] = n
end
-- The party menu hands these strings to its text printer raw, so nothing reaches gStringVar4: name
-- the line by the string a live printer's currentChar walks.
local NEXT_PRINTER = 44
local function printing()
  local p, seen = F.r32(S.sFirstTextPrinter), {}
  for _ = 1, 8 do
    if p < 0x02000000 or p >= 0x02040000 then break end
    local cur = F.r32(p)
    for _, l in ipairs(LINES) do
      if cur >= l[2] and cur <= l[2] + l[3] then seen[#seen + 1] = l[1] end
    end
    p = F.r32(p + NEXT_PRINTER)
  end
  return seen
end
local function decode(addr, max)
  local out = {}
  for i = 0, (max or 200) - 1 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c == 0x00 then out[#out + 1] = " "
    elseif c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c == 0xAB then out[#out + 1] = "!"
    elseif c == 0xAD then out[#out + 1] = "."
    elseif c == 0xB0 then out[#out + 1] = "."
    elseif c == 0xB4 then out[#out + 1] = "'"
    elseif c == 0xFE or c == 0xFA or c == 0xFB then out[#out + 1] = " "
    else out[#out + 1] = "~" end
  end
  return table.concat(out)
end

-- ---- moving the player ---------------------------------------------------------------------
local function waitFree(frames)
  for _ = 1, (frames or 120) do
    if hasControl() then return true end
    F.press("B", 2); F.idle(10)
  end
  return hasControl()
end
local function warpToCoords(g, m, x, y, tag)
  waitFree(200)
  if F.grp() == g and F.mapn() == m then
    F.warpTo(1, 0, 0, 0, 0, 0, 0, 0, 0, HUB_GROUP, 0, tag .. "_hop")
  end
  for _ = 1, 4 do
    F.dbg(); F.sel(0); F.sel(1); F.idle(20)
    F.spin(d(g)); F.spin(d(m))
    F.press("A", 2)
    for _ = 1, 400 do
      F.w8(S.sWarpDestination + 2, 0xFF)
      F.w16(S.sWarpDestination + 4, x)
      F.w16(S.sWarpDestination + 6, y)
      F.idle(1)
      local px, py = F.pos()
      if F.ow() and F.grp() == g and F.mapn() == m and px == x and py == y then
        F.idle(120)
        for i = 1, 900 do
          if hasControl() then break end
          if i % 20 == 0 then F.press("B", 2) else F.idle(1) end
        end
        F.L(string.format("  WARP %s ok %s", tag, where()))
        return true
      end
    end
    F.bOut(5)
  end
  F.shot(tag .. "_warpfail")
  return false
end

-- ---- the three probes ----------------------------------------------------------------------
-- SURF from the party menu: POKeMON on the Start wheel, A on the lead, SURF (row 1, after SUMMARY;
-- the lead knows no other field move). Returns whether the player ended up surfing and the sorted
-- refusal lines the printer walked.
local function partySurf(tag, shots)
  repel()
  for _ = 1, 160 do if freeOnField() then break end; F.press("B", 2); F.idle(15) end
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_PARTY) then
    for _ = 1, 6 do F.press("B", 2); F.idle(20) end
    return false, "no party icon"
  end
  F.press("A", 2)
  local up = false
  for _ = 1, 150 do
    if F.taskLive(S.Task_HandleChooseMonInput) then up = true; break end
    F.idle(2)
  end
  if not up then return false, "party menu never took input" end
  F.idle(40)
  F.press("A", 2); F.idle(60)
  if not F.taskLive(S.Task_HandleSelectionMenuInput) then return false, "no selection menu" end
  F.press("Down", 2); F.idle(14)
  if shots then F.shot(tag .. "_rows") end
  local wasSurfing = surfing()
  F.press("A", 2)
  local seen = {}
  for i = 1, 600 do
    for _, s in ipairs(printing()) do seen[s] = true end
    if F.ow() and not wasSurfing and surfing() and hasControl() then break end
    if F.taskLive(S.Task_CancelAfterAorBPress) and i > 240 then break end
    F.idle(1)
  end
  local lines = {}
  for k in pairs(seen) do lines[#lines + 1] = k end
  table.sort(lines)
  if shots then F.shot(tag .. "_surf") end
  for _ = 1, 40 do
    if freeOnField() then break end
    F.press("B", 2); F.idle(25)
  end
  return surfing() and not wasSurfing, table.concat(lines, "+")
end

-- A at the water: the field message (gStringVar4), answering a question NO.
local function aPress(tag)
  for _ = 1, 160 do if freeOnField() then break end; F.press("B", 2); F.idle(15) end
  F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2)
  local msg
  for i = 1, 300 do
    if F.r8(S.gStringVar4) ~= 0xFF and not msg then msg = decode(S.gStringVar4, 120); F.idle(30); F.shot(tag .. "_a") end
    if i > 30 and hasControl() and not msg then break end
    F.idle(1)
  end
  for _ = 1, 40 do
    if freeOnField() then break end
    F.press("B", 2); F.idle(25)
  end
  return msg or "nothing"
end

local function fishTask()
  for i = 0, S.Task.count - 1 do
    local t = S.gTasks + i * S.Task.stride
    if F.r8(t + S.Task.isActive) ~= 0 and (F.r32(t + S.Task.func) & ~1) == (S.Task_Fishing & ~1) then return t end
  end
end
-- One Old Rod cast through SELECT: "cast" when the fishing task starts, else "refused:<text>".
local function rod(tag, shots)
  for _ = 1, 160 do if freeOnField() then break end; F.press("B", 2); F.idle(15) end
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_OLD_ROD)
  for k = 0, 6 do F.w16(F.sb1() + S.SaveBlock1.registeredItem + 2 + 2 * k, 0) end
  F.w8(S.gStringVar4, 0xFF)
  F.press("Select", 2)
  local cast, msg = false, nil
  for _ = 1, 240 do
    if fishTask() then cast = true; break end
    if F.r8(S.gStringVar4) ~= 0xFF and not msg then msg = decode(S.gStringVar4, 120) end
    F.idle(1)
  end
  if cast and shots then F.idle(40); F.shot(tag .. "_rod") end
  -- The Gen 2 bite waits for A as long as it takes; a hooked Pokemon is a wild battle, RUN action 3.
  for i = 1, 6000 do
    if hasControl() and not fishTask() then break end
    local t = fishTask()
    local st = t and F.rs16(t + S.Task.data) or -1
    if st == FISHING_WAIT_FOR_A or st == FISHING_A_PRESS_NO_MINIGAME then
      F.press("A", 2)
    elseif (F.cb2() & ~1) == (S.BattleMainCB2 & ~1) then
      F.w8(S.gActionSelectionCursor, 3)
      if i % 10 == 0 then F.press("A", 2) else F.idle(1) end
    elseif i % 8 == 0 then
      F.press("B", 2)
    else
      F.idle(1)
    end
  end
  return cast and "cast" or ("refused:" .. tostring(msg))
end

-- ---- spots ---------------------------------------------------------------------------------
local FLAG_HIDE_SEAFOAM_B3F_BOULDERS = { 0xA40 + 0x46, 0xA40 + 0x47 }
local FLAG_HIDE_SEAFOAM_B4F_BOULDERS = { 0xA40 + 0x4C, 0xA40 + 0x4D }
local FLAG_STOPPED_SEAFOAM_CURRENTS = { 0xA40 + 0x2D2, 0xA40 + 0x2D3 }
-- Route 20's OnTransition hides the dropped boulders while the currents run; a debug warp skips it.
local function currents(on)
  for _, f in ipairs(FLAG_HIDE_SEAFOAM_B3F_BOULDERS) do setFlag(f, on) end
  for _, f in ipairs(FLAG_HIDE_SEAFOAM_B4F_BOULDERS) do setFlag(f, on) end
  for _, f in ipairs(FLAG_STOPPED_SEAFOAM_CURRENTS) do setFlag(f, not on) end
end

local CURRENT_A = "The current is much too fast! SURF can't be used here."
local QUESTION_A = "The water is dyed a deep blue. Would you like to SURF~"
local function seafoam() currents(true) end
-- rod: "cast" or the first glyphs of the refusal; a: the field text (nil = nothing printed);
-- surf: true, or the one line the party menu must print. from: walk onto the spot from here (a warp
-- straight onto a bridge's elevation-15 tile leaves the player at no elevation, free to walk onto
-- the water). then: once surfing, turn this way and probe again with these expectations.
local SPOTS = {
  { tag = "seafoam_b3f_fast", region = "kanto", g = 35, m = 86, x = 20, y = 10, dir = "Down", setup = seafoam,
    rod = "cast", a = CURRENT_A, surf = "current too fast" },
  { tag = "seafoam_b3f_east_fast", region = "kanto", g = 35, m = 86, x = 28, y = 11, dir = "Down", setup = seafoam,
    rod = "cast", a = CURRENT_A, surf = "current too fast" },
  { tag = "seafoam_b4f_fast", region = "kanto", g = 35, m = 87, x = 13, y = 12, dir = "Down", setup = seafoam,
    rod = "cast", a = CURRENT_A, surf = "current too fast" },
  { tag = "four_island_fast", region = "kanto", g = 37, m = 15, x = 5, y = 9, dir = "Left",
    rod = "OAK", a = CURRENT_A, surf = "current too fast" },
  { tag = "route17_road", region = "kanto", g = 37, m = 35, x = 2, y = 5, dir = "Left",
    rod = "OAK", surf = "enjoy cycling" },
  { tag = "route18_road", region = "kanto", g = 37, m = 36, x = 17, y = 7, dir = "Up",
    rod = "OAK", surf = "enjoy cycling" },
  { tag = "seafoam_b3f_calm", region = "kanto", g = 35, m = 86, x = 20, y = 10, dir = "Down",
    setup = function() currents(false) end, rod = "cast", a = QUESTION_A, surf = true },
  { tag = "route12_bridge", region = "kanto", g = 37, m = 30, x = 16, y = 14, dir = "Down",
    rod = "cast", a = QUESTION_A, surf = true },
  { tag = "route119_shore", region = "hoenn", g = 0, m = 34, x = 16, y = 29, dir = "Right",
    rod = "cast", a = QUESTION_A, surf = true,
    then_ = { dir = "Up", tag = "route119_falls_surfing", rod = "DAD", a = "A wall of water is crashing down with a mighty roar.",
      surf = "already surfing" } },
  { tag = "route134_current", region = "hoenn", g = 0, m = 49, x = 28, y = 4, dir = "Left",
    rod = "cast", a = QUESTION_A, surf = true },
  { tag = "route120_bridge_top", region = "hoenn", g = 0, m = 35, x = 12, y = 15, dir = "Up", from = { 6, 15 },
    rod = "DAD", surf = "cant surf here" },
  { tag = "route44_bridge", region = "johto", g = 91, m = 3, x = 20, y = 23, dir = "Up",
    rod = "cast", a = QUESTION_A, surf = true },
  { tag = "newbark_shore", region = "johto", g = 75, m = 0, x = 24, y = 12, dir = "Right",
    rod = "cast", a = QUESTION_A, surf = true },
}

local function case(tag, body)
  if ONLY and not tag:find(ONLY, 1, true) then return end
  F.L("== " .. tag .. " ==")
  local ok, err = pcall(body)
  if not ok then F.check(tag .. ": ran without a Lua error", false, tostring(err)) end
  if F.reportCrash(tag) then F.check(tag .. ": no crash screen", false) end
end

-- Rod, A and the party menu at the tile in front of the player, checked against e.
local function probe(tag, e, dir)
  local x0, y0 = F.pos()
  local onWater = surfing()
  face(dir)
  F.shot(tag .. "_spot")
  local r = rod(tag, true)
  F.L(string.format("  %s rod -> %s %s", tag, r, where()))
  if e.rod == "cast" then
    F.check(tag .. ": the Old Rod casts", r == "cast", r)
  else
    F.check(tag .. ": the Old Rod is refused with the adviser's line", r:find("refused:" .. e.rod, 1, true) == 1, r)
  end
  if e.a ~= nil or e.aNone then
    face(dir)
    local a = aPress(tag)
    F.L(string.format("  %s A -> %s %s", tag, a, where()))
    F.check(tag .. ": A at the water says " .. tostring(e.a), a == e.a, a)
  end
  face(dir)
  local surfed, lines = partySurf(tag, true)
  F.L(string.format("  %s party SURF -> surfed=%s lines=%s %s", tag, tostring(surfed), lines, where()))
  if e.surf == true then
    F.check(tag .. ": SURF from the party menu starts surfing", surfed, lines)
    F.check(tag .. ": control comes back on the water", waitFree(200), where())
  else
    F.check(tag .. ": SURF from the party menu is refused with \"" .. e.surf .. "\"", not surfed and lines == e.surf,
      "lines=" .. lines)
    local x, y = F.pos()
    F.check(tag .. ": the player stays put and keeps the same avatar", x == x0 and y == y0 and surfing() == onWater, where())
    F.check(tag .. ": control comes back", waitFree(200), where())
  end
end

local function rowEdges()
  for _, s in ipairs(SPOTS) do
    case(s.tag, function()
      if s.setup then s.setup() end
      setRegion(s.region)
      local wx, wy = s.x, s.y
      if s.from then wx, wy = s.from[1], s.from[2] end
      if not F.check(s.tag .. ": warp", warpToCoords(s.g, s.m, wx, wy, s.tag), where()) then return end
      if s.from then F.check(s.tag .. ": walks onto the spot", F.leg(s.x, s.y), where()) end
      setRegion(s.region)
      textSpeed(1)
      probe(s.tag, s, s.dir)
      if s.then_ and surfing() then probe(s.then_.tag, s.then_, s.then_.dir) end
    end)
  end
end

-- ---- every shore tile beside fast water ----------------------------------------------------
local SHORE_MAPS = {
  PartySurfFastWaterShores = {
    { tag = "seafoam_b3f", g = 35, m = 86, x = 20, y = 10, setup = seafoam },
    { tag = "seafoam_b4f", g = 35, m = 87, x = 12, y = 12, setup = seafoam },
    { tag = "four_island", g = 37, m = 15, x = 5, y = 6 },
    { tag = "three_island_port", g = 37, m = 49, x = 11, y = 13 },
    { tag = "six_island", g = 37, m = 18, x = 10, y = 23 },
  },
  PartySurfFastWaterShoresSevii = {
    { tag = "two_island", g = 37, m = 13, x = 8, y = 4 },
    { tag = "seven_island", g = 37, m = 17, x = 15, y = 13 },
    { tag = "sevault_canyon_entrance", g = 37, m = 59, x = 7, y = 0 },
    { tag = "birth_island", g = 36, m = 56, x = 14, y = 20 },
    { tag = "navel_rock", g = 36, m = 0, x = 8, y = 12 },
  },
}

local function rowShores(maps)
  local total = 0
  for _, mp in ipairs(maps) do
    case(mp.tag, function()
      if mp.setup then mp.setup() end
      setRegion("kanto")
      -- Load the map on one shore tile; the shore list itself comes from the live grid.
      if not F.check(mp.tag .. ": warp", warpToCoords(mp.g, mp.m, mp.x, mp.y, mp.tag .. "_load"), where()) then
        return
      end
      local shores = fastWaterShores()
      F.L(string.format("  %s: %d shore tiles beside fast water", mp.tag, #shores))
      F.check(mp.tag .. ": the map has shore tiles beside fast water", #shores > 0)
      textSpeed(1)
      local bad = {}
      for i, sh in ipairs(shores) do
        local tag = string.format("%s_%d_%d_%s", mp.tag, sh.x, sh.y, sh.dir)
        local px, py = F.pos()
        local ok
        if math.abs(px - sh.x) + math.abs(py - sh.y) == 1 then
          ok = F.step(px < sh.x and "Right" or px > sh.x and "Left" or py < sh.y and "Down" or "Up")
          local nx, ny = F.pos()
          ok = ok and nx == sh.x and ny == sh.y
        end
        if not ok then ok = warpToCoords(mp.g, mp.m, sh.x, sh.y, tag) end
        if not ok then bad[#bad + 1] = tag .. " unreached" else
          face(sh.dir)
          local r = rod(tag, i == 1)
          local wantRod = sh.open and "cast" or "refused:OAK"
          if r:find(wantRod, 1, true) ~= 1 then bad[#bad + 1] = tag .. " rod=" .. r end
          face(sh.dir)
          local surfed, lines = partySurf(tag, i == 1)
          local x, y = F.pos()
          if surfed or lines ~= "current too fast" then bad[#bad + 1] = tag .. " surf=" .. tostring(surfed) .. "/" .. lines end
          if x ~= sh.x or y ~= sh.y or surfing() then bad[#bad + 1] = tag .. " moved " .. where() end
          if not waitFree(200) then bad[#bad + 1] = tag .. " no control" end
          F.L(string.format("  %s rod=%s surf=%s/%s", tag, r, tostring(surfed), lines))
          total = total + 1
          if F.reportCrash(tag) then bad[#bad + 1] = tag .. " crash"; break end
        end
      end
      F.check(string.format("%s: every shore tile casts or refuses as its current allows and SURF says the current is too fast (%d tiles)",
        mp.tag, #shores), #bad == 0, table.concat(bad, "; "))
    end)
  end
  F.L(string.format("  shore tiles played: %d", total))
end

-- ---- DexNav water searches ---------------------------------------------------------------------
local FLAG_SYS_DEXNAV_SEARCHING = 0x948 + 0xBD
local VAR_DEXNAV_SPECIES = 0x40FE
local DEXNAV_WATER = 1 << 14
-- struct DexNavSearch (dexnav.h), offsets measured with the compiler.
local DN_ENVIRONMENT, DN_TILE_X, DN_TILE_Y = 17, 18, 20
local OE_ELEVATION = 0x0B
local function setVar(id, v) F.w16(F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2, v) end
local function flagOn(id) return (F.r8(F.sb1() + S.SaveBlock1.flags + id // 8) & (1 << (id % 8))) ~= 0 end
local function elevationAt(x, y) return (gridAt(x, y) >> 12) & 0xF end
local function playerElevation() return F.r8(playerObj() + OE_ELEVATION) & 0xF end
-- One R search for species on the water: the picked tile, or nil and why.
local function dexSearch(tag, species)
  for _ = 1, 160 do if freeOnField() then break end; F.press("B", 2); F.idle(15) end
  setVar(VAR_DEXNAV_SPECIES, species | DEXNAV_WATER)
  F.press("R", 2)
  local pick
  for _ = 1, 240 do
    F.idle(1)
    local ptr = F.r32(S.sDexNavSearchDataPtr)
    if flagOn(FLAG_SYS_DEXNAV_SEARCHING) and ptr >= 0x02000000 and ptr < 0x02040000 then
      F.idle(20)
      -- tileX/tileY are map-grid coordinates (the save's position plus 7, GetPlayerDistance).
      pick = { x = F.rs16(ptr + DN_TILE_X) - 7, y = F.rs16(ptr + DN_TILE_Y) - 7, env = F.r8(ptr + DN_ENVIRONMENT) }
      break
    end
  end
  if pick then
    pick.b, pick.c, pick.e = behaviorAt(pick.x, pick.y), collisionAt(pick.x, pick.y), elevationAt(pick.x, pick.y)
  end
  for _ = 1, 3 do
    if not flagOn(FLAG_SYS_DEXNAV_SEARCHING) then break end
    F.press("Start", 2); F.idle(60); F.press("B", 2); F.idle(30)
  end
  -- A failed search leaves "It couldn't be found nearby." up as a sign message.
  if not pick and not tag:match("_%d$") then F.idle(60); F.shot(tag .. "_none") end
  for _ = 1, 160 do if freeOnField() then break end; F.press("B", 2); F.idle(15) end
  -- The debug menu opens with R: unregister, or the next warp starts another search.
  setVar(VAR_DEXNAV_SPECIES, 0)
  return pick
end
-- Overworld wild encounters (local ids 249-252) seen on screen: tile -> behaviour.
local OWE_FIRST, OWE_LAST = 249, 252
local function oweWatch(tag, frames)
  F.w16(F.sb1() + S.SaveBlock1.vars + (VAR_REPEL_STEP_COUNT - 0x4000) * 2, 0)
  local seen, n = {}, 0
  for i = 1, frames do
    for k = 0, 15 do
      local o = S.gObjectEvents + k * S.ObjectEvent.stride
      local lid = F.r8(o + S.ObjectEvent.localId)
      if (F.r8(o) & 1) ~= 0 and lid >= OWE_FIRST and lid <= OWE_LAST then
        local x, y = F.rs16(o + S.ObjectEvent.x) - 7, F.rs16(o + S.ObjectEvent.y) - 7
        local key = string.format("(%d,%d)", x, y)
        if not seen[key] then seen[key] = behaviorAt(x, y); n = n + 1 end
      end
    end
    if (F.cb2() & ~1) == (S.BattleMainCB2 & ~1) then
      F.w8(S.gActionSelectionCursor, 3)
      if i % 10 == 0 then F.press("A", 2) end
    end
    F.idle(1)
  end
  for _ = 1, 160 do if freeOnField() then break end; F.press("B", 2); F.idle(15) end
  local list = {}
  for k, b in pairs(seen) do list[#list + 1] = k .. "=" .. b end
  table.sort(list)
  F.L(string.format("  %s OWE tiles over %d frames: %d %s %s", tag, frames, n, table.concat(list, " "), where()))
  repel()
  return seen
end
local DEXNAV_SPOTS = {
  { tag = "dn_seafoam_b4f_stairs", region = "kanto", g = 35, m = 87, x = 13, y = 12, setup = seafoam, species = 86 },
  { tag = "dn_seafoam_b4f_surfing", region = "kanto", g = 35, m = 87, x = 13, y = 12, dir = "Down", surf = true,
    setup = function() currents(false) end, species = 86 },
  { tag = "dn_route119_falls_surfing", region = "hoenn", g = 0, m = 34, x = 16, y = 29, dir = "Right", surf = true, species = 72 },
  { tag = "dn_route134_current", region = "hoenn", g = 0, m = 49, x = 28, y = 4, dir = "Left", surf = true, species = 72 },
  { tag = "dn_route120_bridge_top", region = "hoenn", g = 0, m = 35, x = 12, y = 15, from = { 6, 15 }, species = 183 },
  { tag = "dn_route44_bridge", region = "johto", g = 91, m = 3, x = 20, y = 23, species = 60 },
  { tag = "dn_route12_bridge", region = "kanto", g = 37, m = 30, x = 16, y = 14, species = 72 },
}
local function rowDexNav()
  setFlag(0x948 + 0xBE, true)
  setFlag(0x948 + 1, true)
  for _, s in ipairs(DEXNAV_SPOTS) do
    case(s.tag, function()
      if s.setup then s.setup() end
      setRegion(s.region)
      local wx, wy = s.x, s.y
      if s.from then wx, wy = s.from[1], s.from[2] end
      if not F.check(s.tag .. ": warp", warpToCoords(s.g, s.m, wx, wy, s.tag), where()) then return end
      if s.from then F.check(s.tag .. ": walks onto the spot", F.leg(s.x, s.y), where()) end
      setRegion(s.region)
      textSpeed(1)
      if s.surf then
        face(s.dir)
        local surfed = partySurf(s.tag, false)
        F.check(s.tag .. ": surfing", surfed, where())
        waitFree(300)
      end
      local av = F.r8(S.gPlayerAvatar + 4)
      local oid = F.r8(S.gPlayerAvatar + 5)
      F.L(string.format("  %s player spriteId=%d objectEventId=%d elevation=%d gObjectEvents[spriteId].elevation=%d %s",
        s.tag, av, oid, playerElevation(), F.r8(S.gObjectEvents + av * S.ObjectEvent.stride + OE_ELEVATION) & 0xF, where()))
      local picks, bad = 0, {}
      for i = 1, 8 do
        local p = dexSearch(i == 1 and s.tag or (s.tag .. "_" .. i), s.species)
        if p then
          picks = picks + 1
          F.L(string.format("  %s pick %d: (%d,%d) mb=%d coll=%d elev=%d env=%d player elev=%d %s", s.tag, i, p.x, p.y, p.b, p.c, p.e,
            p.env, playerElevation(), where()))
          if i == 1 then F.shot(s.tag .. "_pick") end
          if not WATER[p.b] or p.b == MB_SHALLOW_WATER or p.c ~= 0 or p.e ~= playerElevation() or p.env ~= 1 then
            bad[#bad + 1] = string.format("(%d,%d) mb=%d coll=%d elev=%d", p.x, p.y, p.b, p.c, p.e)
          end
        else
          F.L(string.format("  %s pick %d: none %s", s.tag, i, where()))
        end
      end
      F.check(s.tag .. ": every hidden Pokemon is on open water at the player's elevation", #bad == 0, table.concat(bad, "; "))
      if s.surf then
        F.check(s.tag .. ": surfing, a search finds the Pokemon at least once in 8", picks > 0, picks .. " picks")
        local owes, off = oweWatch(s.tag, 1800), {}
        for k, b in pairs(owes) do if not ENCOUNTER_WATER[b] then off[#off + 1] = k .. "=" .. b end end
        F.check(s.tag .. ": overworld wild Pokemon appear only on encounter water", #off == 0, table.concat(off, " "))
      else
        F.check(s.tag .. ": on foot above the water, no search finds a water Pokemon", picks == 0, picks .. " picks")
      end
    end)
  end
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.dbg(); F.idle(30); F.bOut(4); F.idle(30)
  setFlag(FLAG_SYS_POKEMON_GET, true)
  -- Four Island's first arrival plays the rival's scene, written for a player off the ferry: from a
  -- warped-in tile its walk puts the player on the sea. The scene is not this suite's subject.
  runScript({ 0x16, VAR_MAP_SCENE_FOUR_ISLAND & 0xFF, VAR_MAP_SCENE_FOUR_ISLAND >> 8, 1, 0, 0x02 })
  clearParty()
  createMon(SPECIES_LAPRAS, 60, { MOVE_SURF })
  addItem(ITEM_SURF_TOOL, 1)
  addItem(ITEM_OLD_ROD, 1)
  F.check("the party is one Lapras that knows SURF", F.r8(S.gPartiesCount) == 1)
  if SHORE_MAPS[ROW] then rowShores(SHORE_MAPS[ROW])
  elseif ROW == "PartySurfWaterEdgesDexNav" then rowDexNav()
  else rowEdges() end
  F.L(string.format("  frames: %d", emu.framecount()))
  F.finish()
end)

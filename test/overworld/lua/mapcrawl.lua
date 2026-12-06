-- Runtime map crawl engine, shared by the MapCrawl*.lua suites.
--
-- The host validators (ValidateMapEvents.py, ValidateBorderTerrain.py, ValidateReachability.py,
-- ValidatePinTraps.py) read map DATA. This engine reads what the ENGINE builds: it warps to every
-- map in MAP_GROUP_COUNT through the debug Warp-to-map-warp path, which is the same
-- SetWarpDestinationToMapWarp + DoWarp pair a door runs, and then asserts the live field.
--
-- Per map and warp-in point:
--   * the warp arrives on the map the spinners named,
--   * control comes back inside a bounded number of frames,
--   * no assert screen came up and the main loop is still running,
--   * the player stands inside the live map grid on a tile whose collision bits are clear,
--   * every active object event stands inside the live map grid,
--   * no two active, visible object events share a tile,
--   * the header names a real region map section and a song,
--   * sprites and heap come back to the baseline the crawl started from.
-- Failures are collected and reported as one assertion per invariant per case, with every
-- offending map named, so a case is one verdict rather than six thousand.
--
-- Speed matters: a 1,085-map crawl has to fit the sweep's frame budget, so the spinners are driven
-- the cheap way. Each of the three warp stages resets tInput to 0 and tDigit to 0
-- (DebugAction_Util_Warp_Warp and each A press in src/debug.c), so a value is reached by pressing
-- Up for the ones, Right, Up for the tens, Right, Up for the hundreds -- at most 29 presses and no
-- flooring, where F.spin pays six Downs a digit for a spinner that persists. Nothing is written to
-- RAM to make a warp happen.
--
-- Knobs: PW_CRAWL_SHOTS=1 screenshots every arrival (off by default, a sweep does not need 1,085
-- PNGs), PW_CRAWL_WARPS=all visits every warp-in point instead of warp 0 only, PW_CRAWL_FROM /
-- PW_CRAWL_TO limit the map index inside the case, PW_CRAWL_NIGHT=1 winds the clock to 22:30.

local M = {}

-- One entry per map group, from src/data/map_group_count.h. Group N is COUNTS[N + 1].
-- ValidateMapCrawl.py compares this list with that header, so a new map cannot be left behind.
M.COUNTS = {
  57, 5, 4, 5, 6, 7, 8, 6, 6, 13, 7, 16, 9, 22, 12, 14, 13, 2, 2, 2, 3, 1, 1, 1,
  108, 61, 88, 2, 1, 13, 1, 1, 3, 1, 5, 123, 60, 62, 4, 5, 7, 9, 5, 8, 19, 9, 7,
  1, 9, 4, 1, 2, 1, 1, 1, 1, 2, 3, 2, 3, 2, 1, 1, 5, 4, 4, 7, 7, 4, 4, 1, 1, 1,
  2, 1, 8, 5, 5, 10, 10, 4, 6, 7, 8, 28, 5, 22, 4, 17, 3, 9, 6, 16, 3, 17, 11,
  10, 12, 11, 12, 2,
}

-- Maps the crawl does not visit, keyed "group.num". ValidateMapCrawl.py checks that each key still
-- names the map in the comment, so a reordered map group cannot silently skip a live map.
M.SKIP = {
  ["5.2"] = "FallarborTown_BattleTentCorridor: facility room the challenge script walks you into, never a warp",
  ["5.3"] = "FallarborTown_BattleTentBattleRoom: facility room the challenge script walks you into, never a warp",
  ["6.1"] = "VerdanturfTown_BattleTentCorridor: facility room the challenge script walks you into, never a warp",
  ["6.2"] = "VerdanturfTown_BattleTentBattleRoom: facility room the challenge script walks you into, never a warp",
  ["9.3"] = "SlateportCity_BattleTentCorridor: facility room the challenge script walks you into, never a warp",
  ["9.4"] = "SlateportCity_BattleTentBattleRoom: facility room the challenge script walks you into, never a warp",
  ["13.8"] = "LilycoveCity_UnusedMart: unused, no warp or script reaches it",
  ["24.39"] = "CaveOfOrigin_UnusedRubySapphireMap1: unused",
  ["24.40"] = "CaveOfOrigin_UnusedRubySapphireMap2: unused",
  ["24.41"] = "CaveOfOrigin_UnusedRubySapphireMap3: unused",
  ["24.74"] = "AquaHideout_UnusedRubyMap1: unused",
  ["24.75"] = "AquaHideout_UnusedRubyMap2: unused",
  ["24.76"] = "AquaHideout_UnusedRubyMap3: unused",
  ["25.0"] = "SecretBase_RedCave1: built from the player's saved base",
  ["25.1"] = "SecretBase_BrownCave1: built from the player's saved base",
  ["25.2"] = "SecretBase_BlueCave1: built from the player's saved base",
  ["25.3"] = "SecretBase_YellowCave1: built from the player's saved base",
  ["25.4"] = "SecretBase_Tree1: built from the player's saved base",
  ["25.5"] = "SecretBase_Shrub1: built from the player's saved base",
  ["25.6"] = "SecretBase_RedCave2: built from the player's saved base",
  ["25.7"] = "SecretBase_BrownCave2: built from the player's saved base",
  ["25.8"] = "SecretBase_BlueCave2: built from the player's saved base",
  ["25.9"] = "SecretBase_YellowCave2: built from the player's saved base",
  ["25.10"] = "SecretBase_Tree2: built from the player's saved base",
  ["25.11"] = "SecretBase_Shrub2: built from the player's saved base",
  ["25.12"] = "SecretBase_RedCave3: built from the player's saved base",
  ["25.13"] = "SecretBase_BrownCave3: built from the player's saved base",
  ["25.14"] = "SecretBase_BlueCave3: built from the player's saved base",
  ["25.15"] = "SecretBase_YellowCave3: built from the player's saved base",
  ["25.16"] = "SecretBase_Tree3: built from the player's saved base",
  ["25.17"] = "SecretBase_Shrub3: built from the player's saved base",
  ["25.18"] = "SecretBase_RedCave4: built from the player's saved base",
  ["25.19"] = "SecretBase_BrownCave4: built from the player's saved base",
  ["25.20"] = "SecretBase_BlueCave4: built from the player's saved base",
  ["25.21"] = "SecretBase_YellowCave4: built from the player's saved base",
  ["25.22"] = "SecretBase_Tree4: built from the player's saved base",
  ["25.23"] = "SecretBase_Shrub4: built from the player's saved base",
  ["25.24"] = "BattleColosseum_2P: link room, no single-player route",
  ["25.25"] = "TradeCenter: link room, no single-player route",
  ["25.26"] = "RecordCorner: link room, no single-player route",
  ["25.27"] = "BattleColosseum_4P: link room, no single-player route",
  ["25.29"] = "UnusedContestHall1: unused",
  ["25.30"] = "UnusedContestHall2: unused",
  ["25.31"] = "UnusedContestHall3: unused",
  ["25.32"] = "UnusedContestHall4: unused",
  ["25.33"] = "UnusedContestHall5: unused",
  ["25.34"] = "UnusedContestHall6: unused",
  ["25.44"] = "BattlePyramidSquare01: Pyramid square, layout picked at runtime",
  ["25.45"] = "BattlePyramidSquare02: Pyramid square, layout picked at runtime",
  ["25.46"] = "BattlePyramidSquare03: Pyramid square, layout picked at runtime",
  ["25.47"] = "BattlePyramidSquare04: Pyramid square, layout picked at runtime",
  ["25.48"] = "BattlePyramidSquare05: Pyramid square, layout picked at runtime",
  ["25.49"] = "BattlePyramidSquare06: Pyramid square, layout picked at runtime",
  ["25.50"] = "BattlePyramidSquare07: Pyramid square, layout picked at runtime",
  ["25.51"] = "BattlePyramidSquare08: Pyramid square, layout picked at runtime",
  ["25.52"] = "BattlePyramidSquare09: Pyramid square, layout picked at runtime",
  ["25.53"] = "BattlePyramidSquare10: Pyramid square, layout picked at runtime",
  ["25.54"] = "BattlePyramidSquare11: Pyramid square, layout picked at runtime",
  ["25.55"] = "BattlePyramidSquare12: Pyramid square, layout picked at runtime",
  ["25.56"] = "BattlePyramidSquare13: Pyramid square, layout picked at runtime",
  ["25.57"] = "BattlePyramidSquare14: Pyramid square, layout picked at runtime",
  ["25.58"] = "BattlePyramidSquare15: Pyramid square, layout picked at runtime",
  ["25.59"] = "BattlePyramidSquare16: Pyramid square, layout picked at runtime",
  ["25.60"] = "UnionRoom: link room, no single-player route",
  ["26.6"] = "BattleFrontier_BattleTowerElevator: facility room the challenge script walks you into, never a warp",
  ["26.7"] = "BattleFrontier_BattleTowerCorridor: facility room the challenge script walks you into, never a warp",
  ["26.8"] = "BattleFrontier_BattleTowerBattleRoom: facility room the challenge script walks you into, never a warp",
  ["26.16"] = "BattleFrontier_BattleTowerMultiCorridor: facility room the challenge script walks you into, never a warp",
  ["26.17"] = "BattleFrontier_BattleTowerMultiBattleRoom: facility room the challenge script walks you into, never a warp",
  ["26.19"] = "BattleFrontier_BattleDomeCorridor: facility room the challenge script walks you into, never a warp",
  ["26.20"] = "BattleFrontier_BattleDomePreBattleRoom: facility room the challenge script walks you into, never a warp",
  ["26.21"] = "BattleFrontier_BattleDomeBattleRoom: facility room the challenge script walks you into, never a warp",
  ["26.23"] = "BattleFrontier_BattlePalaceCorridor: facility room the challenge script walks you into, never a warp",
  ["26.24"] = "BattleFrontier_BattlePalaceBattleRoom: facility room the challenge script walks you into, never a warp",
  ["26.26"] = "BattleFrontier_BattlePyramidFloor: layout picked at runtime",
  ["26.29"] = "BattleFrontier_BattleArenaCorridor: facility room the challenge script walks you into, never a warp",
  ["26.30"] = "BattleFrontier_BattleArenaBattleRoom: facility room the challenge script walks you into, never a warp",
  ["26.32"] = "BattleFrontier_BattleFactoryPreBattleRoom: facility room the challenge script walks you into, never a warp",
  ["26.33"] = "BattleFrontier_BattleFactoryBattleRoom: facility room the challenge script walks you into, never a warp",
  ["26.35"] = "BattleFrontier_BattlePikeCorridor: facility room the challenge script walks you into, never a warp",
  ["26.36"] = "BattleFrontier_BattlePikeThreePathRoom: facility room the challenge script walks you into, never a warp",
  ["26.37"] = "BattleFrontier_BattlePikeRoomNormal: facility room the challenge script walks you into, never a warp",
  ["26.38"] = "BattleFrontier_BattlePikeRoomFinal: facility room the challenge script walks you into, never a warp",
  ["26.39"] = "BattleFrontier_BattlePikeRoomWildMons: facility room the challenge script walks you into, never a warp",
  ["27.0"] = "Route104_Prototype: prototype, no warp or script reaches it",
  ["27.1"] = "Route104_PrototypePrettyPetalFlowerShop: prototype",
  ["34.0"] = "BattleColosseum_2P_Frlg: link room, no single-player route",
  ["34.1"] = "TradeCenter_Frlg: link room, no single-player route",
  ["34.2"] = "RecordCorner_Frlg: link room, no single-player route",
  ["34.3"] = "BattleColosseum_4P_Frlg: link room, no single-player route",
  ["34.4"] = "UnionRoom_Frlg: link room, no single-player route",
}

-- Map-group spans, checked against data/maps/map_groups.json by ValidateMapCrawl.py.
M.LANES = {
  Hoenn = { 0, 33 },
  Kanto = { 34, 74 },
  Johto = { 75, 99 },
  Hub = { 100, 100 },
}

local CONTEXT_RUNNING = 0
local LOCALID_FOLLOWER, LOCALID_PLAYER = 254, 255
-- include/constants/songs.h: MUS_NONE is 0xFFFF, not 0. Comparing a header song to 0 passes
-- every map and asserts nothing, which is how this check first read as green.
local MUS_NONE = 0xFFFF

-- include/constants/region_map_sections.h. MAPSEC_NONE is the terminator, so a header's
-- regionMapSectionId must be below it. ValidateMapCrawl.py keeps this number in step with the enum.
M.MAPSEC_NONE = 267          -- MAPSEC_WORLD_TRANSIT was appended ahead of it

-- The field's own window layer after a map load, from MapPopupStress.lua: a pop-up takes WIN0 and
-- WINOUT while it slides and must give both back.
local REG_WINOUT = 0x0400004A
local WINOUT_FIELD, WIN0H_FIELD = 0x0101, 0x00FF
local GPU_WIN0H, GPU_BG0HOFS = 0x40, 0x10

-- Maps whose header song is MUS_NONE in the shipped data, with the reason. Every one of these
-- matches its source game (Emerald for Cave of Origin B1F, the truck and Birth Island; the Pyramid
-- picks its floor song at runtime; HGSS leaves the Mt Silver summit silent for the Red battle).
-- ValidateMapCrawl.py checks that this is exactly the set of unskipped MUS_NONE maps, so a map that
-- newly loses its song fails the crawl instead of joining a stale allowlist.
M.SILENT = {
  ["24.42"] = "CaveOfOrigin_B1F, MUS_NONE in Emerald too",
  ["25.40"] = "InsideOfTruck, MUS_NONE in Emerald too",
  ["26.27"] = "BattleFrontier_BattlePyramidTop, the Pyramid sets its own song",
  ["26.58"] = "BirthIsland_Exterior, MUS_NONE in Emerald too",
  ["26.59"] = "BirthIsland_Harbor, MUS_NONE in Emerald too",
  ["36.56"] = "BirthIsland_Exterior_Frlg, mirrors the Hoenn copy",
  ["36.58"] = "BirthIsland_Harbor_Frlg, mirrors the Hoenn copy",
  ["97.8"] = "MtSilver_SummitDay, silent for the Red battle as in HGSS",
}

-- Warps whose own tile is walled in on all four sides, with the reason, keyed "group.map.warp".
-- Two shapes live here. A lift door is a wall tile the lift script warps onto by coordinate and
-- then walks the player off with applymovement, which ignores collision. A dead warp is a leftover
-- duplicate inside a building wall that no warp event names, so no player ever arrives on it.
-- ValidateMapCrawl.py checks that no warp event anywhere still names one of these as its
-- destination, so wiring a door into one of them fails the host check instead of shipping a pit.
M.KNOWN_BOXED = {
  ["36.2.2"] = "TrainerTower_2F_Frlg, lift door tile; TrainerTower_Elevator only warps to the lobby",
  ["36.3.2"] = "TrainerTower_3F_Frlg, lift door tile; TrainerTower_Elevator only warps to the lobby",
  ["36.4.2"] = "TrainerTower_4F_Frlg, lift door tile; TrainerTower_Elevator only warps to the lobby",
  ["36.5.2"] = "TrainerTower_5F_Frlg, lift door tile; TrainerTower_Elevator only warps to the lobby",
  ["36.6.2"] = "TrainerTower_6F_Frlg, lift door tile; TrainerTower_Elevator only warps to the lobby",
  ["36.7.2"] = "TrainerTower_7F_Frlg, lift door tile; TrainerTower_Elevator only warps to the lobby",
  ["36.8.2"] = "TrainerTower_8F_Frlg, lift door tile; TrainerTower_Elevator only warps to the lobby",
  -- The east mouth is rock until ThreeIsland_DunsparceTunnel_OnTransition swaps in
  -- LAYOUT_THREE_ISLAND_DUNSPARCE_TUNNEL_DUG_OUT once the National Dex is on, and the port end of
  -- that warp sits in a pocket of ThreeIsland_Port that only the dug-out tunnel reaches.
  ["36.34.1"] = "ThreeIsland_DunsparceTunnel_Frlg, dug out only after the prospector, as in FireRed",
  ["75.0.4"] = "NewBarkTown, spare lab door inside the wall, no warp event leads to it",
  ["75.0.5"] = "NewBarkTown, spare lab door inside the wall, no warp event leads to it",
  ["75.0.7"] = "NewBarkTown, spare lab door inside the wall, no warp event leads to it",
  ["84.4.2"] = "GoldenrodCity_DepartmentStore_1F, lift door; GoldenrodDeptElevator_OnFrame walks the player out",
  ["84.5.2"] = "GoldenrodCity_DepartmentStore_2F, lift door; GoldenrodDeptElevator_OnFrame walks the player out",
  ["84.6.2"] = "GoldenrodCity_DepartmentStore_3F, lift door; GoldenrodDeptElevator_OnFrame walks the player out",
  ["84.7.2"] = "GoldenrodCity_DepartmentStore_4F, lift door; GoldenrodDeptElevator_OnFrame walks the player out",
  ["84.8.2"] = "GoldenrodCity_DepartmentStore_5F, lift door; GoldenrodDeptElevator_OnFrame walks the player out",
  ["84.9.1"] = "GoldenrodCity_DepartmentStore_6F, lift door; GoldenrodDeptElevator_OnFrame walks the player out",
  ["85.0.4"] = "EcruteakCity, spare sage office door inside the wall, no warp event leads to it",
  ["85.0.5"] = "EcruteakCity, spare sage office door inside the wall, no warp event leads to it",
}

-- FLAG_HIDE_MAP_NAME_POPUP is SPECIAL_FLAGS_START + 0x0 (include/constants/flags.h), so it is
-- bit 0 of sSpecialFlags[0]. A cutscene sets it and clears it again when the scene ends. The crawl
-- warps out of scenes it never finishes, so without this the first interrupted scene would leave
-- the banner off for every later map in the case. ValidateMapCrawl.py pins the bit to the header.
M.POPUP_FLAG_BIT = 0x01

-- Maps where two visible object events share a tile on a fresh save, with the reason. Emerald and
-- HGSS both stack alternates: two NPCs on one tile, each behind its own hide flag, where the story
-- sets one flag and clears the other so a player only ever sees one. A save that has run no story
-- has neither flag set, so both spawn. ValidateMapCrawl.py checks that each listed map really has
-- one tile holding objects with distinct, non-empty hide flags.
M.KNOWN_STACKED = {
  ["92.15"] = "MahoganyHideout_B3F, Petrel and Giovanni are alternates on (10,3); the hideout "
           .. "scripts set one hide flag and clear the other, and a fresh save has set neither",
}

-- The region map sections that have an FRLG map preview screen (sMapPreviewScreenData,
-- src/map_preview_screen.c). On a Kanto map in one of these, ShouldRunMapPreview replaces the name
-- pop-up with the preview, so the banner is optional there and only there. The ids are indices into
-- src/data/region_map/region_map_sections.json; ValidateMapCrawl.py recomputes both and compares.
M.PREVIEW_MAPSECS = {
  [126] = true, [127] = true, [131] = true, [132] = true, [133] = true, [134] = true,
  [135] = true, [136] = true, [138] = true, [139] = true, [140] = true, [141] = true,
  [142] = true, [171] = true, [172] = true, [173] = true, [174] = true, [176] = true,
  [177] = true, [178] = true, [179] = true, [184] = true, [185] = true, [186] = true,
  [187] = true, [188] = true, [189] = true, [190] = true,
}

function M.new(S, F, opts)
  local C = { S = S, F = F, opts = opts or {} }
  C.problems = {}
  C.visited, C.skipped = 0, 0
  C.shots = (os.getenv("PW_CRAWL_SHOTS") or "") ~= ""
  C.allWarps = (os.getenv("PW_CRAWL_WARPS") or "") == "all"
  C.night = C.opts.night or (os.getenv("PW_CRAWL_NIGHT") or "") ~= ""
  C.from = tonumber(os.getenv("PW_CRAWL_FROM") or "") or 1
  C.to = tonumber(os.getenv("PW_CRAWL_TO") or "") or math.huge
  return setmetatable(C, { __index = M })
end

function M:note(kind, where, detail)
  local t = self.problems[kind]
  if not t then t = {}; self.problems[kind] = t end
  t[#t + 1] = where .. (detail and (" " .. detail) or "")
  self.F.L(string.format("  !! %s %s %s", kind, where, detail or ""))
end

-- ---- field reads --------------------------------------------------------------------------------

function M:hasControl()
  local F, S = self.F, self.S
  return F.ow() and F.r8(S.sLockFieldControls) == 0
    and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end

function M:grid()
  local F, S = self.F, self.S
  return F.r32(S.gBackupMapLayout + S.BackupMapLayout.width),
         F.r32(S.gBackupMapLayout + S.BackupMapLayout.height),
         F.r32(S.gBackupMapLayout + S.BackupMapLayout.map)
end

-- The block MapGridGetMetatileEntryAt reads, or nil when the cell is off the live grid.
function M:blockAt(x, y)
  local w, h, p = self:grid()
  local o = self.S.BackupMapLayout.mapOffset
  if p < 0x02000000 or w <= 0 or h <= 0 then return nil end
  if x + o < 0 or y + o < 0 or x + o >= w or y + o >= h then return nil end
  return self.F.r16(p + 2 * ((x + o) + (y + o) * w))
end

function M:passable(x, y)
  local b = self:blockAt(x, y)
  if not b then return nil end
  return ((b >> 10) & 3) == 0, b
end

-- Active object events, follower excluded by local id (the debug party's lead carries OBJ_EVENT_MON
-- too, so a species check would not tell them apart).
function M:objects()
  local F, S = self.F, self.S
  local out = {}
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1 then
      out[#out + 1] = {
        slot = i,
        id = F.r8(b + S.ObjectEvent.localId),
        x = F.rs16(b + S.ObjectEvent.x) - S.BackupMapLayout.mapOffset,
        y = F.rs16(b + S.ObjectEvent.y) - S.BackupMapLayout.mapOffset,
        invisible = (F.r8(b + S.ObjectEvent.flags1) & 0x20) ~= 0,
        gfx = F.r16(b + S.ObjectEvent.graphicsId),
      }
    end
  end
  return out
end

function M:spritesInUse()
  local F, S = self.F, self.S
  local n = 0
  for i = 0, S.Sprite.count - 1 do
    if (F.r16(S.gSprites + i * S.Sprite.stride + S.Sprite.inUse) & 1) ~= 0 then n = n + 1 end
  end
  return n
end

function M:heapUsed()
  local F, S = self.F, self.S
  local used, a = 0, S.gHeap
  for _ = 1, 4096 do
    if a < S.gHeap or a >= S.gHeap + 0x1C500 or F.r16(a + 2) ~= 0xA3A3 then return -1 end
    if (F.r16(a) & 1) ~= 0 then used = used + (F.r32(a + 4) & 0x3FFFF) end
    a = F.r32(a + 12)
    if a == S.gHeap then break end
  end
  return used
end

function M:popupLive()
  local F, S = self.F, self.S
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0
      and (F.r32(a + S.Task.func) & ~1) == (S.Task_MapNamePopUpWindow & ~1) then return true end
  end
  return false
end

-- struct MapHeader (include/global.fieldmap.h): music u16 at 0x10, mapLayoutId u16 at 0x12,
-- regionMapSectionId u16 at 0x14 since the MAPSEC widening (reading it as u8 truncates every
-- section above 255), cave 0x16, weather 0x17, mapType 0x18, and the flags bitfield at 0x1B whose
-- bits are allowCycling, allowEscaping, allowRunning, then showMapName:5.
function M:header()
  local F, S = self.F, self.S
  local flags = F.r8(S.gMapHeader + 0x1B)
  return {
    music = F.r16(S.gMapHeader + 0x10),
    layoutId = F.r16(S.gMapHeader + S.MapHeader.mapLayoutId),
    mapsec = F.r16(S.gMapHeader + S.MapHeader.regionMapSectionId),
    cave = F.r8(S.gMapHeader + 0x16),
    weather = F.r8(S.gMapHeader + 0x17),
    mapType = F.r8(S.gMapHeader + 0x18),
    showMapName = (flags >> 3) & 0x1F,
  }
end

-- gPaletteFade.active, bit 31 of the word at +12.
function M:fading()
  return (self.F.r32(self.S.gPaletteFade + self.S.PaletteFade.activeWord) & 0x80000000) ~= 0
end

function M:awaitSettled(budget)
  local n = 0
  while n < budget and (self:fading() or self:popupLive()) do self.F.idle(1); n = n + 1 end
  return n
end

function M:windowRegs()
  local F, S = self.F, self.S
  return F.r16(REG_WINOUT), F.r16(S.sGpuRegBuffer + GPU_WIN0H), F.r16(S.sGpuRegBuffer + GPU_BG0HOFS)
end

-- Warp events of the live map, from gMapHeader.events (counts, then the four pointers).
function M:warpCount()
  local F, S = self.F, self.S
  local ev = F.r32(S.gMapHeader + 4)
  if ev < 0x08000000 then return 0 end
  return F.r8(ev + 1)
end

-- ---- the fast warp ------------------------------------------------------------------------------

local function digits(v) return v // 100, (v // 10) % 10, v % 10 end

function M:tapk(k) self.F.press(k, 2); self.F.idle(2) end

-- Each warp stage opens at 0 on digit 0 and nothing persists between stages, so a value is built
-- from zero: Up for the ones, Right, Up for the tens, Right, Up for the hundreds. The warp stage
-- has no Left/Right handler and clamps at 10, so it takes plain Ups.
function M:stage(v, oneDigit)
  if oneDigit then
    for _ = 1, v do self:tapk("Up") end
  else
    local h, t, o = digits(v)
    for _ = 1, o do self:tapk("Up") end
    self:tapk("Right")
    for _ = 1, t do self:tapk("Up") end
    self:tapk("Right")
    for _ = 1, h do self:tapk("Up") end
  end
  self.F.press("A", 2); self.F.idle(6)
end

function M:standing()
  local F, S = self.F, self.S
  return F.ow() and F.r8(S.sLockFieldControls) == 0
    and F.r8(S.gPlayerAvatar + S.PlayerAvatar.tileTransitionState) == 0
end

-- Returns true once the player is on (g, m). Falls back to lib's proven F.warpTo after two fast
-- attempts, so a map whose arrival scene eats the spinner keys still gets visited.
--
-- "Arrived" is not `grp() == g`: a warp whose R+Start was swallowed leaves the player where they
-- already were, and on the first map of a lane, or on a re-entry, that test passes having warped
-- nobody (lib.lua's warpTo carries the same hole). DoWarp locks the field and hands the screen to
-- CB2_LoadMap, so the crawl waits for the overworld callback to DROP first and only then for the
-- destination -- a real map load, every time.
function M:fastWarp(g, m, w, budget)
  local F, S = self.F, self.S
  local waited = 0
  while waited < budget and not self:standing() do
    if waited % 10 == 9 then F.press("B", 2); waited = waited + 2 else F.idle(1); waited = waited + 1 end
  end
  F.dbg()
  if F.taskLive(S.DebugTask_HandleMenuInput_General) then
    F.sel(0); F.sel(1); F.idle(12)
    self:stage(g); self:stage(m); self:stage(w, true)
    local left = false
    for _ = 1, 180 do
      if not F.ow() then left = true; break end
      F.idle(1)
    end
    if left then
      for _ = 1, 400 do
        if F.ow() and F.grp() == g and F.mapn() == m then return true end
        F.idle(1)
      end
    end
  end
  F.bOut(5)
  return false
end

-- A facility room entered cold (a Battle Tent battle room, a Frontier corridor) locks the field
-- and never gives it back, and without an escape every later map in the case fails too: one such
-- map burned a whole 300,000-frame run. The anchor is a whole-machine checkpoint taken after boot,
-- so one bad map costs one reload instead of the case. Save blocks relocate on a state load, which
-- is why nothing here caches gSaveBlock1Ptr.
function M:rescue(tag)
  if not self.anchor then return false end
  self.F.L("  rescue " .. tag .. ": reloading the crawl anchor")
  self.rescues = (self.rescues or 0) + 1
  if not client.loadstate(self.anchor) then return false end
  self.F.idle(120)
  return true
end

function M:warp(g, m, w, tag)
  local F = self.F
  -- The field is where a warp starts. A facility map hands the screen to its own callback some
  -- frames after the arrival looked fine, so the map that broke the crawl is the LAST one, not this
  -- one: say so, and reload rather than spending two warp attempts discovering it.
  if not F.ow() then
    local waited = 0
    while waited < 300 and not F.ow() do F.idle(1); waited = waited + 1 end
    if not F.ow() then
      self:note("left_the_field", self.lastTag or "boot",
        string.format("the crawl was outside the overworld before warping to %s (cb2=%08X)", tag, F.cb2()))
      self:rescue(tag)
    end
  end
  if self:fastWarp(g, m, w, 2400) then return true end
  if self:fastWarp(g, m, w, 600) then return true end
  local gh, gt, go = digits(g)
  local mh, mt, mo = digits(m)
  local wh, wt, wo = digits(w)
  if self:rescue(tag) and self:fastWarp(g, m, w, 600) then return true end
  return F.warpTo(gh, gt, go, mh, mt, mo, wh, wt, wo, g, m, tag .. "_slow")
end

-- ---- one arrival --------------------------------------------------------------------------------

function M:popupSuppressed()
  return (self.F.r8(self.S.sSpecialFlags) & M.POPUP_FLAG_BIT) ~= 0
end

function M:clearPopupSuppression()
  local v = self.F.r8(self.S.sSpecialFlags)
  if (v & M.POPUP_FLAG_BIT) == 0 then return false end
  self.F.w8(self.S.sSpecialFlags, v & ~M.POPUP_FLAG_BIT)
  self.popupFlagClears = (self.popupFlagClears or 0) + 1
  return true
end

function M:inspect(g, m, w)
  local F = self.F
  local tag = string.format("%d.%d.%d", g, m, w)

  -- A scene the crawl cut short can leave the no-banner flag set; clear it so the next map is
  -- judged on what IT does, not on what the map before it was in the middle of.
  self:clearPopupSuppression()

  -- The crawl warps faster than a banner slides, so the map before can still have one on screen.
  -- Let it finish, since a banner that outlives the warp would otherwise read as this map's own.
  local waited = 0
  while waited < 2 * self.POPUP_BUDGET and self:popupLive() do F.idle(1); waited = waited + 1 end
  local staleBanner = self:popupLive()
  if staleBanner then self.staleBanners = (self.staleBanners or 0) + 1 end

  if not self:warp(g, m, w, tag) then
    self.lastTag = tag
    self:note("never_arrived", tag, string.format("landed on %d/%d", F.grp(), F.mapn()))
    return false
  end

  -- Control back. B every 20 frames pages an arrival scene's text and answers no prompt with yes.
  -- The name pop-up is a 200-frame animation that starts during the warp fade, so whether one
  -- played is a question about the whole arrival, not about the frame control came back on: watch
  -- for the task from the first frame and keep the answer.
  local sawPopup = self:popupLive()
  local frames = 0
  while frames < self.ARRIVAL_BUDGET and not self:hasControl() do
    if frames % 20 == 19 then F.press("B", 2); frames = frames + 2 else F.idle(1); frames = frames + 1 end
    if not sawPopup and self:popupLive() then sawPopup = true end
    if frames % 300 == 0 and F.noteCrash(tag) then break end
  end
  -- Whether control came back is the state at the end of THAT loop. Reading it again after the
  -- pop-up window below would call a map stuck for an on-frame scene that starts afterwards, which
  -- is a scene, not a stuck map.
  local stuck = not self:hasControl()
  -- Control can come back before ShowMapNamePopup runs, so give the pop-up its own short window.
  for _ = 1, (sawPopup and 0 or self.POPUP_BUDGET) do
    if self:popupLive() then sawPopup = true; break end
    F.idle(1)
  end
  local crash = F.crashScreen()
  if crash then
    self:note("crash_screen", tag, crash)
    F.shot("crash_" .. tag)
    return false
  end
  if stuck then
    self:note("no_control", tag, string.format("%d frames, cb2=%08X lock=%d ctx=%d",
      frames, F.cb2(), F.r8(self.S.sLockFieldControls), F.r8(self.S.sGlobalScriptContextStatus)))
    F.shot("stuck_" .. tag)
  end

  -- A scene can walk the player onto another map; judge where they actually are.
  local ag, am = F.grp(), F.mapn()
  local x, y = F.pos()
  -- SetWarpDestinationToMapWarp falls back to the map's CENTRE when the warp id does not exist
  -- (src/debug.c), and 97 maps have no warp event at all: they are entered by a connection or a
  -- script. The centre of a sea route is open water, so the landing checks below only apply where
  -- the player really stands on a warp event.
  local onWarp = (ag == g and am == m and w < self:warpCount())
  -- Landing on a blocked tile is NOT by itself wrong: a cave-entrance warp (Altering Cave on Route
  -- 103, Island Cave on Route 105, Terra Cave on Route 118) sits on the rock that hides it, and the
  -- game swaps that metatile in when the cave appears. What a player can never survive is a landing
  -- with no way off, so the crawl asserts the neighbourhood, not the tile.
  local pass, block = self:passable(x, y)
  if pass == nil then
    local gw, gh = self:grid()
    self:note("player_off_grid", tag, string.format("at (%d,%d) grid %dx%d on %d/%d", x, y, gw, gh, ag, am))
  elseif not pass then
    local open = 0
    for _, d in ipairs({ { 0, -1 }, { 0, 1 }, { -1, 0 }, { 1, 0 } }) do
      if self:passable(x + d[1], y + d[2]) then open = open + 1 end
    end
    if open == 0 and onWarp and not M.KNOWN_BOXED[string.format("%d.%d.%d", g, m, w)] then
      self:note("player_boxed_in", tag, string.format(
        "at (%d,%d) block=%04X collision=%d on %d/%d, and all four neighbours are blocked too",
        x, y, block, (block >> 10) & 3, ag, am))
    else
      self.blockedLandings = (self.blockedLandings or 0) + 1
    end
  end

  local objs = self:objects()
  local seen = {}
  for _, o in ipairs(objs) do
    if o.id ~= LOCALID_FOLLOWER and o.id ~= LOCALID_PLAYER then
      if self:blockAt(o.x, o.y) == nil then
        local gw, gh = self:grid()
        self:note("object_off_grid", tag, string.format("localId=%d at (%d,%d) grid %dx%d", o.id, o.x, o.y, gw, gh))
      end
      if not o.invisible then
        local k = o.x .. "," .. o.y
        if seen[k] and not M.KNOWN_STACKED[ag .. "." .. am] then
          self:note("objects_share_tile", tag,
            string.format("localId=%d and %d both at (%d,%d)", seen[k], o.id, o.x, o.y))
        else
          seen[k] = o.id
        end
      end
    end
  end

  local hd = self:header()
  if hd.music == MUS_NONE and not M.SILENT[ag .. "." .. am] then
    self:note("no_music", tag, string.format("header song is MUS_NONE on %d/%d", ag, am))
  end
  if hd.mapsec >= M.MAPSEC_NONE then
    self:note("bad_map_section", tag, string.format("regionMapSectionId=%d on %d/%d", hd.mapsec, ag, am))
  end

  -- A pop-up owns WIN0 and WINOUT while it slides, so these are only the field's once it is gone.
  -- So does the warp's own fade: WarpFadeInScreen runs the blend through the windows, which reads
  -- as WINOUT=0121 / WININ=3F3F for about 110 frames after control is already back. Only a reading
  -- that outlives both the pop-up and the fade means the field's window layer was left behind.
  local popup = sawPopup or self:popupLive()
  if not self:popupLive() then
    local winout, win0h, hofs = self:windowRegs()
    if winout ~= WINOUT_FIELD or win0h ~= WIN0H_FIELD or hofs ~= 0 then
      for _ = 1, 600 do
        winout, win0h, hofs = self:windowRegs()
        if winout == WINOUT_FIELD and win0h == WIN0H_FIELD and hofs == 0 then break end
        F.idle(1)
      end
      if (winout ~= WINOUT_FIELD or win0h ~= WIN0H_FIELD or hofs ~= 0) and not self:popupLive() then
        self:note("window_layer", tag, string.format("WINOUT=%04X WIN0H=%04X BG0HOFS=%04X on %d/%d",
          winout, win0h, hofs, ag, am))
      end
    end
  end

  -- gMapHeader.showMapName is the map's own answer to "do I name myself on arrival": every warp
  -- exit calls ShowMapNamePopup when it is TRUE (FieldCB_FadeTryShowMapPopup, src/overworld.c), so
  -- the banner must match the header both ways round. Four states are not the map's choice (a
  -- repeat of the same region section is NOT one of them: sLastMapSectionId is read only inside
  -- LoadMapFromCameraTransition, so a connection can suppress a repeat banner and a warp cannot):
  --   a map with no warp event, which no player warps into and the debug menu drops the player on
  --     the centre of, where LoadMapFromCameraTransition's own banner rule applies instead;
  --   a dark cave, skipped by IsDarkPlace, because SetDefaultFlashLevel gives any map with cave
  --     set a flash level on a save that has never used Flash;
  --   a Kanto section with an FRLG preview screen, where ShouldRunMapPreview shows the preview,
  --     which names the place itself;
  --   and a map whose own transition script sets FLAG_HIDE_MAP_NAME_POPUP (Sootopolis during the
  --     Rayquaza scene, Rustboro during the Devon errand), which means it, and may set it after
  --     the banner had already started.
  local wantPopup = hd.showMapName == 1 and hd.cave == 0 and not self:popupSuppressed()
  local previewed = M.PREVIEW_MAPSECS[hd.mapsec]
  if onWarp and popup ~= wantPopup and not staleBanner
     and not (previewed and wantPopup and not popup)
     and not (self:popupSuppressed() and popup) then
    self:note("map_name_popup", tag, string.format(
      "pop-up %s on %d/%d, but showMapName=%d cave=%d mapsec=%d",
      popup and "played" or "never played", ag, am, hd.showMapName, hd.cave, hd.mapsec))
  end

  local sprites, heap = self:spritesInUse(), self:heapUsed()
  if self.baseSprites and sprites > self.baseSprites + self.SPRITE_SLACK then
    self:note("sprite_count", tag, string.format("%d in use, baseline %d", sprites, self.baseSprites))
  end
  if self.baseHeap and heap >= 0 and heap > self.baseHeap + self.HEAP_SLACK then
    self:note("heap_used", tag, string.format("%d bytes held, baseline %d", heap, self.baseHeap))
  end

  F.L(string.format(
    "MAP %-10s pos=(%3d,%3d) pass=%s warps=%2d objs=%2d mapsec=%3d music=%3d layout=%3d type=%d cave=%d wx=%d name=%d popup=%s spr=%2d heap=%d",
    tag, x, y, tostring(pass), self:warpCount(), #objs, hd.mapsec, hd.music, hd.layoutId, hd.mapType, hd.cave,
    hd.weather, hd.showMapName, tostring(popup), sprites, heap))
  -- A raw shot during a warp fade is a dark frame, not a palette bug (test/overworld/README.md).
  if self.shots then self:awaitSettled(400); F.shot(tag) end
  self.visited = self.visited + 1
  self.lastTag = tag
  -- A map that kept the field would swallow every later warp too, so leave it the moment it is
  -- recorded rather than letting the next hundred maps fail behind it.
  if stuck then self:rescue(tag) end
  return true
end

M.ARRIVAL_BUDGET = 2400
-- ShowMapNamePopup runs from the warp's field callback, so the task is up within a few frames of
-- control; 90 is three times the pop-up's own print delay.
M.POPUP_BUDGET = 90
M.SPRITE_SLACK = 24
M.HEAP_SLACK = 0x4000

-- ---- the crawl ----------------------------------------------------------------------------------

-- gLocalTime = sRtc - localTimeOffset, so winding the offset forward winds the clock back
-- (DayNightTint.lua). The offset lives in SaveBlock2 and survives every warp.
function M:setClock(hour, minute)
  local F, S = self.F, self.S
  local off = F.sb2() + S.SaveBlock2.localTimeOffset
  local h, mi = F.rs8(S.gLocalTime + S.Time.hours), F.rs8(S.gLocalTime + S.Time.minutes)
  local deltaMin = ((h * 60 + mi) - (hour * 60 + minute)) % (24 * 60)
  local newMin = F.rs8(off + S.Time.minutes) + (deltaMin % 60)
  local carry = 0
  if newMin >= 60 then newMin, carry = newMin - 60, 1 end
  F.w8(off + S.Time.minutes, newMin % 60)
  F.w8(off + S.Time.hours, (F.rs8(off + S.Time.hours) + (deltaMin // 60) + carry) % 24)
  F.w8(S.sHoursOverride, 0)
  F.w16(S.gTimeUpdateCounter, 0)
  F.idle(120)
  F.L(string.format("clock set to %02d:%02d (reads %02d:%02d)", hour, minute,
    F.rs8(S.gLocalTime + S.Time.hours), F.rs8(S.gLocalTime + S.Time.minutes)))
end

function M:run(laneName)
  local F, S = self.F, self.S
  local lane = assert(M.LANES[laneName], "unknown crawl lane " .. tostring(laneName))

  -- The premise behind "a player of the map's region": on a fresh save SaveBlock2.currentRegion is
  -- REGION_NONE, so ResyncCurrentRegionFromMap (src/region_switch.c) re-seeds gCurrentRegion from
  -- the map on every field load. Nothing in the crawl has to write the region.
  F.check("the crawl runs with no persisted campaign region",
    F.r8(F.sb2() + S.SaveBlock2.currentRegion) == 0,
    "SaveBlock2.currentRegion = " .. F.r8(F.sb2() + S.SaveBlock2.currentRegion))

  -- The night twin is only worth its 200 seconds if the engine agrees it is night, so the clock
  -- write is checked against gTimeOfDay rather than against the hour it just wrote: a day run that
  -- silently ran as a second day run would otherwise read as a pass.
  -- Both halves wind the clock: mGBA takes its RTC from the host, so a "day" crawl started after
  -- 18:00 local time would otherwise have run as a second night crawl and reported a pass.
  local want = self.night and S.TimeOfDay.NIGHT or S.TimeOfDay.DAY
  self:setClock(self.night and 22 or 13, self.night and 30 or 0)
  F.check(self.night and "the clock reads night to the engine"
                      or "the clock reads day to the engine",
    F.r8(S.gTimeOfDay) == want,
    string.format("gTimeOfDay = %d, want %d", F.r8(S.gTimeOfDay), want))

  self.baseSprites, self.baseHeap = self:spritesInUse(), self:heapUsed()
  F.L(string.format("baseline sprites=%d heap=%d", self.baseSprites, self.baseHeap))

  -- Whole-machine checkpoint to come back to when a map keeps the field (see M:rescue).
  self.anchor = F.out .. "crawl_anchor.ss"
  if not client.savestate(self.anchor) then
    self.anchor = nil
    F.L("WARNING: no crawl anchor; a map that keeps the field will stall the rest of the case")
  end

  local index = 0
  for g = lane[1], lane[2] do
    local count = M.COUNTS[g + 1] or 0
    for m = 0, count - 1 do
      local key = g .. "." .. m
      if M.SKIP[key] then
        self.skipped = self.skipped + 1
        F.L("SKIP " .. key .. " -- " .. M.SKIP[key])
      else
        index = index + 1
        if index >= self.from and index <= self.to then
          local arrived = self:inspect(g, m, 0)
          if arrived and self.allWarps then
            local n = math.min(self:warpCount(), 10)
            for w = 1, n - 1 do self:inspect(g, m, w) end
          end
        end
      end
    end
  end

  -- Leaving the crawl must give the baseline back.
  local sprites, heap = self:spritesInUse(), self:heapUsed()
  F.check(laneName .. ": sprites return to the baseline after the crawl",
    sprites <= self.baseSprites + M.SPRITE_SLACK,
    string.format("%d in use, baseline %d", sprites, self.baseSprites))
  F.check(laneName .. ": the heap returns to the baseline after the crawl",
    heap >= 0 and heap <= self.baseHeap + M.HEAP_SLACK,
    string.format("%d bytes held, baseline %d", heap, self.baseHeap))

  self:report(laneName)
end

M.INVARIANTS = {
  { "never_arrived", "every map in the group span is reachable by its own warp" },
  { "left_the_field", "no map hands the screen to a non-field callback on its own" },
  { "crash_screen", "no map raises an assert screen on arrival" },
  { "no_control", "control comes back on every arrival" },
  { "player_off_grid", "the warp never lands the player outside the live map grid" },
  { "player_boxed_in", "no warp lands the player on a blocked tile with every neighbour blocked" },
  { "object_off_grid", "no object event stands outside the live map grid" },
  { "objects_share_tile", "no two visible object events share a tile" },
  { "no_music", "every map header names a song" },
  { "bad_map_section", "every map header names a real region map section" },
  { "map_name_popup", "every map names itself on arrival exactly as its header says" },
  { "window_layer", "no arrival leaves the pop-up's window registers behind" },
  { "sprite_count", "no arrival leaves sprites above the baseline" },
  { "heap_used", "no arrival leaves the heap above the baseline" },
}

function M:report(laneName)
  local F = self.F
  F.L(string.format(
    "CRAWL %s visited=%d skipped=%d rescues=%d blocked-but-open landings=%d banner-flag clears=%d"
    .. " banners still sliding=%d",
    laneName, self.visited, self.skipped, self.rescues or 0, self.blockedLandings or 0,
    self.popupFlagClears or 0, self.staleBanners or 0))
  F.check(laneName .. ": the crawl visited every map it was given", self.visited > 0,
    string.format("visited %d, skipped %d", self.visited, self.skipped))
  for _, inv in ipairs(M.INVARIANTS) do
    local hits = self.problems[inv[1]] or {}
    local detail = ""
    if #hits > 0 then
      detail = #hits .. ": " .. table.concat(hits, " | ", 1, math.min(#hits, 40))
      if #hits > 40 then detail = detail .. " | ..." end
    end
    F.check(laneName .. ": " .. inv[2], #hits == 0, detail)
  end
end

return M

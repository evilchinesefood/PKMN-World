-- Every sign, object and NPC whose script changed in PRs #870 to #1008, talked to and mashed.
--
-- The table below lists each object and sign whose script (or a script it reaches) differs from the
-- tree before #870, with the tiles a player can stand on to use it. Setup is debug-side only: a
-- coordinate warp onto that tile, the object's hide flag cleared, and for PW_RIM_FULL=1 a full
-- party, 420 boxed Pokemon, full Items, Balls and Berries pockets, a full decoration inventory,
-- 999,999 money and 9,999 coins. From there every press is real input:
--
--   talk   A and B paged through the whole script, first row of every menu.
--   mash   a seeded mash of every button (never the soft-reset chord) while the script holds
--          control; nothing is pressed once the player is free, so the mash stays on the subject.
--   reset  for the picture windows, boards, terminals, the Voltorb Flip table and the paid or
--          multi-step talks: a Start-menu save beside the subject, the script opened and paged a
--          seeded number of frames in, a soft reset, Continue, then the script again to its end.
--
-- After each: no crash screen, the player walks again, no window is left open, the scope view is
-- closed, and with PW_RIM_FULL=1 nothing was received: the party, the boxes, the three pockets,
-- the decorations, the money and the coins read exactly as before unless the script takes a fee.
--
-- The run talks to every subject and runs the resets. The mash of the 54 subjects the range added
-- would take it past the runner's default frame budget, so it runs as its own case:
-- RangeInteractMashAdded.lua sets PW_RIM_PART to "mash" and loads this file, which then visits only
-- those 54, talks to each and mashes it. PW_RIM_MASH=all mashes every subject here, changed ones
-- too, and needs --env PW_MAX_FRAMES=900000, as do the two personas below.
--
-- PW_RIM_SEED=<n> reseeds, PW_RIM_ONLY=<text> runs matching targets, PW_RIM_TEXT=<0..3> sets the
-- text speed (default Instant), PW_RIM_FULL=1 plays the full persona, PW_RIM_BROKE=1 plays with no
-- money and no coins and logs whatever a script still hands over, PW_RIM_SHOTS=1 shoots every
-- target's first screen.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "RangeInteractMash")

local HUB = 100
local SEED = tonumber(os.getenv("PW_RIM_SEED") or "") or 12001
local ONLY = os.getenv("PW_RIM_ONLY")
local TEXT = tonumber(os.getenv("PW_RIM_TEXT") or "") or 3
local FULL = os.getenv("PW_RIM_FULL") == "1"
local BROKE = os.getenv("PW_RIM_BROKE") == "1"
local MASH_ALL = os.getenv("PW_RIM_MASH") == "all" or FULL or BROKE
local SHOTS = os.getenv("PW_RIM_SHOTS") == "1"
local PART = rawget(_G, "PW_RIM_PART") or "talk"            -- "talk" or "mash"
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local PARTY_SIZE, BOXES, PER_BOX = 6, 14, 30
local SLOTS = BOXES * PER_BOX
local BOX_MON = S.BoxPokemon.size
local POCKET_ITEMS, POCKET_BALLS, POCKET_TMS, POCKET_BERRIES, POCKET_KEY = 0, 1, 2, 3, 4
local DECORCAT_COUNT = 8
local FILL_DECOR = { 1, 10, 19, 25, 60, 66, 76, 101 }   -- one decoration of each category
local ITEM_COIN_CASE = 718
local USM_ICO_SAVE = 7

-- { tag, region, group, map, kind, x, y, { stand tiles }, hide flag, new in the range }
local TARGETS = {
  { "AlteringCave.ExamineClue", 3, 24, 106, "bg", 16, 22, { {16,21,"Down"},{17,22,"Left"} }, 0, true },
  { "AzaleaTown_KurtsHouse.Kurt", 2, 81, 2, "obj", 15, 3, { {15,4,"Up"},{14,3,"Right"},{16,3,"Left"} }, 24701, false },
  { "CeladonCity_DepartmentStore_Roof.ThirstyGirl", 1, 44, 5, "obj", 5, 4, { {5,3,"Down"},{4,4,"Right"},{6,4,"Left"} }, 0, false },
  { "CeruleanCity_BikeShop.TaggedBicycle", 1, 41, 6, "bg", 4, 5, { {4,6,"Up"},{3,5,"Right"} }, 0, true },
  { "CianwoodHouse3.Kirk", 2, 90, 3, "obj", 4, 4, { {4,5,"Up"},{4,3,"Down"} }, 0, false },
  { "CianwoodHouse3.Shuckie", 2, 90, 3, "obj", 3, 4, { {3,5,"Up"},{3,3,"Down"},{2,4,"Right"} }, 0, true },
  { "CinnabarIsland_PokemonLab_Entrance.FossilRoomSign", 1, 46, 1, "bg", 24, 5, { {24,6,"Up"},{25,5,"Left"} }, 0, true },
  { "CinnabarIsland_PokemonLab_ExperimentRoom.FossilScientist", 1, 46, 4, "obj", 12, 3, { {12,4,"Up"},{11,3,"Right"} }, 0, false },
  { "DewfordTown_Hall.Painting", 3, 3, 4, "bg", 7, 1, { {7,2,"Up"} }, 0, false },
  { "DragonsDen_Shrine.Elder", 2, 94, 14, "obj", 6, 9, { {6,10,"Up"},{6,8,"Down"},{5,9,"Right"} }, 0, false },
  { "DragonsDen_Shrine.Dratini", 2, 94, 14, "obj", 7, 9, { {7,10,"Up"},{7,8,"Down"},{8,9,"Left"} }, 0, true },
  { "EcruteakCity_Theater.FancyPanel", 2, 86, 7, "bg", 11, 8, { {11,9,"Up"},{11,7,"Down"},{12,8,"Left"} }, 0, false },
  { "FallarborTown_CozmosHouse.ProfCozmo", 3, 5, 6, "obj", 6, 4, { {6,5,"Up"},{6,3,"Down"},{5,4,"Right"},{7,4,"Left"} }, 928, false },
  { "FallarborTown_CozmosHouse.Meteorite", 3, 5, 6, "obj", 3, 4, { {3,3,"Down"},{4,4,"Left"} }, 0, true },
  { "FiveIsland_ResortGorgeous_House.WishCard", 1, 71, 0, "obj", 5, 4, { {5,3,"Down"} }, 0, true },
  { "FortreeCity.Kecleon", 3, 0, 4, "obj", 25, 8, { {25,9,"Up"},{25,7,"Down"} }, 969, false },
  { "FuchsiaCity.RodHouseSign", 1, 37, 7, "obj", 37, 32, { {37,33,"Up"},{36,32,"Right"},{38,32,"Left"} }, 0, true },
  { "GoldenrodCity_BillsHouse.Bill", 2, 84, 1, "obj", 5, 4, { {5,3,"Down"},{4,4,"Right"} }, 24792, false },
  { "GoldenrodCity_BillsHouse.Eevee", 2, 84, 1, "obj", 5, 5, { {5,6,"Up"},{4,5,"Right"} }, 0, true },
  { "GoldenrodCity_DepartmentStoreBasement.BlackBelt2", 2, 84, 2, "obj", 16, 11, { {16,12,"Up"},{16,10,"Down"},{15,11,"Right"} }, 0, false },
  { "GoldenrodCity_FlowerShop.RandomBerryGirl", 2, 84, 11, "obj", 10, 8, { {10,7,"Down"},{9,8,"Right"} }, 0, false },
  { "GoldenrodCity_GameCorner.VoltorbFlipTable", 2, 84, 12, "obj", 18, 10, { {18,9,"Down"},{17,10,"Right"} }, 0, true },
  { "GoldenrodCity_RadioTower_1F.LotteryClerk", 2, 84, 18, "obj", 19, 10, { {18,10,"Right"} }, 0, false },
  { "GoldenrodCity_RadioTower_1F.LotoTerminal", 2, 84, 18, "bg", 20, 9, { {20,8,"Down"},{21,9,"Left"} }, 0, true },
  { "GoldenrodCity_TrainStation.Attendant", 2, 84, 23, "obj", 16, 20, { {16,21,"Up"},{16,19,"Down"} }, 0, false },
  { "GoldenrodCity_UndergroundTunnel.Donald", 2, 84, 27, "obj", 1, 27, { {1,28,"Up"},{2,27,"Left"} }, 24793, false },
  { "GoldenrodCity_UndergroundTunnel.SalonNotice", 2, 84, 27, "bg", 6, 18, { {6,19,"Up"},{6,17,"Down"},{5,18,"Right"} }, 0, true },
  { "IcePath_B1F.Sign", 2, 94, 8, "bg", 8, 18, { {8,19,"Up"},{7,18,"Right"} }, 0, false },
  { "IlexForest.Farfetchd_1A", 2, 80, 3, "obj", 42, 47, { {42,48,"Up"},{42,46,"Down"} }, 24704, false },
  { "IlexForest.Farfetchd_2A", 2, 80, 3, "obj", 42, 39, { {42,40,"Up"},{42,38,"Down"} }, 24705, false },
  { "IlexForest.Farfetchd_4A", 2, 80, 3, "obj", 61, 49, { {61,50,"Up"},{61,48,"Down"} }, 24707, false },
  { "IlexForest.Farfetchd_3A", 2, 80, 3, "obj", 64, 40, { {64,41,"Up"},{64,39,"Down"},{65,40,"Left"} }, 24706, false },
  { "IlexForest.IlexRanger", 2, 80, 3, "obj", 20, 61, { {20,62,"Up"},{20,60,"Down"},{19,61,"Right"},{21,61,"Left"} }, 0, true },
  { "JohtoRoute23.IndigoPlateauSign", 2, 99, 11, "bg", 19, 21, { {19,22,"Up"},{18,21,"Right"},{20,21,"Left"} }, 0, true },
  { "LakeOfRage_House2.Fisher", 2, 92, 8, "obj", 5, 4, { {5,5,"Up"},{5,3,"Down"},{4,4,"Right"} }, 0, false },
  { "LavenderTown_House1.CooltrainerF", 1, 42, 3, "obj", 4, 4, { {4,5,"Up"},{4,3,"Down"},{3,4,"Right"} }, 0, false },
  { "LavenderTown_House1.Cubone", 1, 42, 3, "obj", 8, 6, { {8,7,"Up"},{8,5,"Down"},{7,6,"Right"},{9,6,"Left"} }, 0, false },
  { "LilycoveCity_ContestLobby.BerryBlender3", 3, 13, 4, "bg", 23, 9, { {23,10,"Up"} }, 0, false },
  { "LilycoveCity_ContestLobby.BerryBlender1", 3, 13, 4, "bg", 27, 5, { {27,6,"Up"},{27,4,"Down"},{28,5,"Left"} }, 0, false },
  { "LilycoveCity_ContestLobby.BerryBlender2", 3, 13, 4, "bg", 27, 9, { {27,10,"Up"},{27,8,"Down"} }, 0, false },
  { "MahoganyHideout_B1F.Switch", 2, 92, 13, "bg", 31, 11, { {31,12,"Up"} }, 0, false },
  { "MauvilleCity_House2.Woman", 3, 10, 4, "obj", 4, 5, { {4,6,"Up"},{4,4,"Down"},{5,5,"Left"} }, 0, false },
  { "MauvilleCity_House2.TableDisplay", 3, 10, 4, "obj", 2, 4, { {2,3,"Down"},{1,4,"Right"} }, 0, true },
  { "MossdeepCity.RodHouseSign", 3, 0, 6, "obj", 50, 7, { {50,8,"Up"},{49,7,"Right"},{51,7,"Left"} }, 0, true },
  { "MossdeepCity_SpaceCenter_1F.RocketLaunchCounter", 3, 14, 9, "obj", 7, 2, { {7,3,"Up"},{6,2,"Right"},{8,2,"Left"} }, 0, false },
  { "MtPyre_Summit.Orbs", 3, 24, 22, "obj", 22, 4, { {21,4,"Right"} }, 0, true },
  { "NewBarkTown_Lab.ChikoritaBall", 2, 76, 0, "obj", 8, 4, { {8,5,"Up"},{8,3,"Down"},{7,4,"Right"} }, 24578, false },
  { "NewBarkTown_Lab.CyndaquilBall", 2, 76, 0, "obj", 9, 4, { {9,5,"Up"},{9,3,"Down"} }, 24579, false },
  { "NewBarkTown_Lab.TotodileBall", 2, 76, 0, "obj", 10, 4, { {10,5,"Up"},{10,3,"Down"} }, 24580, false },
  { "NewBarkTown_PlayersHouse_1F.Mom", 2, 76, 3, "obj", 2, 2, { {2,3,"Up"},{1,2,"Right"},{3,2,"Left"} }, 0, false },
  { "OldaleTown.Bootprints", 3, 0, 10, "bg", 1, 10, { {1,11,"Up"},{0,10,"Right"},{2,10,"Left"} }, 0, true },
  { "OlivineCity.RodHouseSign", 2, 87, 0, "obj", 20, 37, { {20,38,"Up"},{19,37,"Right"},{21,37,"Left"} }, 0, true },
  { "OlivineCity_Lighthouse.Jasmine", 2, 88, 5, "obj", 156, 9, { {156,10,"Up"},{157,9,"Left"} }, 24886, false },
  { "OlivineCity_PortInside.Youngster", 2, 88, 8, "obj", 5, 12, { {5,13,"Up"},{5,11,"Down"},{4,12,"Right"},{6,12,"Left"} }, 0, false },
  { "OlivineCity_PortInside.DeparturesNotice", 2, 88, 8, "bg", 9, 15, { {9,14,"Down"},{8,15,"Right"} }, 0, true },
  { "PacifidlogTown_House5.Gentleman", 3, 7, 1, "obj", 3, 4, { {3,5,"Up"},{3,3,"Down"},{2,4,"Right"} }, 0, false },
  { "PacifidlogTown_House5.Telescope", 3, 7, 1, "obj", 9, 2, { {9,3,"Up"},{8,2,"Right"} }, 0, true },
  { "PalletTown_ProfessorOaksLab.BulbasaurBall", 1, 38, 3, "obj", 8, 4, { {8,5,"Up"},{8,3,"Down"},{7,4,"Right"} }, 2664, false },
  { "PalletTown_ProfessorOaksLab.SquirtleBall", 1, 38, 3, "obj", 9, 4, { {9,5,"Up"},{9,3,"Down"} }, 2665, false },
  { "PalletTown_ProfessorOaksLab.CharmanderBall", 1, 38, 3, "obj", 10, 4, { {10,5,"Up"},{10,3,"Down"},{11,4,"Left"} }, 2666, false },
  { "PalletTown_RivalsHouse.GroomingBrush", 1, 38, 2, "bg", 7, 4, { {7,3,"Down"},{8,4,"Left"} }, 0, true },
  { "PetalburgWoods.PetalburgRanger", 3, 24, 11, "obj", 19, 36, { {19,37,"Up"},{19,35,"Down"},{18,36,"Right"} }, 0, true },
  { "PewterCity_Museum_1F.Docent", 1, 40, 0, "obj", 10, 3, { {10,4,"Up"},{10,2,"Down"},{9,3,"Right"},{11,3,"Left"} }, 0, true },
  { "PewterCity_Museum_1F.AerodactylFossil", 1, 40, 0, "bg", 4, 4, { {4,5,"Up"},{4,3,"Down"} }, 0, false },
  { "PewterCity_Museum_2F.MoonStone", 1, 40, 1, "bg", 3, 6, { {3,7,"Up"} }, 0, false },
  { "PewterCity_Museum_2F.SpaceShuttle", 1, 40, 1, "bg", 15, 5, { {15,6,"Up"} }, 0, false },
  { "Route104_PrettyPetalFlowerShop.RandomBerryGirl", 3, 17, 1, "obj", 11, 6, { {11,7,"Up"},{11,5,"Down"},{10,6,"Right"} }, 0, false },
  { "Route104_PrettyPetalFlowerShop.BerryChart", 3, 17, 1, "bg", 3, 1, { {3,2,"Up"} }, 0, true },
  { "Route111.WinstrateHouseSign", 3, 0, 26, "bg", 16, 114, { {16,115,"Up"},{16,113,"Down"} }, 0, false },
  { "Route119_WeatherInstitute_2F.WeatherScientist", 3, 32, 1, "obj", 4, 6, { {5,6,"Left"},{4,5,"Down"} }, 0, false },
  { "Route119_WeatherInstitute_2F.Castform", 3, 32, 1, "obj", 5, 7, { {5,8,"Up"},{5,6,"Down"},{6,7,"Left"} }, 0, true },
  { "Route123_BerryMastersHouse.Sampler", 3, 31, 0, "obj", 5, 4, { {5,3,"Down"} }, 0, true },
  { "Route12_FishingHouse.MagikarpRecordSign", 1, 57, 2, "bg", 9, 1, { {9,2,"Up"} }, 0, false },
  { "Route15_WestEntrance_2F.RightBinoculars", 1, 58, 1, "bg", 8, 1, { {8,2,"Up"} }, 0, false },
  { "Route23.CascadeBadgePlaque", 1, 37, 42, "bg", 12, 149, { {12,150,"Up"} }, 0, true },
  { "Route23.ThunderBadgePlaque", 1, 37, 42, "bg", 5, 140, { {5,141,"Up"} }, 0, true },
  { "Route23.RainbowBadgePlaque", 1, 37, 42, "bg", 11, 123, { {11,124,"Up"} }, 0, true },
  { "Route23.SoulBadgePlaque", 1, 37, 42, "bg", 12, 112, { {12,113,"Up"},{11,112,"Right"},{13,112,"Left"} }, 0, true },
  { "Route23.MarshBadgePlaque", 1, 37, 42, "bg", 6, 94, { {6,95,"Up"},{5,94,"Right"},{7,94,"Left"} }, 0, true },
  { "Route23.VolcanoBadgePlaque", 1, 37, 42, "bg", 11, 61, { {11,62,"Up"} }, 0, true },
  { "Route23.EarthBadgePlaque", 1, 37, 42, "bg", 3, 35, { {3,36,"Up"} }, 0, true },
  { "Route25_SeaCottage.Computer", 1, 62, 0, "bg", 4, 5, { {4,6,"Up"} }, 0, false },
  { "Route30.Youngster_Joey", 2, 75, 3, "obj", 20, 28, { {20,29,"Up"},{20,27,"Down"},{21,28,"Left"} }, 24587, false },
  { "Route31.Bugcatcher_Wade", 2, 75, 4, "obj", 27, 10, { {27,11,"Up"},{26,10,"Right"},{28,10,"Left"} }, 0, false },
  { "Route32.PicnickerLiz", 2, 75, 5, "obj", 20, 31, { {20,32,"Up"},{19,31,"Right"},{21,31,"Left"} }, 0, false },
  { "Route39.DairyHatch", 2, 85, 2, "bg", 22, 15, { {22,16,"Up"} }, 0, true },
  { "Route39_FarmHouse.FarmerM", 2, 86, 9, "obj", 4, 4, { {4,5,"Up"},{4,3,"Down"},{3,4,"Right"} }, 0, false },
  { "RuinsOfAlph_Lab.FossilScientist", 2, 79, 3, "obj", 7, 2, { {7,3,"Up"},{6,2,"Right"} }, 0, false },
  { "RustboroCity_DevonCorp_2F.TalkToPokemonScientist", 3, 11, 1, "obj", 6, 5, { {6,6,"Up"},{5,5,"Right"} }, 0, false },
  { "RustboroCity_DevonCorp_2F.BallScientist", 3, 11, 1, "obj", 1, 5, { {1,6,"Up"},{0,5,"Right"} }, 0, false },
  { "RustboroCity_DevonCorp_2F.PokenavScientist", 3, 11, 1, "obj", 2, 6, { {2,7,"Up"},{1,6,"Right"},{3,6,"Left"} }, 0, false },
  { "RustboroCity_DevonCorp_2F.PokemonDreamsScientist", 3, 11, 1, "obj", 10, 5, { {10,6,"Up"},{9,5,"Right"},{11,5,"Left"} }, 0, false },
  { "RustboroCity_DevonCorp_2F.FossilScientist", 3, 11, 1, "obj", 14, 8, { {13,8,"Right"},{15,8,"Left"} }, 0, false },
  { "RustboroCity_DevonCorp_2F.MatchCallScientist", 3, 11, 1, "obj", 14, 5, { {14,6,"Up"},{13,5,"Right"},{15,5,"Left"} }, 0, false },
  { "SSAqua_1F.PlayersCabinSign", 2, 95, 0, "bg", 20, 10, { {20,9,"Down"} }, 0, true },
  { "SSTidalRooms.Bed", 3, 25, 43, "bg", 15, 11, { {14,11,"Right"} }, 0, false },
  { "SSTidalRooms.VoyageChart", 3, 25, 43, "bg", 12, 10, { {12,11,"Up"} }, 0, true },
  { "SafariZoneGate_SafariZoneEntrance.BerryBlender3", 2, 96, 2, "bg", 13, 7, { {13,8,"Up"} }, 0, false },
  { "SafariZoneGate_SafariZoneEntrance.BerryBlender2", 2, 96, 2, "bg", 17, 11, { {17,12,"Up"},{17,10,"Down"} }, 0, false },
  { "SafariZoneGate_SafariZoneEntrance.BerryBlender1", 2, 96, 2, "bg", 17, 7, { {17,8,"Up"},{17,6,"Down"},{18,7,"Left"} }, 0, false },
  { "SafariZone_Center.AreaSign", 1, 35, 63, "bg", 33, 20, { {33,21,"Up"},{33,19,"Down"},{32,20,"Right"},{34,20,"Left"} }, 0, false },
  { "SafariZone_East.AreaSign", 1, 35, 64, "bg", 18, 27, { {18,28,"Up"},{18,26,"Down"},{17,27,"Right"} }, 0, false },
  { "SafariZone_Low_Mid.TrailBoard", 2, 96, 6, "bg", 21, 27, { {21,28,"Up"},{21,26,"Down"},{20,27,"Right"},{22,27,"Left"} }, 0, true },
  { "SafariZone_North.AreaSign", 1, 35, 65, "bg", 23, 31, { {23,32,"Up"},{23,30,"Down"},{22,31,"Right"},{24,31,"Left"} }, 0, false },
  { "SafariZone_Northeast.Girl", 3, 26, 12, "obj", 30, 22, { {30,23,"Up"},{30,21,"Down"},{29,22,"Right"},{31,22,"Left"} }, 0, false },
  { "SafariZone_South.TrailBoard", 3, 26, 3, "bg", 30, 34, { {30,35,"Up"},{29,34,"Right"},{31,34,"Left"} }, 0, true },
  { "SafariZone_Southwest.RestHouseSign", 3, 26, 2, "bg", 32, 7, { {32,8,"Up"},{32,6,"Down"},{33,7,"Left"} }, 0, false },
  { "SafariZone_West.AreaSign", 1, 35, 66, "bg", 35, 26, { {35,27,"Up"},{35,25,"Down"},{34,26,"Right"},{36,26,"Left"} }, 0, false },
  { "SaffronCity_CopycatsHouse_2F.GiftedDoll", 1, 48, 1, "obj", 6, 2, { {6,3,"Up"},{5,2,"Right"} }, 0, true },
  { "SeafoamIslands_B4F.FastCurrentSign", 1, 35, 87, "bg", 30, 2, { {30,3,"Up"},{30,1,"Down"},{29,2,"Right"},{31,2,"Left"} }, 0, false },
  { "SeafoamIslands_B4F.BoulderHintSign", 1, 35, 87, "bg", 14, 18, { {14,19,"Up"},{14,17,"Down"},{13,18,"Right"},{15,18,"Left"} }, 0, false },
  { "SevenIsland_SevaultCanyon_House.ChanseyDanceMan", 1, 74, 0, "obj", 2, 4, { {2,5,"Up"},{2,3,"Down"},{1,4,"Right"},{3,4,"Left"} }, 0, false },
  { "SevenIsland_TanobyRuins.MoneanNameplate", 1, 37, 61, "bg", 119, 10, { {119,11,"Up"} }, 0, true },
  { "SevenIsland_TanobyRuins.LiptooNameplate", 1, 37, 61, "bg", 102, 10, { {102,11,"Up"} }, 0, true },
  { "SevenIsland_TanobyRuins.WeepthNameplate", 1, 37, 61, "bg", 87, 8, { {87,9,"Up"} }, 0, true },
  { "SevenIsland_TanobyRuins.DilfordNameplate", 1, 37, 61, "bg", 43, 11, { {43,12,"Up"} }, 0, true },
  { "SevenIsland_TanobyRuins.ScufibNameplate", 1, 37, 61, "bg", 31, 9, { {31,10,"Up"} }, 0, true },
  { "SevenIsland_TanobyRuins.RixyNameplate", 1, 37, 61, "bg", 11, 15, { {11,16,"Up"} }, 0, true },
  { "SevenIsland_TanobyRuins.ViapoisNameplate", 1, 37, 61, "bg", 10, 6, { {10,7,"Up"} }, 0, true },
  { "ShoalCave_LowTideEntranceRoom.ShellBellExpert", 3, 24, 46, "obj", 18, 15, { {18,16,"Up"},{18,14,"Down"},{19,15,"Left"} }, 0, false },
  { "SilphCo_7F.LaprasGuy", 1, 35, 53, "obj", 0, 7, { {0,6,"Down"},{1,7,"Left"} }, 0, false },
  { "SilphCo_7F.Lapras", 1, 35, 53, "obj", 0, 8, { {0,9,"Up"},{1,8,"Left"} }, 0, true },
  { "SixIsland_AlteringCave.ExamineClue", 1, 35, 122, "bg", 16, 22, { {16,21,"Down"},{17,22,"Left"} }, 0, true },
  { "SixIsland_WaterPath_House1.SizeRecord", 1, 73, 0, "bg", 9, 1, { {9,2,"Up"} }, 0, false },
  { "SlateportCity_PokemonFanClub.Chairman", 3, 9, 6, "obj", 6, 5, { {6,4,"Down"},{5,5,"Right"},{7,5,"Left"} }, 0, false },
  { "SootopolisCity_LotadAndSeedotHouse.SeedotSizeRecord", 3, 15, 12, "bg", 5, 1, { {5,2,"Up"} }, 0, false },
  { "SootopolisCity_LotadAndSeedotHouse.LotadSizeRecord", 3, 15, 12, "bg", 2, 1, { {2,2,"Up"} }, 0, false },
  { "ThreeIsland_BerryForest.Lostelle", 1, 35, 109, "obj", 4, 8, { {4,9,"Up"},{4,7,"Down"},{3,8,"Right"},{5,8,"Left"} }, 2746, false },
  { "TwoIsland_CapeBrink_House.Scroll", 1, 72, 0, "obj", 6, 1, { {6,2,"Up"} }, 0, true },
  { "TwoIsland.MoveManiacSign", 1, 37, 13, "bg", 32, 10, { {32,11,"Up"},{31,10,"Right"},{33,10,"Left"} }, 0, true },
  { "UnionCave_1F.FirebreatherBill", 2, 82, 2, "obj", 27, 30, { {27,29,"Down"},{28,30,"Left"} }, 0, false },
  { "UnionCave_B2F.Lapras", 2, 82, 4, "obj", 15, 35, { {15,36,"Up"},{15,34,"Down"},{14,35,"Right"},{16,35,"Left"} }, 24597, false },
  { "VermilionCity.RodHouseSign", 1, 37, 5, "obj", 8, 7, { {8,8,"Up"},{7,7,"Right"},{9,7,"Left"} }, 0, true },
  { "VioletCity_TrainerSchool.BlackBoard", 2, 78, 5, "bg", 4, 1, { {4,2,"Up"} }, 0, false },
  { "ViridianForest.ViridianRanger", 1, 35, 0, "obj", 26, 60, { {26,61,"Up"},{26,59,"Down"},{25,60,"Right"},{27,60,"Left"} }, 0, true },
  { "ViridianForest.SpikyEaredPichu", 1, 35, 0, "obj", 20, 59, { {20,60,"Up"},{20,58,"Down"},{19,59,"Right"},{21,59,"Left"} }, 0, true },
}

-- These also get the save, soft reset and Continue.
local RESET = { "Telescope", "Sampler", "RightBinoculars", "Scroll", "BlackBoard", "SeaCottage.Computer",
  "LotoTerminal", "RocketLaunchCounter", "DewfordTown_Hall.Painting", "VoyageChart", "WishCard",
  "VoltorbFlipTable", "PlayersHouse_1F.Mom", "KurtsHouse.Kurt", "House2.Fisher", "LotteryClerk", "Museum_1F.Docent",
  "ThirstyGirl", "ExperimentRoom.FossilScientist", "TrainStation.Attendant", "IcePath_B1F.Sign", "DairyHatch" }

-- ---- memory -------------------------------------------------------------------------------------
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function partyCount() return F.r8(S.gPartiesCount) end
local function storage() return F.r32(S.gPokemonStoragePtr) end
local function boxAddr(i) return storage() + 4 + i * BOX_MON end
local function partyAddr(i) return S.gParties + i * S.Pokemon.size end
local function occupied(a) return F.r32(a) ~= 0 or F.r32(a + 4) ~= 0 end
local function blob(a, n)
  local t = {}
  for o = 0, n - 4, 4 do t[#t + 1] = string.pack("<I4", F.r32(a + o)) end
  return table.concat(t)
end
local function boxCount() local n = 0; for i = 0, SLOTS - 1 do if occupied(boxAddr(i)) then n = n + 1 end end; return n end
local function key() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) end
local function money() return F.r32(F.sb1() + S.SaveBlock1.money) ~ key() end
local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ key()) end
local function coins() return F.r16(F.sb1() + S.SaveBlock1.coins) ~ (key() & 0xFFFF) end
local function setCoins(v) F.w16(F.sb1() + S.SaveBlock1.coins, v ~ (key() & 0xFFFF)) end
local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride) end
local function pocketSig(p)
  local ptr, t, used = pocketPtr(p), {}, 0
  for s = 0, F.pocketCap(p) - 1 do
    local id = F.r16(ptr + s * 4)
    if id ~= 0 then used = used + 1; t[#t + 1] = id .. ":" .. (F.r16(ptr + s * 4 + 2) ~ (key() & 0xFFFF)) end
  end
  table.sort(t)
  return table.concat(t, ","), used
end
local function decorSig()
  local t = {}
  for c = 0, DECORCAT_COUNT - 1 do
    local a = S.gDecorationInventories + c * 8
    local items, size = F.r32(a), F.r8(a + 4)
    for i = 0, size - 1 do t[#t + 1] = F.r8(items + i) end
  end
  return table.concat(t, ",")
end
local function windows()
  local n, t = 0, {}
  for i = 0, 31 do
    local a = S.gWindows + i * S.Window.stride
    if F.r8(a + S.Window.bg) ~= 0xFF then n = n + 1; t[#t + 1] = i end
  end
  return n, table.concat(t, ",")
end
local function tasks()
  local t = {}
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 then t[#t + 1] = string.format("%08X", F.r32(a + S.Task.func)) end
  end
  return table.concat(t, ",")
end
local function settledWindows()
  for _ = 1, 400 do
    if not F.taskLive(S.Task_MapNamePopUpWindow) then break end
    F.idle(1)
  end
  return windows()
end
-- The party is compared by its 80 boxed bytes: HP, status and stats change in a heal or a fight.
local function snapshot()
  local s = { party = {}, box = {}, count = partyCount(), money = money(), coins = coins(), decor = decorSig(), pocket = {},
    windows = (settledWindows()) }
  -- A party record is compared by who it is (personality and OT id): walking ticks its friendship.
  for i = 0, PARTY_SIZE - 1 do s.party[i] = blob(partyAddr(i), 8) end
  for i = 0, SLOTS - 1 do s.box[i] = blob(boxAddr(i), BOX_MON) end
  for _, p in ipairs({ POCKET_ITEMS, POCKET_BALLS, POCKET_BERRIES }) do s.pocket[p] = pocketSig(p) end
  return s
end
local function changed(snap)
  local out = {}
  if partyCount() ~= snap.count then out[#out + 1] = "party count " .. snap.count .. "->" .. partyCount() end
  for i = 0, PARTY_SIZE - 1 do if blob(partyAddr(i), 8) ~= snap.party[i] then out[#out + 1] = "party " .. i end end
  local boxes = 0
  for i = 0, SLOTS - 1 do if blob(boxAddr(i), BOX_MON) ~= snap.box[i] then boxes = boxes + 1; if boxes <= 3 then out[#out + 1] = "box " .. i end end end
  if money() ~= snap.money then out[#out + 1] = "money " .. snap.money .. "->" .. money() end
  if coins() ~= snap.coins then out[#out + 1] = "coins " .. snap.coins .. "->" .. coins() end
  if decorSig() ~= snap.decor then out[#out + 1] = "decorations" end
  for _, p in ipairs({ POCKET_ITEMS, POCKET_BALLS, POCKET_BERRIES }) do
    if pocketSig(p) ~= snap.pocket[p] then out[#out + 1] = "pocket " .. p end
  end
  return out
end
local function scriptLive() return F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_SHUTDOWN end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and not scriptLive()
end
local function state()
  return string.format("cb2=%08X at %s script=%d lock=%d windows=[%s] tasks=[%s] battle=%08X", F.cb2(), where(),
    F.r8(S.sGlobalScriptContextStatus), F.r8(S.sLockFieldControls), select(2, windows()), tasks(), F.battleFlags())
end
local function setRegion(r) F.w8(F.sb2() + S.SaveBlock2.currentRegion, r); F.w32(S.gCurrentRegion, r) end
local function setTextSpeed(v)
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | v)
end
local function objAt(x, y)
  for i = 1, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1 and (F.r8(b + 1) & 0x20) == 0
      and ((F.rs16(b + S.ObjectEvent.x) - 7 == x and F.rs16(b + S.ObjectEvent.y) - 7 == y)
        or (F.rs16(b + 0x0C) - 7 == x and F.rs16(b + 0x0E) - 7 == y)) then              -- initialCoords
      return true, F.rs16(b + S.ObjectEvent.x) - 7, F.rs16(b + S.ObjectEvent.y) - 7
    end
  end
  return false
end
-- A wandering subject leaves its tile. Wait until the one spawned at (x,y) stands beside the
-- player and return the way to face it.
local function waitBeside(x, y, budget)
  for _ = 1, budget do
    local found, ox, oy = objAt(x, y)
    if not found then return nil end
    local px, py = F.pos()
    if ox == px and oy == py - 1 then return "Up" end
    if ox == px and oy == py + 1 then return "Down" end
    if ox == px - 1 and oy == py then return "Left" end
    if ox == px + 1 and oy == py then return "Right" end
    if ox == x and oy == y then return nil end          -- at home and not adjacent: across a counter
    F.idle(1)
  end
  return nil
end

-- ---- injected scripts (setup only) --------------------------------------------------------------
local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
-- A setup script takes over the script context, so it only starts from a free field: a step that
-- walked into a wild or trainer encounter is played out first. Replacing an encounter's own script
-- strands its battle.
local recover
local function runScript(bytes, started)
  if not hasControl() then recover("setup") end
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for i = 1, 300 do
    F.idle(1)
    if i == 2 and started then started() end
    if not scriptLive() then break end
  end
end
local function clearflag(id) local b = { 0x2A }; le16(b, id); b[#b + 1] = 0x02; runScript(b) end
local function additem(id, n) local b = { 0x44 }; le16(b, id); le16(b, n or 1); b[#b + 1] = 0x02; runScript(b) end
local function createmon(species, level)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, k == 1 and 33 or (k == 2 and 247 or 0)) end      -- Tackle, Shadow Ball
  b[#b + 1] = 0x02
  runScript(b)
end

-- Trainers on the way are fought, not fled: the party starts every subject whole (setup only).
local function healParty() runScript({ 0x25, 0x00, 0x00, 0x02 }) end          -- special HealPlayerParty

-- ---- battles and backing out ---------------------------------------------------------------------
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function controller(b) return F.r32(S.gBattlerControllerFuncs + b * 4) & ~1 end
local function actionMenu(b)
  local fn = controller(b)
  for _, p in ipairs(S.ActionInputFunctions) do if fn == (p & ~1) then return true end end
  return false
end
-- The key that walks a battle to its end by fighting it.
local function battleKey(n)
  if inBattle() then
    for b = 0, math.min(F.battlers() - 1, 2), 2 do
      local fn = controller(b)
      if fn == (S.PlayerHandleYesNoInput & ~1) then return F.r8(S.gMultiUsePlayerCursor) == 0 and "A" or "Up" end
      -- Every battle is fought: a trainer cannot be fled and Shadow Tag holds a wild one shut.
      if actionMenu(b) then
        local cur = F.r8(S.gActionSelectionCursor + b)
        return cur == 0 and "A" or (cur % 2 == 1 and "Left" or "Up")
      end
      -- Two moves, picked in turn, so a Ghost or a Normal foe is still hit by one of them.
      if fn == (S.HandleInputChooseMove & ~1) then return ({ "A", "Right", "A", "Left" })[n % 4 + 1] end
    end
    return "A"
  end
  return ({ "B", "B", "Down", "A", "A" })[n % 5 + 1]
end
local BACK = { Right = "Left", Left = "Right", Down = "Up", Up = "Down" }
local battled = false
local function walkable()
  for attempt = 1, 2 do
    for _, dir in ipairs({ "Right", "Left", "Down", "Up" }) do
      if F.step(dir) then
        F.step(BACK[dir])
        return true
      end
    end
    -- A step that walked into a trainer's sight or a wild encounter did move: play it out, try again.
    if attempt == 2 or hasControl() then return false end
    if not recover("walk") then return false end
  end
  return false
end
-- Back out to a free field: mostly B, A to page text, Start for a naming screen.
recover = function(tag, budget)
  local spent, i = 0, 0
  budget = budget or 5000
  -- A battle is not charged to the budget: a trainer's sleep or immunity can stretch one out.
  while spent < budget and i < 60000 do
    i = i + 1
    if i % 30 == 0 and F.reportCrash(tag) then return false, "crash" end
    if hasControl() and i % 45 == 0 then return true, "free after " .. i end
    local fighting = not F.ow() and F.battleFlags() ~= 0 and F.outcome() == 0
    if not fighting then spent = spent + 1 end
    local p = i % 24
    if p < 2 then
      local n = i // 24
      local k = (n % 10 == 9) and "Start" or ((n % 6 == 5) and "Down" or ((n % 4 == 3) and "A" or "B"))
      if fighting then battled = true; k = battleKey(n) end
      joypad.set({ [k] = true })
    else
      joypad.set({})
    end
    emu.frameadvance()
  end
  return false, state()
end

local missShots = 0
local function warp(g, n, x, y)
  local b = { 0x39, g, n, 0xFF }; le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  -- SetWarpDestination takes s8 tiles; a tile past 127 is written to the pending warp as the s16 it is.
  runScript(b, (x > 127 or y > 127) and function()
    if F.rs8(S.sWarpDestination) == g and F.rs8(S.sWarpDestination + 1) == n then
      F.w16(S.sWarpDestination + 4, x); F.w16(S.sWarpDestination + 6, y)
    end
  end or nil)
  for i = 1, 600 do
    F.idle(4)
    local px, py = F.pos()
    if F.grp() == g and F.mapn() == n and px == x and py == y and hasControl() then F.idle(40); return true end
    -- A trainer who sees the arrival tile starts a battle before control comes back: fight it out.
    if i % 60 == 0 and F.grp() == g and F.mapn() == n and not hasControl() then recover("warp") end
  end
  F.L(string.format("  warp to %d/%d (%d,%d) missed: %s", g, n, x, y, state()))
  if not F.ow() and F.battleFlags() ~= 0 then
    local foe = S.gBattleMons + S.BattlePokemon.size
    F.L(string.format("    in battle: outcome=%d battlers=%d foe species=%d hp=%d/%d", F.outcome(), F.battlers(),
      F.r16(foe), F.r16(foe + S.BattlePokemon.hp), F.r16(foe + S.BattlePokemon.maxHP)))
  end
  if missShots < 3 then missShots = missShots + 1; F.shot("warp_missed_" .. missShots) end
  return false
end

-- ---- seeded input --------------------------------------------------------------------------------
local rng = 1
local function seedFor(tag)
  local h = SEED & 0x7FFFFFFF
  for i = 1, #tag do h = ((h ~ tag:byte(i)) * 16777619) & 0x7FFFFFFF end
  rng = h ~= 0 and h or 1
end
local function rnd(n) rng = (rng * 1103515245 + 12345) & 0x7FFFFFFF; return (rng >> 8) % n end
local DIRS = { "Up", "Down", "Left", "Right" }
local WEIGHT = { A = 34, B = 18, Start = 6, Select = 5, L = 7, R = 7 }
local function mashKeys()
  local t = {}
  for _, b in ipairs({ "A", "B", "Start", "Select", "L", "R" }) do
    if rnd(100) < WEIGHT[b] then t[b] = true end
  end
  if t.A and t.B and t.Start and t.Select then t.Select = nil end
  if rnd(100) < 40 then t[DIRS[rnd(4) + 1]] = true end
  return t
end

-- Face the subject and press A. Returns true once a script or a locked field answers.
local function open(face)
  F.face(face)
  F.press("A", 2)
  for _ = 1, 40 do
    if scriptLive() or F.r8(S.sLockFieldControls) ~= 0 or not F.ow() then return true end
    F.idle(1)
  end
  return false
end

-- Page the script with A (B every fourth press) until the player is free again.
local function talk(tag, shoot)
  local crashed = false
  -- One screenshot for each window the script opens on top of the last, a few frames after it draws.
  local most, shotAt, shots = (windows()), nil, 0
  for i = 1, 6000 do
    if i % 30 == 0 and F.reportCrash(tag) then crashed = true; break end
    if shoot and shots < 4 then
      local count = windows()
      if count > most or i == 8 then most = math.max(most, count); shotAt = i + 9 end
      if shotAt == i then shots = shots + 1; F.shot((tag:gsub("%W", "_")) .. "_" .. shots) end
    end
    if i > 20 and hasControl() then break end
    if not F.ow() and F.battleFlags() ~= 0 and F.outcome() == 0 then battled = true end
    if i % 20 == 0 then
      local k = ((i // 20) % 4 == 3) and "B" or "A"
      if inBattle() then k = battleKey(i // 20) end
      joypad.set({ [k] = true })
    else
      joypad.set({})
    end
    emu.frameadvance()
  end
  joypad.set({})
  return not crashed
end

-- Mash every button while the script holds control, for at most `frames` frames.
local function mash(tag, frames)
  local idleRun = 0
  for i = 1, frames do
    if i % 30 == 0 and F.reportCrash(tag) then return false end
    if not F.ow() and F.battleFlags() ~= 0 and F.outcome() == 0 then battled = true end
    if hasControl() then
      idleRun = idleRun + 1
      if idleRun > 30 then break end
      joypad.set({})
    else
      idleRun = 0
      joypad.set(mashKeys())
    end
    emu.frameadvance()
  end
  joypad.set({})
  return true
end

-- ---- the full persona (setup only) ---------------------------------------------------------------
local function drain(tries)
  for i = 1, tries or 40 do
    F.press("B", 3); F.idle(20)
    if i % 5 == 0 and hasControl() then return true end
  end
  return hasControl()
end
local function debugAction(path)
  F.dbg(); F.idle(60)
  for i, row in ipairs(path) do
    for _ = 1, row do F.press("Down", 3); F.idle(16) end
    F.press("A", 3); F.idle(i == #path and 240 or 60)
  end
  return drain(20)
end
local function pocketFree(p)
  local ptr, n = pocketPtr(p), 0
  for s = 0, F.pocketCap(p) - 1 do if F.r16(ptr + s * 4) == 0 then n = n + 1 end end
  return n
end
local function fillPockets()
  -- The game's own additem sorts each id into its pocket. The TM and Key Items pockets cannot
  -- fill in play, so they are put back as they were.
  local keep = {}
  for _, p in ipairs({ POCKET_TMS, POCKET_KEY }) do keep[p] = blob(pocketPtr(p), F.pocketCap(p) * 4) end
  for id = 1, 900 do
    if pocketFree(POCKET_ITEMS) + pocketFree(POCKET_BALLS) + pocketFree(POCKET_BERRIES) == 0 then break end
    additem(id, 999)
  end
  for _, p in ipairs({ POCKET_TMS, POCKET_KEY }) do
    local a, s = pocketPtr(p), keep[p]
    for o = 0, #s - 4, 4 do F.w32(a + o, string.unpack("<I4", s, o + 1)) end
  end
  additem(ITEM_COIN_CASE, 1)
end
local function fillDecorations()
  for c = 0, DECORCAT_COUNT - 1 do
    local a = S.gDecorationInventories + c * 8
    local items, size = F.r32(a), F.r8(a + 4)
    for i = 0, size - 1 do F.w8(items + i, FILL_DECOR[c + 1]) end
  end
end

-- ---- saving and resetting ------------------------------------------------------------------------
local SENTINEL = 0xFFFF
local function driveSave()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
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

-- ---- one target ----------------------------------------------------------------------------------
local stats = { ran = 0, absent = 0, silent = 0, resets = 0, mashed = 0 }

local function after(tag, snap, g, n, fee)
  local ok, how = recover(tag)
  if not ok then F.shot((tag:gsub("%W", "_")) .. "_stuck") end
  F.check(tag .. ": control returns", ok, how)
  if not ok then return false end
  local same = F.grp() == g and F.mapn() == n
  if same then
    F.idle(20)
    local count, list = settledWindows()
    F.check(tag .. ": no window left open", count == snap.windows, "windows [" .. list .. "] tasks [" .. tasks() .. "]")
    if S.sScopeViewOpen then F.check(tag .. ": the scope view is closed", F.r8(S.sScopeViewOpen) == 0) end
    F.check(tag .. ": the field is walkable", walkable(), state())
  end
  if BROKE then
    -- Nothing is asserted about a gift, but every change with no money and no coins is logged to read.
    local diff = changed(snap)
    if #diff > 0 then F.L("  " .. tag .. " changed with no money: " .. table.concat(diff, "; ")) end
  end
  if FULL and not battled then
    local diff = changed(snap)
    local onlyFee = fee and #diff == 1 and diff[1]:find("^money") and money() < snap.money
    F.check(tag .. ": nothing received or lost with everything full", #diff == 0 or onlyFee, table.concat(diff, "; "))
  end
  return true
end

-- PW_RIM_ONLY takes one tag fragment or several separated by commas.
local function wanted(tag)
  if not ONLY then return true end
  for part in ONLY:gmatch("[^,]+") do if tag:find(part, 1, true) then return true end end
  return false
end

-- Story state a subject needs before it answers, set for its visit only.
local FLAG_SYS_GAME_CLEAR, VAR_MAP_SCENE_PALLET_TOWN_RIVALS_HOUSE = 0x94C, 0xA031
local function setflag(id) local b = { 0x29 }; le16(b, id); b[#b + 1] = 0x02; runScript(b) end
local function setvar(id, v) local b = { 0x16 }; le16(b, id); le16(b, v); b[#b + 1] = 0x02; runScript(b) end
local VAR_WEATHER_INSTITUTE_STATE, FLAG_HIDE_ROUTE_119_TEAM_AQUA, FLAG_RECEIVED_CASTFORM = 0x40B3, 0x37A, 0x97
-- TEAM AQUA gone and the gift not yet taken: the scientist stands by the beds with CASTFORM beside him.
local function weatherInstitute()
  setvar(VAR_WEATHER_INSTITUTE_STATE, 1); setflag(FLAG_HIDE_ROUTE_119_TEAM_AQUA); clearflag(FLAG_RECEIVED_CASTFORM)
  return function()
    setvar(VAR_WEATHER_INSTITUTE_STATE, 0); clearflag(FLAG_HIDE_ROUTE_119_TEAM_AQUA); clearflag(FLAG_RECEIVED_CASTFORM)
  end
end
local PREP = {
  ["Route119_WeatherInstitute_2F.WeatherScientist"] = weatherInstitute,
  ["Route119_WeatherInstitute_2F.Castform"] = weatherInstitute,
  -- DAISY's brush lies out once the TOWN MAP is handed over and the Hall of Fame is entered.
  ["PalletTown_RivalsHouse.GroomingBrush"] = function()
    setflag(FLAG_SYS_GAME_CLEAR); setvar(VAR_MAP_SCENE_PALLET_TOWN_RIVALS_HOUSE, 2)
    return function() clearflag(FLAG_SYS_GAME_CLEAR); setvar(VAR_MAP_SCENE_PALLET_TOWN_RIVALS_HOUSE, 0) end
  end,
}

local runTargetBody
local function runTarget(t)
  if not wanted(t[1]) or (PART == "mash" and not t[10]) then return end
  local undo = PREP[t[1]] and PREP[t[1]]()
  runTargetBody(t)
  if undo then
    recover(t[1] .. " undo")
    undo()
  end
end

runTargetBody = function(t)
  local tag, region, g, n, kind, x, y, stands, hide, isNew = table.unpack(t)
  healParty()
  if hide ~= 0 then clearflag(hide) end
  setRegion(region)
  local stand
  for _, c in ipairs(stands) do
    -- Arrive from another map so the hide flag and the map's own load scripts take effect.
    if F.grp() == g and F.mapn() == n then warp(HUB, 0, 6, 8) end
    if warp(g, n, c[1], c[2]) then
      setTextSpeed(TEXT)
      if kind == "obj" and not objAt(x, y) then
        F.L(string.format("  %s: no object at (%d,%d) in this state", tag, x, y)); stats.absent = stats.absent + 1
        return
      end
      battled = false
      local snap = snapshot()
      local face = c[3]
      if kind == "obj" then face = waitBeside(x, y, 900) or face end
      if face and open(face) then
        stand = { c[1], c[2], face }
        stats.ran = stats.ran + 1
        F.L(string.format("== %s == talk from (%d,%d) facing %s", tag, c[1], c[2], c[3]))
        local alive = talk(tag .. " talk", SHOTS or isNew)
        F.check(tag .. " talk: no crash", alive, state())
        if not alive then return end
        after(tag .. " talk", snap, g, n, true)
        break
      end
    end
  end
  if not stand then
    F.L("  " .. tag .. ": no script answered A from any tile"); stats.silent = stats.silent + 1
    return
  end
  -- The mash, from a fresh arrival. The "mash" part mashes the subjects the range added; the
  -- "talk" part only talks, which keeps each inside the runner's default frame budget.
  if not (MASH_ALL or ONLY or (PART == "mash" and isNew)) then return end
  stats.mashed = stats.mashed + 1
  if hide ~= 0 then clearflag(hide) end
  warp(HUB, 0, 6, 8)
  setRegion(region)
  if not warp(g, n, stand[1], stand[2]) then F.L("  " .. tag .. ": the second warp missed"); return end
  setTextSpeed(TEXT)
  if kind == "obj" and not objAt(x, y) then F.L("  " .. tag .. ": gone after the first talk"); return end
  battled = false
  seedFor(tag)
  local snap = snapshot()
  local face = stand[3]
  if kind == "obj" then face = waitBeside(x, y, 900) or face end
  if not face or not open(face) then F.L("  " .. tag .. ": silent on the second visit"); return end
  local alive = mash(tag .. " mash", 1800)
  F.check(tag .. " mash: no crash", alive, state())
  if not alive then return end
  setTextSpeed(3)
  after(tag .. " mash", snap, g, n, true)
end

local function runReset(t)
  local tag, region, g, n, kind, x, y, stands = table.unpack(t)
  local listed = false
  for _, name in ipairs(RESET) do if tag:find(name, 1, true) then listed = true end end
  if not listed or not wanted(tag) then return end
  setRegion(region)
  local c = stands[1]
  if F.grp() == g and F.mapn() == n then warp(HUB, 0, 6, 8) end
  if not warp(g, n, c[1], c[2]) then F.L("  " .. tag .. ": reset warp missed"); return end
  setTextSpeed(TEXT)
  local saved = driveSave()
  F.check(tag .. " reset: the game saves beside it", saved == "done", saved)
  if saved ~= "done" then recover(tag .. " reset"); return end
  stats.resets = stats.resets + 1
  local snap = snapshot()
  seedFor(tag .. " reset")
  local face = c[3]
  if kind == "obj" then face = waitBeside(x, y, 900) or face end
  if not face or not open(face) then F.L("  " .. tag .. ": silent before the reset"); return end
  -- Page a seeded way into the script, then reset with whatever is on screen.
  local hold = 20 + rnd(420)
  for i = 1, hold do
    if i % 24 == 0 and scriptLive() then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  F.L(string.format("  %s: soft reset %d frames in, %s", tag, hold, state()))
  softReset()
  F.idle(60)
  local booted = F.boot(nil, true)
  F.idle(60)
  if F.reportCrash(tag .. " reset") then F.check(tag .. " reset: no crash after Continue", false); return end
  for _ = 1, 40 do if hasControl() then break end; F.press("B", 2); F.idle(20) end
  local px, py = F.pos()
  F.check(tag .. " reset: Continue lands on the saved tile with control",
    booted and hasControl() and F.grp() == g and F.mapn() == n and px == c[1] and py == c[2], state())
  local count, list = settledWindows()
  F.check(tag .. " reset: no window survives the reset", count == snap.windows, list)
  if S.sScopeViewOpen then F.check(tag .. " reset: the scope view is closed", F.r8(S.sScopeViewOpen) == 0) end
  local diff = changed(snap)
  F.check(tag .. " reset: the save holds what was saved", #diff == 0, table.concat(diff, "; "))
  setTextSpeed(TEXT)
  if kind == "obj" then
    local beside = waitBeside(x, y, 900)
    local _, ox, oy = objAt(x, y)
    if not beside and (ox ~= x or oy ~= y) then F.L("  " .. tag .. ": wandered off after the reset"); return end
    face = beside or face
  end
  local answered = face ~= nil and open(face)
  -- A wandering subject can step away in the frames between the wait and the press. Wait for it
  -- to come back beside the player; one that still stands where it was faced gets no second try.
  local delta = { Up = { 0, -1 }, Down = { 0, 1 }, Left = { -1, 0 }, Right = { 1, 0 } }
  for _ = 1, 3 do
    if answered or kind ~= "obj" or not face then break end
    local px, py = F.pos()
    local _, ox, oy = objAt(x, y)
    if ox == px + delta[face][1] and oy == py + delta[face][2] then break end
    F.L(string.format("  %s: stepped away to (%s,%s) before the press", tag, tostring(ox), tostring(oy)))
    face = waitBeside(x, y, 900)
    answered = face ~= nil and open(face)
  end
  if answered then
    local alive = talk(tag .. " after reset", false)
    F.check(tag .. " after reset: no crash", alive, state())
    if alive then after(tag .. " after reset", snap, g, n, true) end
  elseif kind == "obj" and not face then
    F.L("  " .. tag .. ": wandered off after the reset")
  else
    local found, ox, oy = objAt(x, y)
    F.shot((tag:gsub("%W", "_")) .. "_silent_after_reset")
    F.check(tag .. " after reset: the subject still answers A", false, string.format("%s face=%s subject=%s (%s,%s)",
      state(), tostring(face), tostring(found), tostring(ox), tostring(oy)))
  end
end

F.run(function()
  if not F.boot(HUB) then F.check("boot to the hub", false); F.finish(); return end
  for _, sp in ipairs({ 376, 1, 149 }) do createmon(sp, 100) end
  if FULL then
    for _, sp in ipairs({ 130, 143, 94 }) do createmon(sp, 100) end
    F.check("setup: six in the party", partyCount() == PARTY_SIZE, "n=" .. partyCount())
    F.check("setup: debug Fill PC Boxes Fast fills all 420 slots", debugAction({ 1, 1, 0 }) and boxCount() == SLOTS,
      "boxed=" .. boxCount())
    fillPockets()
    F.check("setup: Items, Balls and Berries pockets are full",
      pocketFree(POCKET_ITEMS) + pocketFree(POCKET_BALLS) + pocketFree(POCKET_BERRIES) == 0,
      string.format("free %d/%d/%d", pocketFree(POCKET_ITEMS), pocketFree(POCKET_BALLS), pocketFree(POCKET_BERRIES)))
    fillDecorations()
    setMoney(999999); setCoins(9999)
  else
    F.check("setup: three in the party", partyCount() == 3, "n=" .. partyCount())
    additem(ITEM_COIN_CASE, 1)
    setMoney(50000); setCoins(500)
    if BROKE then setMoney(0); setCoins(0) end
  end
  for _, t in ipairs(TARGETS) do runTarget(t) end
  F.L(string.format("targets: %d listed, %d played, %d mashed, %d absent in this state, %d silent", #TARGETS, stats.ran, stats.mashed,
    stats.absent, stats.silent))
  if PART == "mash" then
    F.check("at least 40 of the subjects the range added were mashed", ONLY ~= nil or stats.mashed >= 40, "mashed " .. stats.mashed)
  else
    F.check("at least 110 of the listed targets were played", ONLY ~= nil or stats.ran >= 110, "played " .. stats.ran)
  end
  if PART == "talk" and not FULL then
    for _, t in ipairs(TARGETS) do runReset(t) end
    F.check("every listed reset was played", ONLY ~= nil or stats.resets == #RESET, string.format("played %d of %d", stats.resets, #RESET))
  end
  F.L(string.format("frames: %d", emu.framecount()))
  F.finish()
end)

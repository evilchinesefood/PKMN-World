#!/usr/bin/env python3
# Generate test/overworld/lua/symbols.lua from a built pokemonworld.elf.
#
# Every ROM rebuild moves the runtime addresses, which is why the old _pwtest scripts
# hardcoded per-build values and rotted on the next build. This reads them fresh from the
# ELF symbol table so a promoted suite just does `local S = require("symbols")` and never
# edits an address again.
#
# Usage (see the `symbols` make target):
#   python3 test/overworld/GenLuaSymbols.py pokemonworld.elf [arm-none-eabi-nm] > test/overworld/lua/symbols.lua
#
# The generated file is a build artifact (gitignored) — commit the generator, not its output.
import subprocess, sys, re, os, hashlib, argparse

# Runtime symbols scripts need. sMenu is disambiguated by size (the 12-byte definition backs
# script multichoice / yes-no; the other same-named symbols are 4-byte pointers from other TUs).
WANT = [
    "MahoganyHideout_B2F_EventScript_DoLanceMultiBattle",
    # OweContactCoordEvent.lua: the script pointer inside [Trigger1, EntranceBattle) means Wally's
    # Victory Road coord event ran.
    "VictoryRoad_1F_EventScript_WallyBattleTrigger1", "VictoryRoad_1F_EventScript_WallyEntranceBattle",
    "gSelectedOrderFromParty", "gPartnerTrainerId",
    "CB2_Overworld",
    # HofCreditsMash.lua tells the Hall of Fame, the credits roll and the front end apart by CB2.
    "CB2_DoHallOfFameScreen", "CB2_DoHallOfFameScreenFrlg", "CB2_HallOfFame", "CB2_HofIdle",
    # FrontierHofPcRegion.lua: which Hall of Fame PC viewer AccessHallOfFamePC picked.
    "CB2_InitHofPC", "CB2_DoHallOfFamePC",
    # FrontierEscapeAttempts.lua: inside a Pyramid challenge the BAG is the pyramid bag.
    "CB2_PyramidBag",
    "CB2_Credits", "CB2_InitCopyrightScreenAfterBootup",
    "CB2_Story", "sStoryRegion", "sStoryPage", "sStoryDetail", "sStoryProgress",
    # StoryMapPins.lua: the Story destination map on screen, and its view (map, objective, pinned).
    "CB2_StoryDestinationMap", "sStoryDestinationMap",
    "sUsmMemory",
    # BagPanelReviveIcon.lua: the SwSh Bag's party-column status icon sprite per slot.
    "sStatusIconSpriteIds",
    # VictoryCatchStress.lua reads the one-battle special flag (B_FLAG_VICTORY_CATCH).
    "sSpecialFlags",
    # FortreeGymRotatingGates.lua: the rotating gate puzzle keeps its rotations in VAR_TEMP_0, but
    # whether the gates exist at all is these two EWRAM statics, loaded by
    # RotatingGate_LoadPuzzleConfig. A continued save that never reloaded them would leave a gym
    # with no gates in it and nothing else to show for it.
    "sRotatingGate_PuzzleConfig", "sRotatingGate_PuzzleCount",
    # UsmOpenCloseStress.lua: the restored Start-menu cursor, and the sprite VRAM and OAM matrix
    # allocators, whose popcounts must return to the field baseline after every close.
    "sUsmSavedIcon", "sUsmSavedOffset", "sSpriteTileAllocBitmap", "gOamMatrixAllocBitmap",
    # PokedexAreaAfterBattle.lua reads the area page's species and highlight counts.
    "sPokedexAreaScreen",
    # MultiHalfTeamSummary.lua: the summary's mon index, in the interleaved multi order.
    "gLastViewedMonIndex",
    # PyramidSummaryRelearn.lua: the Summary's move relearner screen is open.
    "CB2_MoveRelearnerMain",
    # UsmDarkPopupIcons.lua opens the Start menu while the map-name pop-up task is still running.
    "Task_MapNamePopUpWindow",
    "gMain", "gSaveBlock1Ptr", "gSaveBlock2Ptr", "gSaveblock3",
    "gObjectEvents", "gPlayerAvatar", "sFlightActive",
    # RedGyarados.lua points the wandering Gyarados sprite at this callback.
    # movement_type_def emits it as a global. The walk-sequence callback is
    # chosen once at spawn, so writing ObjectEvent.movementType alone does not
    # stop the object. nm's address has the Thumb bit clear; the suite sets it.
    "MovementType_FaceDirection",
    # The 64-sprite pool and the 16 OBJ palette tags. CreateSprite/CreateSpriteAtEnd FATAL on
    # exhaustion (src/sprite.c:436/452), so "how close does this map get to the cap" is a
    # measurable quantity rather than something to argue about from object counts.
    "gSprites", "sSpritePaletteTags",
    # BattleUiStress.lua: the sprite sheet tag table Battle Status must hand back in full, the menu's
    # own callback and input task, and the battle state its rows are read against.
    "sSpriteTileRangeTags", "BattleInfoMainCB", "Task_BattleMenuStatus_HandleInput",
    # BattleStatusFacts.lua: the name and description of every Battle Status row (with its size below).
    "sBattleInfoEffects",
    "gSideStatuses", "gSideTimers", "gFieldTimers", "gLastUsedItem", "gProtectSpriteTemplate",
    "gActionSelectionCursor", "gBattleAnimAttacker", "gBattleAnimTarget",
    "AnimKnockOffItem", "AnimKnockOffOpponentsItem", "AnimItemSteal", "AnimItemSteal_Step1", "AnimItemSteal_Step2", "AnimItemSteal_Step3",
    "AnimProtect", "AnimProtect_Step", "StartMarowakBattle", "gBattleSpritesDataPtr", "HandleInputShowTargets", "HandleInputShowEntireFieldTargets",
    # The heap. Alloc/AllocZeroed FATAL on exhaustion (src/malloc.c:209/226) and InitWindows
    # fatals at window.c:51 when its buffer alloc fails, so "is the heap draining as you play"
    # is the measurable form of the most plausible overworld red screen.
    "gHeap",
    "BattleMainCB2", "SetActionsAndBattlersTurnOrder", "CB2_QuitRecordedBattle", "CB2_FrontierPass",
    # FrontierRecordedBattle.lua: each battler's recorded byte count and the bytes that did not fit.
    "sBattlerRecordSizes", "sDroppedRecordBytes",
    "gProtectStructs", "gChosenMoveByBattler",
    "gBattleTypeFlags", "gBattlersCount", "gBattleOutcome", "gBattleMons", "gBattleHistory",
    # TimerBallLongBattle.lua reads the completed-turn counter (battleTurnCounter).
    "gBattleResults",
    # Issue #120 playtests A/B. gDisplayedStringBattle is the expanded battle line
    # (u8[425]); CatchTutorial pokeStrs it for "old man" vs "WALLY". gNumSafariBalls
    # is the leftover-ball counter UpdateLeftNoOfBallsTextOnHealthbox prints at
    # left=55 (the unaligned FillSpriteRectColor case). gSafariZoneStepCounter must
    # be non-zero or the first step fires the times-up script instead of a battle.
    "gDisplayedStringBattle", "gNumSafariBalls", "gSafariZoneStepCounter",
    # PayDayMoneyText: the u16 per-battle Pay Day pot, seeded after battle start.
    "gPaydayMoney",
    "gHealthboxSpriteIds", "gActionSelectionCursor",
    "gBattlerControllerFuncs", "gBattlescriptCurrInstr", "gBattleCommunication",
    "PlayerHandleYesNoInput", "HandleInputChooseMove", "gMovesInfo", "gMultiUsePlayerCursor", "gBattlerPartyIndexes", "gBattleScripting",
    # Post-battle level-up summary. gLevelUpStartLevels is the u8[PARTY_SIZE] of pre-battle levels
    # that drives the box, and sLevelUpSummaryState is its stage machine — the only way a suite can
    # tell "the box is up and waiting for A" apart from "the box never appeared", since the whole
    # thing is drawn straight to VRAM and leaves no other observable.
    "gLevelUpStartLevels", "sLevelUpSummaryState",
    # MegaTriggerChoice.lua finds the BW move menu's gimmick trigger sprite by its template.
    "sBWBattleUI_GimmickTriggerTemplate",
    # CatchSummaryStress.lua: the caught battler's sprite slot, the battle struct (boxedLevelUp),
    # the ball's target, and the catch commands, found through the command table so a suite can
    # tell the nickname prompt from the full-party swap prompt.
    "gBattlerSpriteIds", "gBattleStruct", "gBattlerTarget", "gMultiuseSpriteTemplate",
    "gBattleScriptingCommandsTable", "Cmd_trygivecaughtmonnick", "Cmd_givecaughtmon", "Cmd_displaydexinfo",
    # FrontierFacilityStress.lua: the Battle Factory rental and swap screens and the Dome tourney tree.
    "CB2_SelectScreen", "Swap_CB2", "CB2_TourneyTree",
    # PikeChallengeStress.lua: the room type the last Battle Pike door chose (battle_pike.c).
    "sRoomType",
    # ArenaJudgeStress.lua: the referee's judgment and its two losing branches (battle_scripts_1.s).
    "BattleScript_ArenaDoJudgment", "BattleScript_ArenaJudgmentPlayerLoses", "BattleScript_ArenaJudgmentDraw",
    "sWindowFrames",  # Compare the visible scorecard with the selected frame art.
    # DexNavHudFrames.lua compares the search HUD's VRAM frame and palette with the ROM art.
    "gTextWindowFrame1_Gfx", "sTextWindowDexNavFrame",
    # BattleYesNoFrames.lua: the battle Yes/No box's text palette and BG0 scroll, so it can tell the
    # box is on screen and compare it with what was loaded.
    "gMessageBox_Pal", "gBattle_BG0_Y", "gBattle_BG1_Y", "gBattle_BG2_Y",
    # ExchangeCornerPurchases.lua / MasterRankMuseum.lua: the scrollable prize list, the decoration
    # inventories, the contest's move-select task and the contest and painting screens.
    "ScrollableMultichoice_ProcessInput", "gDecorationInventories", "Task_HandleMoveSelectInput",
    # VendorAndFerryTextNamesTheBagItem.lua reads the rows an open scrollable list is drawing out
    # of the struct ListMenuItem array ShowScrollableMultichoice allocated, so the oracle is the
    # text on screen and not a copy of the table in the suite.
    "sScrollableMultichoice_ListMenuItem",
    # ControlsGuideTopBarPalette.lua waits for FireRed's controls guide, the third and only
    # unplayed caller of HofPCTopBar_AddWindow, by its own main callback.
    "CB2_NewGameScene",
    "CB2_ContestMain", "CB2_ContestPainting",
    # PokeblockFeedScene.lua and BlenderFullCase.lua follow the Pokeblock Case, the feeding scene
    # and the Berry Blender by their main callbacks.
    "CB2_PokeblockMenu", "CB2_UsePokeblockMenu", "CB2_PokeblockFeed", "CB2_PlayBlender",
    "CB2_CheckPlayAgainLocal", "CB2_EndBlenderGame",
    # BlenderFullCase.lua compares the blender's frames in VRAM with the message box art, during
    # the start message (CB2_LoadBerryBlender) and after the Bag.
    "CB2_LoadBerryBlender", "gMessageBox_Gfx",
    "gParties", "gPartiesCount", "gCurrentRegion",
    "gPokemonStoragePtr", "sWarpDestination", "sSubstructOffsets",
    "gBagPockets", "sMartInfo",
    "gBackupMapLayout",
    # What the field camera actually drew. DrawMetatileAt writes each map cell's eight tile entries
    # into these three BG tilemap buffers (pointers, COMMON_DATA) at the slot
    # MapPosToBgTilemapOffset derives from sFieldCameraOffset's tile offsets, so a suite can read the
    # picture at a map coordinate, including border cells no map or connection covers
    # (OlivineSeaBorder.lua).
    "gOverworldTilemapBuffer_Bg1", "gOverworldTilemapBuffer_Bg2", "gOverworldTilemapBuffer_Bg3",
    "sFieldCameraOffset",
    # Tells an overworld-Pokemon collision apart from a grass encounter. ProcessPlayerFieldInput
    # clears it to LOCALID_NONE on every call and a grass roll fires inside that same call, whereas
    # a contact's script start (StartContact in wild_encounter_ow.c) sets it to the wild mon's local id. So
    # non-zero at battle start means "walked into an overworld mon", which no proximity heuristic can
    # establish: the collision test matches previousCoords too, and the FOLLOWER can trigger it.
    "gSpecialVar_LastTalked",
    # The string buffer {STR_VAR_1} expands from. `bufferitemname` is load-bearing on every
    # credential row of the OLIVINE harbour board — OlivinePort_Text_NoPass prints {STR_VAR_1}
    # three times — and WHICH BRANCH RAN is not the same claim as WHAT IT PRINTED: a suite that
    # only checks the player did not sail stays green if the buffer call is deleted and the
    # refusal starts naming nothing. Reading it turns that into an assertion (see
    # OlivineHarborBoard.lua, which seeds EOS into byte 0 first so the check cannot pass on a
    # stale buffer).
    "gStringVar1", "gStringVar2",
    # HatchMetLocation.lua reads the SwSh summary memo's encounter line (BufferMonEncounter).
    "gStringVar3",
    # JohtoPortedMenus.lua reads the open multichoice's option texts, to pick a row by its label.
    "sMultichoiceLists",
    # KantoPortedScenes.lua reads the whiteboard grid's list id from its script and waits on its task.
    "ViridianCity_School_EventScript_ChooseBlackboardTopic", "Task_HandleMultichoiceGridInput",
    # RelearnerLongLearnset.lua reads the relearner's list and its cursor.
    "sMoveRelearnerStruct", "sMoveRelearnerScrollState",
    "Task_MoveRelearner_HandleInput", "Task_MoveRelearner_Giveup_Answer", "Task_MoveRelearner_LearnMove", "gRelearnMode",
    "gMoveRelearnerState",
    # RelearnerPromptWording.lua reads the category label the relearner's header is drawn from.
    "sRelearnTypes",
    # HatchMetLocation.lua counts the turns an OHKO takes to see a traded Pokemon disobey.
    "gBattleTurnCounter",
    # ResortGorgeousRequest.lua reads a requested species' enabled bit, base form and dex number.
    "gSpeciesInfo",
    # SpecialChecklistPaging.lua reads the Special Pokemon checklist's selected row.
    "sSpecialPokemonMenu", "Task_HandlePokedexInput", "HandleCollectionInput",
    "gStringVar4", "gBagPosition", "gSpecialVar_ItemId",
    # PyramidBagRefusalAdvice.lua drives the Battle Pyramid bag from the Start menu and needs its
    # own main callback to know the bag is up (the field callback is gone while it runs).
    "CB2_PyramidBag",
    # JohtoTradeOddEgg.lua: the Easy Chat screen the Route 34 Odd Egg question opens, and its
    # struct (currentPhrase at 0x3C) where the word picker leaves the chosen words.
    "CB2_EasyChatScreen", "sEasyChatScreen",
    # QuizLadyWordEntry.lua makes the Lilycove lady the quiz one and reads her state and prize.
    "InitLilycoveLady", "sQuizLadyPtr",
    "gSpecialVar_Result", "gSpecialVar_0x8004",
    # SafariFeederPair.lua asks the feeder lookup the wild nature roll uses and reads the loaded feeders.
    "GetPokeblockFeederWithinRange", "sPokeblockFeeders",
    # VsSeekerRematch.lua / MatchCallRematch.lua: the trainer a battle was set up for, the Kanto
    # rematch states held in EWRAM (table ids >= MAX_REMATCH_ENTRIES), and the seeker's tasks.
    "gTrainerBattleParameter", "sKantoRematches", "sMatchCallState",
    "Task_InitVsSeekerAndCheckForTrainersOnScreen", "Task_VsSeeker_ShowResponseToPlayer",
    "EventScript_VsSeekerChargingDone",
    # HoennLeaderMugshots.lua: the battle transition a trainer battle opens with, the mugshot's
    # state, and the band palettes it picks by the trainer's mugshot colour.
    "Task_BattleTransition", "Task_Mugshot", "sOpponentMugshotsPals",
    # MoneySinkEdges.lua: the Day Care withdrawal fee GetDaycareCostAndPrepareString leaves for
    # IsEnoughForCostInVar0x8005 and SubtractMoneyFromVar0x8005.
    "gSpecialVar_0x8005",
    "sUsmState", "sFirstTextPrinter", "sRegionMap", "sFlyMap",
    # UsmLabelNames.lua: the graphical Start menu's icon labels against the classic menu's names.
    "sUsmMenuItems", "gText_MenuPokedex", "gText_MenuBag", "gText_MenuPokenav", "gText_MenuDexNav",
    "gText_MenuSave", "gText_MenuOption",
    # BugContestStartMenuRetire.lua: the classic Start menu's rows (reached from a sign's box), the
    # Retire label, the sign box's Start flag, and the RNG held fixed while the judge rolls.
    "sCurrentStartMenuActions", "sNumStartMenuActions", "sStartMenuCursorPos", "sStartMenuItems",
    "gText_MenuRetire", "gMsgBoxIsCancelable", "gRngValue",
    # SignWalkAwayRegions.lua, StartFromSignMenu.lua: the classic Start menu's tasks (StartMenuTask
    # draws it, then hands over to Task_ShowStartMenu), and the Berry Crush rankings board's task.
    "StartMenuTask", "Task_ShowStartMenu", "Task_ShowRankings",
    # FollowChoiceHiddenPlaces.lua: wild encounters held off while it steps on a Pyramid floor.
    "sWildEncountersDisabled",
    # TrainerHillRun.lua: the running challenge timer is SaveBlock1.trainerHill.timer, found through
    # the VBlank counter that points at it.
    "gTrainerHillVBlankCounter",
    # ClassicStartMenuContexts.lua: the classic menu is taking input (not a save or Retire question),
    # which rows the box shows, and the box itself.
    "gMenuCallback", "HandleStartMenuInput", "sStartMenuScrollOffset", "sStartMenuWindowId",
    # PyramidRetireNoKeepsMenu.lua: the save dialog's YES/NO box has no task, so the suite knows it
    # is up when sMenu runs the YES/NO window.
    "sYesNoWindowId",
    # SaveCardLabelCase.lua: the labels the save window and the Trainer Card front print.
    "gText_SavingPlayer", "gText_SavingBadges", "gText_SavingPokedex", "gText_SavingTime",
    "gText_TrainerCardName", "gText_TrainerCardMoney", "gText_TrainerCardPokedex", "gText_TrainerCardTime",
    # PartySurfWaterEdges.lua: the party menu prints its Surf refusals raw, so the suite names the
    # one on screen by the string the live text printer is walking.
    "gText_CantSurfHere", "gText_AlreadySurfing", "gText_CurrentIsTooFast", "gText_EnjoyCycling",
    # StoryMapIslandTitles.lua reads the map pages' titles, which the Story destination map prints.
    "gRegionMapInfos",
    # glyphtext.lua renders a window's expected text from the ROM's fonts and keypad icons.
    "gFontNormalLatinGlyphs", "gFontNormalLatinGlyphWidths", "gFontSmallLatinGlyphs", "gFontSmallLatinGlyphWidths",
    "gFontNarrowLatinGlyphs", "gFontNarrowLatinGlyphWidths", "gFontNarrowerLatinGlyphs", "gFontNarrowerLatinGlyphWidths",
    "gFontShortNarrowLatinGlyphs", "gFontShortNarrowLatinGlyphWidths",
    "sKeypadIconTiles",
    # The place-name table GetMapName/GetMapNameGeneric copy out of. The save window's location
    # line is GetMapNameGeneric(gMapHeader.regionMapSectionId) into gStringVar4, and all five of
    # its lines reuse that one buffer inside a single frame, so the drawn string is gone before a
    # suite can read it. SaveWindowHubLocation.lua reads the entry the live map header indexes
    # instead, and proves the index with a named control map.
    "gRegionMapEntries",
    # Overworld weather object. Route41SurfBgm.lua zeros curr/next/rain so a
    # Route 41 surf check cannot pass on a raining map (or fail on one).
    "gWeather",
    # The rain/thunder colour maps ApplyColorMap indexes by colorMapIndex - 1. RainPaletteSlots.lua
    # recomputes each object palette's expected faded colours from these and gPlttBufferUnfaded.
    "sDarkenedContrastColorMaps", "sContrastColorMaps",
    # The in-game clock. gLocalTime is recomputed from the RTC inside UpdateTimeOfDay() itself
    # (overworld.c:1857), so it is fresh whenever gTimeOfDay is, and a suite can read both to
    # prove the Johto day/night flags agree with the clock rather than with its own seeding.
    "gLocalTime", "gTimeOfDay",
    # Issue #120 playtest C (day/night tint, not Johto objects). gTimeBlend is the
    # TimeBlendSettings OverworldBasic snapshots; gPlttBufferFaded/Unfaded are the
    # software palettes ApplyWeatherColorMapIfIdle writes. BG_PLTT (0x05000000) is
    # the hardware copy, but VBlank restores from faded, so the buffer is the
    # discriminating read.
    "gTimeBlend", "gPlttBufferFaded", "gPlttBufferUnfaded",
    # play.lua's settled beat screenshot waits for gPaletteFade.active to clear: a delay-8
    # FadeScreen holds each step for 18 frames, longer than any fixed stillness window.
    "gPaletteFade",
    # BattleBgFloors.lua compares the battlefield's BG palette banks 2-4 with the authored
    # background palette the trainer class or map scene should select.
    "gBattleEnvironmentPalette_StadiumLeader", "gBattleEnvironmentPalette_BuildingGym",
    # BattleBgSpecialScenes.lua compares the Champion and legendary battlefields' BG palette banks
    # 2-4 with these authored palettes.
    "gBattleEnvironmentPalette_StadiumWallace", "gBattleEnvironmentPalette_Groudon",
    "gBattleEnvironmentPalette_Kyogre", "gBattleEnvironmentPalette_Rayquaza",
    # BattleBgMoveAnims.lua compares the battlefield (BG3 scroll, palette banks 2-4, tilemap) before
    # and after each move animation and logs the battle's environment, weather and terrain.
    "gBattle_BG3_X", "gBattle_BG3_Y", "gAnimScriptActive", "gBattleEnvironment", "gBattleWeather",
    "gFieldStatuses",
    # OverworldFogBattle.lua also reads gBattleWeather and gFieldStatuses (above) at the first action
    # menu and compares the battlefield palette with the authored one sBattlePresentation points at.
    "sBattlePresentation",
    # sHoursOverride is the debug time menu's lever (SetTimeOfDay, src/overworld.c:4110) and it
    # lives in EWRAM, NOT in the save. That is what makes it the only way to build the state issue
    # #56 item 3 needs: a save whose flags disagree with its own clock. Wind localTimeOffset (which
    # IS saved) to night, override the displayed hour back to day, save, then reboot — EWRAM clears,
    # the override is gone, and the reloaded save reads night against day flags and day objects.
    # gTimeUpdateCounter is the TOD tick's countdown; SetTimeOfDay zeroes it to force an immediate
    # tick, and a suite can do the same instead of idling out a whole period.
    "sHoursOverride", "gTimeUpdateCounter",
    # Issue #55's bedroom-PC checklist. sTopMenuOptionOrder is the load-bearing one: the
    # no-decoration bedroom table and the regular player-PC table have IDENTICAL contents AND an
    # identical count (both {ITEMSTORAGE, MAILBOX, TURNOFF}), so only the table POINTER can tell
    # them apart — which is exactly the key PlayerPC_TurnOff branches on (src/player_pc.c:518).
    # Comparing counts there would be silently wrong.
    "sTopMenuNumOptions", "sTopMenuOptionOrder",
    "sPlayerPC_OptionOrder", "sBedroomPC_OptionOrder", "sBedroomPC_NoDecorOptionOrder",
    # gWindows[sMenu.windowId].window.height IS the drawn frame — AddWindow copies the template
    # verbatim (src/window.c) — so the "snug box" is assertable in RAM, not screenshot-only.
    "gWindows", "gMapHeader", "sGlobalScriptContext",
    # HubCampaignRegionText.lua waits for the Trainer Card to own the screen before reading its badge row.
    "CB2_TrainerCard",
    # Animated doors. sDoorAnimGraphicsTable is the table GetDoorGraphics() walks, and it is the
    # only place the (metatile id, tileset POINTER) pairing exists at runtime -- a tileset that
    # borrows another tileset's door metatile and has no row of its own simply fails the lookup,
    # FieldAnimateDoorOpen returns -1, and the player warps through a door that never opened. It
    # is a file-local `static`, so nm lists it with a LOWERCASE type letter ('r'); load_syms()
    # keys off the field COUNT, never the type letter, so statics resolve like any other symbol.
    # gTileset_General is not read for its contents. It is the known-good anchor: row 0 of that
    # table is (METATILE_General_Door 0x021, &gTileset_General), so a suite can prove its decode of
    # struct DoorGraphics reproduces the source before trusting any other row.
    "sDoorAnimGraphicsTable", "gTileset_General",
    # The door animation itself. StartDoorAnimationTask is the ONLY caller of
    # CreateTask(Task_AnimateDoor), and it is reached only after GetDoorGraphics returns non-NULL,
    # so "is there a live task whose func is Task_AnimateDoor" is a behavioural read of the same
    # lookup -- an unregistered door never creates one. Also a lowercase-'t' static.
    "gTasks", "Task_AnimateDoor",
    # HofSharedCap.lua reads the Hall of Fame records the PC viewer loaded from the save.
    "gHoFSaveBuffer",
    # The four TURN OFF scripts PlayerPC_TurnOff dispatches to. Watching sGlobalScriptContext's
    # scriptPtr land inside one of these proves the shutdown branch independently of the tile,
    # which is what caught issue #57's mis-dispatch (New Bark ran May's script on a female save).
    "LittlerootTown_BrendansHouse_2F_EventScript_TurnOffPlayerPC",
    "LittlerootTown_MaysHouse_2F_EventScript_TurnOffPlayerPC",
    "EventScript_PalletTown_PlayersHouse_2F_ShutDownPC",
    "NewBarkTown_PlayersHouse_2F_EventScript_TurnOffPlayerPC",
    # v1.5 playtests. Addresses move every rebuild; suites must read these from symbols.lua.
    "gMPlayInfo_BGM", "gMPlayInfo_SE2", "gSongTable", "gWildMonHeaders",
    # SkyCharmSealedPockets.lua hears SE_BOO, which plays on the first sound effect player.
    "gMPlayInfo_SE1",
    # HubWardrobeSprite.lua compares the wardrobe object's OBJ tiles with its first frame.
    "gObjectEventPic_Wardrobe",
    "gTileset_PokemonCenterFrlg", "gTileset_Kanto_PokemonCenter",
    "gTileset_PokemonCenter_White", "gTileset_TrainerTower", "gTileset_PokemonCenter",
    # SurfPromptNamesMount.lua. The surf mount is the gSprites entry whose callback is
    # UpdateSurfBlobFieldEffect; its `images` is the species' overworld picture. The Surf,
    # Waterfall and Dive prompts pass the named party slot in gFieldEffectArguments[0].
    "UpdateSurfBlobFieldEffect", "gFieldEffectArguments",
    # JohtoNightLights.lua. A light sprite is a bare gSprites entry whose callback is
    # UpdateLightSprite, and its template's `images` is the picture it draws, so comparing that
    # pointer with these tables says which light a lamp really shows.
    "UpdateLightSprite", "gFieldEffectObjectPicTable_BallLight",
    "gFieldEffectObjectPicTable_PokeCenterLight", "gFieldEffectObjectPicTable_MartLight",
    "gFieldEffectObjectPicTable_SmallLight",
    "sSpriteTemplate_PokecenterMonitor_FrLg", "sSpriteTemplate_PokecenterMonitor",
    "TilesetAnim_JohtoDayCare", "InitTilesetAnim_JohtoDayCare",
    # FrostyGrassFieldEffect.lua finds the grass rustle, OWE spawn hop, DexNav shaking grass and Cut
    # clipping sprites by template.
    "gFieldEffectObjectTemplate_TallGrass", "gFieldEffectObjectTemplate_JumpTallGrass",
    "gFieldEffectObjectTemplate_UnusedGrass", "sSpriteTemplate_CutGrass",
    # DexNavFogGrass.lua places the shaking grass on screen to read its drawn pixels.
    "gSpriteCoordOffsetX", "gSpriteCoordOffsetY",
    "CB2_InitTitleScreen", "CB2_InitMainMenu", "CB2_MainMenu", "MainCB2_Intro",
    "Task_DisplayMainMenu", "Task_HandleMainMenuInput", "gSaveFileStatus", "gSaveVersionRefusal",
    # SaveGateStress.lua: the main menu's save-error window and the flash slot layout it forges.
    "Task_WaitForSaveFileErrorWindow", "gRamSaveSectorLocations", "gRegionSaveCorrupt",
    "sCurrItemAndOptionMenuCheck", "sGpuRegBuffer",
    "MainCB2_WorldTitleScreen", "gBattle_BG1_Y", "gScanlineEffect",
    "CB2_InitClearSaveDataScreen", "CB2_InitResetRtcScreen",
    "CB2_NewGameScene",
    "CB2_NamingScreen", "CB2_BagMenuRun", "CB2_ShowPartyMenuForItemUse",
    "CB2_PartyMenuFromStartMenu", "CB2_UpdatePartyMenu", "CB2_FlyMap", "CB2_OpenFlyMap", "CB2_MoveRelearnerMain",
    "Task_OakSpeech_HandleGenderInput",
    "gPlayerOutfitPicker", "Task_OutfitPicker",
    # DexMenuChord.lua tells the Pokedex screen from the Special Pokemon checklist by CB2.
    "CB2_Pokedex", "RunCollection",
    # BaobaMatchCall.lua reads the PokeNav Match Call list and waits for a call to end.
    "gPokenavResources", "CB2_HandleMatchCallInput",
    # MatchCallSafariZonesRefuse.lua: the task StartMatchCall creates, which is what
    # IsMatchCallTaskActive looks for. "the field controls are locked" is not a ring -- a stale
    # lock and a script both read the same way -- so the suite asks for this task by name.
    "ExecuteMatchCall",
    # PokeRiderFlyFrees.lua checks the TOWN MAP's handler is freed after an R-to-Fly.
    "sFieldRegionMapHandler",
    "Task_CallYesOrNoCallback", "Task_HandleYesNoInput", "Task_HandleMultichoiceInput",
    # SecretBaseMidFlow.lua / SecretBaseDeskLoad.lua tell the decoration menus and the placing and
    # putting-away cursor apart by their task funcs.
    "HandleDecorationActionsMenuInput", "HandleDecorationCategoriesMenuInput",
    "HandleDecorationItemsMenuInput", "Task_SelectLocation",
    # NamingKeyboardStress.lua reads the naming screen's buffer, page and state.
    "sNamingScreen", "Task_NamingScreen",
    # InputSpamStress confirms Dig's "Escape from here?" before its mash.
    "Task_HandleFieldMoveExitAreaYesNoInput",
    "Task_HandleDaycareLevelMenuInput",
    "Task_OakSpeech_LetsGo", "Task_EvIvChangerHandleInput",
    # The PC storage screen's release confirmation (StorageReleaseHeldItem.lua).
    "Task_ReleaseMon",
    "CB2_InitOptionMenu", "Task_OptionMenuProcessInput",
    "sCondMsg51", "sCondMsg52", "sCondMsg53",
    "EventScript_FollowerLookAround",
    "TohjoFalls_EventScript_GiovanniScene",
    "TohjoFalls_EventScript_GiovanniSceneLeft",
    "TohjoFalls_EventScript_GiovanniSceneRight",
    "JohtoPokemonLeague_HallOfFame_EventScript_SetGameClearFlags",
    "JohtoPokemonLeague_HallOfFame_EventScript_SetFirstGameClearFlags",
    "gSaveAttemptStatus", "gSaveCounter",
    "gReadWriteSector", "gDamagedSaveSectors", "gLastWrittenSector",
    # SaveWriteFailStress.lua points the flash driver's ProgramFlashSector at a stub above the IWRAM
    # .bss end so chosen sectors fail, then follows the save-failed screen by CB2.
    "ProgramFlashSector", "ProgramFlashByte", "EraseFlashSector", "__bss_end", "gGameContinueCallback",
    "CB2_SaveFailedScreen", "CB2_WipeSave", "CB2_FadeAndReturnToTitleScreen", "CB2_GameplayCannotBeContinued",
    # SpecialSectorDamage.lua reads the open Frontier Pass's cursor area and hasBattleRecord bit.
    "sPassData",
    "sGlobalScriptContextStatus",
    "sSecondaryTilesetAnimCallback", "sSecondaryTilesetAnimCounter",
    "sCondMsg43", "EventScript_Follower",
    "CB2_InitPartyMenu", "CB2_Bag",
    # BagSortChord.lua tells the bag's list, its context menu and its message apart by task func.
    "Task_BagMenu_HandleInput", "Task_ItemContext_MultipleRows", "Task_ContinueTaskAfterMessagePrints",
    # BagActionMenuReach.lua reads the open action menu's rows and tells the one-column menu apart.
    "gBagMenu", "Task_ItemContext_SingleRow",
    # BagSortedBerryGiveCursor.lua waits for the Bag's party column to take input again after a Give or a Use.
    "Task_BagMenu_PartyInput",
    # BagRegisterSlotPrompt.lua reads the key item wheel's D-pad slot prompt while it waits.
    "Task_RegisterUsingDpad", "gText_PressAnyDpadKey",
    # PokenavExitStress.lua leaves shadow sprites out of its count: they follow wandering NPCs.
    "UpdateShadowFieldEffect",
    "HandleErrorMessage",
    "Task_OakSpeech_HandleConfirmNameInput",
    # OweEggOnlyParty.lua. sLockFieldControls is what ArePlayerFieldControlsLocked() reads; with
    # sGlobalScriptContextStatus it tells "the player has control" apart from "a script or task
    # still holds it" without stepping the player. sOWESpawnCountdown is zeroed to spawn an
    # encounter now; the debug Give Egg task's input is where the suite writes the species.
    "sLockFieldControls", "sOWESpawnCountdown", "DebugAction_Give_Pokemon_SelectId",
    # RangeInteractMash.lua: the picture window of OpenScopeView must be closed after every script.
    "sScopeViewOpen",
    # InputSpamStress.lua: the Battle Status screen's main callback, to prove an L mash opened it.
    "BattleInfoMainCB",
    # lib.lua's warpTo types its spinner keys only once the debug menu's input task is live.
    "DebugTask_HandleMenuInput_General",
    # RegisteredItemDecline.lua: the `lock` wait that a frozen, mid-animation follower never ends.
    "Task_FreezeSelectedObjectAndPlayer",
    # WhiteoutEveryCenter.lua walks the heal-location table and its parallel whiteout respawn
    # tables. OweStressFuzz.lua tells a battle from a menu by CB2 and watches the approach task.
    "sHealLocations", "sWhiteoutRespawnHealCenterMapIdxs", "sWhiteoutRespawnHealerNpcIds",
    "BattleMainCB2", "Task_OWEApproachForBattle", "DebugAction_Give_Pokemon_SelectLevel",
    "gMoveSelectionCursor",
    # OweApproachLatency.lua times each encounter script from its first command to its battle; the
    # NoParty label sits right after the script's closing `end`.
    "InteractWithOverworldWildEncounter", "InteractWithOverworldWildEncounter_NoParty",
    # SpecialDexFormsNav.lua: proves the Pokedex is on the Forms page before reading its tilemap.
    "Task_HandleFormsScreenInput",
    # SafariActionMenu.lua tells the Pokeblock case a Safari choice opened from the battle by CB2.
    "CB2_PokeblockMenu",
    # DoubleBattleStress.lua. BattleSetup_StartDoubleWildBattle is the natural wild double entry
    # (DoStandardWildBattle(TRUE)); the suite reaches it with an EWRAM `callnative` script because
    # nothing in this build's encounter tables rolls a double. The rest observe double-only
    # selection state: the last-used-ball shortcut, which battlers are absent, what each battler
    # chose, the move target cursor, and the evolution scene callback.
    "BattleSetup_StartDoubleWildBattle", "HandleInputChooseTarget",
    "gBallToDisplay", "gLastThrownBall", "gLastUsedBallMenuPresent",
    "gAbsentBattlerFlags", "gChosenActionByBattler", "CB2_EvolutionSceneUpdate",
    "BattleScript_BallThrow", "ScrCmd_createmon", "gPartyMenu",
    # StorytellerTakesTale.lua makes the Mauville old man the storyteller for its trainer ID.
    "SetMauvilleOldMan",
    # KurtBallThrows.lua reads each throw's shake count from the animation the engine asked for
    # (BattleAnimationInfo.ballThrowCaseId) through this pointer.
    "gBattleSpritesDataPtr", "StartMarowakBattle",
    # DoubleBattleStress.lua opens the forced switch's Send Out box on the fainted Pokemon: the
    # party list's input task, then the box's.
    "Task_HandleChooseMonInput", "Task_HandleSelectionMenuInput",
    # TmHmTeachStress.lua tells the party menu's two field-move refusals apart. The badge refusal
    # hands gText_CantUseUntilNewBadge to DisplayPartyMenuMessage RAW, so it never reaches
    # gStringVar4 and cannot be read there; the "nothing to CUT" refusal expands into gStringVar4
    # first. The follow-up task is the branch, so read that for the badge case.
    "Task_ReturnToChooseMonAfterText", "Task_CancelAfterAorBPress",
    # DefaultBoxCatchMessages.lua: the givecaughtmon step, where "add it to your party?" waits.
    "BattleScript_GiveCaughtMonAfterNick",
    # AutosaveStress.lua. The QoL #7 autosave is armed by CB2_LoadMap (sAutosaveSettleTimer) and
    # rate-limited against sLastAutosaveFrame; rewinding the latter is how a suite reaches the
    # next autosave without idling out ten emulated minutes. Task_Autosave is the live SAVING
    # window, and gDifferentSaveFile is the new-game-over-a-file latch that must block it.
    "sAutosaveSettleTimer", "sLastAutosaveFrame", "Task_Autosave", "gDifferentSaveFile",
    # RoamerParkRelease.lua: the Lati TV special, and each roamer's current map (EWRAM, re-rolled
    # on every map change) so a suite can meet a roamer in known grass.
    "InitRoamer", "sRoamerLocation",
    # Clearing it makes TrySavingData fail without touching flash: the autosave's error path.
    "gFlashMemoryPresent",
    # EvolutionMashStress.lua. gLeveledUpInBattle is the per-slot bitmask TryEvolvePokemon reads to
    # run level-up evolutions after a battle; seeding it is how the suite arms an evolution without
    # out-levelling a debug trainer. The callbacks and task tell "the evolution scene is running"
    # apart from "the battle is still ending" and from "back on the field", and Task_EvolutionScene's
    # data words carry its state machine (tState, tLearnMoveState). gItemUseCB proves the bag really
    # armed a stone use.
    "gLeveledUpInBattle", "gTriedEvolving", "gCB2_AfterEvolution", "gBattleMainFunc",
    "CB2_EvolutionSceneUpdate", "CB2_BeginEvolutionScene", "CB2_EvolutionSceneLoadGraphics",
    "Task_EvolutionScene", "Task_BeginEvolutionScene", "sEvoStructPtr", "gMoveToLearn",
    "TryEvolvePokemon", "WaitForEvoSceneToFinish", "gItemUseCB", "ItemUseCB_EvolutionStone",
    # EconomyStress.lua. The shop's task functions tell the shop menu, the buy list, the quantity
    # spinner and the post-purchase wait apart; sShopData holds the spinner's cap and running cost.
    # Task_ChooseHowManyToSell is the SwSh bag's sell spinner. gBattleTextBuff1 carries the money
    # number the prize and defeat lines print.
    "sShopData", "CB2_BuyMenu", "Task_ShopMenu", "Task_BuyMenu", "Task_BuyHowManyDialogueHandleInput",
    "Task_ReturnToItemListAfterItemPurchase", "Task_ReturnToShopMenu", "Task_ChooseHowManyToSell",
    "gBattleTextBuff1",
    # ItemPcStorageEdges.lua. The item PC's own task functions are how a suite tells the item list,
    # the "how many" roller, the post-action message and an error message apart -- all four run
    # inside CB2_Overworld with no callback change, so a screen-state heuristic cannot separate
    # them. gPlayerPCItemPageInfo carries the list's row count (slots + Cancel) and cursor, which
    # is the only read that proves a deposit or a withdrawal changed the PC's slot count.
    # Task_ChooseHowManyToDeposit and WaitDepositErrorMessage are the bag side of the same flow.
    "gPlayerPCItemPageInfo", "ItemStorageMenuProcessInput", "ItemStorage_ProcessInput",
    "ItemStorage_HandleQuantityRolling", "ItemStorage_HandleRemoveItem",
    "ItemStorage_HandleErrorMessageInput", "Task_ChooseHowManyToDeposit", "WaitDepositErrorMessage",
    # PCStorageMashStress.lua: PC storage screen tasks, read to leave the PC from any of them.
    "Task_PokeStorageMain", "Task_OnSelectedMon", "Task_OnBPressed", "Task_CloseBoxWhileHoldingItem",
    # StorageWallpaperPageArrows.lua: a list's scroll or page arrow is the sprite with this callback.
    "SpriteCallback_ScrollIndicatorArrow",
    # InstantTextStress.lua starts these shared scripts the way their bg events do.
    "EventScript_PC", "EventScript_AccessHallOfFame", "EventScript_TV", "EventScript_UseFlash",
    # StartOptionsStateStress.lua: the runtime state of a DexNav search, a fishing chain, the
    # Safari Zone and the Bug-Catching Contest, and the Flash window's scanline buffers.
    # FishingAcrossRegions.lua reads the rod task's step (data[0]) to reel in on the bite.
    "Task_Fishing",
    "sDexNavSearchDataPtr", "gChainFishingDexNavStreak", "EnterSafariMode",
    # JohtoHeadbuttTreeStress.lua's notable case leaves the Johto Safari Zone's Safari mode as it found it.
    "ExitSafariMode",
    "gScanlineEffectRegBuffers", "sBugContestStartTime", "sBugContestTimerActive",
    # PC storage screen state (src/swsh_storage_system.c): the cursor, the Pokemon or item in hand.
    "sStorage", "sCursorArea", "sCursorPosition", "sIsMonBeingMoved", "sMovingItemId",
    # SummaryMoveCancelRace.lua: the SwSh summary's move-select input, the effect panel's
    # slide-in task, and the move category icon's template (src/swsh_summary_screen.c).
    "Task_HandleInput_MoveSelect", "Task_ShowEffectTilemap", "sSpriteTemplate_CategoryIcons",
    # ServiceNpcStress.lua: the move list a tutor, relearner or Move Deleter opens to pick a move to forget.
    "Task_HandleReplaceMoveInput",
    # AlphSlidingPuzzles.lua: the Ruins of Alph sliding puzzle's live board (src/sliding_puzzle.c).
    "sSlidingPuzzle", "CB2_SlidingPuzzle",
    # TextWidthTour.lua opens the classic Start menu, a Safari battle with a scripted wild Pokemon,
    # and the nickname screen the way their callers do.
    "ShowStartMenu", "BattleSetup_StartWildBattle", "ChangePokemonNickname",
    # The BW action box art under the four labels; the label pixels are the window's differences.
    "sBWBattleUI_ActionBox",
    # MoveCursorClearsText.lua: the four move boxes' art (text pixels are the window's differences),
    # BG0's x scroll, which places the move windows on screen, and the move cursor's callback.
    "sBWBattleUI_MoveBoxGraphics", "gBattle_BG0_X", "SpriteCB_BattleUICursor",
    # VoltorbFlipStress.lua: the live board, its coin counter, the board's tasks and the table menu.
    "sVoltorbFlipState", "sVflip", "Task_VoltorbFlipFadeIn", "Task_VoltorbFlipWaitForKeyPress",
    "Task_VoltorbFlipHandleQuitInput", "Task_VoltorbFlipFadeOut", "Task_HandleScrollingMultichoiceInput",
    "sBoardConfigs",
    # MomSavingsStress.lua: the amount picker and the figure it is showing.
    "Task_AmountInput", "sAmount", "sMaxAmount", "gBattleTextBuff2",
    # PokedexRegionCursor.lua: the open Pokedex list and the National Dex grant.
    "sPokedexView", "EnableNationalPokedex",
    # PokedexSearchStress.lua: which search screen owns the input. The whole search flow is one
    # task whose func moves between the top bar, the menu, the scrolling parameter box, the
    # "SEARCHING..." wait and the results list, and the task func is the only observable that
    # tells them apart (currentPage sits behind three nested structs in PokedexView).
    "Task_HandleSearchTopBarInput", "Task_HandleSearchMenuInput", "Task_HandleSearchParameterInput",
    "Task_StartPokedexSearch", "Task_WaitAndCompleteSearch", "Task_SearchCompleteWaitForInput",
    "Task_HandleSearchResultsInput", "Task_HandleSearchResultsStartMenuInput",
    # DexStatsRegionalNumber.lua: which entry page owns the input (info, area, stats, evolutions,
    # cry, size) and the list row the Pokedex reopens on.
    "Task_HandleInfoScreenInput", "Task_WaitForAreaScreenInput", "Task_HandleStatsScreenInput",
    "Task_HandleEvolutionScreenInput", "Task_HandleCryScreenInput", "Task_HandleSizeScreenInput",
    "Task_HandlePokedexStartMenuInput", "sLastSelectedPokemon",
    # DexNavInfoPanelRows.lua: the DexNav screen's task and its slot and cursor data.
    "Task_DexNavMain", "sDexNavUiDataPtr",
    # RoamerArrivalCue.lua: the queued cue species, the "?" icon's sprite callback, the cry
    # player and the Burned Tower beast release. RidingMusicOption.lua reads the map music id.
    "sRoamerArrivalCueSpecies", "SpriteCB_TrainerIcons", "InitJohtoBeastRoamers",
    "gMPlay_PokemonCry", "sCurrentMapMusic",
    # LinkDesksNoPartner.lua: the link state a Pokemon Center exit must leave closed.
    "gWirelessCommType", "gReceivedRemoteLinkPlayers", "gLinkStatus", "sLinkOpen",
    # RegionDexCountScreens.lua reads the dex counts the Trainer Card, the save window and the
    # Continue screen print. Both specials write their answer into 0x8005 / 0x8006, so the suite
    # reads the same numbers those screens do without decoding drawn glyphs.
    "ScriptGetPokedexInfo", "GetFrlgPokedexCount",
    "gSpecialVar_0x8005", "gSpecialVar_0x8006",
    # ScrollMultichoiceArrows.lua: the scroll offset the list's arrow pair reads, and the Fan Club's
    # rating question, the only scrolling list whose rows have descenders ("pts"), started directly
    # because reaching it by play takes a TV interview.
    "gScrollableMultichoice_ScrollOffset", "LilycoveCity_PokemonTrainerFanClub_EventScript_RateTrainer",
    # WallClockPlayerColours.lua: the clock screen's callback and its two palettes, to tell which one
    # the clock loaded.
    "CB2_WallClock", "gWallClockMale_Pal", "gWallClockFemale_Pal",
]
# name -> emitted as <name>_size, the ELF symbol size in bytes, so a suite can walk a table.
SIZE_OF = ["sHealLocations", "gSaveblock1", "gSaveblock2", "gSaveblock3", "gPokemonStorage", "sBattleInfoEffects"]
# name -> exact byte size to pick among duplicates. sMessageWindowSpriteIds: the PC storage
# screen's u8[6] (src/swsh_storage_system.c), not the party menu's u8[16].
SIZED = {"sMenu": 12, "sMessageWindowSpriteIds": 6}

# Private probes only exist in their renderer. Use the linked entry point so the
# export follows this ELF even when the source checkout is configured differently.
RENDERER_PROBES = {
    "ShowPokemonSummaryScreen_SwSh": ("Task_ShowEffectTilemap", "sSpriteTemplate_CategoryIcons",
                                      "Task_HandleReplaceMoveInput"),
    "ShowPokemonStorageSystemPC_SwSh": ("sMessageWindowSpriteIds",),
    "Usm_InitStartMenu": ("sUsmSavedIcon", "sUsmSavedOffset"),
}

# Feature-gated: compiled out of some flag-matrix builds. Emit 0 rather than
# failing the ROM (symbols.lua is a prerequisite of `make`). Suites that need
# these already range-check the pointer and fail closed at 0.
OPTIONAL = {
    "MainCB2_WorldTitleScreen",  # ALL_REGIONS title screen
    "sUsmState",  # PW_GRAPHICAL_START_MENU
    "sUsmMemory",  # PW_GRAPHICAL_START_MENU
    "sUsmMenuItems",  # PW_GRAPHICAL_START_MENU
    "gFieldEffectObjectPicTable_SmallLight",  # absent before the street-lamp light existed
    "sDroppedRecordBytes",  # absent before Frontier recordings counted overflow
    "sBWBattleUI_GimmickTriggerTemplate",  # BW_BATTLE_UI
}

# Struct offsets are ABI-fixed (they only change if the struct changes, which is a source edit,
# not a rebuild), so they live here as a curated table rather than being re-derived each build.
# All verified with the repo's own CFLAGS (-mabi=apcs-gnu) via an offsetof probe.
#
# NOTE the SaveBlock3 line is NOT here — it is derived from src/load_save.c's compiler-enforced
# STATIC_ASSERTs by saveblock3_offsets() below. It used to be hand-rebased in this table
# (johtoFlags = 800 is really 768 + 0x20, etc). All six happened to match, but nothing enforced
# it, and a stale SaveBlock3 offset does not crash — it reads zero, which every fixture assert
# accepts. That is a test suite reporting green while proving nothing.
OFFSETS_LUA = """  -- struct offsets (ABI-fixed; verify with an offsetof probe if a struct changes)
  Pokemon      = { size = 100, status = 80, level = 84, hp = 86, maxHP = 88 },
  SpeciesInfo  = { stride = 264, baseHP = 0, natDexNum = 60, formSpeciesIdTable = 164, overworldData = 172,
                   overworldDataFemale = 208 },
  ObjectEventGraphicsInfo = { images = 28 },
                                                            -- offsetof probe with the modern CFLAGS;
                                                            --   overworldData and overworldDataFemale
                                                            --   are ObjectEventGraphicsInfo structs.
                                                            --   natDexNum is a u16 bitfield, read
                                                            --   as the halfword before height (62).
                                                            --   formSpeciesIdTable NULL = no forms;
                                                            --   entry 0 is the base species.
  SpecialPokemonMenu = { selected = 2056, detail = 2057 },
                                                            -- src/special_pokemon_menu.c, offsetof probe
                                                            --   with the modern CFLAGS.
  BoxPokemon   = { size = 80 },
  ProtectStruct= { size = 12, palaceUnableToUseMove = 0x4000 },
  BattlePokemon= { size = 140, attack = 2, spAttack = 8, moves = 12, pp = 37, hp = 42, level = 44, maxHP = 46, status1 = 80 },
  MoveInfo     = { size = 68, word2 = 8, powerShift = 23 }, -- power is the top 9 bits of the word at 8
  BattleScripting = { battleStyle = 29 },
  BattlePresentation = { dayPalette = 16, tintWithTime = 22, time = 24 },
                                                            -- include/battle_presentation.h, offsetof
                                                            --   probe with the modern CFLAGS.
  BagPocket    = { stride = 8, itemsPtr = 0, count = 4 },  -- ItemSlot{u16 id,u16 qty} stride 4
  BackupMapLayout = { width = 0, height = 4, map = 8, mapOffset = 7 },
                                                            -- live map grid: map[(x+7) + (y+7)*width],
                                                            -- u16/block, metatile id = bits 0-9 (& 0x3FF)
  MemBlock     = { header = 16, allocated = 0x00, size = 0x04, sizeMask = 0x3FFFF, next = 0x0C },
                                                            -- include/malloc.h: allocated is bit 0
                                                            -- of the u16 at 0, size is bits 0-17 of
                                                            -- the u32 at 4. Walk `next` from gHeap
                                                            -- until it returns to the start.
  Sprite       = { stride = 68, inUse = 0x3E, count = 64, template = 0x14, animNum = 0x2A, data = 0x2E,
                   callback = 0x1C, x = 0x20, y = 0x22, images = 0x0C },
                                                            -- inUse is BIT 0 of the u16 at 0x3E
                                                            -- (struct Sprite's first bitfield),
                                                            -- invisible is BIT 2 of it.
                                                            -- data is s16 data[8], from 0x2E.
                                                            -- x and y are s16; the OAM is at 0.
                                                            -- gSprites is [MAX_SPRITES + 1]; only
                                                            -- 0..63 are real, index 64 is the
                                                            -- sentinel CreateSprite* returns on
                                                            -- exhaustion before fataling.
  SpritePalette= { count = 16, free = 0xFFFF },             -- sSpritePaletteTags, TAG_NONE = free
  PaletteFade  = { activeWord = 12 },                       -- gPaletteFade.active is bit 31 of the
                                                            --   u32 at +12 (include/palette.h)
  ObjectEvent  = { stride = 0x24, x = 0x10, y = 0x12, localId = 0x08, facing = 0x18, flags1 = 0x01,
                   graphicsId = 0x04 },
                                                            -- graphicsId is u16; for a follower it is
                                                            --   species + OBJ_EVENT_MON (0x4000), so the
                                                            --   species is (graphicsId & 0x8FFF)
                                                            -- byte0 bit0 = active; coords = map+7
                                                            -- byte0 bit6 = heldMovementActive, bit7 = heldMovementFinished
                                                            -- byte1 (flags1) bit5 = invisible. ACTIVE IS NOT VISIBLE: a follower
                                                            --   pocketed by ScriptHideFollower stays active at its last tile with
                                                            --   this bit set, so an active-only check reads it as still on the map.
                                                            -- facing: low nibble of the u16 at 0x18 (DIR_SOUTH 1 / NORTH 2 / WEST 3 / EAST 4)
  SaveBlock1   = { x = 0, y = 2, mapGroup = 4, mapNum = 5, dynamicWarp = 0x14, lastHealLocation = 0x1C,
                   coins = 0x494, registeredItem = 0x496, @SB1@ },
                                                            -- lastHealLocation is the BASE of a
                                                            --   struct WarpData (global.h:710):
                                                            --   +0 s8 mapGroup, +1 s8 mapNum,
                                                            --   +2 s8 warpId, +4 s16 x, +6 s16 y.
                                                            -- registeredItem (global.h:1231) is the
                                                            --   SELECT-button key item. Writing it is
                                                            --   how a suite fires a field item-use
                                                            --   callback without driving the BAG UI
                                                            --   (JohtoMusicPass, HubPassReCross).
                                                            -- coins is the u16 between money and
                                                            --   registeredItem, XORed with the low half
                                                            --   of encryptionKey like money.
  SaveBlock2   = { encryptionKey = 172, hardModeU16 = 0x16, hardModeBit = 0x10,
                   optionsU16 = 0x14, ratesU16 = 0x16, encounterMask = 0x00C0, moneyLossMask = 0x0300,
                   currentRegion = 0x90, saveVersion = 0x91, introDoneBits = 0x92,
                   followerSlot = 0x93, bp = 3768, berryPowder = 0x1F4,
                   playerName = 0, playerGender = 8, localTimeOffset = 0x98,
                   frontierChallengeStatus = 0xCA8 },
                                                            -- berryPowder: berryCrush (0x1EC) + 8, the
                                                            --   u32 XORed with encryptionKey
                                                            --   (probe-verified, NewGameOverSave).
                                                            -- introDoneBits (global.h:629-632) packs
                                                            --   the three region first-visit bits into
                                                            --   ONE byte: bit0 kanto, bit1 johto,
                                                            --   bit2 hoenn (LSB-first bitfields). The
                                                            --   table used to jump 0x91 -> 0x93 and
                                                            --   skip it, so #195's only persisted
                                                            --   observable was unreadable.
                                                            -- playerGender: MALE 0 / FEMALE 1. Both
                                                            --   Littleroot bedroom PCs are gender-gated
                                                            --   (Brendan's MALE-only, May's FEMALE-only),
                                                            --   so a suite covering both must seed it.
                                                            -- frontierChallengeStatus is
                                                            --   frontier.challengeStatus
                                                            --   (CHALLENGE_STATUS_*), offsetof probe
                                                            --   with the modern CFLAGS = 3240.
                                                            -- gLocalTime = sRtc - localTimeOffset
                                                            --   (RtcCalcLocalTime, src/rtc.c:319), so
                                                            --   ADDING hours here SUBTRACTS them from the
                                                            --   in-game clock. This is the only clock lever
                                                            --   a warp-based suite can use: LoadMapFromWarp
                                                            --   zeroes sHoursOverride (overworld.c:989)
                                                            --   eighteen lines before the day/night hook.
  Time         = { size = 8, days = 0, hours = 2, minutes = 3, seconds = 4 },
                                                            -- size is 8, NOT the hand-summed 6
  TimeOfDay    = { MORNING = 0, DAY = 1, EVENING = 2, NIGHT = 3 },
  TimeBlend    = { size = 12, startBlend = 0, endBlend = 4, weight = 8, altWeight = 10 },
                                                            -- struct TimeBlendSettings: two BlendSettings
                                                            --   (u32 each) then two u16 weights. OverworldBasic
                                                            --   diffs the first 12 bytes as three u32s.

  Menu         = { size = 12, left = 0, top = 1, cursorPos = 2, minCursorPos = 3,
                   maxCursorPos = 4, windowId = 5 },
                                                            -- struct Menu, src/menu.c:38. rows/columns
                                                            --   are NOT written by
                                                            --   InitMenuInUpperLeftCornerNormal, so
                                                            --   reading them is vacuous — row count is
                                                            --   maxCursorPos + 1.
  Window       = { stride = 12, window = 0, bg = 0, tilemapLeft = 1, tilemapTop = 2,
                   width = 3, height = 4, paletteNum = 5, baseBlock = 6, tileData = 8 },
                                                            -- gWindows[i].window is a verbatim copy of
                                                            --   the WindowTemplate (sizeof 8), and
                                                            --   .height is what the frame is drawn at.
                                                            -- bg + baseBlock together locate the
                                                            --   window's tiles in VRAM (char base comes
                                                            --   from BGxCNT, never assumed), which is
                                                            --   how a suite reads the palette indices a
                                                            --   window was actually drawn with.
  MapHeader    = { mapLayout = 0x00, events = 0x04, mapLayoutId = 0x12, regionMapSectionId = 0x14 },
  RegionMapLoc = { stride = 8, x = 0, y = 1, width = 2, height = 3, name = 4 },
                                                            -- struct RegionMapLocation
                                                            --   (include/region_map.h): four u8 cells
                                                            --   then a pointer to the place name.
                                                            --   width 0 is what sends a section
                                                            --   through the MAPSEC_NONE branch of
                                                            --   InitMapBasedOnPlayerLocation, so an
                                                            --   off-map section never reaches the TOWN
                                                            --   MAP's name window and only the save
                                                            --   window shows its name.
  RegionMapInfo = { stride = 32, title = 28 },             -- struct RegionMapInfo
                                                            --   (include/region_map.h): six pointers,
                                                            --   a u16, then the page's title.
  MapEvents    = { objectEventCount = 0x00, warpCount = 0x01, coordEventCount = 0x02,
                   bgEventCount = 0x03, objectEvents = 0x04, warps = 0x08, coordEvents = 0x0C,
                   bgEvents = 0x10 },
  WarpEvent    = { size = 0x08, x = 0x00, y = 0x02, elevation = 0x04, warpId = 0x05,
                   mapNum = 0x06, mapGroup = 0x07 },
                                                            -- struct MapEvents and struct WarpEvent
                                                            --   (include/global.fieldmap.h). Reading the
                                                            --   live warp table is how a suite tells a
                                                            --   hole tile that drops the player from a
                                                            --   hole-looking tile that does nothing:
                                                            --   both carry MB_MT_PYRE_HOLE and only the
                                                            --   first has a warp event on it.
  MoveRelearner= { movesToLearn = 16, menuItems = 136, menuItemStride = 8, numMenuChoices = 625 },
                                                            -- sMoveRelearnerStruct's anonymous struct
                                                            --   (src/move_relearner.c), probe-verified
                                                            --   with the build's ABI.
  MapLayout    = { width = 0x00, height = 0x04, border = 0x08, map = 0x0C,
                   primaryTileset = 0x10, secondaryTileset = 0x14,
                   isFrlg = 0x18, borderWidth = 0x19, borderHeight = 0x1A, isJohto = 0x1B },
                                                            -- gMapHeader.mapLayout is the pointer
                                                            --   GetDoorGraphics compares against, so a
                                                            --   suite reading these two tileset pointers
                                                            --   is comparing exactly what the game does
                                                            --   and needs no per-tileset symbol.
  Tileset      = { size = 0x18, flags0 = 0x00, flags1 = 0x01, tiles = 0x04, palettes = 0x08,
                   metatiles = 0x0C, metatileAttributes = 0x10, callback = 0x14,
                   isSecondaryBit = 1 << 0, hasFrlgAttributesBit = 1 << 1 },
                                                            -- flags1 is the byte holding the two 1-bit
                                                            --   fields; little-endian bitfields fill from
                                                            --   the LSB, so isSecondary is bit 0 and
                                                            --   hasFrlgAttributes bit 1. The latter, NOT
                                                            --   MapLayout.isFrlg, selects the attribute
                                                            --   width (src/fieldmap.c, issue #53).
  DoorGraphics = { stride = 20, metatileNum = 0, tileset = 4, sound = 8, size = 9,
                   tiles = 12, palettes = 16 },
                                                            -- struct DoorGraphics, src/field_door.c. The
                                                            --   u16 metatileNum is followed by 2 bytes of
                                                            --   alignment padding before the pointer, so
                                                            --   the stride is 20 and NOT the hand-summed
                                                            --   18. GetDoorGraphics terminates on
                                                            --   `tiles == NULL`, not on the whole row
                                                            --   being zero -- one live row (0x3B0) has a
                                                            --   NULL TILESET and must still be walked.
  ShopData     = { totalCost = 0x2000, maxQuantity = 0x200A },
                                                            -- struct ShopData, src/shop.c: four u16[0x400]
                                                            --   tilemap buffers come first.
  Task         = { stride = 40, func = 0, isActive = 4, count = 16, data = 8 },
                                                            -- struct Task, include/task.h. func holds a
                                                            --   Thumb pointer, so compare it to a symbol
                                                            --   address with the low bit masked off.
  ScriptCtx    = { scriptPtr = 8 },                         -- struct ScriptContext
  PlayerAvatar = { tileTransitionState = 3 },               -- struct PlayerAvatar, global.fieldmap.h;
                                                            --   0 (T_NOT_MOVING) between steps.
  Hours        = { MORNING_BEGIN = 6, MORNING_END = 10, DAY_BEGIN = 10, DAY_END = 19,
                   EVENING_BEGIN = 19, EVENING_END = 20, NIGHT_BEGIN = 20, NIGHT_END = 6 },
                                                            -- OW_TIMES_OF_DAY = GEN_LATEST. Only TIME_NIGHT
                                                            --   counts as night for the Johto HIDE flags.
"""

# The SaveBlock3 banks the Lua suites read, as offsets from the START of SaveBlock3.
# Source of truth: the STATIC_ASSERTs in src/load_save.c, which the compiler enforces every build.
SB3_FIELDS = ["regionVars", "johtoFlags", "usmSaved", "kantoTrainerFlags",
              "route5DayCareMon", "obstacleTableHash", "clearedObstacleBits",
              "johtoTrainerFlags", "regionalTravel"]

# The SaveBlock1 banks the suites read, derived the same way and for the same reason. These WERE
# hardcoded in the table above and silently rotted across save format v7: flags moved 4728 -> 5524
# and vars 5246 -> 6042, so a suite writing a flag wrote into neighbouring save data, read its own
# write back, and agreed with itself while the game saw nothing.
SB1_FIELDS = ["flags", "vars", "money", "pcItems", "berryTrees", "daycare", "mail", "dexSeen", "dexCaught", "roamer", "gameStats", "pokeblocks", "playerPartyCount", "playerParty", "trainerRematchStepCounter", "trainerRematches"]


def load_save_src(root):
    path = os.path.join(root, "src", "load_save.c")
    try:
        return path, open(path, encoding="utf-8", errors="replace").read()
    except OSError as e:
        sys.exit(f"cannot read {path} to derive save-block offsets: {e}")


def saveblock1_offsets(root):
    """Derive SaveBlock1 bank offsets from load_save.c's asserts instead of hardcoding them."""
    path, src = load_save_src(root)
    out = {}
    for field in SB1_FIELDS:
        m = re.search(r"offsetof\s*\(\s*struct\s+SaveBlock1\s*,\s*" + field
                      + r"\s*\)\s*==\s*(0x[0-9a-fA-F]+|\d+)", src)
        if not m:
            sys.exit(f"{path}: no STATIC_ASSERT pinning offsetof(struct SaveBlock1, {field}) — "
                     f"the Lua suites read that bank and would silently read the wrong address")
        out[field] = int(m.group(1), 0)
    return out


def saveblock3_offsets(root):
    """Derive SaveBlock3 bank offsets from load_save.c's asserts instead of hand-rebasing them."""
    path, src = load_save_src(root)

    m = re.search(r"offsetof\s*\(\s*struct\s+SaveBlock3\s*,\s*region\s*\)\s*==\s*(0x[0-9a-fA-F]+|\d+)", src)
    if not m:
        sys.exit(f"{path}: no STATIC_ASSERT pinning offsetof(struct SaveBlock3, region) — "
                 f"cannot derive the Lua offsets; restore the assert or update this generator")
    base = int(m.group(1), 0)

    out = {}
    for field in SB3_FIELDS:
        m = re.search(r"offsetof\s*\(\s*struct\s+RegionSave\s*,\s*" + field
                      + r"\s*\)\s*==\s*(0x[0-9a-fA-F]+|\d+)", src)
        if not m:
            sys.exit(f"{path}: no STATIC_ASSERT pinning offsetof(struct RegionSave, {field}) — "
                     f"the Lua suites read that bank and would silently read the wrong address")
        out[field] = base + int(m.group(1), 0)
    return out


# Values a door suite has to agree with the game about. These live in headers rather than in
# load_save.c, so there is no STATIC_ASSERT to key off — but they are still DERIVED, because every
# one of them is a silent-wrong-answer if it rots. MB_ANIMATED_DOOR is an unnumbered enum member,
# so inserting a behaviour above it renumbers it and a hardcoded 105 would then match some other
# behaviour entirely; the primary metatile counts pick which half of the tileset pair a metatile id
# belongs to, and getting that wrong reads a completely different tileset's attributes.
def save_format_constant(root, name):
    path = os.path.join(root, "include", "constants", "global.h")
    with open(path, encoding="utf-8") as header:
        match = re.search(rf"^#define\s+{name}\s+(\d+)", header.read(), re.M)
    if not match:
        sys.exit(f"{path}: missing {name}")
    return int(match.group(1))


def behavior_enum(root):
    """Number the MB_* enum in include/constants/metatile_behaviors.h."""
    path = os.path.join(root, "include", "constants", "metatile_behaviors.h")
    try:
        src = open(path, encoding="utf-8", errors="replace").read()
    except OSError as e:
        sys.exit(f"cannot read {path} to derive metatile behaviours: {e}")
    src = re.sub(r"//[^\n]*", "", re.sub(r"/\*.*?\*/", "", src, flags=re.S))
    m = re.search(r"enum\s*\{(.*?)\}\s*;", src, re.S)
    if not m:
        sys.exit(f"{path}: could not find the MB_* enum")
    values, counter = {}, 0
    for entry in m.group(1).split(","):
        entry = entry.strip()
        if not entry:
            continue
        if "=" in entry:
            name, val = entry.split("=", 1)
            counter, name = int(val.strip(), 0), name.strip()
        else:
            name = entry
        values[name] = counter
        counter += 1
    return values


def defines(path, prefix, names):
    """Parse `#define <PREFIX>FOO 0x123` style constants, failing loudly on a missing one."""
    out, pat = {}, re.compile(r"^\s*#define\s+(" + re.escape(prefix)
                              + r"\w+)\s+\(?\s*(0[xX][0-9a-fA-F]+|\d+)\s*\)?\s*$")
    try:
        text = open(path, encoding="utf-8", errors="replace").read()
    except OSError as e:
        sys.exit(f"cannot read {path}: {e}")
    for line in text.splitlines():
        m = pat.match(re.sub(r"//[^\n]*", "", line))
        if m:
            out[m.group(1)] = int(m.group(2), 0)
    for n in names:
        if n not in out:
            sys.exit(f"{path}: no `#define {n}` — the Lua suites need it and would otherwise "
                     f"assume a value that has already changed")
    return out


def door_constants(root):
    beh = behavior_enum(root)
    for n in ("MB_ANIMATED_DOOR", "MB_PETALBURG_GYM_DOOR", "MB_OCEAN_WATER"):
        if n not in beh:
            sys.exit(f"include/constants/metatile_behaviors.h: {n} not found")
    counts = defines(os.path.join(root, "include", "fieldmap.h"), "NUM_METATILES_",
                     ("NUM_METATILES_IN_PRIMARY", "NUM_METATILES_IN_PRIMARY_FRLG",
                      "NUM_METATILES_TOTAL"))
    attrs = defines(os.path.join(root, "include", "global.fieldmap.h"), "METATILE_ATTR_",
                    ("METATILE_ATTR_BEHAVIOR_MASK", "METATILE_ATTR_BEHAVIOR_MASK_FRLG"))
    grid = defines(os.path.join(root, "include", "global.fieldmap.h"), "MAPGRID_",
                   ("MAPGRID_METATILE_ID_MASK", "MAPGRID_METATILE_ID_SHIFT"))
    return beh, counts, attrs, grid


def rom_hashes(elf, rom=None):
    rom = rom or os.path.splitext(elf)[0] + ".gba"
    if not os.path.exists(rom):
        sys.exit(f"ROM not found: {rom} — symbols.lua must be bound to a ROM")
    data = open(rom, "rb").read()
    return os.path.basename(rom), hashlib.md5(data).hexdigest(), hashlib.sha1(data).hexdigest()


def load_syms(elf, nm):
    out = subprocess.run([nm, "-S", elf], capture_output=True, text=True, check=True).stdout
    by_name = {}          # name -> [(addr, size)]
    for line in out.splitlines():
        parts = line.split()
        if len(parts) == 4:
            addr, size, _typ, name = parts
            by_name.setdefault(name, []).append((int(addr, 16), int(size, 16)))
        elif len(parts) == 3:
            addr, _typ, name = parts
            by_name.setdefault(name, []).append((int(addr, 16), 0))
    return by_name


def main():
    parser = argparse.ArgumentParser(description="Generate ROM-bound Lua symbols")
    parser.add_argument("elf")
    parser.add_argument("nm", nargs="?", default=os.environ.get("ARM_NM", "arm-none-eabi-nm"))
    parser.add_argument("--rom")
    parser.add_argument("--title", action="store_true")
    args = parser.parse_args()
    elf, nm, title_only = args.elf, args.nm, args.title
    wanted = ["gMain", "MainCB2_WorldTitleScreen", "gBattle_BG1_Y",
              "gScanlineEffect", "CB2_MainMenu", "CB2_InitClearSaveDataScreen",
              "CB2_Overworld"] if title_only else WANT
    syms = load_syms(elf, nm)
    omitted = set()
    for renderer, probes in RENDERER_PROBES.items():
        if renderer not in syms:
            omitted.update(probes)

    lines = []
    for name in wanted:
        if name in omitted:
            continue
        ent = syms.get(name)
        if not ent:
            if name in OPTIONAL:
                lines.append(f"  {name} = 0,  -- absent in this build")
                continue
            sys.exit(f"symbol not found in {elf}: {name}")
        # Fail loud on AMBIGUOUS names too, not just missing ones: a file-local static shadowing a
        # global (or a symbol in a discarded section) would otherwise silently resolve to whichever
        # occurrence nm listed first, making every test read the wrong RAM. Add it to SIZED (like
        # sMenu) to disambiguate by size.
        addrs = {a for (a, _s) in ent}
        if len(addrs) > 1:
            sys.exit(f"AMBIGUOUS symbol {name}: {sorted(hex(a) for a in addrs)} "
                     f"— disambiguate by size in SIZED before trusting an address")
        lines.append(f"  {name} = 0x{ent[0][0]:08x},")
    for name, want_size in ({} if title_only else SIZED).items():
        if name in omitted:
            continue
        ent = syms.get(name, [])
        pick = [a for (a, s) in ent if s == want_size]
        if not pick:
            sys.exit(f"symbol {name} with size {want_size} not found in {elf}")
        lines.append(f"  {name} = 0x{pick[0]:08x},  -- {want_size}-byte definition")

    for name in ([] if title_only else SIZE_OF):
        sizes = {s for (_a, s) in syms.get(name, [])}
        if len(sizes) != 1 or not next(iter(sizes)):
            sys.exit(f"symbol {name} has no single size in {elf}")
        lines.append(f"  {name}_size = {next(iter(sizes))},")

    if not title_only:
        actions = sorted({address for address, _size in syms.get("HandleInputChooseAction", [])})
        if not actions:
            sys.exit(f"action input callbacks not found in {elf}")
        lines.append("  ActionInputFunctions = { " + ", ".join(f"0x{address:08x}" for address in actions) + " },")

    root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    sb1 = saveblock1_offsets(root)
    sb3 = saveblock3_offsets(root)
    romName, romMD5, romSHA1 = rom_hashes(elf, args.rom)

    print(f"-- AUTO-GENERATED from {os.path.basename(elf)} by test/overworld/GenLuaSymbols.py — do not edit.")
    print("-- Regenerated every build (`make symbols`); addresses move each rebuild.")
    print("return {")
    print("\n".join(lines))
    print(OFFSETS_LUA.replace("@SB1@", ", ".join(f"{k} = {sb1[k]}" for k in SB1_FIELDS)), end="")
    # Derived from include/constants/global.h — never hand-edit this either.
    for name in ("SAVE_FORMAT_VERSION", "SAVE_FORMAT_LAYOUT_MIN"):
        print(f"  {name} = {save_format_constant(root, name)},")
    # Derived from src/load_save.c's compiler-enforced asserts — never hand-edit these.
    print("  SaveBlock3   = { " + ", ".join(f"{k} = {sb3[k]}" for k in SB3_FIELDS) + " },")
    # Derived from the headers by door_constants() — never hand-edit these either.
    beh, counts, attrs, grid = door_constants(root)
    print("  MetatileBehavior = { ANIMATED_DOOR = %d, PETALBURG_GYM_DOOR = %d, OCEAN_WATER = %d },"
          % (beh["MB_ANIMATED_DOOR"], beh["MB_PETALBURG_GYM_DOOR"], beh["MB_OCEAN_WATER"]))
    print("                                                            "
          "-- MetatileBehavior_IsDoor() accepts exactly")
    print("                                                            "
          "--   the two door values (src/metatile_behavior.c).")
    print("  Metatiles    = { inPrimary = %d, inPrimaryFrlg = %d, total = %d,"
          % (counts["NUM_METATILES_IN_PRIMARY"], counts["NUM_METATILES_IN_PRIMARY_FRLG"],
             counts["NUM_METATILES_TOTAL"]))
    print("                   behaviorMask = 0x%08X, behaviorMaskFrlg = 0x%08X,"
          % (attrs["METATILE_ATTR_BEHAVIOR_MASK"], attrs["METATILE_ATTR_BEHAVIOR_MASK_FRLG"]))
    print("                   idMask = 0x%04X, idShift = %d },"
          % (grid["MAPGRID_METATILE_ID_MASK"], grid["MAPGRID_METATILE_ID_SHIFT"]))
    print("                                                            "
          "-- GetNumMetatilesInPrimary() picks 640 for an")
    print("                                                            "
          "--   isFrlg OR isJohto layout and 512 otherwise;")
    print("                                                            "
          "--   below that the metatile is the PRIMARY's,")
    print("                                                            "
          "--   above it the SECONDARY's, rebased.")
    print()
    print("  -- Binds this symbol table to the ROM it was generated from. lib.new() refuses to run")
    print("  -- against anything else: `make -j12` does NOT refresh symbols.lua (only `make symbols`")
    print("  -- does), and the ROM actually launched in BizHawk is routinely a stale hand-copy, so")
    print("  -- fresh-symbols-against-old-ROM is the normal accident, not an edge case. gSaveblock3")
    print("  -- is a fixed EWRAM symbol, so that pairing boots happily and reports 8/8 having")
    print("  -- exercised the PREVIOUS build's code.")
    print(f'  romName = "{romName}",')
    print(f'  romMD5  = "{romMD5}",')
    print(f'  romSHA1 = "{romSHA1}",')
    print("}")


if __name__ == "__main__":
    main()

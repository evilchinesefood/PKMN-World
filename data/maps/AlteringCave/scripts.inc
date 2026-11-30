#include "constants/wild_encounter.h"

AlteringCave_MapScripts::
	map_script MAP_SCRIPT_ON_LOAD, AlteringCave_DrawResidentClue
	map_script MAP_SCRIPT_ON_TRANSITION, AlteringCave_OnTransition
	.byte 0

AlteringCave_OnTransition:
	setflag FLAG_LANDMARK_ALTERING_CAVE
	end


AlteringCave_DrawResidentClue::
	call AlteringCave_GetClueIndex
	addvar VAR_0x8008, METATILE_Cave_AlteringCaveFirstClue
	setmetatile 16, 22, VAR_0x8008, TRUE
	end

AlteringCave_GetClueIndex::
	copyvar VAR_0x8008, VAR_ALTERING_CAVE_WILD_SET
	goto_if_lt VAR_0x8008, NUM_ALTERING_CAVE_TABLES, AlteringCave_ClueIndexReady
	setvar VAR_0x8008, 0
AlteringCave_ClueIndexReady:
	return

AlteringCave_EventScript_ExamineClue::
	lockall
	call AlteringCave_GetClueIndex
	switch VAR_0x8008
	case 1, AlteringCave_ClueMareep
	case 2, AlteringCave_CluePineco
	case 3, AlteringCave_ClueHoundour
	case 4, AlteringCave_ClueTeddiursa
	case 5, AlteringCave_ClueAipom
	case 6, AlteringCave_ClueShuckle
	case 7, AlteringCave_ClueStantler
	case 8, AlteringCave_ClueSmeargle

AlteringCave_ClueZubat:
	msgbox AlteringCave_Text_Zubat
	releaseall
	end

AlteringCave_ClueMareep:
	msgbox AlteringCave_Text_Mareep
	releaseall
	end

AlteringCave_CluePineco:
	msgbox AlteringCave_Text_Pineco
	releaseall
	end

AlteringCave_ClueHoundour:
	msgbox AlteringCave_Text_Houndour
	releaseall
	end

AlteringCave_ClueTeddiursa:
	msgbox AlteringCave_Text_Teddiursa
	releaseall
	end

AlteringCave_ClueAipom:
	msgbox AlteringCave_Text_Aipom
	releaseall
	end

AlteringCave_ClueShuckle:
	msgbox AlteringCave_Text_Shuckle
	releaseall
	end

AlteringCave_ClueStantler:
	msgbox AlteringCave_Text_Stantler
	releaseall
	end

AlteringCave_ClueSmeargle:
	msgbox AlteringCave_Text_Smeargle
	releaseall
	end

AlteringCave_Text_Zubat:
	.string "Claw marks on the rock…\n"
	.string "ZUBAT must roost overhead.$"

AlteringCave_Text_Mareep:
	.string "A tuft of wool clings to the rock.\n"
	.string "MAREEP must have brushed past.$"

AlteringCave_Text_Pineco:
	.string "Pinecone scales litter the ledge.\n"
	.string "A PINECO was here.$"

AlteringCave_Text_Houndour:
	.string "A paw print has singed the stone.\n"
	.string "It looks like HOUNDOUR’s.$"

AlteringCave_Text_Teddiursa:
	.string "Sticky drops of honey…\n"
	.string "TEDDIURSA has been snacking here.$"

AlteringCave_Text_Aipom:
	.string "A three-fingered print!\n"
	.string "An AIPOM gripped this with its tail.$"

AlteringCave_Text_Shuckle:
	.string "Sweet berry juice stains the rock.\n"
	.string "Could a SHUCKLE have spilled it?$"

AlteringCave_Text_Stantler:
	.string "A pair of hoofprints…\n"
	.string "STANTLER passed this way.$"

AlteringCave_Text_Smeargle:
	.string "Wet paint streaks the stone.\n"
	.string "A SMEARGLE just passed by.$"

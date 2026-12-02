.set LOCALID_LAVENDER_HOUSE1_CUBONE, 2

LavenderTown_House1_Frlg_MapScripts::
	map_script MAP_SCRIPT_ON_TRANSITION, LavenderTown_House1_OnTransition
	.byte 0

LavenderTown_House1_OnTransition::
	call_if_ge VAR_MAP_SCENE_POKEMON_TOWER_6F, 1, LavenderTown_House1_EventScript_SettleCubone
	end

LavenderTown_House1_EventScript_SettleCubone::
	setobjectxyperm LOCALID_LAVENDER_HOUSE1_CUBONE, 3, 4
	setobjectmovementtype LOCALID_LAVENDER_HOUSE1_CUBONE, MOVEMENT_TYPE_FACE_DOWN
	return

LavenderTown_House1_EventScript_CooltrainerF::
	lock
	faceplayer
	goto_if_set FLAG_RESCUED_MR_FUJI, LavenderTown_House1_EventScript_CooltrainerFGhostGone
	goto_if_ge VAR_MAP_SCENE_POKEMON_TOWER_6F, 1, LavenderTown_House1_EventScript_CooltrainerFTowerAtPeace
	msgbox LavenderTown_House1_Text_RocketsKilledCubonesMother
	release
	end

LavenderTown_House1_EventScript_CooltrainerFGhostGone::
	msgbox LavenderTown_House1_Text_GhostOfPokemonTowerIsGone
	release
	end

LavenderTown_House1_EventScript_CooltrainerFTowerAtPeace::
	msgbox LavenderTown_House1_Text_TowerIsAtPeace
	release
	end

LavenderTown_House1_EventScript_Cubone::
	lock
	goto_if_ge VAR_MAP_SCENE_POKEMON_TOWER_6F, 1, LavenderTown_House1_EventScript_CuboneSettled
	faceplayer
	waitse
	playmoncry SPECIES_CUBONE, CRY_MODE_NORMAL
	msgbox LavenderTown_House1_Text_Cubone
	waitmoncry
	release
	end

LavenderTown_House1_EventScript_CuboneSettled::
	waitse
	playmoncry SPECIES_CUBONE, CRY_MODE_NORMAL
	msgbox LavenderTown_House1_Text_CuboneSettled
	waitmoncry
	release
	end

LavenderTown_House1_Text_CuboneSettled::
	.string "CUBONE: Kyaru… goo…\p"
	.string "It looks calm and sleepy.$"

LavenderTown_House1_Text_TowerIsAtPeace::
	.string "CUBONE came and sat by me today.\n"
	.string "It hasn't done that in so long.\p"
	.string "The crying from POKéMON TOWER has\n"
	.string "stopped, too. It feels at peace.\p"
	.string "If only MR. FUJI were home to\n"
	.string "see this…$"

LavenderTown_House1_Text_Cubone::
	.string "CUBONE: Kyarugoo!$"

LavenderTown_House1_Text_RocketsKilledCubonesMother::
	.string "Those horrible ROCKETS!\n"
	.string "They deserve no mercy!\p"
	.string "That poor CUBONE's mother…\p"
	.string "It was killed trying to escape from\n"
	.string "TEAM ROCKET.$"

LavenderTown_House1_Text_GhostOfPokemonTowerIsGone::
	.string "The ghost of POKéMON TOWER is\n"
	.string "gone!\p"
	.string "Someone must have soothed its\n"
	.string "restless spirit!\p"
	.string "And MR. FUJI is home safe!\n"
	.string "CUBONE can finally rest easy.$"


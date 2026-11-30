SixIsland_AlteringCave_Frlg_MapScripts::
	map_script MAP_SCRIPT_ON_LOAD, SixIsland_AlteringCave_DrawResidentClue
	map_script MAP_SCRIPT_ON_TRANSITION, SixIsland_AlteringCave_OnTransition
	.byte 0

SixIsland_AlteringCave_OnTransition::
	setworldmapflag FLAG_WORLD_MAP_SIX_ISLAND_ALTERING_CAVE
	end

SixIsland_AlteringCave_DrawResidentClue::
	call AlteringCave_GetClueIndex
	addvar VAR_0x8008, METATILE_RockTunnel_AlteringCaveFirstClue
	setmetatile 16, 22, VAR_0x8008, TRUE
	end

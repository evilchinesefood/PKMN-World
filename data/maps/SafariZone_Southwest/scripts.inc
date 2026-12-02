SafariZone_Southwest_MapScripts::
	.byte 0

SafariZone_Southwest_EventScript_Woman::
	msgbox SafariZone_Southwest_Text_Woman, MSGBOX_NPC
	end

SafariZone_Southwest_EventScript_RestHouseSign::
	lockall
	specialvar VAR_RESULT, GetSafariZoneStepsRemaining
	buffernumberstring STR_VAR_1, VAR_RESULT
	msgbox SafariZone_Southwest_Text_RestHouseSign
	msgbox SafariZone_Southwest_Text_TrailBoard
	releaseall
	end

SafariZone_Southwest_Text_TrailBoard:
	.string "SOUTHWEST AREA\n"
	.string "EAST: SOUTH AREA\p"
	.string "NORTH: NORTHWEST AREA (MACH BIKE)\n"
	.string "Steps left: {STR_VAR_1}$"

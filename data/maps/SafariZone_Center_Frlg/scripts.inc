SafariZone_Center_Frlg_MapScripts::
	map_script MAP_SCRIPT_ON_TRANSITION, SafariZone_Center_OnTransition
	.byte 0

SafariZone_Center_OnTransition::
	setworldmapflag FLAG_WORLD_MAP_SAFARI_ZONE_CENTER
	end

SafariZone_Center_EventScript_RestHouseSign::
	msgbox SafariZone_Center_Text_RestHouse, MSGBOX_SIGN
	end

SafariZone_Center_EventScript_TrainerTips::
	msgbox SafariZone_Center_Text_PressStartToCheckTime, MSGBOX_SIGN
	end

SafariZone_Center_EventScript_AreaSign::
	specialvar VAR_RESULT, GetSafariZoneStepsRemaining
	buffernumberstring STR_VAR_1, VAR_RESULT
	msgbox SafariZone_Center_Text_CenterArea, MSGBOX_SIGN
	end

SafariZone_Center_Text_RestHouse::
	.string "REST HOUSE$"

SafariZone_Center_Text_PressStartToCheckTime::
	.string "TRAINER TIPS\p"
	.string "Press START to check\n"
	.string "remaining time.$"

SafariZone_Center_Text_CenterArea::
	.string "CENTER AREA\n"
	.string "NORTH: AREA 2\p"
	.string "WEST: AREA 3\n"
	.string "EAST: AREA 1\p"
	.string "SOUTH: ENTRANCE GATE\n"
	.string "Steps left: {STR_VAR_1}$"


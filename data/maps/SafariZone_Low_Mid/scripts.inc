SafariZone_Low_Mid_MapScripts::
	.byte 0

@ FLAG_SAFARI_ZONE_WEST_EXPANSION and _EAST_EXPANSION hide the engineers who block those trails.
SafariZone_Low_Mid_EventScript_TrailBoard::
	lockall
	specialvar VAR_RESULT, GetSafariZoneStepsRemaining
	buffernumberstring STR_VAR_1, VAR_RESULT
	msgbox SafariZone_Low_Mid_Text_TrailBoard
	call_if_set FLAG_SAFARI_ZONE_WEST_EXPANSION, SafariZone_Low_Mid_EventScript_TrailBoardWestOpen
	call_if_unset FLAG_SAFARI_ZONE_WEST_EXPANSION, SafariZone_Low_Mid_EventScript_TrailBoardWestClosed
	goto_if_set FLAG_SAFARI_ZONE_EAST_EXPANSION, SafariZone_Low_Mid_EventScript_TrailBoardEastOpen
	msgbox SafariZone_Low_Mid_Text_TrailBoardEastClosed
	releaseall
	end

SafariZone_Low_Mid_EventScript_TrailBoardEastOpen::
	msgbox SafariZone_Low_Mid_Text_TrailBoardEastOpen
	releaseall
	end

SafariZone_Low_Mid_EventScript_TrailBoardWestOpen::
	msgbox SafariZone_Low_Mid_Text_TrailBoardWestOpen
	return

SafariZone_Low_Mid_EventScript_TrailBoardWestClosed::
	msgbox SafariZone_Low_Mid_Text_TrailBoardWestClosed
	return

SafariZone_Low_Mid_Text_TrailBoard:
	.string "SAFARI ZONE CENTRAL AREA\p"
	.string "NORTH: NORTH AREA\n"
	.string "SOUTH: ENTRANCE$"

SafariZone_Low_Mid_Text_TrailBoardWestOpen:
	.string "WEST: WEST AREA$"

SafariZone_Low_Mid_Text_TrailBoardWestClosed:
	.string "WEST: Closed for expansion work$"

SafariZone_Low_Mid_Text_TrailBoardEastOpen:
	.string "EAST: EAST AREA\n"
	.string "Steps left: {STR_VAR_1}$"

SafariZone_Low_Mid_Text_TrailBoardEastClosed:
	.string "EAST: Closed for expansion work\n"
	.string "Steps left: {STR_VAR_1}$"

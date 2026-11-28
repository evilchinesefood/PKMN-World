Route7_Frlg_MapScripts::
	map_script MAP_SCRIPT_ON_RETURN_TO_FIELD, Route7_OnReturnToField
	.byte 0

Route7_OnReturnToField:
	callnative RestoreChangedBerryPlots
	end

Route7_EventScript_UndergroundPathSign::
	msgbox Route7_Text_UndergroundPathSign, MSGBOX_SIGN
	end

Route7_Text_UndergroundPathSign::
	.string "UNDERGROUND PATH\n"
	.string "CELADON CITY - LAVENDER TOWN$"


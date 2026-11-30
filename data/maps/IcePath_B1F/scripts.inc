IcePath_B1F_MapScripts::
	.byte 0

IcePath_B1F_EventScript_Item_Iron::
	finditem ITEM_IRON
	end
IcePath_B1F_EventScript_Item_Revive::
	finditem ITEM_REVIVE
	end

IcePath_B1F_EventScript_Sign::
	lockall
	msgbox IcePath_B1F_Text_Boulders, MSGBOX_DEFAULT
	msgbox IcePath_B1F_Text_Skip, MSGBOX_YESNO
	goto_if_eq VAR_RESULT, NO, IcePath_B1F_Stay
	warp MAP_ICE_PATH_B2F, 16, 16
	waitstate
IcePath_B1F_Stay:
	releaseall
	end

IcePath_B1F_Text_Boulders:
	.string "Push the four boulders into the\n"
	.string "holes with STRENGTH.\p"
	.string "On the floor below, slide against\n"
	.string "them to reach the middle ladder.\p"
	.string "A stuck boulder returns to its spot\n"
	.string "when you leave this floor.$"

IcePath_B1F_Text_Skip:
	.string "Skip the puzzle and go straight\n"
	.string "to the middle ladder?$"

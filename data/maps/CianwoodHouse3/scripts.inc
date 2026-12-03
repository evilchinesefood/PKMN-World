@ VAR_SHUCKIE: 0 = Kirk still has SHUCKIE, 1 = on loan, 3 = handed back, 4 = the player kept it
CianwoodHouse3_MapScripts::
	map_script MAP_SCRIPT_ON_TRANSITION, CianwoodHouse3_OnTransition
	.byte 0

CianwoodHouse3_OnTransition::
	@ Older saves stored 3 for the keep ending too. A player who still owns SHUCKIE kept it.
	call_if_eq VAR_SHUCKIE, 3, CianwoodHouse3_EventScript_CheckKeptShuckie
	@ SHUCKIE is at Kirk's side only while Kirk really has it
	call_if_eq VAR_SHUCKIE, 1, CianwoodHouse3_EventScript_HideShuckie
	call_if_eq VAR_SHUCKIE, 4, CianwoodHouse3_EventScript_HideShuckie
	end

CianwoodHouse3_EventScript_CheckKeptShuckie::
	callnative Script_CheckPlayerOwnsShuckie
	goto_if_eq VAR_RESULT, FALSE, Common_EventScript_NopReturn
	setvar VAR_SHUCKIE, 4
	return

CianwoodHouse3_EventScript_HideShuckie::
	setflag FLAG_TEMP_1
	return

CianwoodCity_EventScript_Shuckie::
	lock
	faceplayer
	waitse
	playmoncry SPECIES_SHUCKLE, CRY_MODE_NORMAL
	msgbox CianwoodCity_Text_Shuckie, MSGBOX_DEFAULT
	waitmoncry
	release
	end

CianwoodCity_EventScript_Kirk::
	lock
	faceplayer
	goto_if_eq VAR_SHUCKIE, 1, CianwoodCity_EventScript_KirkGivenShuckie
	goto_if_ge VAR_SHUCKIE, 3, CianwoodCity_EventScript_KirkReturnedShuckie
	msgbox CianwoodCity_Text_ManiacAskShuckle, MSGBOX_YESNO
	goto_if_eq VAR_RESULT, FALSE, CianwoodCity_EventScript_KirkDeclined

	@HnS named gift pokemon setup
	setvar VAR_TEMP_TRANSFERRED_SPECIES, SPECIES_SHUCKLE
	bufferspeciesname STR_VAR_1, SPECIES_SHUCKLE
	givenamedmon 2
	goto_if_eq VAR_RESULT, MON_CANT_GIVE, Common_EventScript_NoRoomInPartyForPokemon
	call Common_EventScript_ReceivedNamedGiftMon
	removeobject LOCALID_CIANWOOD_SHUCKIE

	setvar VAR_SHUCKIE, 1
	release
	end

CianwoodCity_EventScript_KirkDeclined::
	msgbox CianwoodCity_Text_ManiacIfHeComesBack, MSGBOX_DEFAULT
	closemessage
	release
	end

CianwoodCity_EventScript_KirkGivenShuckie::
	goto_if_set FLAG_JOHTO_BADGE_1, CianwoodCity_EventScript_KirkReturnShuckie
	msgbox CianwoodCity_Text_ManiacHowsdoing, MSGBOX_DEFAULT
	closemessage
	release
	end

CianwoodCity_EventScript_KirkReturnShuckie::
	msgbox CianwoodCity_Text_ManiacAskReturn, MSGBOX_YESNO
	goto_if_eq VAR_RESULT, FALSE, CianwoodCity_EventScript_KirkDeclineReturnShuckie
	removenamedmon 2
	goto_if_eq VAR_RESULT, MON_CANT_GIVE, CianwoodCity_EventScript_KirkNotRight
	goto_if_eq VAR_RESULT, REMOVE_NAMED_MON_KEPT, CianwoodCity_EventScript_KirkKeepShuckie
	@ removenamedmon now really removes the mon, and it refuses when SHUCKIE is the player's last
	@ healthy non-egg POKeMON. Without this branch that refusal would fall straight through into
	@ the success path below: fanfare, "returned", VAR_SHUCKIE = 3 -- with SHUCKIE still in the
	@ party and Kirk's quest closed forever.
	goto_if_eq VAR_RESULT, REMOVE_NAMED_MON_LAST_MON, CianwoodCity_EventScript_KirkNotRight
	playse MUS_OBTAIN_ITEM
	callnative UpdateFollowingPokemon
	msgbox CianwoodCity_Text_ManiacReturnedMon, MSGBOX_DEFAULT
	waitse
	clearflag FLAG_TEMP_1
	@ SHUCKIE's tile west of Kirk is free while it is on loan, so the player may be standing on it
	call_if_eq VAR_FACING, DIR_EAST, CianwoodHouse3_EventScript_ShuckieToKirksOtherSide
	addobject LOCALID_CIANWOOD_SHUCKIE
	msgbox CianwoodCity_Text_ManiacThankYou, MSGBOX_DEFAULT
	setvar VAR_SHUCKIE, 3
	release
	end

CianwoodHouse3_EventScript_ShuckieToKirksOtherSide::
	setobjectxyperm LOCALID_CIANWOOD_SHUCKIE, 4, 5
	return

CianwoodCity_EventScript_KirkDeclineReturnShuckie::
	msgbox CianwoodCity_Text_ManiacRobbed2, MSGBOX_DEFAULT
	closemessage
	release
	end

CianwoodCity_EventScript_KirkNotRight::
	msgbox CianwoodCity_Text_ManiacRobbed, MSGBOX_DEFAULT
	closemessage
	release
	end

CianwoodCity_EventScript_KirkKeepShuckie::
	msgbox CianwoodCity_Text_ManiacShuckleLikesYou, MSGBOX_DEFAULT
	closemessage
	setvar VAR_SHUCKIE, 4
	release
	end

CianwoodCity_EventScript_KirkReturnedShuckie::
	msgbox CianwoodCity_Text_ManiacHappinessSpeech, MSGBOX_DEFAULT
	closemessage
	release
	end

CianwoodCity_Text_Shuckie:
	.string "SHUCKIE: Shuckuku!$"

CianwoodCity_Text_ManiacAskShuckle:
	.string "I, I'm in shock!\p"
	.string "A guy about your age with piercing\n"
	.string "eyes and long hair came in.\p"
	.string "He scared me into giving him my\n"
	.string "prized POKéMON!\p"
	.string "I still have one left, but what if\n"
	.string "he comes back?\p"
	.string "You look strong. Could you look\n"
	.string "after my POKéMON for a while?$"

CianwoodCity_Text_ManiacIfHeComesBack:
	.string "Oh, no… What'll I do if he comes\n"
	.string "back?$"

CianwoodCity_Text_ManiacHowsdoing:
	.string "Hi! How's my POKéMON?$"

CianwoodCity_Text_ManiacAskReturn:
	.string "Hi! How's my POKéMON?\p"
	.string "I think I'm safe now, so may I\n"
	.string "have it back?$"

CianwoodCity_Text_ManiacThankYou:
	.string "Thank you!$"

CianwoodCity_Text_ManiacShuckleLikesYou:
	.string "My POKéMON has come to like you.\p"
	.string "All right, you should keep it.\p"
	.string "But promise to be good to it!$"

CianwoodCity_Text_ManiacRobbed:
	.string "Huh, something's not right.$"

CianwoodCity_Text_ManiacRobbed2:
	.string "Oh, no, no… That's the same as\n"
	.string "being robbed.$"

CianwoodCity_Text_ManiacHappinessSpeech:
	.string "For POKéMON, happiness is being\n"
	.string "with a person who treats them well.$"

CianwoodCity_Text_ManiacLastMon:
	.string "If I take my POKéMON back,\n"
	.string "what are you going to use\n"
	.string "in battle?$"


CianwoodCity_Text_ManiacReturnedMon:
	.string "{PLAYER} returned SHUCKIE.$"

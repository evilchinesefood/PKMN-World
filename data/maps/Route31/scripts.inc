Route31_MapScripts::
	.byte 0

Route31_EventScript_Bugcatcher_Wade::
	trainerbattle_single TRAINER_WADE_JT, Route31_Text_BugCatcherWade1_Seen, Route31_Text_BugCatcherWade1_Beaten, Route31_EventScript_WadeAfterFirstBattle
	goto_if_unset FLAG_CONTACT_WADE, Route31_EventScript_WadeOfferNumber
	goto_if_unset FLAG_DAILY_CONTACT_WADE_GAVE_BERRY, Route31_EventScript_WadeGiveBerry
	msgbox Route31_Text_WadeNothingToday, MSGBOX_DEFAULT
	release
	end

Route31_EventScript_WadeAfterFirstBattle::
	special PlayerFaceTrainerAfterBattle
	waitmovement 0
Route31_EventScript_WadeOfferNumber::
	goto_if_unset FLAG_ADDED_MATCH_CALL_TO_POKENAV, Route31_EventScript_WadeNoContactMenu
	msgbox Route31_Text_WadeAskNumber, MSGBOX_YESNO
	goto_if_eq VAR_RESULT, NO, Route31_EventScript_WadeDeclined
	setvar VAR_0x8000, TRAINER_WADE_JT
	callstd STD_REGISTER_MATCH_CALL
	setflag FLAG_CONTACT_WADE
	msgbox Route31_Text_WadeRegistered, MSGBOX_DEFAULT
	release
	end

Route31_EventScript_WadeNoContactMenu::
	msgbox Route31_Text_BugCatcherWade1_After, MSGBOX_DEFAULT
	release
	end

Route31_EventScript_WadeDeclined::
	msgbox Route31_Text_WadeDeclined, MSGBOX_DEFAULT
	release
	end

@ One Berry a day. The daily flag is set only when the Berry fits in the Bag,
@ so a full Bag leaves today's Berry with him. The Berry comes from the day's
@ seed, not a roll per talk, so he offers that same Berry until the day changes.
Route31_EventScript_WadeGiveBerry::
	msgbox Route31_Text_WadeFoundBerry, MSGBOX_DEFAULT
	specialvar VAR_RESULT, GetWadeBerryOfTheDay
	switch VAR_RESULT
	case 0, Route31_EventScript_WadeGiveOran
	case 1, Route31_EventScript_WadeGivePecha
	case 2, Route31_EventScript_WadeGiveCheri
	giveitem ITEM_PERSIM_BERRY
	goto Route31_EventScript_WadeGaveBerry

Route31_EventScript_WadeGiveOran::
	giveitem ITEM_ORAN_BERRY
	goto Route31_EventScript_WadeGaveBerry

Route31_EventScript_WadeGivePecha::
	giveitem ITEM_PECHA_BERRY
	goto Route31_EventScript_WadeGaveBerry

Route31_EventScript_WadeGiveCheri::
	giveitem ITEM_CHERI_BERRY
	goto Route31_EventScript_WadeGaveBerry

Route31_EventScript_WadeGaveBerry::
	goto_if_eq VAR_RESULT, FALSE, Route31_EventScript_WadeBagFull
	setflag FLAG_DAILY_CONTACT_WADE_GAVE_BERRY
	msgbox Route31_Text_WadeGaveBerry, MSGBOX_DEFAULT
	release
	end

Route31_EventScript_WadeBagFull::
	msgbox Route31_Text_WadeBagFull, MSGBOX_DEFAULT
	release
	end

Route31_EventScript_Youngster::
	lock
	faceplayer
	msgbox Route31_Text_CooltrainerM, MSGBOX_DEFAULT
	closemessage
	release
	end

Route31_EventScript_SleepyMan::
	lock
	faceplayer
	goto_if_eq VAR_KENYA, 1, Route31_EventScript_SleepyMan_AskForKenya
	msgbox Route31_Text_SleepyMan, MSGBOX_DEFAULT
	closemessage
	release
	end

Route31_EventScript_SleepyMan_AskForKenya::
	msgbox Route31_Text_SleepyManGotMail, MSGBOX_YESNO
	goto_if_eq VAR_RESULT, TRUE, Route31_EventScript_SleepyMan_GiveKenya
	msgbox Route31_Text_DeclinedToHandOverMail, MSGBOX_DEFAULT
	closemessage
	release
	end

@ removenamedmon reports WHY it refused (REMOVE_NAMED_MON_*, constants/johto_compat.h) so each
@ of these branches lands on the text HnS wrote for it. Before, the handler was a stub that
@ never wrote VAR_RESULT at all, the MSGBOX_YESNO above left it at TRUE, and the MON_CANT_GIVE
@ branch could not fire - so the player kept Kenya AND collected the TM.
Route31_EventScript_SleepyMan_GiveKenya::
	@ Bag room is checked BEFORE the mon is taken, not after. giveitem (STD_OBTAIN_ITEM) prints
	@ "the BAG is full" and sets VAR_RESULT = FALSE but does NOT abort, and by the time it runs
	@ KENYA is already gone - the TM would be lost with no second chance to ask for it.
	checkitemspace ITEM_TM_TORMENT, 1
	goto_if_eq VAR_RESULT, FALSE, Common_EventScript_ShowBagIsFull
	removenamedmon 1
	goto_if_eq VAR_RESULT, REMOVE_NAMED_MON_NO_MAIL, Route31_EventScript_SleepyMan_NoMail
	goto_if_eq VAR_RESULT, REMOVE_NAMED_MON_WRONG_MAIL, Route31_EventScript_SleepyMan_WrongMail
	goto_if_eq VAR_RESULT, REMOVE_NAMED_MON_LAST_MON, Route31_EventScript_SleepyMan_LastMon
	goto_if_eq VAR_RESULT, REMOVE_NAMED_MON_NOT_FOUND, Route31_EventScript_SleepyMan_Fail
	msgbox Route31_Text_HandOverMailMon, MSGBOX_DEFAULT
	delay 55
	callnative UpdateFollowingPokemon
	msgbox Route31_Text_ReadingMail, MSGBOX_DEFAULT
	giveitem ITEM_TM_TORMENT
	msgbox Route31_Text_DescribeNightmare, MSGBOX_DEFAULT
	closemessage
	setvar VAR_KENYA, 2
	release
	end

Route31_EventScript_SleepyMan_Fail::
	msgbox Route31_Text_SleepyManFail, MSGBOX_DEFAULT
	closemessage
	release
	end

Route31_EventScript_SleepyMan_NoMail::
	msgbox Route31_Text_MissingMail, MSGBOX_DEFAULT
	closemessage
	release
	end

Route31_EventScript_SleepyMan_WrongMail::
	msgbox Route31_Text_WrongMail, MSGBOX_DEFAULT
	closemessage
	release
	end

Route31_EventScript_SleepyMan_LastMon::
	msgbox Route31_Text_CantTakeLastMon, MSGBOX_DEFAULT
	closemessage
	release
	end


Route31_EventScript_Boy::
	lock
	faceplayer
	msgbox Route31_Text_Youngster, MSGBOX_DEFAULT
	closemessage
	release
	end

Route31_EventScript_DarkCaveSign::
	lock
	msgbox Route31_Text_DarkCaveSign, MSGBOX_SIGN
	closemessage
	release
	end

Route31_EventScript_Sign::
	lock
	msgbox Route31_Text_Sign, MSGBOX_SIGN
	closemessage
	release
	end

Route31_EventScript_ItemPokeBall::
	finditem ITEM_POKE_BALL
	end

Route31_EventScript_ItemAntidote::
	finditem ITEM_ANTIDOTE
	end

Route31_Text_CooltrainerM:
	.string "DARK CAVE…\p"
	.string "If POKéMON could light it up,\n"
	.string "I'd explore it.$"

Route31_Text_BugCatcherWade1_Seen:
	.string "I caught a bunch of POKéMON.\n"
	.string "Let me battle with you!$"

Route31_Text_BugCatcherWade1_Beaten:
	.string "Awwwww…$"

Route31_Text_BugCatcherWade1_After:
	.string "You can catch POKéMON even if\n"
	.string "you have six with you.\p"
	.string "If you catch one, it'll go to\n"
	.string "your BOX automatically.$"

Route31_Text_WadeAskNumber:
	.string "I'm always looking under the trees\n"
	.string "for bug POKéMON.\p"
	.string "Sometimes I find a BERRY instead.\n"
	.string "Swap numbers and I'll save them\l"
	.string "for you?$"

Route31_Text_WadeRegistered:
	.string "Great! Look me up to see if I've\n"
	.string "found one. I'll be on ROUTE 31.$"

Route31_Text_WadeDeclined:
	.string "Okay. Ask me again if you want\n"
	.string "my number.$"

Route31_Text_WadeFoundBerry:
	.string "{PLAYER}! Look what fell out of\n"
	.string "the tree I was shaking.$"

Route31_Text_WadeGaveBerry:
	.string "I'll look again tomorrow.\n"
	.string "Bug POKéMON love these trees!$"

Route31_Text_WadeBagFull:
	.string "Your BAG is stuffed! I'll hold on\n"
	.string "to it until you make room.$"

Route31_Text_WadeNothingToday:
	.string "No more BERRIES today.\p"
	.string "You can catch POKéMON even if\n"
	.string "you have six with you.$"

Route31_Text_SleepyMan:
	.string "… Hnuurg… Huh?\p"
	.string "I walked too far today looking\n"
	.string "for POKéMON.\p"
	.string "My feet hurt and I'm sleepy…\p"
	.string "If I were a wild POKéMON, I'd\n"
	.string "be easy to catch…\p"
	.string "…Zzzz…$"

Route31_Text_SleepyManGotMail:
	.string "…Zzzz… Huh?\p"
	.string "What's that? You have MAIL\n"
	.string "for me?$"

Route31_Text_SleepyManFail:
	.string "…Zzzz…$"

Route31_Text_HandOverMailMon:
	.string "{PLAYER} handed over the\n"
	.string "POKéMON holding the MAIL.$"

Route31_Text_ReadingMail:
	.string "Let's see…\p"
	.string "Thanks for bringing this to\n"
	.string "me.\p"
	.string "My friend's a good guy, and\n"
	.string "you're swell too!\p"
	.string "I'd like to do something good\n"
	.string "in return too!\p"
	.string "I know! I want you to have\n"
	.string "this!$"

Route31_Text_DescribeNightmare:
	.string "That TM contains TORMENT.\p"
	.string "It's a wicked move that\n"
	.string "makes the enemy super nervous and\l"
	.string "stops them from using the same\p"
	.string "move multiple times in a row.$"

Route31_Text_WrongMail:
	.string "This MAIL isn't for me.$"

Route31_Text_MissingMail:
	.string "Why is this POKéMON so special?\p"
	.string "It doesn't have any MAIL.$"

Route31_Text_DeclinedToHandOverMail:
	.string "What? You don't want\n"
	.string "anything?$"

Route31_Text_CantTakeLastMon:
	.string "If I take that POKéMON from\n"
	.string "you,\p"
	.string "what are you going to use in\n"
	.string "battle?$"

Route31_Text_Youngster:
	.string "I found a good POKéMON in DARK\n"
	.string "CAVE.\p"
	.string "I'm going to raise it to take\n"
	.string "on FALKNER.\p"
	.string "He's the leader of VIOLET\n"
	.string "CITY's GYM.$"

Route31_Text_Sign:
	.string "ROUTE 31\p"
	.string "VIOLET CITY - CHERRYGROVE CITY$"

Route31_Text_DarkCaveSign:
	.string "DARK CAVE$"

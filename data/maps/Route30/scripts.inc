.set LOCALID_ROUTE_30_JOEY, 6

Route30_MapScripts::
	map_script MAP_SCRIPT_ON_FRAME_TABLE, Route30_OnFrame
	.byte 0

Route30_OnFrame::
	map_script_2 VAR_CHERRYGROVE_CITY_STATE, 2, Route30_EventScript_ElmCall_Trigger
	.2byte 0
	
Route30_EventScript_Boy::
	lock
	faceplayer
	goto_if_set FLAG_JOHTO_ADVENTURE_STARTED, Route30_EventScript_Boy2
	msgbox Route30_Text_YoungsterDirectionsToMrPokemon, MSGBOX_DEFAULT
	closemessage
	release
	end

Route30_EventScript_Boy2::
	lock
	faceplayer
	msgbox Route30_Text_YoungsterEveryoneIsBattling, MSGBOX_DEFAULT
	closemessage
	release
	end

Route30_EventScript_Girl::
	lock
	faceplayer
	msgbox Route30_Text_CooltrainerF, MSGBOX_DEFAULT
	closemessage
	release
	end

Route30_EventScript_Youngster_Joey_Fighting::
	lock
	msgbox Route30_Text_UseTackle, 	MSGBOX_AUTOCLOSE
	waitmessage
	playse SE_PIN
	applymovement LOCALID_ROUTE_30_JOEY, Common_Movement_QuestionMark
	delay 30
	faceplayer
	msgbox Route30_Text_ThisIsABigBattle, MSGBOX_AUTOCLOSE
	waitmessage
	turnobject LOCALID_ROUTE_30_JOEY DIR_NORTH
	release
	end


Route30_EventScript_Youngster_Joey::
	trainerbattle_single TRAINER_JOEY_JT, Route30_Text_YoungsterJoey1Seen, Route30_Text_YoungsterJoey1Beaten, Route30_EventScript_JoeyAfterFirstBattle
	goto_if_unset FLAG_CONTACT_JOEY, Route30_EventScript_JoeyOfferNumber
	goto_if_unset FLAG_DAILY_CONTACT_JOEY_BATTLED, Route30_EventScript_JoeyRematch
	msgbox Route30_Text_JoeyTrainingToday, MSGBOX_DEFAULT
	release
	end

@ The first battle is that day's battle. A number swapped on a later day leaves the rematch open.
Route30_EventScript_JoeyAfterFirstBattle::
	special PlayerFaceTrainerAfterBattle
	waitmovement 0
	setflag FLAG_DAILY_CONTACT_JOEY_BATTLED
Route30_EventScript_JoeyOfferNumber::
	goto_if_unset FLAG_ADDED_MATCH_CALL_TO_POKENAV, Route30_EventScript_JoeyNoContactMenu
	msgbox Route30_Text_JoeyAskNumber, MSGBOX_YESNO
	goto_if_eq VAR_RESULT, NO, Route30_EventScript_JoeyDeclined
	setvar VAR_0x8000, TRAINER_JOEY_JT
	callstd STD_REGISTER_MATCH_CALL
	setflag FLAG_CONTACT_JOEY
	msgbox Route30_Text_JoeyRegistered, MSGBOX_DEFAULT
	release
	end

Route30_EventScript_JoeyNoContactMenu::
	msgbox Route30_Text_YoungsterJoey1After, MSGBOX_DEFAULT
	release
	end

Route30_EventScript_JoeyDeclined::
	msgbox Route30_Text_JoeyDeclined, MSGBOX_DEFAULT
	release
	end

@ One rematch a day. His team grows with the player's Johto Badges.
Route30_EventScript_JoeyRematch::
	msgbox Route30_Text_JoeyRematchAsk, MSGBOX_YESNO
	goto_if_eq VAR_RESULT, NO, Route30_EventScript_JoeyRematchLater
	goto_if_set FLAG_JOHTO_BADGE_7, Route30_EventScript_JoeyRematch3
	goto_if_set FLAG_JOHTO_BADGE_3, Route30_EventScript_JoeyRematch2
	trainerbattle_no_intro TRAINER_JOEY_REMATCH_1_JT, Route30_Text_JoeyRematchBeaten
	goto Route30_EventScript_JoeyRematchWon

Route30_EventScript_JoeyRematch2::
	trainerbattle_no_intro TRAINER_JOEY_REMATCH_2_JT, Route30_Text_JoeyRematchBeaten
	goto Route30_EventScript_JoeyRematchWon

Route30_EventScript_JoeyRematch3::
	trainerbattle_no_intro TRAINER_JOEY_REMATCH_3_JT, Route30_Text_JoeyRematchBeaten
	goto Route30_EventScript_JoeyRematchWon

Route30_EventScript_JoeyRematchWon::
	setflag FLAG_DAILY_CONTACT_JOEY_BATTLED
	msgbox Route30_Text_JoeyRematchAfter, MSGBOX_DEFAULT
	release
	end

Route30_EventScript_JoeyRematchLater::
	msgbox Route30_Text_JoeyRematchLater, MSGBOX_DEFAULT
	release
	end

Route30_EventScript_Youngster_Mikey::
	trainerbattle_single TRAINER_MIKEY, Route30_Text_YoungsterMikeySeen, Route30_Text_YoungsterMikeyBeaten
	msgbox Route30_Text_YoungsterMikeyAfter, MSGBOX_AUTOCLOSE
	end
	
Route30_EventScript_Bugcatcher_Don::
	trainerbattle_single TRAINER_DON, Route30_Text_BugCatcherDonSeen, Route30_Text_BugCatcherDonBeaten
	msgbox Route30_Text_BugCatcherDonAfter, MSGBOX_AUTOCLOSE
	end

Route30_EventScript_ElmCall_Trigger::
	lock
	pokenavcall Route30_Text_Elm_Disaster
	waitmessage
	delay 30
	setvar VAR_CHERRYGROVE_CITY_STATE, 3
	release
	end

Route30_EventScript_Sign::
	lock
	msgbox Route30_Text_Sign, MSGBOX_SIGN
	closemessage
	release
	end

Route30_EventScript_TrainerTips::
	lock
	msgbox Route30_Text_TrainerTips, MSGBOX_SIGN
	closemessage
	release
	end	

Route30_EventScript_Poliwag::
	lock
	faceplayer
	waitse
	playmoncry SPECIES_POLIWAG, CRY_MODE_NORMAL
	msgbox Route30_Text_Poliwag, MSGBOX_DEFAULT
	waitmoncry
	release
	end

Route30_EventScript_Mailbox::
	msgbox Route30_Text_Mailbox, MSGBOX_SIGN
	end

Route30_Text_Mailbox:
	.string "MR.POKéMON's House$"

Route30_Text_UseTackle:
	.string "Go, RATTATA!\p"
	.string "TACKLE!$"

Route30_Text_ThisIsABigBattle:
	.string "What? This is a big battle!\n"
	.string "Leave me alone!$"

Route30_Text_YoungsterJoey1Seen:
	.string "I just lost, so I'm trying to\n"
	.string "find more POKéMON.\p"
	.string "Wait! You look weak! Come on,\n"
	.string "let's battle!$"

Route30_Text_YoungsterJoey1Beaten:
	.string "Ack! I lost again!\n"
	.string "Doggone it!$"

Route30_Text_YoungsterJoey1After:
	.string "Do I have to have more POKéMON\n"
	.string "in order to battle better?\p"
	.string "No! I'm sticking with this one\n"
	.string "no matter what!$"

Route30_Text_JoeyAskNumber:
	.string "Hey, you're pretty good.\p"
	.string "Let's swap numbers! I'll tell you\n"
	.string "when my RATTATA is ready for a\l"
	.string "rematch.$"

Route30_Text_JoeyRegistered:
	.string "I'll call you! You can look me up\n"
	.string "any time to see if I want a battle.$"

Route30_Text_JoeyDeclined:
	.string "Oh. Well, I'm always on ROUTE 30.\n"
	.string "Ask me if you change your mind.$"

Route30_Text_JoeyRematchAsk:
	.string "{PLAYER}! You came!\p"
	.string "My RATTATA is in the top percentage\n"
	.string "of RATTATA. Want a rematch?$"

Route30_Text_JoeyRematchBeaten:
	.string "Doggone it! Not again!$"

Route30_Text_JoeyRematchAfter:
	.string "We'll be even stronger tomorrow.\n"
	.string "Look me up again!$"

Route30_Text_JoeyRematchLater:
	.string "Okay. We'll keep training right\n"
	.string "here until you're ready.$"

Route30_Text_JoeyTrainingToday:
	.string "We already battled today.\p"
	.string "I'm sticking with this one\n"
	.string "no matter what!$"

Route30_Text_YoungsterMikeySeen:
	.string "You're a POKéMON trainer,\n"
	.string "right?\p"
	.string "Then you have to battle!$"

Route30_Text_YoungsterMikeyBeaten:
	.string "That's strange.\n"
	.string "I won before.$"

Route30_Text_YoungsterMikeyAfter:
	.string "Becoming a good trainer is\n"
	.string "really tough.\p"
	.string "I'm going to battle other\n"
	.string "people to get better.$"

Route30_Text_BugCatcherDonSeen:
	.string "Instead of a bug POKéMON,\n"
	.string "I found a trainer!$"

Route30_Text_BugCatcherDonBeaten:
	.string "Argh! You're too strong!$"

Route30_Text_BugCatcherDonAfter:
	.string "I ran out of POKé BALLS while\n"
	.string "I was catching POKéMON.\p"
	.string "I should've bought some more…$"

Route30_Text_YoungsterDirectionsToMrPokemon:
	.string "MR. POKéMON's house?\n"
	.string "It's a bit farther ahead.$"

Route30_Text_YoungsterEveryoneIsBattling:
	.string "Everyone's having fun\n"
	.string "battling!\p"
	.string "You should too!$"

Route30_Text_CooltrainerF:
	.string "I'm not a trainer.\p"
	.string "But if you look one in the\n"
	.string "eyes, prepare to battle.$"

Route30_Text_Sign:
	.string "ROUTE 30\p"
	.string "VIOLET CITY - CHERRYGROVE CITY$"

Route30_Text_TrainerTips:
	.string "TRAINER TIPS\p"
	.string "No stealing other people's\n"
	.string "POKéMON!\p"
	.string "POKé BALLS are to be thrown\n"
	.string "only at wild POKéMON!$"

Route30_Text_Elm_Disaster:
	.string "PROF.ELM: H-hello? {PLAYER}? It's\n"
	.string "a disaster!\p"
	.string "Uh, um, it's just terrible!\p"
	.string "What should I do? It…\n"
	.string "Oh, no…\p"
	.string "Please get back here now!$"


Route30_Text_Poliwag:
	.string "POLIWAG: Wag waag!$"

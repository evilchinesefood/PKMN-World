.set LOCALID_GOLDENROD_RADIOTOWER_WHITNEY, 6
.set LOCALID_GOLDENROD_RADIOTOWER_GRUNT, 3
.set LOCALID_GOLDENROD_LOTTERY_CLERK, 2

GoldenrodCity_RadioTower_1F_MapScripts::
	map_script MAP_SCRIPT_ON_TRANSITION, GoldenrodCity_RadioTower_1F_OnTransition
	map_script MAP_SCRIPT_ON_LOAD, GoldenrodCity_RadioTower_1F_OnLoad
	.byte 0

GoldenrodCity_RadioTower_1F_OnLoad:
	call GoldenrodCity_RadioTower_1F_EventScript_SetLotoTerminal
	end

@ The terminal at the east end of the counter shows a held prize, a used daily draw or an open draw.
GoldenrodCity_RadioTower_1F_EventScript_SetLotoTerminal::
	goto_if_ne VAR_RADIO_TOWER_POKELOT_PRIZE_ITEM, ITEM_NONE, GoldenrodCity_RadioTower_1F_EventScript_SetLotoTerminalPrize
	goto_if_set FLAG_DAILY_RADIO_TOWER_PICKED_LOTO_TICKET, GoldenrodCity_RadioTower_1F_EventScript_SetLotoTerminalUsed
	setmetatile 20, 9, METATILE_GoldenrodUndergroundRocket_LotoTerminalTop_Open, TRUE
	setmetatile 20, 10, METATILE_GoldenrodUndergroundRocket_LotoTerminalBottom_Open, TRUE
	return

GoldenrodCity_RadioTower_1F_EventScript_SetLotoTerminalPrize::
	setmetatile 20, 9, METATILE_GoldenrodUndergroundRocket_LotoTerminalTop_Prize, TRUE
	setmetatile 20, 10, METATILE_GoldenrodUndergroundRocket_LotoTerminalBottom_Prize, TRUE
	return

GoldenrodCity_RadioTower_1F_EventScript_SetLotoTerminalUsed::
	setmetatile 20, 9, METATILE_GoldenrodUndergroundRocket_LotoTerminalTop_Used, TRUE
	setmetatile 20, 10, METATILE_GoldenrodUndergroundRocket_LotoTerminalBottom_Used, TRUE
	return

GoldenrodCity_RadioTower_1F_EventScript_RefreshLotoTerminal::
	call GoldenrodCity_RadioTower_1F_EventScript_SetLotoTerminal
	special DrawWholeMapView
	return

@ A ticket slides out of the terminal while the number is checked. 11 loops of 20 frames keep the old 220-frame wait.
GoldenrodCity_RadioTower_1F_EventScript_AnimateLotoTerminal::
	setvar VAR_0x8009, 0
GoldenrodCity_RadioTower_1F_EventScript_AnimateLotoTerminalLoop::
	setmetatile 20, 9, METATILE_GoldenrodUndergroundRocket_LotoTerminalTop_DrawA, TRUE
	setmetatile 20, 10, METATILE_GoldenrodUndergroundRocket_LotoTerminalBottom_DrawA, TRUE
	special DrawWholeMapView
	delay 10
	setmetatile 20, 9, METATILE_GoldenrodUndergroundRocket_LotoTerminalTop_DrawB, TRUE
	setmetatile 20, 10, METATILE_GoldenrodUndergroundRocket_LotoTerminalBottom_DrawB, TRUE
	special DrawWholeMapView
	delay 10
	addvar VAR_0x8009, 1
	goto_if_lt VAR_0x8009, 11, GoldenrodCity_RadioTower_1F_EventScript_AnimateLotoTerminalLoop
	call GoldenrodCity_RadioTower_1F_EventScript_RefreshLotoTerminal
	return

GoldenrodCity_RadioTower_1F_EventScript_LotoTerminal::
	lockall
	dotimebasedevents
	call GoldenrodCity_RadioTower_1F_EventScript_RefreshLotoTerminal
	goto_if_ne VAR_RADIO_TOWER_POKELOT_PRIZE_ITEM, ITEM_NONE, GoldenrodCity_RadioTower_1F_EventScript_LotoTerminalPrize
	goto_if_set FLAG_DAILY_RADIO_TOWER_PICKED_LOTO_TICKET, GoldenrodCity_RadioTower_1F_EventScript_LotoTerminalUsed
	msgbox GoldenrodCity_RadioTower_1F_Text_LotoTerminalOpen, MSGBOX_DEFAULT
	releaseall
	end

GoldenrodCity_RadioTower_1F_EventScript_LotoTerminalPrize::
	bufferitemname STR_VAR_1, VAR_RADIO_TOWER_POKELOT_PRIZE_ITEM
	msgbox GoldenrodCity_RadioTower_1F_Text_LotoTerminalPrize, MSGBOX_DEFAULT
	releaseall
	end

GoldenrodCity_RadioTower_1F_EventScript_LotoTerminalUsed::
	msgbox GoldenrodCity_RadioTower_1F_Text_LotoTerminalUsed, MSGBOX_DEFAULT
	releaseall
	end

GoldenrodCity_RadioTower_1F_Text_LotoTerminalOpen:
	.string "POKéMON LOTTERY TERMINAL\p"
	.string "Today's draw is open.\n"
	.string "Please ask at the counter.$"

GoldenrodCity_RadioTower_1F_Text_LotoTerminalUsed:
	.string "POKéMON LOTTERY TERMINAL\p"
	.string "Today's ticket has been drawn.\n"
	.string "The next draw opens tomorrow.$"

GoldenrodCity_RadioTower_1F_Text_LotoTerminalPrize:
	.string "POKéMON LOTTERY TERMINAL\p"
	.string "A prize is held at the counter:\n"
	.string "{STR_VAR_1}.\p"
	.string "Please make room in your BAG\n"
	.string "and collect it.$"

@ Rocket occupation theme. GoldenrodCity's own coord_events already switch the CITY to
@ MUS_HG_ROCKET_TAKEOVER for VAR_GOLDENROD_CITY_STATE in [6,11), but the tower floors kept the
@ plain MUS_HG_GOLDENROD header music throughout the takeover -- so walking into the occupied
@ building made the music revert to the peacetime city theme (issue #173).
@
@ Same state window as GoldenrodCity_Trigger_Music, so the two agree at every point in the story
@ and both stop at state 11, which is where RadioTower_5F's post-fight playbgm restores the city
@ theme. savebgm in ON_TRANSITION is the idiomatic override here (cf. CinnabarIsland_Frlg).
GoldenrodCity_RadioTower_1F_OnTransition::
	dotimebasedevents
	goto_if_lt VAR_GOLDENROD_CITY_STATE, 6, GoldenrodCity_RadioTower_1F_NoTakeoverMusic
	goto_if_ge VAR_GOLDENROD_CITY_STATE, 11, GoldenrodCity_RadioTower_1F_NoTakeoverMusic
	savebgm MUS_HG_ROCKET_TAKEOVER
GoldenrodCity_RadioTower_1F_NoTakeoverMusic::
	end


RadioTower1F_EventScript_Grunt::
	lock
	faceplayer
	msgbox RadioTower1F_Text_GruntM3Seen, MSGBOX_DEFAULT
	trainerbattle_no_intro TRAINER_GRUNT_2,  RadioTower1F_Text_GruntM3Beaten
	msgbox RadioTower1F_Text_GruntM3After, MSGBOX_AUTOCLOSE
	turnobject LOCALID_GOLDENROD_RADIOTOWER_GRUNT, DIR_EAST
	applymovement2 LOCALID_GOLDENROD_RADIOTOWER_GRUNT, RadioTower1F_Movement_Rocket
	waitmovement 0
	playse SE_EXIT
	removeobject LOCALID_GOLDENROD_RADIOTOWER_GRUNT
	setflag FLAG_HIDE_ROCKET_GOLDENROD_RADIOTOWER_1
	release
	end

RadioTower1F_Movement_Rocket::
	walk_in_place_right
	step_end

RadioTower1F_EventScript_Lass::
	lock
	faceplayer
	msgbox RadioTower1F_Text_Lass, MSGBOX_DEFAULT
	closemessage
	release
	end

RadioTower1F_EventScript_Youngster::
	lock
	faceplayer
	msgbox RadioTower1F_Text_Youngster, MSGBOX_DEFAULT
	closemessage
	release
	end

RadioTower1F_EventScript_Whitney::
	lock
	faceplayer
	msgbox RadioTower1F_Text_Whitney1, MSGBOX_DEFAULT
	closemessage
	turnobject LOCALID_GOLDENROD_RADIOTOWER_WHITNEY, DIR_SOUTH
	release
	end

RadioTower1F_Text_Whitney1::
	.string "WHITNEY: Hi!\p"
	.string "My name is WHITNEY!\p"
	.string "I heard about the QUIZ to win our\n"
	.string "listeners' applause, so I came\l"
	.string "here…\p"
	.string "But this QUIZ is so hard!$"

RadioTower1F_Text_Whitney2::
	.string "WHITNEY: Wow, you did it!\p"
	.string "I thought the answer to the third\n"
	.string "question was surely apricorns!\l"
	.string "Oops!\p"
	.string "It's time to go back to the GYM!$"

RadioTower1F_EventScript_Reception::
	lock
	faceplayer
	msgbox RadioTower1F_Text_ReceptionistWelcome, MSGBOX_DEFAULT
	goto_if_unset FLAG_ENABLE_RADIO, RadioTower1F_EventScript_ReceptionOfferQuiz
	msgbox RadioTower1F_Text_ReceptionistNoTours, MSGBOX_DEFAULT
	closemessage
	release
	end

RadioTower1F_EventScript_ReceptionOfferQuiz::
	msgbox RadioTower1F_Text_RadioCardWomanOfferQuiz, MSGBOX_YESNO
	goto_if_eq VAR_RESULT, TRUE, RadioTower1F_EventScript_ReceptionQuiz1
	msgbox RadioTower1F_Text_DeclineQuiz, MSGBOX_DEFAULT
	closemessage
	release
	end

RadioTower1F_EventScript_ReceptionQuiz1::
	msgbox RadioTower1F_Text_QuizQuestion1, MSGBOX_YESNO
	goto_if_eq VAR_RESULT, TRUE, RadioTower1F_EventScript_ReceptionQuiz2
	msgbox RadioTower1F_Text_WrongAnswer, MSGBOX_DEFAULT
	closemessage
	release
	end

RadioTower1F_EventScript_ReceptionQuiz2::
	msgbox RadioTower1F_Text_QuizQuestion2, MSGBOX_YESNO
	goto_if_eq VAR_RESULT, TRUE, RadioTower1F_EventScript_ReceptionQuiz3
	msgbox RadioTower1F_Text_WrongAnswer, MSGBOX_DEFAULT
	closemessage
	release
	end

RadioTower1F_EventScript_ReceptionQuiz3::
	msgbox RadioTower1F_Text_QuizQuestion3, MSGBOX_YESNO
	goto_if_eq VAR_RESULT, FALSE, RadioTower1F_EventScript_ReceptionQuiz4
	msgbox RadioTower1F_Text_WrongAnswer, MSGBOX_DEFAULT
	closemessage
	release
	end

RadioTower1F_EventScript_ReceptionQuiz4::
	msgbox RadioTower1F_Text_QuizQuestion4, MSGBOX_YESNO
	goto_if_eq VAR_RESULT, TRUE, RadioTower1F_EventScript_ReceptionQuiz5
	msgbox RadioTower1F_Text_WrongAnswer, MSGBOX_DEFAULT
	closemessage
	release
	end

RadioTower1F_EventScript_ReceptionQuiz5::
	msgbox RadioTower1F_Text_QuizQuestion5, MSGBOX_YESNO
	goto_if_eq VAR_RESULT, FALSE, RadioTower1F_EventScript_ReceptionQuizWon
	msgbox RadioTower1F_Text_WrongAnswer, MSGBOX_DEFAULT
	closemessage
	release
	end

@ Region merge (Johto): the quiz is the whole reward here - there is deliberately no
@ RADIO item. In GSC/HGSS the quiz prize is a radio card for the Pokegear, whose only
@ mechanical function is the Poke Flute channel that wakes the Kanto Snorlax. This tree
@ ships the real ITEM_POKE_FLUTE instead (Mr Fuji, LavenderTown_VolunteerPokemonHouse_Frlg)
@ and both roadblocks gate on FLAG_GOT_POKE_FLUTE, so a radio would carry no mechanics -
@ only flavour message boxes - and this tree has no Pokegear to host it (we run Emerald's
@ Pokenav, which has no radio app). ITEM_RADIO is therefore pinned to ITEM_NONE in
@ include/constants/johto_compat_ids.h and the prize text was rewritten to promise nothing.
@ FLAG_ENABLE_RADIO below is a misnomer inherited from upstream: it means "quiz completed",
@ and its only readers are the receptionist's repeat-visit branch and the Whitney object's
@ visibility flag. Cut confirmed by the owner, issue #101 - do not re-derive this.
RadioTower1F_EventScript_ReceptionQuizWon::
	msgbox RadioTower1F_Text_QuizWin, MSGBOX_DEFAULT
	closemessage
	msgbox RadioTower1F_Text_QuizThanks, MSGBOX_DEFAULT
	closemessage
	playse SE_PIN
	applymovement LOCALID_GOLDENROD_RADIOTOWER_WHITNEY, Common_Movement_ExclamationMark
	delay 60
	turnobject LOCALID_GOLDENROD_RADIOTOWER_WHITNEY, DIR_EAST
	delay 20
	turnobject OBJ_EVENT_ID_PLAYER, DIR_WEST
	msgbox RadioTower1F_Text_Whitney2, MSGBOX_DEFAULT
	closemessage
	applymovement2 LOCALID_GOLDENROD_RADIOTOWER_WHITNEY, GoldenrodCity_RadioTower_4F_Movement_WhitneyLeave
	waitmovement 0
	playse SE_EXIT
	removeobject LOCALID_GOLDENROD_RADIOTOWER_WHITNEY
	setflag FLAG_ENABLE_RADIO
	setflag FLAG_HIDE_GOLDENROD_BEAUTY
	@ The quiz stays open until it is won, so it can be won long after arrival (state 1). Only
	@ advance: dropping a later state back to 2 undid the takeover (6..10), relocked the
	@ Underground and 3F, and withheld the Magnet Train PASS for good.
	goto_if_ge VAR_GOLDENROD_CITY_STATE, 2, RadioTower1F_EventScript_ReceptionQuizWonEnd
	setvar VAR_GOLDENROD_CITY_STATE, 2
RadioTower1F_EventScript_ReceptionQuizWonEnd:
	release
	end

GoldenrodCity_RadioTower_4F_Movement_WhitneyLeave:
	face_left
	walk_left
	walk_left
	walk_left
	walk_left
	walk_down
	walk_down
	walk_in_place_down
	step_end

GoldenrodCity_RadioTower_1F_EventScript_Sign::
	lock
	msgbox RadioTower1F_Text_Directory, MSGBOX_SIGN
	closemessage
	release
	end

RadioTower1F_Text_ReceptionistWelcome:
    .string "Welcome!$"

RadioTower1F_Text_ReceptionistNoTours:
    .string "Hello. I'm sorry, but we're not\n"
    .string "offering any tours today.$"

RadioTower1F_Text_RadioCardWomanOfferQuiz:
    .string "We have a special QUIZ campaign on\n"
    .string "right now.\p"
    .string "Answer five questions correctly to\n"
    .string "win our listeners' applause!\p"
    .string "Would you like to take the QUIZ?$"

RadioTower1F_Text_QuizQuestion1:
    .string "Question 1:\p"
    .string "Is there a POKéMON that appears only\n"
    .string "in the daytime?$"

RadioTower1F_Text_QuizQuestion2:
    .string "Correct!\n"
    .string "Question 2:\p"
    .string "Is this statement correct?\p"
    .string "The GOLDENROD DEPT.STORE sells\n"
    .string "LUM BERRIES.$"

RadioTower1F_Text_QuizQuestion3:
    .string "Bull's-eye!\n"
    .string "Question 3:\p"
    .string "KURT, the POKé BALL creator, uses\n"
	.string "apricorns as ingredients?$"

RadioTower1F_Text_QuizQuestion4:
    .string "So far so good!\n"
    .string "Question 4:\p"
    .string "Is FALKNER the VIOLET GYM LEADER\n"
    .string "who uses bird POKéMON?$"

RadioTower1F_Text_QuizQuestion5:
    .string "Wow! Right again!\n"
    .string "Here's the final question:\p"
    .string "Do GOLDENROD GAME CORNER's slots\n"
    .string "have CHARMANDER on their reels?$"

RadioTower1F_Text_QuizWin:
    .string "Bingo! You got it!\n"
    .string "Congratulations!\p"
    .string "You really know your stuff!\n"
    .string "Take our listeners' applause!$"

RadioTower1F_Text_QuizThanks:
    .string "Thanks for playing along!\p"
    .string "Drop by the RADIO TOWER again\n"
    .string "whenever you're in GOLDENROD.$"

RadioTower1F_Text_WrongAnswer:
    .string "Oh, dear.\n"
    .string "Sorry, but you got it wrong.\p"
    .string "Please try again!$"

RadioTower1F_Text_DeclineQuiz:
    .string "Oh. I see. Please see me if you\n"
    .string "change your mind.$"

RadioTower1F_Text_Lass:
    .string "BEN is a fabulous DJ.\p"
    .string "His sweet voice makes me melt!$"

RadioTower1F_Text_Youngster:
    .string "I love MARY, from POKéMON TALK.\p"
    .string "I only know what she sounds like,\n"
    .string "though.$"

RadioTower1F_Text_GruntM3Seen:
    .string "We've finally taken over the\n"
    .string "RADIO TOWER!\p"
    .string "Now everyone will get to experience\n"
    .string "the true terror of TEAM ROCKET!\p"
    .string "We'll show you how scary we are!$"

RadioTower1F_Text_GruntM3Beaten:
    .string "Too strong! I'm sorry boss…$"

RadioTower1F_Text_GruntM3After:
    .string "You're too strong.\p"
    .string "Our plan could be ruined. I must\n"
    .string "warn the others…$"

RadioTower1F_Text_Directory:
    .string "1F RECEPTION\n"
    .string "2F SALES\p"
    .string "3F PERSONNEL\n"
    .string "4F PRODUCTION\p"
    .string "5F DIRECTOR'S OFFICE$"


GoldenrodCity_RadioTower_1F_EventScript_LotteryClerk::
	lock
	faceplayer
	dotimebasedevents
	@ A day that turned over at the counter reopens the draw here, so the lamp follows it here too.
	call GoldenrodCity_RadioTower_1F_EventScript_RefreshLotoTerminal
	goto_if_ne VAR_RADIO_TOWER_POKELOT_PRIZE_ITEM, ITEM_NONE, GoldenrodCity_RadioTower_1F_EventScript_GivePrizeFromEarlier
	goto_if_set FLAG_DAILY_RADIO_TOWER_PICKED_LOTO_TICKET, GoldenrodCity_RadioTower_1F_EventScript_ComeBackTomorrow
	msgbox GoldenrodCity_RadioTower_1F_Text_LotteryCornerDrawTicket, MSGBOX_YESNO
	goto_if_eq VAR_RESULT, NO, GoldenrodCity_RadioTower_1F_EventScript_PleaseVisitAgain
	setflag FLAG_DAILY_RADIO_TOWER_PICKED_LOTO_TICKET
	message GoldenrodCity_RadioTower_1F_Text_PleasePickTicket
	waitmessage
	special RetrieveLotteryNumber
	copyvar VAR_0x8008, VAR_RESULT
	special BufferLottoTicketNumber
	msgbox GoldenrodCity_RadioTower_1F_Text_TicketNumberIsXPleaseWait, MSGBOX_DEFAULT
	applymovement LOCALID_RADIO_TOWER_LOTTERY_CLERK, Common_Movement_WalkInPlaceFasterRight
	waitmovement 0
	playse SE_PC_ON
	@special DoLotteryCornerComputerEffect
	special PickLotteryCornerTicket
	call GoldenrodCity_RadioTower_1F_EventScript_AnimateLotoTerminal
	@special EndLotteryCornerComputerEffect
	delay 10
	applymovement LOCALID_RADIO_TOWER_LOTTERY_CLERK, Common_Movement_FacePlayer
	waitmovement 0
	goto_if_eq VAR_0x8004, 0, GoldenrodCity_RadioTower_1F_EventScript_NoMatch
	incrementgamestat GAME_STAT_WON_POKEMON_LOTTERY
	call_if_eq VAR_0x8006, 0, GoldenrodCity_RadioTower_1F_EventScript_TicketMatchPartyMon
	call_if_eq VAR_0x8006, 1, GoldenrodCity_RadioTower_1F_EventScript_TicketMatchPCMon
	bufferitemname STR_VAR_1, VAR_0x8005
	call_if_eq VAR_0x8004, 1, GoldenrodCity_RadioTower_1F_EventScript_TwoDigitMatch
	call_if_eq VAR_0x8004, 2, GoldenrodCity_RadioTower_1F_EventScript_ThreeDigitMatch
	call_if_eq VAR_0x8004, 3, GoldenrodCity_RadioTower_1F_EventScript_FourDigitMatch
	call_if_eq VAR_0x8004, 4, GoldenrodCity_RadioTower_1F_EventScript_FullMatch
	giveitem VAR_0x8005
	goto_if_eq VAR_RESULT, FALSE, GoldenrodCity_RadioTower_1F_EventScript_RecordPrizeNoRoom
	special TryPutLotteryWinnerReportOnAir
	goto GoldenrodCity_RadioTower_1F_EventScript_PleaseVisitAgain2
	end

GoldenrodCity_RadioTower_1F_EventScript_TicketMatchPartyMon::
	msgbox GoldenrodCity_RadioTower_1F_Text_TicketMatchesPartyMon, MSGBOX_DEFAULT
	return

GoldenrodCity_RadioTower_1F_EventScript_TicketMatchPCMon::
	msgbox GoldenrodCity_RadioTower_1F_Text_TicketMatchesPCMon, MSGBOX_DEFAULT
	return

GoldenrodCity_RadioTower_1F_EventScript_ComeBackTomorrow::
	msgbox GoldenrodCity_RadioTower_1F_Text_ComeBackTomorrow, MSGBOX_DEFAULT
	release
	end

GoldenrodCity_RadioTower_1F_EventScript_PleaseVisitAgain::
	msgbox GoldenrodCity_RadioTower_1F_Text_PleaseVisitAgain, MSGBOX_DEFAULT
	release
	end

GoldenrodCity_RadioTower_1F_EventScript_NoMatch::
	msgbox GoldenrodCity_RadioTower_1F_Text_NoNumbersMatched, MSGBOX_DEFAULT
	goto GoldenrodCity_RadioTower_1F_EventScript_PleaseVisitAgain2
	end

GoldenrodCity_RadioTower_1F_EventScript_PleaseVisitAgain2::
	msgbox GoldenrodCity_RadioTower_1F_Text_PleaseVisitAgain2, MSGBOX_DEFAULT
	release
	end

GoldenrodCity_RadioTower_1F_EventScript_TwoDigitMatch::
	msgbox GoldenrodCity_RadioTower_1F_Text_TwoDigitsMatched, MSGBOX_DEFAULT
	return

GoldenrodCity_RadioTower_1F_EventScript_ThreeDigitMatch::
	msgbox GoldenrodCity_RadioTower_1F_Text_ThreeDigitsMatched, MSGBOX_DEFAULT
	return

GoldenrodCity_RadioTower_1F_EventScript_FourDigitMatch::
	msgbox GoldenrodCity_RadioTower_1F_Text_FourDigitsMatched, MSGBOX_DEFAULT
	return

GoldenrodCity_RadioTower_1F_EventScript_FullMatch::
	msgbox GoldenrodCity_RadioTower_1F_Text_AllFiveDigitsMatched, MSGBOX_DEFAULT
	return

GoldenrodCity_RadioTower_1F_EventScript_RecordPrizeNoRoom::
	copyvar VAR_RADIO_TOWER_POKELOT_PRIZE_PLACE, VAR_0x8004
	copyvar VAR_RADIO_TOWER_POKELOT_PRIZE_ITEM, VAR_0x8005
	call GoldenrodCity_RadioTower_1F_EventScript_RefreshLotoTerminal
	goto GoldenrodCity_RadioTower_1F_EventScript_NoRoomForPrize
	end

GoldenrodCity_RadioTower_1F_EventScript_NoRoomForPrize::
	msgbox GoldenrodCity_RadioTower_1F_Text_NoRoomForThis, MSGBOX_DEFAULT
	release
	end

GoldenrodCity_RadioTower_1F_EventScript_GivePrizeFromEarlier::
	msgbox GoldenrodCity_RadioTower_1F_Text_PrizeWeveBeenHolding, MSGBOX_DEFAULT
	giveitem VAR_RADIO_TOWER_POKELOT_PRIZE_ITEM
	goto_if_eq VAR_RESULT, FALSE, GoldenrodCity_RadioTower_1F_EventScript_NoRoomForPrize
	copyvar VAR_0x8004, VAR_RADIO_TOWER_POKELOT_PRIZE_PLACE
	copyvar VAR_0x8005, VAR_RADIO_TOWER_POKELOT_PRIZE_ITEM
	special TryPutLotteryWinnerReportOnAir
	setvar VAR_RADIO_TOWER_POKELOT_PRIZE_ITEM, ITEM_NONE
	setvar VAR_RADIO_TOWER_POKELOT_PRIZE_PLACE, 0
	call GoldenrodCity_RadioTower_1F_EventScript_RefreshLotoTerminal
	release
	end

GoldenrodCity_RadioTower_1F_Text_LotteryCornerDrawTicket:
	.string "This is the POKéMON LOTTERY CORNER.\p"
	.string "If the LOTO TICKET's number matches\n"
	.string "the ID number of any of your POKéMON,\l"
	.string "you will receive a fabulous gift.\p"
	.string "Would you like to draw a POKéMON\n"
	.string "LOTO TICKET?$"

GoldenrodCity_RadioTower_1F_Text_ComeBackTomorrow:
	.string "Please come back tomorrow.$"

GoldenrodCity_RadioTower_1F_Text_PleaseVisitAgain:
	.string "Please do visit again.$"

GoldenrodCity_RadioTower_1F_Text_PleasePickTicket:
	.string "Please pick a LOTO TICKET.\n"
	.string "…{PAUSE 0x0F}{PAUSE 0x0F}{PAUSE 0x0F}{PAUSE 0x0F}…{PAUSE 0x0F}{PAUSE 0x0F}{PAUSE 0x0F}{PAUSE 0x0F}…{PAUSE 0x0F}{PAUSE 0x0F}{PAUSE 0x0F}{PAUSE 0x0F}$"

GoldenrodCity_RadioTower_1F_Text_TicketNumberIsXPleaseWait:
	.string "The LOTO TICKET number is {STR_VAR_1}.\p"
	.string "I need to run a check on this number\n"
	.string "to see if it matches any of your\l"
	.string "POKéMON's ID numbers. Please wait.$"

GoldenrodCity_RadioTower_1F_Text_TicketMatchesPartyMon:
	.string "Congratulations!\p"
	.string "The ID number of your team's\n"
	.string "{STR_VAR_1} matches your\l"
	.string "LOTO TICKET's number!$"

GoldenrodCity_RadioTower_1F_Text_TicketMatchesPCMon:
	.string "Congratulations!\p"
	.string "The ID number of your PC-boxed\n"
	.string "{STR_VAR_1} matches your\l"
	.string "LOTO TICKET's number!$"

GoldenrodCity_RadioTower_1F_Text_NoNumbersMatched:
	.string "I'm sorry.\n"
	.string "None of the numbers matched.$"

GoldenrodCity_RadioTower_1F_Text_TwoDigitsMatched:
	.string "Two digits matched, so you win the\n"
	.string "third prize!\l"
	.string "You've won the {STR_VAR_1}!$"

GoldenrodCity_RadioTower_1F_Text_ThreeDigitsMatched:
	.string "Three digits matched, so you win the\n"
	.string "second prize!\l"
	.string "You've won the {STR_VAR_1}!$"

GoldenrodCity_RadioTower_1F_Text_FourDigitsMatched:
	.string "Four digits matched, so you win the\n"
	.string "first prize!\l"
	.string "You've won the {STR_VAR_1}!$"

GoldenrodCity_RadioTower_1F_Text_AllFiveDigitsMatched:
	.string "Oh, my goodness, all five digits\n"
	.string "matched!\p"
	.string "You've won the jackpot prize!\n"
	.string "You've won the {STR_VAR_1}!$"

GoldenrodCity_RadioTower_1F_Text_NoRoomForThis:
	.string "Oh?\n"
	.string "You seem to have no room for this.\p"
	.string "Please make room in your BAG and\n"
	.string "let me know.$"

GoldenrodCity_RadioTower_1F_Text_PrizeWeveBeenHolding:
	.string "{PLAYER}?\n"
	.string "Yes, I've been expecting you.\p"
	.string "This is the prize we've been holding\n"
	.string "for you.$"

GoldenrodCity_RadioTower_1F_Text_PleaseVisitAgain2:
	.string "Please do visit again.$"



RadioTower1F_EventScript_JessieJames::
	lock
	faceplayer
	msgbox RadioTower1F_Text_JessieJamesMotto, MSGBOX_DEFAULT
	trainerbattle_two_trainers TRAINER_ROCKET_JESSIE_2, RadioTower1F_Text_JessieDefeat, TRAINER_ROCKET_JAMES_2, RadioTower1F_Text_JamesDefeat
	msgbox RadioTower1F_Text_JessieJamesBlastOff, MSGBOX_AUTOCLOSE
	setflag FLAG_HIDE_JESSIE_JAMES_RADIO_TOWER
	removeobject LOCALID_RADIO_TOWER_JESSIE
	removeobject LOCALID_RADIO_TOWER_JAMES
	release
	end

RadioTower1F_Text_JessieJamesMotto:
	.string "Prepare for trouble… and make it\n"
	.string "double!\p"
	.string "It's TEAM ROCKET! Hand over your\n"
	.string "POKéMON, you little twerp!$"

RadioTower1F_Text_JessieDefeat:
	.string "JESSIE: How dare you!$"

RadioTower1F_Text_JamesDefeat:
	.string "JAMES: It's not fair!$"

RadioTower1F_Text_JessieJamesBlastOff:
	.string "JESSIE & JAMES: We're blasting off\n"
	.string "agaaain!$"

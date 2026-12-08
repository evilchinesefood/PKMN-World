BugContest_EventScript_WhiteOut::
	lockall
	delay 200
	msgbox BugContest_Text_WhiteOut, MSGBOX_DEFAULT
	closemessage
	goto BugContest_EventScript_End
	end

@ The contest ends for three reasons and each announces its own. Only the 8-minute limit may say
@ "Time's up!": the others leave minutes on the clock, and Crystal's officer answers an early
@ finish with "OK. Please wait here for the announcement of the winners," never the time.
@
@ CB2_EndBugContestBattle runs this once the battle that used the last contest ball is over, as
@ the attendant's rules promise ("If you run out of SAFARI BALLS, you're done.") and as Crystal
@ does; the attendant and the Start menu's Retire run it when the player answers YES to
@ "Would you like to end the contest?".
BugContest_EventScript_ContestIsOver::
	lockall
	playse SE_DING_DONG
	msgbox BugContest_Text_ContestIsOver, MSGBOX_DEFAULT
	goto BugContest_EventScript_Concluded
	end

@ CB2_EndBugContestBattle also ends the contest when a catch fills the party: there is nowhere to
@ put a sixth catch, so say that instead of claiming the time ran out.
BugContest_EventScript_PartyFull::
	lockall
	playse SE_DING_DONG
	msgbox BugContest_Text_PartyFull, MSGBOX_DEFAULT
	goto BugContest_EventScript_Concluded
	end

BugContest_EventScript_RetirePrompt::
	lockall
	msgbox BugContest_Text_WouldYouLikeToEnd, MSGBOX_YESNO
	goto_if_eq VAR_RESULT, YES, BugContest_EventScript_ContestIsOver
	releaseall
	initusm
	end

BugContest_EventScript_TimesUp::
	lockall
	playse SE_DING_DONG
	msgbox BugContest_Text_TimesUp, MSGBOX_DEFAULT
BugContest_EventScript_Concluded:
	closemessage
	waitse
	getpartysize
	goto_if_eq VAR_RESULT, 1, BugContest_EventScript_Didntcatch
	fadescreen FADE_TO_BLACK
	setvar VAR_BUG_CONTEST_STATE, 3
	
	msgbox BugContest_Text_Judging0, MSGBOX_DEFAULT
	closemessage
	BugContest_EventScript_TimesUp2::
	special ChoosePartyMon
	waitstate
	copyvar VAR_0x800A, VAR_0x8004
	goto_if_eq VAR_0x8004, PARTY_NOTHING_CHOSEN, BugContest_EventScript_WrongChoiceMon
	goto_if_eq VAR_0x8004, 0, BugContest_EventScript_WrongChoiceMon
	fadescreen FADE_TO_BLACK
	warp MAP_NATIONAL_PARK_BUG_CONTEST, 5
	waitstate
	delay 90
	end

BugContest_EventScript_WrongChoiceMon::
	msgbox BugContest_Text_WrongChoiceMon, MSGBOX_DEFAULT
	goto BugContest_EventScript_TimesUp2
	end

BugContestEventScript_Judging::
	msgbox BugContest_Text_Judging1, MSGBOX_DEFAULT
	closemessage
	special JudgeBugContestMon
	call_if_eq VAR_RESULT, 1, BugContest_EventScript_First
	call_if_eq VAR_RESULT, 2, BugContest_EventScript_Second
	call_if_eq VAR_RESULT, 3, BugContest_EventScript_Third
	copyvar VAR_TEMP_2, VAR_0x8005
BugContest_EventScript_TransferKeep::
	special TransferBugContestMon
	goto_if_ne VAR_RESULT, MON_GIVEN_TO_PC, BugContest_EventScript_NeedBoxSpace
	delay 20
	checkitemspace VAR_TEMP_2
	goto_if_eq VAR_RESULT, FALSE, BugContest_EventScript_PrizeToPC
	giveitem VAR_TEMP_2
BugContest_EventScript_ReturnParty::
	msgbox BugContest_Text_TransferAndReturn, MSGBOX_DEFAULT
	playse SE_SUCCESS
	waitse
	msgbox BugContest_Text_TakePartInFuture, MSGBOX_DEFAULT
	closemessage
	goto BugContest_EventScript_End
	end

@ Std_ObtainItem prints nothing when additem fails, so a full pocket used to drop the prize
@ without a word.
BugContest_EventScript_PrizeToPC::
	addpcitem VAR_TEMP_2
	goto_if_eq VAR_RESULT, FALSE, BugContest_EventScript_PrizeBagFull
	bufferitemname STR_VAR_2, VAR_TEMP_2
	playfanfare MUS_OBTAIN_ITEM
	msgbox BugContest_Text_PrizeSentToPC, MSGBOX_DEFAULT
	waitfanfare
	goto BugContest_EventScript_ReturnParty
	end

BugContest_EventScript_PrizeBagFull::
	msgbox gText_TooBadBagIsFull, MSGBOX_DEFAULT
	goto BugContest_EventScript_ReturnParty
	end

@ The PC edits the real party, not the contest one: BugContest_EventScript_End restores the
@ parked party with LoadPlayerParty, which would delete a Pokemon withdrawn here and clone one
@ deposited here. Park whatever the player leaves in the party so End restores exactly that.
BugContest_EventScript_NeedBoxSpace::
	msgbox BugContest_Text_BoxesFullMakeRoom, MSGBOX_DEFAULT
	closemessage
	special KeepBugContestLead
	special LoadPlayerParty
	special ShowPokemonStorageSystemPC
	special SavePlayerParty
	goto BugContest_EventScript_TransferKeep
	end

BugContest_EventScript_Didntcatch::
	msgbox BugContest_Text_DidntCatch, MSGBOX_DEFAULT
	playse SE_SUCCESS
	closemessage
	fadescreen FADE_TO_BLACK
	goto BugContest_EventScript_End
	end

BugContest_EventScript_First::
	msgbox BugContest_Text_First1, MSGBOX_DEFAULT
	playfanfare MUS_OBTAIN_BERRY
	waitfanfare
	msgbox BugContest_Text_First2, MSGBOX_DEFAULT
	playfanfare MUS_OBTAIN_BERRY
	waitfanfare
	msgbox BugContest_Text_First3, MSGBOX_DEFAULT
	playfanfare MUS_OBTAIN_BADGE
	waitfanfare
	closemessage
	return

BugContest_EventScript_Second::
	msgbox BugContest_Text_Second1, MSGBOX_DEFAULT
	playfanfare MUS_OBTAIN_BERRY
	waitfanfare
	msgbox BugContest_Text_Second2, MSGBOX_DEFAULT
	playfanfare MUS_OBTAIN_BERRY
	waitfanfare
	msgbox BugContest_Text_Second3, MSGBOX_DEFAULT
	playfanfare MUS_OBTAIN_BADGE
	waitfanfare
	closemessage
	return

BugContest_EventScript_Third::
	msgbox BugContest_Text_Third1, MSGBOX_DEFAULT
	playfanfare MUS_OBTAIN_BERRY
	waitfanfare
	msgbox BugContest_Text_Third2, MSGBOX_DEFAULT
	playfanfare MUS_OBTAIN_BERRY
	waitfanfare
	msgbox BugContest_Text_Third3, MSGBOX_DEFAULT
	playfanfare MUS_OBTAIN_BADGE
	waitfanfare
	closemessage
	return

BugContest_EventScript_End::
	@ Both Gate attendants refuse once this is set, and ClearDailyFlags clears it; nothing set it,
	@ so the contest and its prizes could be repeated without limit in one day.
	setflag FLAG_DAILY_BUG_CONTEST_COMPLETED
	special HealPlayerParty
	special KeepBugContestLead
	special LoadPlayerParty
	special ExitBugContestMode
	setvar VAR_BUG_CONTEST_STATE, 0
	special RemoveSafariBalls
	goto_if_eq VAR_TEMP_1, 1, BugContest_EventScript_SideEnd
	warp MAP_GATE_NATIONAL_PARK, 7, 2
	waitstate
	releaseall
	end

BugContest_EventScript_SideEnd::
	warp MAP_GATE_NATIONAL_PARK, 35, 7
	waitstate
	releaseall
	end

BugContest_Text_Judging0::
	.string "The contest has now concluded.\n"
	.string "Please pick the POKéMON you would\l"
	.string "like to keep and have judged.$"

BugContest_Text_Judging1::
	.string "We will now judge the POKéMON\n"
	.string "you've caught.\p"
	.string "………………\n"
	.string "………………\p"
	.string "We have chosen the winners!\n"
	.string "Are you ready for this?$"

BugContest_Text_WrongChoiceMon:
	.string "Please pick the POKéMON you would\n"
	.string "like to keep and have judged.$"

BugContest_Text_DidntCatch:
	.string "Oh no! You didn't catch a POKéMON.\n"
	.string "You've forfeited the competition.\p"
	.string "Your party will now be returned.$"

BugContest_Text_TimesUp:
	.string "Ding-dong! Time's up!$"

BugContest_Text_ContestIsOver:
	.string "Ding-dong! The contest is over!$"

BugContest_Text_WouldYouLikeToEnd:
	.string "Would you like to end\n"
	.string "the contest?$"

BugContest_Text_PartyFull:
	.string "Ding-dong! You can't carry any\n"
	.string "more POKéMON!\p"
	.string "The contest is over!$"

BugContest_Text_WhiteOut:
	.string "{PLAYER} is out of useable POKéMON.\n"
	.string "{PLAYER} forfeited the contest.$"

BugContest_Text_First1:
	.string "Placing third is the COOLTRAINER\n"
	.string "BELINDA, who caught a wriggling\l"
	.string "BUTTERFREE!$"
BugContest_Text_First2:
	.string "Placing second is the BUG CATCHER\n"
	.string "SHAUN, who caught a writhing\l"
	.string "PINSIR!$"
BugContest_Text_First3:
	.string "This Bug-Catching Contest Winner\n"
	.string "is…\p"
	.string "{PLAYER}, who caught a whopping\n"
	.string "{STR_VAR_1}!$"

BugContest_Text_Second1:
	.string "Placing third is the COOLTRAINER\n"
	.string "BELINDA, who caught a wriggling\l"
	.string "BUTTERFREE!$"
BugContest_Text_Second2:
	.string "Placing second is {PLAYER}, who\n"
	.string "caught a writhing {STR_VAR_1}!$"
BugContest_Text_Second3:
	.string "This Bug-Catching Contest Winner\n"
	.string "is…\p"
	.string "BUG CATCHER SHAUN, who caught a\n"
	.string "whopping PINSIR!$"


BugContest_Text_Third1:
	.string "Placing third is {PLAYER}, who\n"
	.string "caught a wriggling {STR_VAR_1}!$"
BugContest_Text_Third2:
	.string "Placing second is the COOLTRAINER\n"
	.string "BELINDA, who caught a writhing\l"
	.string "BUTTERFREE!$"
BugContest_Text_Third3:
	.string "This Bug-Catching Contest Winner\n"
	.string "is…\p"
	.string "BUG CATCHER SHAUN, who caught a\n"
	.string "whopping PINSIR!$"

BugContest_Text_TakePartInFuture:
	.string "Thank you for participating!\n"
	.string "We hope you'll take part in the\l"
	.string "future.$"

BugContest_Text_PrizeSentToPC:
	.string "The BAG is full, so the {STR_VAR_2}\n"
	.string "was sent to your PC.$"

BugContest_Text_TransferAndReturn:
	.string "Your chosen BUG POKéMON will now\n"
	.string "be sent to the PC and your party\l"
	.string "will be returned to you.$"

BugContest_Text_BoxesFullMakeRoom:
	.string "Your PC BOXES are full.\p"
	.string "Please make room so your BUG POKéMON\n"
	.string "can be sent to the PC.$"

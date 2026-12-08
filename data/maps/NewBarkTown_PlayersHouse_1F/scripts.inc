.set LOCALID_MOM, 1
.set LOCALID_MOMS_FRIEND, 2

NewBarkTown_PlayersHouse_1F_MapScripts::
	map_script MAP_SCRIPT_ON_TRANSITION, NewBarkTown_PlayersHouse_1F_OnTransition
	.byte 0

NewBarkTown_PlayersHouse_1F_OnTransition::
	call_if_eq VAR_NEWBARK_TOWN_STATE, 1, NewBarkTown_PlayersHouse_1F_SetMomStandingAtTable
	call_if_eq VAR_NEWBARK_TOWN_STATE, 2, NewBarkTown_PlayersHouse_1F_SetMomStandingAtTable
	call_if_eq VAR_NEWBARK_TOWN_STATE, 3, NewBarkTown_PlayersHouse_1F_SetMomStandingAtTable
	end

NewBarkTown_PlayersHouse_1F_SetMomStandingAtTable::
	setobjectxyperm LOCALID_MOM, 8, 4
	setobjectmovementtype LOCALID_MOM, MOVEMENT_TYPE_FACE_LEFT

	@add to newgame later
	clearflag FLAG_HIDE_MOMS_FRIEND
	clearflag FLAG_MOM_VISITED
	return

NewBarkTown_PlayersHouse_1F_EventScript_Mom::
	lock
	faceplayer
	goto_if_set FLAG_MOM_VISITED, NewBarkTown_PlayersHouse_1F_EventScript_Mom_Regular
	goto_if_set FLAG_JOHTO_ADVENTURE_STARTED, NewBarkTown_PlayersHouse_1F_MomEventScript_GoodLuck
	msgbox NewBarkTown_PlayersHouse_1F_Text_MomHurryUpElmIsWaiting, MSGBOX_DEFAULT
	applymovement LOCALID_MOM, NewBarkTown_PlayersHouse_1F_MovementFaceLeft
	waitmovement 0
	release
	end

NewBarkTown_PlayersHouse_1F_EventScript_MomsFriend::
	lock
	faceplayer
	msgbox NewBarkTown_PlayersHouse_1F_Text_MomsFriend, MSGBOX_DEFAULT
	applymovement LOCALID_MOMS_FRIEND, NewBarkTown_PlayersHouse_1F_MovementFaceRight
	waitmovement 0
	release
	end

NewBarkTown_PlayersHouse_1F_MomEventScript_GoodLuck::
	msgbox NewBarkTown_PlayersHouse_1F_Text_MomLeaving, MSGBOX_DEFAULT
	setflag FLAG_MOM_VISITED
	clearflag FLAG_HIDE_ROUTE_30_NPCS
	setvar VAR_NEWBARK_TOWN_STATE, 5
	release
	end


@ Once the account has been offered, Mom asks what the player needs. REST is her old
@ heal-the-party talk, unchanged.
NewBarkTown_PlayersHouse_1F_EventScript_Mom_Regular::
	goto_if_unset FLAG_MOM_SAVINGS_OFFERED, NewBarkTown_PlayersHouse_1F_EventScript_MomOffersSavings
	message NewBarkTown_PlayersHouse_1F_Text_MomWhatDoYouNeed
	waitmessage
	dynmultichoice 0, 0, FALSE, 3, 0, DYN_MULTICHOICE_CB_NONE, NewBarkTown_PlayersHouse_1F_Text_OptRest, NewBarkTown_PlayersHouse_1F_Text_OptSavings, NewBarkTown_PlayersHouse_1F_Text_OptNothing
	goto_if_eq VAR_RESULT, 0, PlayersHouse_1F_EventScript_MomHealsParty
	goto_if_eq VAR_RESULT, 1, NewBarkTown_PlayersHouse_1F_EventScript_MomSavingsMenu
	closemessage
	release
	end

NewBarkTown_PlayersHouse_1F_EventScript_MomOffersSavings::
	buffernumberstring STR_VAR_1, MOM_SAVINGS_SHARE_PERCENT
	msgbox NewBarkTown_PlayersHouse_1F_Text_MomSavingsOffer, MSGBOX_YESNO
	setflag FLAG_MOM_SAVINGS_OFFERED
	goto_if_eq VAR_RESULT, NO, NewBarkTown_PlayersHouse_1F_EventScript_MomSavingsDeclined
	setflag FLAG_MOM_SAVINGS_ON
	msgbox NewBarkTown_PlayersHouse_1F_Text_MomSavingsStarted, MSGBOX_DEFAULT
	goto NewBarkTown_PlayersHouse_1F_EventScript_Mom_Regular

NewBarkTown_PlayersHouse_1F_EventScript_MomSavingsDeclined::
	msgbox NewBarkTown_PlayersHouse_1F_Text_MomSavingsDeclined, MSGBOX_DEFAULT
	goto NewBarkTown_PlayersHouse_1F_EventScript_Mom_Regular

NewBarkTown_PlayersHouse_1F_EventScript_MomSavingsMenu::
	special MomSavings_BufferBalance
	message NewBarkTown_PlayersHouse_1F_Text_MomHolding
	waitmessage
	goto_if_set FLAG_MOM_SAVINGS_ON, NewBarkTown_PlayersHouse_1F_EventScript_MomSavingsMenuOn
	dynmultichoice 0, 0, FALSE, 4, 0, DYN_MULTICHOICE_CB_NONE, NewBarkTown_PlayersHouse_1F_Text_OptDeposit, NewBarkTown_PlayersHouse_1F_Text_OptWithdraw, NewBarkTown_PlayersHouse_1F_Text_OptStartSaving, NewBarkTown_PlayersHouse_1F_Text_OptExit
	goto NewBarkTown_PlayersHouse_1F_EventScript_MomSavingsChoice

NewBarkTown_PlayersHouse_1F_EventScript_MomSavingsMenuOn::
	dynmultichoice 0, 0, FALSE, 4, 0, DYN_MULTICHOICE_CB_NONE, NewBarkTown_PlayersHouse_1F_Text_OptDeposit, NewBarkTown_PlayersHouse_1F_Text_OptWithdraw, NewBarkTown_PlayersHouse_1F_Text_OptStopSaving, NewBarkTown_PlayersHouse_1F_Text_OptExit
NewBarkTown_PlayersHouse_1F_EventScript_MomSavingsChoice::
	goto_if_eq VAR_RESULT, 0, NewBarkTown_PlayersHouse_1F_EventScript_MomDeposit
	goto_if_eq VAR_RESULT, 1, NewBarkTown_PlayersHouse_1F_EventScript_MomWithdraw
	goto_if_eq VAR_RESULT, 2, NewBarkTown_PlayersHouse_1F_EventScript_MomToggleSaving
	msgbox NewBarkTown_PlayersHouse_1F_Text_MomTakeCare, MSGBOX_DEFAULT
	release
	end

NewBarkTown_PlayersHouse_1F_EventScript_MomDeposit::
	setvar VAR_0x8004, FALSE
	special MomSavings_CheckTransfer
	goto_if_eq VAR_RESULT, MOM_TRANSFER_SOURCE_EMPTY, NewBarkTown_PlayersHouse_1F_EventScript_MomNothingToDeposit
	goto_if_eq VAR_RESULT, MOM_TRANSFER_DEST_FULL, NewBarkTown_PlayersHouse_1F_EventScript_MomAccountFull
	message NewBarkTown_PlayersHouse_1F_Text_MomHowMuchDeposit
	waitmessage
	showmoneybox 0, 0
	special MomSavings_OpenDepositInput
	goto_if_eq VAR_RESULT, FALSE, NewBarkTown_PlayersHouse_1F_EventScript_MomNoTransfer
	updatemoneybox
	msgbox NewBarkTown_PlayersHouse_1F_Text_MomDeposited, MSGBOX_DEFAULT
	hidemoneybox
	goto NewBarkTown_PlayersHouse_1F_EventScript_MomSavingsMenu

NewBarkTown_PlayersHouse_1F_EventScript_MomWithdraw::
	setvar VAR_0x8004, TRUE
	special MomSavings_CheckTransfer
	goto_if_eq VAR_RESULT, MOM_TRANSFER_SOURCE_EMPTY, NewBarkTown_PlayersHouse_1F_EventScript_MomNothingToWithdraw
	goto_if_eq VAR_RESULT, MOM_TRANSFER_DEST_FULL, NewBarkTown_PlayersHouse_1F_EventScript_MomWalletFull
	message NewBarkTown_PlayersHouse_1F_Text_MomHowMuchWithdraw
	waitmessage
	showmoneybox 0, 0
	special MomSavings_OpenWithdrawInput
	goto_if_eq VAR_RESULT, FALSE, NewBarkTown_PlayersHouse_1F_EventScript_MomNoTransfer
	updatemoneybox
	msgbox NewBarkTown_PlayersHouse_1F_Text_MomWithdrew, MSGBOX_DEFAULT
	hidemoneybox
	goto NewBarkTown_PlayersHouse_1F_EventScript_MomSavingsMenu

@ The amount picker was left with B (or A at 0): nothing moved, so the box closes at once.
NewBarkTown_PlayersHouse_1F_EventScript_MomNoTransfer::
	hidemoneybox
	goto NewBarkTown_PlayersHouse_1F_EventScript_MomSavingsMenu

NewBarkTown_PlayersHouse_1F_EventScript_MomNothingToDeposit::
	msgbox NewBarkTown_PlayersHouse_1F_Text_MomNothingToDeposit, MSGBOX_DEFAULT
	goto NewBarkTown_PlayersHouse_1F_EventScript_MomSavingsMenu

NewBarkTown_PlayersHouse_1F_EventScript_MomAccountFull::
	msgbox NewBarkTown_PlayersHouse_1F_Text_MomAccountFull, MSGBOX_DEFAULT
	goto NewBarkTown_PlayersHouse_1F_EventScript_MomSavingsMenu

NewBarkTown_PlayersHouse_1F_EventScript_MomNothingToWithdraw::
	msgbox NewBarkTown_PlayersHouse_1F_Text_MomNothingToWithdraw, MSGBOX_DEFAULT
	goto NewBarkTown_PlayersHouse_1F_EventScript_MomSavingsMenu

NewBarkTown_PlayersHouse_1F_EventScript_MomWalletFull::
	msgbox NewBarkTown_PlayersHouse_1F_Text_MomWalletFull, MSGBOX_DEFAULT
	goto NewBarkTown_PlayersHouse_1F_EventScript_MomSavingsMenu

NewBarkTown_PlayersHouse_1F_EventScript_MomToggleSaving::
	goto_if_set FLAG_MOM_SAVINGS_ON, NewBarkTown_PlayersHouse_1F_EventScript_MomStopSaving
	buffernumberstring STR_VAR_1, MOM_SAVINGS_SHARE_PERCENT
	msgbox NewBarkTown_PlayersHouse_1F_Text_MomStartSavingAsk, MSGBOX_YESNO
	goto_if_eq VAR_RESULT, NO, NewBarkTown_PlayersHouse_1F_EventScript_MomSavingsMenu
	setflag FLAG_MOM_SAVINGS_ON
	msgbox NewBarkTown_PlayersHouse_1F_Text_MomSavingsStarted, MSGBOX_DEFAULT
	goto NewBarkTown_PlayersHouse_1F_EventScript_MomSavingsMenu

NewBarkTown_PlayersHouse_1F_EventScript_MomStopSaving::
	msgbox NewBarkTown_PlayersHouse_1F_Text_MomStopSavingAsk, MSGBOX_YESNO
	goto_if_eq VAR_RESULT, NO, NewBarkTown_PlayersHouse_1F_EventScript_MomSavingsMenu
	clearflag FLAG_MOM_SAVINGS_ON
	msgbox NewBarkTown_PlayersHouse_1F_Text_MomSavingsStopped, MSGBOX_DEFAULT
	goto NewBarkTown_PlayersHouse_1F_EventScript_MomSavingsMenu

NewBarkTown_PlayersHouse_1F_Text_OptRest:
	.string "REST$"
NewBarkTown_PlayersHouse_1F_Text_OptSavings:
	.string "SAVINGS$"
NewBarkTown_PlayersHouse_1F_Text_OptNothing:
	.string "NOTHING$"
NewBarkTown_PlayersHouse_1F_Text_OptDeposit:
	.string "DEPOSIT$"
NewBarkTown_PlayersHouse_1F_Text_OptWithdraw:
	.string "WITHDRAW$"
NewBarkTown_PlayersHouse_1F_Text_OptStartSaving:
	.string "START SAVING$"
NewBarkTown_PlayersHouse_1F_Text_OptStopSaving:
	.string "STOP SAVING$"
NewBarkTown_PlayersHouse_1F_Text_OptExit:
	.string "EXIT$"

NewBarkTown_PlayersHouse_1F_Text_MomWhatDoYouNeed:
	.string "MOM: What do you need, honey?$"

NewBarkTown_PlayersHouse_1F_Text_MomSavingsOffer:
	.string "MOM: {PLAYER}, shall I look after\n"
	.string "some of your money for you?\p"
	.string "I would put aside {STR_VAR_1}% of the prize\n"
	.string "money you win from TRAINERS.\p"
	.string "You can collect it, add to it, or\n"
	.string "stop whenever you like.\p"
	.string "Shall I start saving for you?$"

NewBarkTown_PlayersHouse_1F_Text_MomSavingsStarted:
	.string "MOM: Then {STR_VAR_1}% of your prize money\n"
	.string "comes home to me from now on.$"

NewBarkTown_PlayersHouse_1F_Text_MomSavingsDeclined:
	.string "MOM: That's fine, honey.\n"
	.string "Just ask if you change your mind.$"

NewBarkTown_PlayersHouse_1F_Text_MomHolding:
	.string "MOM: I'm holding ¥{STR_VAR_1} for you.$"

NewBarkTown_PlayersHouse_1F_Text_MomHowMuchDeposit:
	.string "MOM: How much shall I keep?$"

NewBarkTown_PlayersHouse_1F_Text_MomHowMuchWithdraw:
	.string "MOM: How much do you need?$"

NewBarkTown_PlayersHouse_1F_Text_MomDeposited:
	.string "MOM: ¥{STR_VAR_2}. It's safe with me.$"

NewBarkTown_PlayersHouse_1F_Text_MomWithdrew:
	.string "MOM: Here you are, ¥{STR_VAR_2}.\n"
	.string "Spend it wisely!$"

NewBarkTown_PlayersHouse_1F_Text_MomNothingToDeposit:
	.string "MOM: You don't have any money on\n"
	.string "you right now, honey.$"

NewBarkTown_PlayersHouse_1F_Text_MomAccountFull:
	.string "MOM: I can't keep any more than\n"
	.string "this for you, honey.$"

NewBarkTown_PlayersHouse_1F_Text_MomNothingToWithdraw:
	.string "MOM: I'm not holding any money\n"
	.string "for you yet, honey.$"

NewBarkTown_PlayersHouse_1F_Text_MomWalletFull:
	.string "MOM: Your wallet can't hold any\n"
	.string "more, honey.$"

NewBarkTown_PlayersHouse_1F_Text_MomStartSavingAsk:
	.string "MOM: Shall I put aside {STR_VAR_1}% of the\n"
	.string "prize money you win from TRAINERS?$"

NewBarkTown_PlayersHouse_1F_Text_MomStopSavingAsk:
	.string "MOM: Shall I stop putting your prize\n"
	.string "money aside?\p"
	.string "What I'm holding stays here for you.$"

NewBarkTown_PlayersHouse_1F_Text_MomSavingsStopped:
	.string "MOM: All right. Your prize money is\n"
	.string "all yours from now on.$"

NewBarkTown_PlayersHouse_1F_Text_MomTakeCare:
	.string "MOM: Take care, honey!$"

NewBarkTown_PlayersHouse_1F_EventScript_MomsIntroTrigger1::
	lock
	applymovement OBJ_EVENT_ID_PLAYER, NewBarkTown_PlayersHouse_1F_PlayerIntroMovement1
	waitmovement 0
	goto NewBarkTown_PlayersHouse_1F_EventScript_MomsIntro
	end

NewBarkTown_PlayersHouse_1F_EventScript_MomsIntroTrigger2::
	lock
	applymovement OBJ_EVENT_ID_PLAYER, NewBarkTown_PlayersHouse_1F_PlayerIntroMovement2
	waitmovement 0
	goto NewBarkTown_PlayersHouse_1F_EventScript_MomsIntro
	end


NewBarkTown_PlayersHouse_1F_EventScript_MomsIntro::
	playse SE_PIN
	applymovement LOCALID_MOM, Common_Movement_ExclamationMark
	delay 60
	applymovement LOCALID_MOM, NewBarkTown_PlayersHouse_1F_MomMovement_1
	waitmovement 0
	msgbox NewBarkTown_PlayersHouse_1F_Text_ElmsLookingForYou, MSGBOX_DEFAULT
	call NewBarkTown_PlayersHouse_1F_EventScript_GivePokeGear
	call NewBarkTown_PlayersHouse_1F_EventScript_GiveRunningShoes
	applymovement LOCALID_MOM, NewBarkTown_PlayersHouse_1F_MomMovement_2
	waitmovement 0
	setvar VAR_NEWBARK_TOWN_STATE, 2
	setvar VAR_NEWBARKTOWN_LABSTATE, 0
	setflag FLAG_HIDE_LAB_POLICEMAN
	setflag FLAG_VISITED_NEWBARK_TOWN

	@former flagheap location

	releaseall
	end



NewBarkTown_PlayersHouse_1F_EventScript_GivePokeGear::
	playfanfare MUS_OBTAIN_ITEM
	message NewBarkTown_PlayersHouse_1F_Text_ObtainedPokeGear
	waitfanfare
	@ Not FLAG_RECEIVED_POKENAV: that is Hoenn's Devon scene, and Hoenn starts tracking
	@ Mr. Briney's shore once it is set.
	setflag FLAG_SYS_POKENAV_GET
	setflag FLAG_ADDED_MATCH_CALL_TO_POKENAV
	msgbox NewBarkTown_PlayersHouse_1F_Text_ExplainPokeGear, MSGBOX_DEFAULT
	closemessage
	delay 30
	return
	
NewBarkTown_PlayersHouse_1F_EventScript_GiveRunningShoes::
	msgbox NewBarkTown_PlayersHouse_1F_Text_WearTheseRunningShoes, MSGBOX_DEFAULT
	waitmessage
	closemessage
	playfanfare MUS_OBTAIN_ITEM
	msgbox NewBarkTown_PlayersHouse_1F_Text_SwitchShoesWithRunningShoes, MSGBOX_DEFAULT
	waitfanfare
	closemessage
	setflag FLAG_RECEIVED_RUNNING_SHOES
	setflag FLAG_SYS_B_DASH
	msgbox NewBarkTown_PlayersHouse_1F_Text_ExplainRunningShoes, MSGBOX_DEFAULT
	closemessage
	delay 30
	return

NewBarkTown_PlayersHouse_1F_PlayerIntroMovement1:
	delay_8
	walk_down
	walk_right
	walk_down
	face_left
	delay_8
	step_end

NewBarkTown_PlayersHouse_1F_PlayerIntroMovement2:
	delay_8
	walk_down
	face_left
	delay_8
	step_end

NewBarkTown_PlayersHouse_1F_MomMovement_1:
	face_right
	walk_right
	step_end

NewBarkTown_PlayersHouse_1F_MomMovement_2:
	face_left
	walk_left
	delay_8
	step_end

NewBarkTown_PlayersHouse_1F_MovementFaceRight:
	face_right
	step_end

NewBarkTown_PlayersHouse_1F_MovementFaceLeft:
	face_left
	step_end

NewBarkTown_PlayersHouse_1F_Text_ElmsLookingForYou:
	.string "Oh, {PLAYER}…! Our neighbor,\n"
	.string "PROF.ELM, was looking for you.\p"
	.string "He said he wanted you to do\n"
	.string "something for him.\p"
	.string "Oh! I almost forgot! Your POKéNAV\n"
	.string "is back from the repair shop.\p"
	.string "Here you go!$"

NewBarkTown_PlayersHouse_1F_Text_ObtainedPokeGear:
	.string "{PLAYER} obtained the POKéNAV.$"

NewBarkTown_PlayersHouse_1F_Text_ExplainPokeGear:
	.string "MOM: Phone numbers are stored\n"
	.string "in memory.\p"
	.string "Just choose a name you want to call.\p"
	.string "Gee, isn't that convenient?$"

NewBarkTown_PlayersHouse_1F_Text_WearTheseRunningShoes:
	.string "Oh, and don't forget your\n"
	.string "RUNNING SHOES!$"

NewBarkTown_PlayersHouse_1F_Text_SwitchShoesWithRunningShoes:
	.string "{PLAYER} switched shoes with the\n"
	.string "RUNNING SHOES.$"

NewBarkTown_PlayersHouse_1F_Text_ExplainRunningShoes:
	.string "MOM: {PLAYER}, press the B Button\n"
	.string "while wearing these to run fast!$"

NewBarkTown_PlayersHouse_1F_Text_MomHurryUpElmIsWaiting:
	.string "MOM: PROF.ELM is waiting for you.\p"
	.string "Hurry up, baby!$"

NewBarkTown_PlayersHouse_1F_Text_MomsFriend:
	.string "Hi, {PLAYER}!\p"
	.string "I'm visiting!\p"
	.string "Have you heard?\p"
	.string "My daughter is adamant about\n"
	.string "becoming PROF.ELM's assistant.\p"
	.string "She really loves POKéMON!$"

NewBarkTown_PlayersHouse_1F_Text_MomLeaving:
	.string "MOM: Wow, that's a cute POKéMON.\n"
	.string "Where did you get it?\p"
	.string "…\p"
	.string "So, you're leaving on an adventure…\n"
	.string "That does sound challenging…\p"
	.string "Just be careful.\p"
	.string "POKéMON are your friends.\n"
	.string "You need to work as a team.\p"
	.string "Now, go on!\n"
	.string "I'm behind you all the way!$"

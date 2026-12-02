.set LOCALID_MAUVILLE_HOUSE2_DISPLAY, 2

MauvilleCity_House2_MapScripts::
	map_script MAP_SCRIPT_ON_TRANSITION, MauvilleCity_House2_OnTransition
	.byte 0

MauvilleCity_House2_OnTransition:
	setvar VAR_OBJ_GFX_ID_0, OBJ_EVENT_GFX_COIN_CASE
	call_if_set FLAG_MAUVILLE_HARBOR_MAIL_DELIVERED, MauvilleCity_House2_EventScript_ShowHarborMail
	end

MauvilleCity_House2_EventScript_ShowHarborMail::
	setvar VAR_OBJ_GFX_ID_0, OBJ_EVENT_GFX_HARBOR_MAIL
	return

MauvilleCity_House2_EventScript_TableDisplay::
	goto_if_set FLAG_MAUVILLE_HARBOR_MAIL_DELIVERED, MauvilleCity_House2_EventScript_TableHarborMail
	msgbox MauvilleCity_House2_Text_CoinCaseOnTable, MSGBOX_SIGN
	end

MauvilleCity_House2_EventScript_TableHarborMail::
	msgbox MauvilleCity_House2_Text_HarborMailOnTable, MSGBOX_SIGN
	end

MauvilleCity_House2_EventScript_Woman::
	lock
	faceplayer
	goto_if_set FLAG_RECEIVED_COIN_CASE, MauvilleCity_House2_EventScript_ReceivedCoinCase
	msgbox MauvilleCity_House2_Text_BuyHarborMailAtSlateport, MSGBOX_DEFAULT
	checkitem ITEM_HARBOR_MAIL
	goto_if_eq VAR_RESULT, TRUE, MauvilleCity_House2_EventScript_AskToTradeForHarborMail
	release
	end

MauvilleCity_House2_EventScript_AskToTradeForHarborMail::
	playse SE_PIN
	applymovement VAR_LAST_TALKED, Common_Movement_ExclamationMark
	waitmovement 0
	applymovement VAR_LAST_TALKED, Common_Movement_Delay48
	waitmovement 0
	msgbox MauvilleCity_House2_Text_TradeHarborMailForCoinCase, MSGBOX_YESNO
	goto_if_eq VAR_RESULT, YES, MauvilleCity_House2_EventScript_AcceptTrade
	goto_if_eq VAR_RESULT, NO, MauvilleCity_House2_EventScript_DeclineTrade
	end

MauvilleCity_House2_EventScript_AcceptTrade::
	msgbox MauvilleCity_House2_Text_IllTradeYouCoinCase, MSGBOX_DEFAULT
	checkitem ITEM_COIN_CASE
	goto_if_eq VAR_RESULT, TRUE, MauvilleCity_House2_EventScript_AlreadyHaveCoinCase
	giveitem ITEM_COIN_CASE
	goto_if_eq VAR_RESULT, FALSE, Common_EventScript_ShowBagIsFull
	removeitem ITEM_HARBOR_MAIL
	setflag FLAG_RECEIVED_COIN_CASE
	setflag FLAG_MAUVILLE_HARBOR_MAIL_DELIVERED
	call MauvilleCity_House2_EventScript_ShowHarborMail
	removeobject LOCALID_MAUVILLE_HOUSE2_DISPLAY
	addobject LOCALID_MAUVILLE_HOUSE2_DISPLAY
	goto MauvilleCity_House2_EventScript_ReceivedCoinCase
	end

@ Kanto's Celadon gambler and Johto's Underground hand out the same COIN CASE, and the bag
@ holds one. The trade is off, so the player keeps the HARBOR MAIL.
MauvilleCity_House2_EventScript_AlreadyHaveCoinCase::
	msgbox MauvilleCity_House2_Text_AlreadyHaveCoinCase, MSGBOX_DEFAULT
	setflag FLAG_RECEIVED_COIN_CASE
	goto MauvilleCity_House2_EventScript_ReceivedCoinCase
	end

MauvilleCity_House2_EventScript_ReceivedCoinCase::
	msgbox MauvilleCity_House2_Text_UseCoinCaseAtGameCorner, MSGBOX_DEFAULT
	release
	end

MauvilleCity_House2_EventScript_DeclineTrade::
	msgbox MauvilleCity_House2_Text_ThatsDisappointing, MSGBOX_DEFAULT
	release
	end

MauvilleCity_House2_Text_CoinCaseOnTable:
	.string "A COIN CASE sits on the table.$"

MauvilleCity_House2_Text_HarborMailOnTable:
	.string "The HARBOR MAIL you traded.\n"
	.string "It has pride of place on the table.$"

MauvilleCity_House2_Text_BuyHarborMailAtSlateport:
	.string "If I had a BIKE, it'd be easy to cycle to\n"
	.string "SLATEPORT for some shopping.\p"
	.string "I'd be able to buy HARBOR MAIL at the\n"
	.string "POKéMON MART in SLATEPORT…$"

MauvilleCity_House2_Text_TradeHarborMailForCoinCase:
	.string "Oh! You have HARBOR MAIL?\n"
	.string "Will you trade it for a COIN CASE?$"

MauvilleCity_House2_Text_IllTradeYouCoinCase:
	.string "Oh, I'm so happy!\n"
	.string "Okay, I'll trade you a COIN CASE!$"

MauvilleCity_House2_Text_AlreadyHaveCoinCase:
	.string "Oh! You already have a COIN CASE?\p"
	.string "Then keep your HARBOR MAIL.\n"
	.string "Just seeing it made me happy!$"

MauvilleCity_House2_Text_UseCoinCaseAtGameCorner:
	.string "That COIN CASE can be used\n"
	.string "at the GAME CORNER.$"

MauvilleCity_House2_Text_ThatsDisappointing:
	.string "Oh, that's disappointing.\p"
	.string "A COIN CASE is needed for the\n"
	.string "GAME CORNER.$"


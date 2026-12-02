GoldenrodCity_GameCorner_MapScripts::
	.byte 0

GoldenrodCity_GameCorner_EventScript_CoinsClerk::
	lock
	faceplayer
	msgbox GoldenrodCity_GameCorner_Text_ThisIsGoldenrodGameCorner, MSGBOX_DEFAULT
	goto MauvilleCity_GameCorner_EventScript_CoinsClerkOffer

GoldenrodCity_GameCorner_PrizeRoom_EventScript_PrizeClerkMons::
	lock
	faceplayer
	checkitem ITEM_COIN_CASE
	goto_if_eq VAR_RESULT, FALSE, GoldenrodCity_GameCorner_PrizeRoom_EventScript_NeedCoinCase
	msgbox MauvilleCity_GameCorner_Text_ExchangeCoinsForPrizes, MSGBOX_DEFAULT
	goto GoldenrodCity_GameCorner_PrizeRoom_EventScript_ChoosePrizeMon
	end

GoldenrodCity_GameCorner_PrizeRoom_EventScript_ChoosePrizeMon::
	showcoinsbox 1, 1
	message MauvilleCity_GameCorner_Text_WhichPrize
	waitmessage
	multichoice 20, 0, MULTI_PRIZE_MONS, FALSE
	switch VAR_RESULT
	case 0, GoldenrodCity_GameCorner_PrizeRoom_EventScript_Abra
	case 1, GoldenrodCity_GameCorner_PrizeRoom_EventScript_Clefairy
	case 2, GoldenrodCity_GameCorner_PrizeRoom_EventScript_Wobbuffet
	case 3, GoldenrodCity_GameCorner_PrizeRoom_EventScript_Dratini
	case 4, GoldenrodCity_GameCorner_PrizeRoom_EventScript_Porygon
	case 5, GoldenrodCity_GameCorner_PrizeRoom_EventScript_EndPrizeExchange
	case 127, GoldenrodCity_GameCorner_PrizeRoom_EventScript_EndPrizeExchange
	end

GoldenrodCity_GameCorner_PrizeRoom_EventScript_EndPrizeExchange::
	hidecoinsbox 0, 0
	closemessage
	release
	end

GoldenrodCity_GameCorner_PrizeRoom_EventScript_Abra::
	setvar VAR_TEMP_1, SPECIES_ABRA
	setvar VAR_TEMP_2, 120
	goto GoldenrodCity_GameCorner_PrizeRoom_EventScript_ConfirmPrizeMon
	end

GoldenrodCity_GameCorner_PrizeRoom_EventScript_Clefairy::
	setvar VAR_TEMP_1, SPECIES_CLEFAIRY
	setvar VAR_TEMP_2, 500
	goto GoldenrodCity_GameCorner_PrizeRoom_EventScript_ConfirmPrizeMon
	end

GoldenrodCity_GameCorner_PrizeRoom_EventScript_Wobbuffet::
	setvar VAR_TEMP_1, SPECIES_WOBBUFFET
	setvar VAR_TEMP_2, 2800
	goto GoldenrodCity_GameCorner_PrizeRoom_EventScript_ConfirmPrizeMon
	end

GoldenrodCity_GameCorner_PrizeRoom_EventScript_Dratini::
	setvar VAR_TEMP_1, SPECIES_DRATINI
	setvar VAR_TEMP_2, 5500
	goto GoldenrodCity_GameCorner_PrizeRoom_EventScript_ConfirmPrizeMon
	end

GoldenrodCity_GameCorner_PrizeRoom_EventScript_Porygon::
	setvar VAR_TEMP_1, SPECIES_PORYGON
	setvar VAR_TEMP_2, 6500
	goto GoldenrodCity_GameCorner_PrizeRoom_EventScript_ConfirmPrizeMon
	end

GoldenrodCity_GameCorner_PrizeRoom_EventScript_ConfirmPrizeMon::
	bufferspeciesname STR_VAR_1, VAR_TEMP_1
	msgbox GoldenrodCity_GameCorner_PrizeRoom_Text_YouWantPrize, MSGBOX_YESNO
	goto_if_eq VAR_RESULT, NO, GoldenrodCity_GameCorner_PrizeRoom_EventScript_EndPrizeExchange
	checkcoins VAR_RESULT
	goto_if_lt VAR_RESULT, VAR_TEMP_2, GoldenrodCity_GameCorner_PrizeRoom_EventScript_NotEnoughCoins
	switch VAR_TEMP_1
	updatecoinsbox 1, 1
	playse SE_SHOP
	case SPECIES_ABRA,     GoldenrodCity_GameCorner_PrizeRoom_EventScript_GiveAbra
	case SPECIES_CLEFAIRY, GoldenrodCity_GameCorner_PrizeRoom_EventScript_GiveClefairy
	case SPECIES_DRATINI,  GoldenrodCity_GameCorner_PrizeRoom_EventScript_GiveDratini
	case SPECIES_WOBBUFFET,  GoldenrodCity_GameCorner_PrizeRoom_EventScript_GiveWobbuffet
	case SPECIES_PORYGON,  GoldenrodCity_GameCorner_PrizeRoom_EventScript_GivePorygon
	case SPECIES_PINSIR,   GoldenrodCity_GameCorner_PrizeRoom_EventScript_GivePinsir
	end

GoldenrodCity_GameCorner_PrizeRoom_EventScript_GiveAbra::
	givemon VAR_TEMP_1, 15
	goto GoldenrodCity_GameCorner_PrizeRoom_EventScript_CheckReceivedMon
	end

GoldenrodCity_GameCorner_PrizeRoom_EventScript_GiveClefairy::
	givemon VAR_TEMP_1, 15
	goto GoldenrodCity_GameCorner_PrizeRoom_EventScript_CheckReceivedMon
	end

GoldenrodCity_GameCorner_PrizeRoom_EventScript_GiveDratini::
	givemon VAR_TEMP_1, 15
	goto GoldenrodCity_GameCorner_PrizeRoom_EventScript_CheckReceivedMon
	end

GoldenrodCity_GameCorner_PrizeRoom_EventScript_GiveWobbuffet::
	givemon VAR_TEMP_1, 15
	goto GoldenrodCity_GameCorner_PrizeRoom_EventScript_CheckReceivedMon
	end

GoldenrodCity_GameCorner_PrizeRoom_EventScript_GivePorygon::
	givemon VAR_TEMP_1, 15
	goto GoldenrodCity_GameCorner_PrizeRoom_EventScript_CheckReceivedMon
	end

GoldenrodCity_GameCorner_PrizeRoom_EventScript_GivePinsir::
	givemon VAR_TEMP_1, 15
	goto GoldenrodCity_GameCorner_PrizeRoom_EventScript_CheckReceivedMon
	end

GoldenrodCity_GameCorner_PrizeRoom_EventScript_CheckReceivedMon::
	bufferspeciesname STR_VAR_1, VAR_TEMP_1
	goto_if_eq VAR_RESULT, 0, GoldenrodCity_GameCorner_PrizeRoom_EventScript_ReceivedMonParty
	goto_if_eq VAR_RESULT, 1, GoldenrodCity_GameCorner_PrizeRoom_EventScript_ReceivedMonPC
	goto_if_eq VAR_RESULT, 2, GoldenrodCity_GameCorner_PrizeRoom_EventScript_PartyFull
	end

GoldenrodCity_GameCorner_PrizeRoom_EventScript_PartyFull::
	msgbox Route119_WeatherInstitute_2F_Text_NoRoomForPokemon
	hidecoinsbox 0, 0
	closemessage
	release
	end

GoldenrodCity_GameCorner_PrizeRoom_EventScript_NicknamePartyMon::
	getpartysize
	subvar VAR_RESULT, 1
	copyvar VAR_0x8004, VAR_RESULT
	call Common_EventScript_GetGiftMonPartySlot
	call Common_EventScript_NameReceivedPartyMon
	goto GoldenrodCity_GameCorner_PrizeRoom_EventScript_EndPrizeExchange
	end

GoldenrodCity_GameCorner_PrizeRoom_EventScript_NeedCoinCase::
	msgbox GoldenrodCity_GameCorner_Text_PrizeVendorNoCoinCase
	release
	end

GoldenrodCity_GameCorner_PrizeRoom_EventScript_NotEnoughCoins::
	msgbox GoldenrodCity_GameCorner_Text_PrizeVendorNeedMoreCoins
	goto GoldenrodCity_GameCorner_PrizeRoom_EventScript_EndPrizeExchange
	end

GoldenrodCity_GameCorner_PrizeRoom_EventScript_ReceivedMonParty::
	removecoins VAR_TEMP_2
	playse SE_SHOP
	updatecoinsbox 1, 1
	bufferspeciesname STR_VAR_1, VAR_TEMP_1
	playfanfare MUS_LEVEL_UP
	message GoldenrodCity_GameCorner_Text_PlayerObtainedTheMon
	waitmessage
	waitfanfare
	msgbox GoldenrodGamecorner_Text_GiveNicknameToThisMon, MSGBOX_YESNO
	goto_if_eq VAR_RESULT, YES, GoldenrodCity_GameCorner_PrizeRoom_EventScript_NicknamePartyMon
	goto GoldenrodCity_GameCorner_PrizeRoom_EventScript_EndPrizeExchange
	end

GoldenrodCity_GameCorner_PrizeRoom_EventScript_ReceivedMonPC::
	removecoins VAR_TEMP_2
	playse SE_SHOP
	updatecoinsbox 1, 1
	bufferspeciesname STR_VAR_1, VAR_TEMP_1
	playfanfare MUS_LEVEL_UP
	message GoldenrodCity_GameCorner_Text_PlayerObtainedTheMon
	waitmessage
	waitfanfare
	goto GoldenrodCity_GameCorner_PrizeRoom_EventScript_TransferredToPC
	end

GoldenrodCity_GameCorner_PrizeRoom_EventScript_TransferredToPC::
	call Common_EventScript_TransferredToPC
	goto GoldenrodCity_GameCorner_PrizeRoom_EventScript_EndPrizeExchange
	end

GoldenrodCity_GameCorner_EventScript_PokefanM::
	lock
	faceplayer
	msgbox GoldenrodCity_GameCorner_Text_PokefanM1, MSGBOX_DEFAULT
	closemessage
	release
	end

GoldenrodCity_GameCorner_EventScript_Hiker::
	lock
	faceplayer
	msgbox GoldenrodCity_GameCorner_Text_MoveTutorInside, MSGBOX_DEFAULT
	closemessage
	release
	end

GoldenrodCity_GameCorner_EventScript_Woman::
	lock
	faceplayer
	msgbox GoldenrodCity_GameCorner_Text_Woman, MSGBOX_DEFAULT
	closemessage
	release
	end

GoldenrodCity_GameCorner_EventScript_Gentleman::
	lock
	faceplayer
	msgbox GoldenrodCity_GameCorner_Text_Gentleman, MSGBOX_DEFAULT
	closemessage
	release
	end

GoldenrodCity_GameCorner_EventScript_PokefanF::
	lock
	faceplayer
	msgbox GoldenrodCity_GameCorner_Text_PokefanF, MSGBOX_DEFAULT
	closemessage
	release
	end

GoldenrodCity_GameCorner_EventScript_PokefanM2::
	lock
	faceplayer
	msgbox GoldenrodCity_GameCorner_Text_PokefanM2, MSGBOX_DEFAULT
	closemessage
	release
	end

GoldenrodCity_GameCorner_EventScript_CooltrainerM::
	lock
	faceplayer
	msgbox GoldenrodCity_GameCorner_Text_CooltrainerM, MSGBOX_DEFAULT
	closemessage
	release
	end

GoldenrodCity_GameCorner_EventScript_Pharmacist::
	lock
	faceplayer
	msgbox GoldenrodCity_GameCorner_Text_Pharmacist, MSGBOX_DEFAULT
	closemessage
	release
	end

GoldenrodCity_GameCorner_PrizeRoom_Text_YouWantPrize:
	.string "{STR_VAR_1} is what you want?$"

GoldenrodCity_GameCorner_Text_PlayerObtainedTheMon:
	.string "{PLAYER} got {STR_VAR_1}!$"

GoldenrodGamecorner_Text_GiveNicknameToThisMon:
	.string "Nickname {STR_VAR_1}?$"

GoldenrodCity_GameCorner_Text_PrizeVendorNeedMoreCoins:
    .string "Sorry! You need more coins.$"

GoldenrodCity_GameCorner_Text_PrizeVendorNoCoinCase:
    .string "Oh? You don't have a COIN CASE.$"

GoldenrodCity_GameCorner_Text_Pharmacist:
    .string "I always play this slot machine.\n"
    .string "It pays out more than others,\l"
    .string "I think.$"

GoldenrodCity_GameCorner_Text_Woman:
    .string "I can't stop winning!$"

GoldenrodCity_GameCorner_Text_PokefanM1:
    .string "I just love this new slot machine.\p"
    .string "It's more of a challenge than the\n"
    .string "ones in CELADON.$"

GoldenrodCity_GameCorner_Text_CooltrainerM:
    .string "Life is a gamble. I'm going to pull\n"
    .string "till I drop!$"

GoldenrodCity_GameCorner_Text_PokefanF:
    .string "Roulette…\p"
    .string "I prefer it over the slots because\n"
    .string "it's easier to figure the odds.\p"
    .string "But the payout is much lower.$"

GoldenrodCity_GameCorner_Text_Gentleman:
    .string "I taught ICE BEAM to my POKéMON.\p"
    .string "It was hard to get enough coins for\n"
    .string "it, but it was worth it.$"

GoldenrodCity_GameCorner_Text_PokefanM2:
    .string "I couldn't win at the slots, and I\n"
    .string "blew it on roulette.\p"
    .string "I got so furious, I tossed out my\n"
    .string "COIN CASE in the UNDERGROUND.$"

GoldenrodCity_GameCorner_Text_MoveTutorInside:
    .string "Wahahah! The coins keep rolling in!$"

GoldenrodCity_GameCorner_Text_ThisIsGoldenrodGameCorner:
	.string "This is GOLDENROD GAME CORNER.$"

@ Voltorb Flip table. The board itself is src/voltorb_flip.c. It reports through VAR_RESULT
@ (0 hit a Voltorb, 1 cleared, 2 cashed out), VAR_TEMP_5 (coins won) and VAR_TEMP_4 (next level).
@ VAR_TEMP_6 keeps the level played so the script can announce a change. VAR_TEMP_7 is the
@ board's win streak.
GoldenrodCity_GameCorner_EventScript_VoltorbFlipTable::
	lockall
	checkitem ITEM_COIN_CASE
	goto_if_eq VAR_RESULT, FALSE, GoldenrodCity_GameCorner_EventScript_VoltorbFlipNoCoinCase
	msgbox GoldenrodCity_GameCorner_Text_VoltorbFlipWelcome, MSGBOX_DEFAULT
	setvar VAR_TEMP_4, 0
	setvar VAR_TEMP_7, 0
@ The coin box is hidden whenever the script reaches the cap check or the menu. The menu shows it,
@ and every way out of the menu hides it again, so showcoinsbox and hidecoinsbox stay paired.
GoldenrodCity_GameCorner_EventScript_VoltorbFlipCheckCoinCap::
	checkcoins VAR_RESULT
	goto_if_lt VAR_RESULT, MAX_COINS, GoldenrodCity_GameCorner_EventScript_VoltorbFlipMenu
	msgbox GoldenrodCity_GameCorner_Text_VoltorbFlipCoinCap, MSGBOX_DEFAULT
	goto GoldenrodCity_GameCorner_EventScript_VoltorbFlipLeaveBoxHidden

GoldenrodCity_GameCorner_EventScript_VoltorbFlipMenu::
	showcoinsbox 1, 1
GoldenrodCity_GameCorner_EventScript_VoltorbFlipMenuBoxShown::
	copyvar VAR_TEMP_A, VAR_TEMP_4
	addvar VAR_TEMP_A, 1
	buffernumberstring STR_VAR_1, VAR_TEMP_A
	message GoldenrodCity_GameCorner_Text_VoltorbFlipPlayLevel
	waitmessage
	dynmultichoice 19, 6, FALSE, 3, 0, DYN_MULTICHOICE_CB_NONE, GoldenrodCity_GameCorner_Text_VoltorbFlipOptPlay, GoldenrodCity_GameCorner_Text_VoltorbFlipOptRules, GoldenrodCity_GameCorner_Text_VoltorbFlipOptQuit
	goto_if_eq VAR_RESULT, 0, GoldenrodCity_GameCorner_EventScript_VoltorbFlipPlay
	goto_if_eq VAR_RESULT, 1, GoldenrodCity_GameCorner_EventScript_VoltorbFlipRules
GoldenrodCity_GameCorner_EventScript_VoltorbFlipLeave::
	closemessage
	hidecoinsbox 0, 5
GoldenrodCity_GameCorner_EventScript_VoltorbFlipLeaveBoxHidden::
	setvar VAR_TEMP_4, 0
	setvar VAR_TEMP_7, 0
	releaseall
	end

GoldenrodCity_GameCorner_EventScript_VoltorbFlipRules::
	call GoldenrodCity_GameCorner_EventScript_VoltorbFlipExplain
	goto GoldenrodCity_GameCorner_EventScript_VoltorbFlipMenuBoxShown

GoldenrodCity_GameCorner_EventScript_VoltorbFlipExplain::
	msgbox GoldenrodCity_GameCorner_Text_VoltorbFlipHowToPlay, MSGBOX_DEFAULT
	msgbox GoldenrodCity_GameCorner_Text_VoltorbFlipClues, MSGBOX_DEFAULT
	msgbox GoldenrodCity_GameCorner_Text_VoltorbFlipNotes, MSGBOX_DEFAULT
	setflag FLAG_VOLTORB_FLIP_EXPLAINED
	return

@ The clues are explained before the first board, whether or not the player asks.
GoldenrodCity_GameCorner_EventScript_VoltorbFlipPlay::
	call_if_unset FLAG_VOLTORB_FLIP_EXPLAINED, GoldenrodCity_GameCorner_EventScript_VoltorbFlipExplain
	closemessage
	copyvar VAR_TEMP_6, VAR_TEMP_4
	setvar VAR_TEMP_5, 0
	hidecoinsbox 0, 5
	special Special_ViewVoltorbFlip
	goto_if_eq VAR_RESULT, 0, GoldenrodCity_GameCorner_EventScript_VoltorbFlipLost
	goto_if_eq VAR_RESULT, 1, GoldenrodCity_GameCorner_EventScript_VoltorbFlipCleared
	goto GoldenrodCity_GameCorner_EventScript_VoltorbFlipCashedOut

GoldenrodCity_GameCorner_EventScript_VoltorbFlipCleared::
	msgbox GoldenrodCity_GameCorner_Text_VoltorbFlipCleared, MSGBOX_DEFAULT
	call GoldenrodCity_GameCorner_EventScript_VoltorbFlipPayOut
	goto_if_le VAR_TEMP_4, VAR_TEMP_6, GoldenrodCity_GameCorner_EventScript_VoltorbFlipCheckCoinCap
	copyvar VAR_TEMP_A, VAR_TEMP_4
	addvar VAR_TEMP_A, 1
	buffernumberstring STR_VAR_1, VAR_TEMP_A
	msgbox GoldenrodCity_GameCorner_Text_VoltorbFlipLevelUp, MSGBOX_DEFAULT
	goto GoldenrodCity_GameCorner_EventScript_VoltorbFlipCheckCoinCap

GoldenrodCity_GameCorner_EventScript_VoltorbFlipLost::
	msgbox GoldenrodCity_GameCorner_Text_VoltorbFlipLost, MSGBOX_DEFAULT
	call GoldenrodCity_GameCorner_EventScript_VoltorbFlipAnnounceDrop
	goto GoldenrodCity_GameCorner_EventScript_VoltorbFlipMenu

GoldenrodCity_GameCorner_EventScript_VoltorbFlipCashedOut::
	call_if_ne VAR_TEMP_5, 0, GoldenrodCity_GameCorner_EventScript_VoltorbFlipPayOut
	call GoldenrodCity_GameCorner_EventScript_VoltorbFlipAnnounceDrop
	goto GoldenrodCity_GameCorner_EventScript_VoltorbFlipCheckCoinCap

@ The case holds MAX_COINS, so the winnings are trimmed to the room left before they are announced.
@ The box shows the old total, then the new one while the message is still up.
GoldenrodCity_GameCorner_EventScript_VoltorbFlipPayOut::
	checkcoins VAR_TEMP_8
	setvar VAR_TEMP_9, MAX_COINS
	subvar VAR_TEMP_9, VAR_TEMP_8
	showcoinsbox 1, 1
	goto_if_gt VAR_TEMP_5, VAR_TEMP_9, GoldenrodCity_GameCorner_EventScript_VoltorbFlipPayOutTrimmed
	buffernumberstring STR_VAR_1, VAR_TEMP_5
	message GoldenrodCity_GameCorner_Text_VoltorbFlipReceivedCoins
GoldenrodCity_GameCorner_EventScript_VoltorbFlipPayOutAdd::
	waitmessage
	addcoins VAR_TEMP_5
	setvar VAR_TEMP_5, 0
	updatecoinsbox 1, 1
	waitbuttonpress
	closemessage
	hidecoinsbox 0, 5
	return

GoldenrodCity_GameCorner_EventScript_VoltorbFlipPayOutTrimmed::
	copyvar VAR_TEMP_5, VAR_TEMP_9
	buffernumberstring STR_VAR_1, VAR_TEMP_5
	message GoldenrodCity_GameCorner_Text_VoltorbFlipReceivedCoinsFull
	goto GoldenrodCity_GameCorner_EventScript_VoltorbFlipPayOutAdd

GoldenrodCity_GameCorner_EventScript_VoltorbFlipAnnounceDrop::
	goto_if_ge VAR_TEMP_4, VAR_TEMP_6, GoldenrodCity_GameCorner_EventScript_VoltorbFlipReturn
	copyvar VAR_TEMP_A, VAR_TEMP_4
	addvar VAR_TEMP_A, 1
	buffernumberstring STR_VAR_1, VAR_TEMP_A
	msgbox GoldenrodCity_GameCorner_Text_VoltorbFlipLevelDown, MSGBOX_DEFAULT
GoldenrodCity_GameCorner_EventScript_VoltorbFlipReturn::
	return

GoldenrodCity_GameCorner_EventScript_VoltorbFlipNoCoinCase::
	msgbox GoldenrodCity_GameCorner_Text_VoltorbFlipNeedCoinCase, MSGBOX_DEFAULT
	releaseall
	end

GoldenrodCity_GameCorner_Text_VoltorbFlipOptPlay:
	.string "PLAY$"

GoldenrodCity_GameCorner_Text_VoltorbFlipOptRules:
	.string "RULES$"

GoldenrodCity_GameCorner_Text_VoltorbFlipOptQuit:
	.string "QUIT$"

GoldenrodCity_GameCorner_Text_VoltorbFlipWelcome:
	.string "This table plays VOLTORB FLIP.\n"
	.string "No bet is needed.$"

GoldenrodCity_GameCorner_Text_VoltorbFlipPlayLevel:
	.string "Play VOLTORB FLIP Lv. {STR_VAR_1}?$"

GoldenrodCity_GameCorner_Text_VoltorbFlipHowToPlay:
	.string "Twenty-five cards lie face down.\n"
	.string "Each hides a 1, a 2, a 3 or a VOLTORB.\p"
	.string "The first number you flip is your\n"
	.string "COIN total. Each later number\l"
	.string "multiplies it.\p"
	.string "Flip a VOLTORB and the round is over.\n"
	.string "You lose that round's COINS.\p"
	.string "Press B to cash out and keep what\n"
	.string "you have. Find every 2 and 3 to\l"
	.string "clear the board.$"

GoldenrodCity_GameCorner_Text_VoltorbFlipClues:
	.string "Read the clues beside each row and\n"
	.string "under each column.\p"
	.string "The top number is the sum of that\n"
	.string "line's cards. The bottom number is\l"
	.string "how many VOLTORB hide in it.\p"
	.string "A line with no VOLTORB is safe.\n"
	.string "A line whose sum and VOLTORB count\l"
	.string "add up to five holds only 1s.$"

GoldenrodCity_GameCorner_Text_VoltorbFlipNotes:
	.string "Press L or R to pick a memo mark,\n"
	.string "then A to write it on a card.\p"
	.string "Write it again to erase it.$"

GoldenrodCity_GameCorner_Text_VoltorbFlipCleared:
	.string "Board cleared!\n"
	.string "You found every 2 and 3.$"

GoldenrodCity_GameCorner_Text_VoltorbFlipReceivedCoins:
	.string "{PLAYER} received {STR_VAR_1} COIN(S)!$"

GoldenrodCity_GameCorner_Text_VoltorbFlipReceivedCoinsFull:
	.string "The COIN CASE can't hold them all!\n"
	.string "{PLAYER} received {STR_VAR_1} COIN(S).$"

GoldenrodCity_GameCorner_Text_VoltorbFlipLevelUp:
	.string "The table moves up to Lv. {STR_VAR_1}.$"

GoldenrodCity_GameCorner_Text_VoltorbFlipLevelDown:
	.string "The table drops to Lv. {STR_VAR_1}.$"

GoldenrodCity_GameCorner_Text_VoltorbFlipLost:
	.string "A VOLTORB! The round's COINS\n"
	.string "are gone.$"

GoldenrodCity_GameCorner_Text_VoltorbFlipCoinCap:
	.string "Your COIN CASE is full.\n"
	.string "Spend some COINS at the prize\l"
	.string "counter first.$"

GoldenrodCity_GameCorner_Text_VoltorbFlipNeedCoinCase:
	.string "A VOLTORB FLIP table.\n"
	.string "You need a COIN CASE to play.$"

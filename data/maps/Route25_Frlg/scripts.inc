.set LOCALID_ROUTE25_SUICUNE, 14

Route25_Frlg_MapScripts::
	map_script MAP_SCRIPT_ON_TRANSITION, Route25_Frlg_OnTransition
	map_script MAP_SCRIPT_ON_RETURN_TO_FIELD, Route25_OnReturnToField
	.byte 0

Route25_OnReturnToField:
	call_if_unset FLAG_ROUTE25_SECOND_SITRUS_INITIALIZED, Route25_EventScript_SeedSecondSitrus
	callnative RestoreChangedBerryPlots
	end

@ Suicune spawns only after the JOHTO Hall of Fame. Its caught Pokédex flag is
@ the durable completion marker. FLAG_FOUGHT_SUICUNE means the current encounter
@ was resolved; the Hall of Fame helper clears it only when Suicune was not caught.
Route25_Frlg_OnTransition::
	call_if_unset FLAG_ROUTE25_SECOND_SITRUS_INITIALIZED, Route25_EventScript_SeedSecondSitrus
	getcaughtmon SPECIES_SUICUNE
	goto_if_eq VAR_RESULT, TRUE, Route25_EventScript_HideCaughtSuicune
	goto_if_set FLAG_FOUGHT_SUICUNE, Route25_EventScript_HideSuicune
	goto_if_unset FLAG_JOHTO_CHAMPION, Route25_EventScript_HideSuicune
	goto_if_lt VAR_SUICUNE_ENCOUNTERS, 3, Route25_EventScript_HideSuicune
	clearflag FLAG_HIDE_ROUTE25_SUICUNE
	end

Route25_EventScript_HideCaughtSuicune::
	setflag FLAG_FOUGHT_SUICUNE
Route25_EventScript_HideSuicune::
	setflag FLAG_HIDE_ROUTE25_SUICUNE
	end

Route25_EventScript_Suicune::
	lock
	faceplayer
	playmoncry SPECIES_SUICUNE, CRY_MODE_ENCOUNTER
	waitmoncry
	seteventmon SPECIES_SUICUNE, 50
	special BattleSetup_StartLegendaryBattle
	waitstate
	specialvar VAR_RESULT, GetBattleOutcome
	goto_if_eq VAR_RESULT, B_OUTCOME_RAN, Route25_EventScript_SuicuneRan
	goto_if_eq VAR_RESULT, B_OUTCOME_PLAYER_TELEPORTED, Route25_EventScript_SuicuneRan
	goto_if_eq VAR_RESULT, B_OUTCOME_CAUGHT, Route25_EventScript_SuicuneCaught
	goto_if_eq VAR_RESULT, B_OUTCOME_WON, Route25_EventScript_SuicuneDefeated
	release
	end

Route25_EventScript_SuicuneCaught::
Route25_EventScript_SuicuneDefeated::
	setflag FLAG_FOUGHT_SUICUNE
	fadescreenswapbuffers FADE_TO_BLACK
	removeobject LOCALID_ROUTE25_SUICUNE
	setflag FLAG_HIDE_ROUTE25_SUICUNE
	fadescreenswapbuffers FADE_FROM_BLACK
	release
	end

Route25_EventScript_SuicuneRan::
	release
	end

Route25_EventScript_SeaCottageSign::
	msgbox Route25_Text_SeaCottageSign, MSGBOX_SIGN
	end

Route25_EventScript_Man::
	msgbox Route25_Text_AreYouHereAlone, MSGBOX_NPC
	end

Route25_Text_JoeyIntro::
	.string "Local TRAINERS come here to\n"
	.string "practice.$"

Route25_Text_JoeyDefeat::
	.string "You're decent.$"

Route25_Text_JoeyPostBattle::
	.string "All POKéMON have weaknesses.\n"
	.string "Even the strongest ones.\p"
	.string "That's why it's best to raise\n"
	.string "POKéMON of different types.$"

Route25_Text_DanIntro::
	.string "Dad took me to a great party on\n"
	.string "the S.S. ANNE at VERMILION CITY.$"

Route25_Text_DanDefeat::
	.string "I'm not mad!$"

Route25_Text_DanPostBattle::
	.string "On the S.S. ANNE, I saw TRAINERS\n"
	.string "from around the world.$"

Route25_Text_FlintIntro::
	.string "I'm a cool guy.\n"
	.string "I've got a girlfriend!$"

Route25_Text_FlintDefeat::
	.string "Aww, darn…$"

Route25_Text_FlintPostBattle::
	.string "Oh, well.\n"
	.string "My girlfriend will cheer me up.$"

Route25_Text_KelseyIntro::
	.string "Hi!\n"
	.string "My boyfriend is cool!$"

Route25_Text_KelseyDefeat::
	.string "My conditioning isn't the best…$"

Route25_Text_KelseyPostBattle::
	.string "I wish my boyfriend was as good\n"
	.string "as you.$"

Route25_Text_ChadIntro::
	.string "I had this feeling…\n"
	.string "I knew I had to battle you!$"

Route25_Text_ChadDefeat::
	.string "I knew I'd lose, too!$"

Route25_Text_ChadPostBattle::
	.string "If your POKéMON gets confused,\n"
	.string "switch it out.\p"
	.string "That's a good tactic.$"

Route25_Text_HaleyIntro::
	.string "My friend has many cute POKéMON.\n"
	.string "I'm so jealous!$"

Route25_Text_HaleyDefeat::
	.string "I'm not so jealous!$"

Route25_Text_HaleyPostBattle::
	.string "You came from MT. MOON?\n"
	.string "May I have a CLEFAIRY?$"

Route25_Text_FranklinIntro::
	.string "I just got down from MT. MOON,\n"
	.string "but I've still got gas in the tank!$"

Route25_Text_FranklinDefeat::
	.string "You worked hard!$"

Route25_Text_FranklinPostBattle::
	.string "Drat!\n"
	.string "A ZUBAT bit me back in that cave.$"

Route25_Text_NobIntro::
	.string "I'm off to see a POKéMANIAC's\n"
	.string "collection at the cape.$"

Route25_Text_NobDefeat::
	.string "You done got me, and real good,\n"
	.string "too!$"

Route25_Text_NobPostBattle::
	.string "The POKéMANIAC sure lives up to\n"
	.string "his name.\p"
	.string "His collection includes many rare\n"
	.string "species of POKéMON.$"

Route25_Text_WayneIntro::
	.string "You're going to see BILL?\n"
	.string "First, we battle!$"

Route25_Text_WayneDefeat::
	.string "You're something.$"

Route25_Text_WaynePostBattle::
	.string "The trail below is a shortcut to\n"
	.string "CERULEAN CITY.$"

Route25_Text_SeaCottageSign::
	.string "SEA COTTAGE\n"
	.string "BILL lives here!$"

Route25_Text_MistyHighHopesAboutThisPlace::
	.string "This cape is a famous date spot.\p"
	.string "MISTY, the GYM LEADER, has high\n"
	.string "hopes about this place.$"

Route25_Text_AreYouHereAlone::
	.string "Hello, are you here alone?\p"
	.string "If you're out at CERULEAN's cape…\n"
	.string "Well, it should be as a couple.$"

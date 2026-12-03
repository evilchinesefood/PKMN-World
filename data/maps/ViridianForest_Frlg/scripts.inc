ViridianForest_Frlg_MapScripts::
	map_script MAP_SCRIPT_ON_TRANSITION, ViridianForest_OnTransition
	map_script MAP_SCRIPT_ON_RESUME, ViridianForest_OnResume
	.byte 0

@ Continue runs ON_RESUME but not ON_TRANSITION. A save made in here while the chase was still on
@ Mt. Moon B2F's var is split here, before the Pichu can be talked to.
ViridianForest_OnResume::
	call ViridianForest_EventScript_SplitPichuChaseFromMtMoon
	end

ViridianForest_OnTransition::
	setworldmapflag FLAG_WORLD_MAP_VIRIDIAN_FOREST
	call ViridianForest_EventScript_SplitPichuChaseFromMtMoon
	call ViridianForest_EventScript_PlacePichu
	end

@ The chase first shipped on var 0x408B, which Mt. Moon B2F's Miguel scene also uses. A save
@ from then can hold chase progress in Miguel's var. Miguel's scene only uses 0 and 1, and 1
@ only once he is beaten, so anything else is chase progress and moves to the chase's own var.
ViridianForest_EventScript_SplitPichuChaseFromMtMoon::
	goto_if_eq VAR_MAP_SCENE_MT_MOON_B2F, 0, ViridianForest_EventScript_SplitPichuChaseReturn
	goto_if_defeated TRAINER_SUPER_NERD_MIGUEL, ViridianForest_EventScript_SplitPichuChaseMiguelBeaten
	copyvar VAR_VIRIDIAN_FOREST_PICHU_CHASE, VAR_MAP_SCENE_MT_MOON_B2F
	setvar VAR_MAP_SCENE_MT_MOON_B2F, 0
	return

ViridianForest_EventScript_SplitPichuChaseMiguelBeaten::
	goto_if_lt VAR_MAP_SCENE_MT_MOON_B2F, 2, ViridianForest_EventScript_SplitPichuChaseReturn
	copyvar VAR_VIRIDIAN_FOREST_PICHU_CHASE, VAR_MAP_SCENE_MT_MOON_B2F
	setvar VAR_MAP_SCENE_MT_MOON_B2F, 1
ViridianForest_EventScript_SplitPichuChaseReturn::
	return

@ Spiky-eared Pichu chase. It appears once the shrine Celebi has been caught and leads the
@ player from the sand by the south gate, to the sand in the middle, to the northern flowers.
ViridianForest_EventScript_PlacePichu::
	setflag FLAG_TEMP_1
	goto_if_unset FLAG_CAUGHT_CELEBI, ViridianForest_EventScript_PichuReturn
	goto_if_ge VAR_VIRIDIAN_FOREST_PICHU_CHASE, 3, ViridianForest_EventScript_PichuReturn
	clearflag FLAG_TEMP_1
	call_if_eq VAR_VIRIDIAN_FOREST_PICHU_CHASE, 0, ViridianForest_EventScript_PichuAtSouthSand
	call_if_eq VAR_VIRIDIAN_FOREST_PICHU_CHASE, 1, ViridianForest_EventScript_PichuAtMiddleSand
	call_if_eq VAR_VIRIDIAN_FOREST_PICHU_CHASE, 2, ViridianForest_EventScript_PichuAtFlowers
ViridianForest_EventScript_PichuReturn::
	return

ViridianForest_EventScript_PichuAtSouthSand::
	setobjectxyperm LOCALID_VIRIDIAN_FOREST_PICHU, 20, 59
	return

ViridianForest_EventScript_PichuAtMiddleSand::
	setobjectxyperm LOCALID_VIRIDIAN_FOREST_PICHU, 27, 24
	return

ViridianForest_EventScript_PichuAtFlowers::
	setobjectxyperm LOCALID_VIRIDIAN_FOREST_PICHU, 40, 5
	return

ViridianForest_EventScript_SpikyEaredPichu::
	lock
	faceplayer
	goto_if_eq VAR_VIRIDIAN_FOREST_PICHU_CHASE, 2, ViridianForest_EventScript_PichuBattle
	playmoncry SPECIES_PICHU_SPIKY_EARED, CRY_MODE_NORMAL
	call_if_eq VAR_VIRIDIAN_FOREST_PICHU_CHASE, 0, ViridianForest_EventScript_PichuFirstHint
	call_if_eq VAR_VIRIDIAN_FOREST_PICHU_CHASE, 1, ViridianForest_EventScript_PichuSecondHint
	waitmoncry
	closemessage
	applymovement LOCALID_VIRIDIAN_FOREST_PICHU, ViridianForest_Movement_PichuHop
	waitmovement 0
	playse SE_FLEE
	removeobject LOCALID_VIRIDIAN_FOREST_PICHU
	addvar VAR_VIRIDIAN_FOREST_PICHU_CHASE, 1
	call ViridianForest_EventScript_PlacePichu
	addobject LOCALID_VIRIDIAN_FOREST_PICHU
	release
	end

ViridianForest_EventScript_PichuFirstHint::
	msgbox ViridianForest_Text_PichuFirstHint, MSGBOX_DEFAULT
	return

ViridianForest_EventScript_PichuSecondHint::
	msgbox ViridianForest_Text_PichuSecondHint, MSGBOX_DEFAULT
	return

ViridianForest_EventScript_PichuBattle::
	playmoncry SPECIES_PICHU_SPIKY_EARED, CRY_MODE_ENCOUNTER
	msgbox ViridianForest_Text_PichuWantsToPlay, MSGBOX_DEFAULT
	waitmoncry
	closemessage
	setwildbattle SPECIES_PICHU_SPIKY_EARED, 35
	dowildbattle
	specialvar VAR_RESULT, GetBattleOutcome
	goto_if_eq VAR_RESULT, B_OUTCOME_RAN, ViridianForest_EventScript_PichuStays
	goto_if_eq VAR_RESULT, B_OUTCOME_PLAYER_TELEPORTED, ViridianForest_EventScript_PichuStays
	call_if_eq VAR_RESULT, B_OUTCOME_CAUGHT, ViridianForest_EventScript_PichuCaught
	fadescreenswapbuffers FADE_TO_BLACK
	removeobject LOCALID_VIRIDIAN_FOREST_PICHU
	fadescreenswapbuffers FADE_FROM_BLACK
	call_if_ne VAR_VIRIDIAN_FOREST_PICHU_CHASE, 3, ViridianForest_EventScript_PichuRanHome
	release
	end

ViridianForest_EventScript_PichuStays::
	release
	end

ViridianForest_EventScript_PichuCaught::
	setvar VAR_VIRIDIAN_FOREST_PICHU_CHASE, 3
	return

ViridianForest_EventScript_PichuRanHome::
	msgbox ViridianForest_Text_PichuRanHome, MSGBOX_DEFAULT
	return

ViridianForest_Movement_PichuHop:
	jump_in_place_down
	jump_in_place_down
	step_end

ViridianForest_Text_PichuFirstHint:
	.string "A PICHU with a spiky ear is\n"
	.string "peeking at you!\p"
	.string "It giggled and scampered off\n"
	.string "toward the sand in the middle\l"
	.string "of the forest!$"

ViridianForest_Text_PichuSecondHint:
	.string "The spiky-eared PICHU giggled\n"
	.string "again!\p"
	.string "It dashed off toward the flowers\n"
	.string "at the north end of the forest!$"

ViridianForest_Text_PichuWantsToPlay:
	.string "PICHU: Pi! Pichu!\p"
	.string "It stopped running.\n"
	.string "It wants to play with you!$"

ViridianForest_Text_PichuRanHome:
	.string "The spiky-eared PICHU slipped away.\p"
	.string "It may come back to play among\n"
	.string "these flowers.$"

ViridianForest_EventScript_Youngster::
	msgbox ViridianForest_Text_FriendsItchingToBattle, MSGBOX_NPC
	end

ViridianForest_EventScript_Boy::
	msgbox ViridianForest_Text_RanOutOfPokeBalls, MSGBOX_NPC
	end

ViridianForest_EventScript_TrainerTips1::
	msgbox ViridianForest_Text_AvoidGrassyAreasWhenWeak, MSGBOX_SIGN
	end

ViridianForest_EventScript_TrainerTips2::
	msgbox ViridianForest_Text_UseAntidoteForPoison, MSGBOX_SIGN
	end

ViridianForest_EventScript_TrainerTips3::
	msgbox ViridianForest_Text_ContactOakViaPCToRatePokedex, MSGBOX_SIGN
	end

ViridianForest_EventScript_TrainerTips4::
	msgbox ViridianForest_Text_CantCatchOwnedMons, MSGBOX_SIGN
	end

ViridianForest_EventScript_TrainerTips5::
	msgbox ViridianForest_Text_WeakenMonsBeforeCapture, MSGBOX_SIGN
	end

ViridianForest_EventScript_ExitSign::
	msgbox ViridianForest_Text_LeavingViridianForest, MSGBOX_SIGN
	end

ViridianForest_EventScript_Rick::
	trainerbattle_single TRAINER_BUG_CATCHER_RICK, ViridianForest_Text_RickIntro, ViridianForest_Text_RickDefeat
	msgbox ViridianForest_Text_RickPostBattle, MSGBOX_AUTOCLOSE
	end

ViridianForest_EventScript_Doug::
	trainerbattle_single TRAINER_BUG_CATCHER_DOUG, ViridianForest_Text_DougIntro, ViridianForest_Text_DougDefeat
	msgbox ViridianForest_Text_DougPostBattle, MSGBOX_AUTOCLOSE
	end

ViridianForest_EventScript_Sammy::
	trainerbattle_single TRAINER_BUG_CATCHER_SAMMY, ViridianForest_Text_SammyIntro, ViridianForest_Text_SammyDefeat
	msgbox ViridianForest_Text_SammyPostBattle, MSGBOX_AUTOCLOSE
	end

ViridianForest_EventScript_Anthony::
	trainerbattle_single TRAINER_BUG_CATCHER_ANTHONY, ViridianForest_Text_AnthonyIntro, ViridianForest_Text_AnthonyDefeat
	msgbox ViridianForest_Text_AnthonyPostBattle, MSGBOX_AUTOCLOSE
	end

ViridianForest_EventScript_Charlie::
	trainerbattle_single TRAINER_BUG_CATCHER_CHARLIE, ViridianForest_Text_CharlieIntro, ViridianForest_Text_CharlieDefeat
	msgbox ViridianForest_Text_CharliePostBattle, MSGBOX_AUTOCLOSE
	end

ViridianForest_Text_FriendsItchingToBattle::
	.string "I came here with some friends to\n"
	.string "catch us some BUG POKéMON!\p"
	.string "They're all itching to get into\n"
	.string "some POKéMON battles!$"

ViridianForest_Text_RickIntro::
	.string "Hey! You have POKéMON!\n"
	.string "Come on!\l"
	.string "Let's battle 'em!$"

ViridianForest_Text_RickDefeat::
	.string "No!\nCATERPIE can't hack it!$"

ViridianForest_Text_RickPostBattle::
	.string "Ssh! You'll scare the bugs away.\n"
	.string "Another time, okay?$"

ViridianForest_Text_DougIntro::
	.string "Yo!\n"
	.string "You can't jam out if you're a\l"
	.string "POKéMON TRAINER!$"

ViridianForest_Text_DougDefeat::
	.string "Huh?\n"
	.string "I ran out of POKéMON!$"

ViridianForest_Text_DougPostBattle::
	.string "That totally stinks! I'm going to\n"
	.string "catch some stronger ones!$"

ViridianForest_Text_SammyIntro::
	.string "Hey, wait up!\n"
	.string "What's the hurry? Why the rush?$"

ViridianForest_Text_SammyDefeat::
	.string "I give!\n"
	.string "You're good at this!$"

ViridianForest_Text_SammyPostBattle::
	.string "Sometimes, you can find stuff on\n"
	.string "the ground.\p"
	.string "I'm looking for the stuff I\n"
	.string "dropped. Can you help me?$"

ViridianForest_Text_AnthonyIntro::
	.string "I might be little, but I won't like\n"
	.string "it if you go easy on me!$"

ViridianForest_Text_AnthonyDefeat::
	.string "Oh, boo.\n"
	.string "Nothing went right.$"

ViridianForest_Text_AnthonyPostBattle::
	.string "I lost some of my allowance…$"

ViridianForest_Text_CharlieIntro::
	.string "Did you know that POKéMON evolve?$"

ViridianForest_Text_CharlieDefeat::
	.string "Oh!\n"
	.string "I lost!$"

ViridianForest_Text_CharliePostBattle::
	.string "BUG POKéMON evolve quickly.\n"
	.string "They're a lot of fun!$"

ViridianForest_Text_RanOutOfPokeBalls::
	.string "I was throwing POKé BALLS to\n"
	.string "catch POKéMON, and I ran out.\p"
	.string "That's why you can never have too\n"
	.string "many POKé BALLS.$"

ViridianForest_Text_AvoidGrassyAreasWhenWeak::
	.string "TRAINER TIPS\p"
	.string "If your POKéMON are weak and you\n"
	.string "want to avoid battles, stay away\l"
	.string "from grassy areas!$"

ViridianForest_Text_UseAntidoteForPoison::
	.string "For poison, use ANTIDOTE!\n"
	.string "Get it at POKéMON MARTS!$"

ViridianForest_Text_ContactOakViaPCToRatePokedex::
	.string "TRAINER TIPS\p"
	.string "Contact PROF. OAK via a PC to\n"
	.string "get your POKéDEX evaluated!$"

ViridianForest_Text_CantCatchOwnedMons::
	.string "TRAINER TIPS\p"
	.string "You can't catch a POKéMON that\n"
	.string "belongs to someone else.\p"
	.string "Throw POKé BALLS only at wild\n"
	.string "POKéMON to catch them!$"

ViridianForest_Text_WeakenMonsBeforeCapture::
	.string "TRAINER TIPS\p"
	.string "Weaken POKéMON before attempting\n"
	.string "capture!\p"
	.string "When healthy, they may escape!$"

ViridianForest_Text_LeavingViridianForest::
	.string "LEAVING VIRIDIAN FOREST\n"
	.string "PEWTER CITY AHEAD$"


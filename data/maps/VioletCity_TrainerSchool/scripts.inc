VioletCity_TrainerSchool_MapScripts::
	.byte 0

VioletCity_TrainerSchool_EventScript_Earl::
	lock
	faceplayer
	msgbox VioletCity_TrainerSchool_Text_EarlIntro, MSGBOX_DEFAULT
	closemessage
	release
	end

VioletCity_TrainerSchool_EventScript_Teacher::
	lock
	faceplayer
	msgbox VioletCity_TrainerSchool_Text_Teacher, MSGBOX_DEFAULT
	closemessage
	release
	end

VioletCity_TrainerSchool_EventScript_Boy1::
	lock
	faceplayer
	msgbox VioletCity_TrainerSchool_Text_GameboyKid1, MSGBOX_DEFAULT
	closemessage
	release
	end

VioletCity_TrainerSchool_EventScript_Boy2::
	lock
	faceplayer
	msgbox VioletCity_TrainerSchool_Text_GameboyKid2, MSGBOX_DEFAULT
	closemessage
	release
	end

VioletCity_TrainerSchool_EventScript_Kid::
	lock
	faceplayer
	msgbox VioletCity_TrainerSchool_Text_Youngster1, MSGBOX_DEFAULT
	closemessage
	release
	end

VioletCity_TrainerSchool_EventScript_Girl::
	lock
	faceplayer
	msgbox VioletCity_TrainerSchool_Text_Youngster2, MSGBOX_DEFAULT
	closemessage
	release
	end

VioletCity_TrainerSchool_EventScript_Twin::
	msgbox VioletCity_TrainerSchool_Text_Twin, MSGBOX_NPC
	end

VioletCity_TrainerSchool_EventScript_BlackBoard::
	lock
VioletCity_TrainerSchool_EventScript_ChooseLesson::
	message VioletCity_TrainerSchool_Text_Blackboard
	waitmessage
	multichoice 0, 0, MULTI_VIOLET_SCHOOL_BLACKBOARD, FALSE
	switch VAR_RESULT
	case 0, VioletCity_TrainerSchool_EventScript_CutLesson
	case 1, VioletCity_TrainerSchool_EventScript_RockSmashLesson
	case 2, VioletCity_TrainerSchool_EventScript_SurfLesson
	closemessage
	release
	end

VioletCity_TrainerSchool_EventScript_CutLesson::
	msgbox VioletCity_TrainerSchool_Text_CutLesson, MSGBOX_DEFAULT
	goto VioletCity_TrainerSchool_EventScript_ChooseLesson

VioletCity_TrainerSchool_EventScript_RockSmashLesson::
	msgbox VioletCity_TrainerSchool_Text_RockSmashLesson, MSGBOX_DEFAULT
	goto VioletCity_TrainerSchool_EventScript_ChooseLesson

VioletCity_TrainerSchool_EventScript_SurfLesson::
	msgbox VioletCity_TrainerSchool_Text_SurfLesson, MSGBOX_DEFAULT
	goto VioletCity_TrainerSchool_EventScript_ChooseLesson

VioletCity_TrainerSchool_Text_Twin:
	.string "I'm not a GBA kid, but I love\n"
	.string "playing POKéMON games!\p"
	.string "In the old games, you had to battle\n"
	.string "a lot of wild POKéMON to get enough\l"
	.string "EXP.\p"
	.string "But in newer games, the EXP. SHARE\n"
	.string "makes your POKéMON level up too fast.\p"
	.string "In this game, the EXP. SHARE is\n"
	.string "balanced to put your POKéMON at just\l"
	.string "the right level. Or slightly higher,\l"
	.string "depending on how many battles you do.\p"
	.string "If you want a traditional GEN 1-4\n"
	.string "experience, turn EXP. SHARE off.\l"
	.string "If you want a modern experience,\l"
	.string "turn EXP. SHARE ON.\p"
	.string "You choose how you want to play!$"

VioletCity_TrainerSchool_Text_EarlIntro:
	.string "EARL, I am!\p"
	.string "Wonderful are POKéMON, yes!\p"
	.string "Teach you I will to be a better\n"
	.string "trainer!$"

VioletCity_TrainerSchool_Text_Teacher:
	.string "Certain POKéMON start off weak and\n"
	.string "require much more EXP to become\l"
	.string "strong than others do.\p"
	.string "For example, LARVITAR is quite weak\n"
	.string "but will eventually become a\l"
	.string "mighty TYRANITAR, at the cost of\l"
	.string "much EXP.\p"
	.string "Only the most dedicated trainers\n"
	.string "should attempt to train such a\l"
	.string "POKéMON.$"

VioletCity_TrainerSchool_Text_Youngster1:
	.string "POKéMON previously thought to\n"
	.string "only evolve through trade can\p"
	.string "evolve with a LINKING CORD.\n"
	.string "Use it on MACHOKE, GRAVELER,\p"
	.string "KADABRA or HAUNTER like a stone.\p"
	.string "Items like the METAL COAT work\n"
	.string "the same way on the POKéMON that\p"
	.string "evolve when traded holding them.$"

VioletCity_TrainerSchool_Text_GameboyKid1:
	.string "Notable POKéMON available in an\n"
	.string "area can be seen in the overworld!\p"
	.string "But make sure to check routes\n"
	.string "at DAY and NIGHT!$"

VioletCity_TrainerSchool_Text_GameboyKid2:
	.string "BERRIES in the JOHTO region are\n"
	.string "good for healing and making BALLS.\p"
	.string "BERRIES in KANTO are good for\n"
	.string "reducing a POKéMON's stats.\p"
	.string "The DOJO in KANTO helps POKéMON\n"
	.string "perfect individual stats.$"

VioletCity_TrainerSchool_Text_Youngster2:
	.string "Be aware that your opponents\n"
	.string "now use teams with better type\l"
	.string "coverage, so expect a much\l"
	.string "more challenging journey ahead.$"

VioletCity_TrainerSchool_Text_Blackboard:
	.string "The blackboard shows three\n"
	.string "obstacles. Which one?$"

VioletCity_TrainerSchool_Text_CutLesson:
	.string "A small tree blocks the path.\n"
	.string "CUT chops it down.\p"
	.string "In JOHTO, CUT works once you earn\n"
	.string "the HIVE BADGE in AZALEA TOWN.$"

VioletCity_TrainerSchool_Text_RockSmashLesson:
	.string "A cracked rock blocks the path.\n"
	.string "ROCK SMASH breaks it.\p"
	.string "In JOHTO, ROCK SMASH works once you\n"
	.string "earn the ZEPHYR BADGE in VIOLET CITY.$"

VioletCity_TrainerSchool_Text_SurfLesson:
	.string "Water blocks the path.\n"
	.string "SURF carries you across.\p"
	.string "In JOHTO, SURF works once you earn\n"
	.string "the FOG BADGE in ECRUTEAK CITY.$"

VioletCity_TrainerSchool_Text_Notebook3:
	.string "People who catch and use\n"
	.string "POKéMON in battle are POKéMON\n"
	.string "trainers.\p"
	.string "They are expected to visit\n"
	.string "POKéMON GYMS and defeat other\n"
	.string "trainers.\p"
	.string "The next page is… Blank!\p"
	.string "Boy: E-he-he…\p"
	.string "I haven't written anymore…$"

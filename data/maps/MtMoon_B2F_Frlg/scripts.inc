MtMoon_B2F_Frlg_MapScripts::
	map_script MAP_SCRIPT_ON_TRANSITION, MtMoon_B2F_OnTransition
	map_script MAP_SCRIPT_ON_RESUME, MtMoon_B2F_OnResume
	.byte 0

@ Continue runs ON_RESUME but not ON_TRANSITION. A save made in here with chase progress in
@ Miguel's var is split here, before his trigger or his battle can read or overwrite it.
MtMoon_B2F_OnResume::
	call ViridianForest_EventScript_SplitPichuChaseFromMtMoon
	end

MtMoon_B2F_OnTransition::
	call ViridianForest_EventScript_SplitPichuChaseFromMtMoon
	call_if_set FLAG_GOT_DOME_FOSSIL, MtMoon_B2F_EventScript_HideDomeFossil
	call_if_unset FLAG_GOT_DOME_FOSSIL, MtMoon_B2F_EventScript_ShowDomeFossil
	call_if_set FLAG_GOT_HELIX_FOSSIL, MtMoon_B2F_EventScript_HideHelixFossil
	call_if_unset FLAG_GOT_HELIX_FOSSIL, MtMoon_B2F_EventScript_ShowHelixFossil
	end

MtMoon_B2F_EventScript_ShowDomeFossil::
	clearflag FLAG_HIDE_DOME_FOSSIL
	return

MtMoon_B2F_EventScript_HideDomeFossil::
	setflag FLAG_HIDE_DOME_FOSSIL
	return

MtMoon_B2F_EventScript_ShowHelixFossil::
	clearflag FLAG_HIDE_HELIX_FOSSIL
	return

MtMoon_B2F_EventScript_HideHelixFossil::
	setflag FLAG_HIDE_HELIX_FOSSIL
	return

MtMoon_B2F_EventScript_MiguelTrigger::
	lockall
	applymovement LOCALID_MIGUEL, Common_Movement_WalkInPlaceFasterRight
	waitmovement 0
	call MtMoon_B2F_EventScript_BattleMiguel
	releaseall
	end

MtMoon_B2F_EventScript_Miguel::
	lock
	faceplayer
	goto_if_unset FLAG_GOT_DOME_FOSSIL, MtMoon_B2F_EventScript_MiguelNotDone
	goto_if_unset FLAG_GOT_HELIX_FOSSIL, MtMoon_B2F_EventScript_MiguelNotDone
	goto MtMoon_B2F_EventScript_MiguelFossilPicked
	end

MtMoon_B2F_EventScript_MiguelNotDone::
	goto_if_defeated TRAINER_SUPER_NERD_MIGUEL, MtMoon_B2F_EventScript_MiguelGoPickFossil
	call MtMoon_B2F_EventScript_BattleMiguel
	release
	end

MtMoon_B2F_EventScript_BattleMiguel::
	textcolor NPC_TEXT_COLOR_MALE
	message MtMoon_B2F_Text_MiguelIntro
	waitmessage
	playbgm MUS_RG_ENCOUNTER_GYM_LEADER, 0
	waitbuttonpress
	setvar VAR_LAST_TALKED, LOCALID_MIGUEL
	trainerbattle_no_intro TRAINER_SUPER_NERD_MIGUEL, MtMoon_B2F_Text_MiguelDefeat
	setvar VAR_MAP_SCENE_MT_MOON_B2F, 1
	msgbox MtMoon_B2F_Text_WellEachTakeAFossil
	return

MtMoon_B2F_EventScript_MiguelFossilPicked::
	msgbox MtMoon_B2F_Text_LabOnCinnabarRegeneratesFossils
	release
	end

MtMoon_B2F_EventScript_MiguelGoPickFossil::
	msgbox MtMoon_B2F_Text_WellEachTakeAFossil
	release
	end

MtMoon_B2F_EventScript_DomeFossil::
	lock
	faceplayer
	goto_if_set FLAG_GOT_DOME_FOSSIL, MtMoon_B2F_EventScript_AlreadyTookThisFossil
	msgbox MtMoon_B2F_Text_YouWantDomeFossil, MSGBOX_YESNO
	goto_if_eq VAR_RESULT, NO, MtMoon_B2F_EventScript_DontTakeFossil
	giveitem ITEM_DOME_FOSSIL
	goto_if_eq VAR_RESULT, FALSE, MtMoon_B2F_EventScript_NoRoomForFossil
	removeobject LOCALID_DOME_FOSSIL
	setflag FLAG_GOT_DOME_FOSSIL
	setflag FLAG_GOT_FOSSIL_FROM_MT_MOON
	release
	end

MtMoon_B2F_EventScript_HelixFossil::
	lock
	faceplayer
	goto_if_set FLAG_GOT_HELIX_FOSSIL, MtMoon_B2F_EventScript_AlreadyTookThisFossil
	msgbox MtMoon_B2F_Text_YouWantHelixFossil, MSGBOX_YESNO
	goto_if_eq VAR_RESULT, NO, MtMoon_B2F_EventScript_DontTakeFossil
	giveitem ITEM_HELIX_FOSSIL
	goto_if_eq VAR_RESULT, FALSE, MtMoon_B2F_EventScript_NoRoomForFossil
	removeobject LOCALID_HELIX_FOSSIL
	setflag FLAG_GOT_HELIX_FOSSIL
	setflag FLAG_GOT_FOSSIL_FROM_MT_MOON
	release
	end

MtMoon_B2F_EventScript_AlreadyTookThisFossil::
	release
	end

MtMoon_B2F_EventScript_DontTakeFossil::
	release
	end

MtMoon_B2F_EventScript_NoRoomForFossil::
	msgbox gText_TooBadBagIsFull
	release
	end

MtMoon_B2F_EventScript_Grunt1::
	trainerbattle_single TRAINER_TEAM_ROCKET_GRUNT, MtMoon_B2F_Text_Grunt1Intro, MtMoon_B2F_Text_Grunt1Defeat
	msgbox MtMoon_B2F_Text_Grunt1PostBattle, MSGBOX_AUTOCLOSE
	end

MtMoon_B2F_EventScript_Grunt2::
	trainerbattle_single TRAINER_TEAM_ROCKET_GRUNT_2, MtMoon_B2F_Text_Grunt2Intro, MtMoon_B2F_Text_Grunt2Defeat
	msgbox MtMoon_B2F_Text_Grunt2PostBattle, MSGBOX_AUTOCLOSE
	end

MtMoon_B2F_EventScript_Grunt3::
	trainerbattle_single TRAINER_TEAM_ROCKET_GRUNT_3, MtMoon_B2F_Text_Grunt3Intro, MtMoon_B2F_Text_Grunt3Defeat
	msgbox MtMoon_B2F_Text_Grunt3PostBattle, MSGBOX_AUTOCLOSE
	end

MtMoon_B2F_EventScript_Grunt4::
	trainerbattle_single TRAINER_TEAM_ROCKET_GRUNT_4, MtMoon_B2F_Text_Grunt4Intro, MtMoon_B2F_Text_Grunt4Defeat
	msgbox MtMoon_B2F_Text_Grunt4PostBattle, MSGBOX_AUTOCLOSE
	end

MtMoon_B2F_Text_MiguelIntro::
	.string "Hey, stop!\p"
	.string "I found these fossils!\n"
	.string "They're both mine!$"

MtMoon_B2F_Text_MiguelDefeat::
	.string "Okay!\n"
	.string "I'll share!$"

MtMoon_B2F_Text_WellEachTakeAFossil::
	.string "Go ahead and take the fossils!\n"
	.string "I don't even want them anymore.$"

MtMoon_B2F_Text_LabOnCinnabarRegeneratesFossils::
	.string "Far away, on CINNABAR ISLAND,\n"
	.string "there's a POKéMON LAB.\p"
	.string "They do research on regenerating\n"
	.string "fossils.$"

MtMoon_B2F_Text_Grunt1Intro::
	.string "We, TEAM ROCKET, shall find the\n"
	.string "fossils!\p"
	.string "Reviving POKéMON from them will\n"
	.string "earn us huge riches!$"

MtMoon_B2F_Text_Grunt1Defeat::
	.string "Urgh!\n"
	.string "Now I'm mad!$"

MtMoon_B2F_Text_Grunt1PostBattle::
	.string "You made me mad!\n"
	.string "TEAM ROCKET will blacklist you!$"

MtMoon_B2F_Text_Grunt2Intro::
	.string "We, TEAM ROCKET, are POKéMON\n"
	.string "gangsters!\l"
	.string "We strike fear with our strength!$"

MtMoon_B2F_Text_Grunt2Defeat::
	.string "I blew it!$"

MtMoon_B2F_Text_Grunt2PostBattle::
	.string "Darn it all!\n"
	.string "My associates won't stand for this!$"

MtMoon_B2F_Text_Grunt3Intro::
	.string "We're pulling a big job here!\n"
	.string "Get lost, kid!$"

MtMoon_B2F_Text_Grunt3Defeat::
	.string "So, you are good…$"

MtMoon_B2F_Text_Grunt3PostBattle::
	.string "If you find a fossil, give it to me\n"
	.string "and scram!$"

MtMoon_B2F_Text_Grunt4Intro::
	.string "Little kids shouldn't be messing\n"
	.string "around with grown-ups!\p"
	.string "It could be bad news!$"

MtMoon_B2F_Text_Grunt4Defeat::
	.string "I'm steamed!$"

MtMoon_B2F_Text_Grunt4PostBattle::
	.string "POKéMON lived here long before\n"
	.string "people came.$"

MtMoon_B2F_Text_YouWantDomeFossil::
	.string "Do you want the DOME FOSSIL?$"

MtMoon_B2F_Text_YouWantHelixFossil::
	.string "Do you want the HELIX FOSSIL?$"

MtMoon_B2F_Text_ObtainedHelixFossil::
	.string "Obtained the HELIX FOSSIL!$"

MtMoon_B2F_Text_ObtainedDomeFossil::
	.string "Obtained the DOME FOSSIL!$"


MtMoon_B2F_EventScript_JessieJames::
	lock
	faceplayer
	msgbox MtMoon_B2F_Text_JessieJamesMotto, MSGBOX_DEFAULT
	trainerbattle_two_trainers TRAINER_ROCKET_JESSIE, MtMoon_B2F_Text_JessieDefeat, TRAINER_ROCKET_JAMES, MtMoon_B2F_Text_JamesDefeat
	msgbox MtMoon_B2F_Text_JessieJamesBlastOff, MSGBOX_AUTOCLOSE
	setflag FLAG_HIDE_JESSIE_JAMES_MT_MOON
	removeobject LOCALID_MTMOON_B2F_JESSIE
	removeobject LOCALID_MTMOON_B2F_JAMES
	removeobject LOCALID_MTMOON_B2F_MEOWTH
	release
	end

MtMoon_B2F_Text_JessieJamesMotto:
	.string "Prepare for trouble… and make it\n"
	.string "double!\p"
	.string "It's TEAM ROCKET! Hand over your\n"
	.string "POKéMON, you little twerp!$"

MtMoon_B2F_Text_JessieDefeat:
	.string "JESSIE: How dare you!$"

MtMoon_B2F_Text_JamesDefeat:
	.string "JAMES: It's not fair!$"

MtMoon_B2F_Text_JessieJamesBlastOff:
	.string "MEOWTH: We're blasting off\n"
	.string "agaaain!$"

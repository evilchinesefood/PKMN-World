@ Habitat surveys: a ranger in Petalburg Woods, Ilex Forest and Viridian Forest checks three local
@ species against the Pokedex caught flags. Forest completion and the two rewards have separate flags,
@ so a reward that does not fit stays claimable from any ranger.

HabitatSurvey_EventScript_PetalburgRanger::
	lock
	faceplayer
	bufferstring STR_VAR_2, HabitatSurvey_Text_PetalburgName
	goto_if_set FLAG_HABITAT_SURVEY_PETALBURG, HabitatSurvey_EventScript_AlreadyOnFile
	msgbox HabitatSurvey_Text_PetalburgIntro, MSGBOX_DEFAULT
	setvar VAR_0x8009, 0
	bufferspeciesname STR_VAR_1, SPECIES_WURMPLE
	getcaughtmon SPECIES_WURMPLE
	call HabitatSurvey_EventScript_ReportSpecies
	bufferspeciesname STR_VAR_1, SPECIES_SHROOMISH
	getcaughtmon SPECIES_SHROOMISH
	call HabitatSurvey_EventScript_ReportSpecies
	bufferspeciesname STR_VAR_1, SPECIES_POOCHYENA
	getcaughtmon SPECIES_POOCHYENA
	call HabitatSurvey_EventScript_ReportSpecies
	goto_if_ne VAR_0x8009, 3, HabitatSurvey_EventScript_StillMissing
	setflag FLAG_HABITAT_SURVEY_PETALBURG
	goto HabitatSurvey_EventScript_Completed
	end

HabitatSurvey_EventScript_IlexRanger::
	lock
	faceplayer
	bufferstring STR_VAR_2, HabitatSurvey_Text_IlexName
	goto_if_set FLAG_HABITAT_SURVEY_ILEX, HabitatSurvey_EventScript_AlreadyOnFile
	msgbox HabitatSurvey_Text_IlexIntro, MSGBOX_DEFAULT
	setvar VAR_0x8009, 0
	bufferspeciesname STR_VAR_1, SPECIES_CATERPIE
	getcaughtmon SPECIES_CATERPIE
	call HabitatSurvey_EventScript_ReportSpecies
	bufferspeciesname STR_VAR_1, SPECIES_PARAS
	getcaughtmon SPECIES_PARAS
	call HabitatSurvey_EventScript_ReportSpecies
	bufferspeciesname STR_VAR_1, SPECIES_ODDISH
	getcaughtmon SPECIES_ODDISH
	call HabitatSurvey_EventScript_ReportSpecies
	goto_if_ne VAR_0x8009, 3, HabitatSurvey_EventScript_StillMissing
	setflag FLAG_HABITAT_SURVEY_ILEX
	goto HabitatSurvey_EventScript_Completed
	end

HabitatSurvey_EventScript_ViridianRanger::
	lock
	faceplayer
	bufferstring STR_VAR_2, HabitatSurvey_Text_ViridianName
	goto_if_set FLAG_HABITAT_SURVEY_VIRIDIAN, HabitatSurvey_EventScript_AlreadyOnFile
	msgbox HabitatSurvey_Text_ViridianIntro, MSGBOX_DEFAULT
	setvar VAR_0x8009, 0
	bufferspeciesname STR_VAR_1, SPECIES_CATERPIE
	getcaughtmon SPECIES_CATERPIE
	call HabitatSurvey_EventScript_ReportSpecies
	bufferspeciesname STR_VAR_1, SPECIES_WEEDLE
	getcaughtmon SPECIES_WEEDLE
	call HabitatSurvey_EventScript_ReportSpecies
	bufferspeciesname STR_VAR_1, SPECIES_KAKUNA
	getcaughtmon SPECIES_KAKUNA
	call HabitatSurvey_EventScript_ReportSpecies
	goto_if_ne VAR_0x8009, 3, HabitatSurvey_EventScript_StillMissing
	setflag FLAG_HABITAT_SURVEY_VIRIDIAN
	goto HabitatSurvey_EventScript_Completed
	end

HabitatSurvey_EventScript_ReportSpecies:
	goto_if_eq VAR_RESULT, FALSE, HabitatSurvey_EventScript_ReportMissing
	addvar VAR_0x8009, 1
	msgbox HabitatSurvey_Text_SpeciesRecorded, MSGBOX_DEFAULT
	return

HabitatSurvey_EventScript_ReportMissing:
	msgbox HabitatSurvey_Text_SpeciesMissing, MSGBOX_DEFAULT
	return

HabitatSurvey_EventScript_StillMissing:
	msgbox HabitatSurvey_Text_ComeBackWhenCaught, MSGBOX_DEFAULT
	goto HabitatSurvey_EventScript_Rewards
	end

HabitatSurvey_EventScript_Completed:
	playfanfare MUS_LEVEL_UP
	message HabitatSurvey_Text_SurveyComplete
	waitmessage
	waitfanfare
	waitbuttonpress
	goto HabitatSurvey_EventScript_Rewards
	end

HabitatSurvey_EventScript_AlreadyOnFile:
	msgbox HabitatSurvey_Text_AlreadyOnFile, MSGBOX_DEFAULT
	goto HabitatSurvey_EventScript_Rewards
	end

@ VAR_0x800A counts finished forests. STR_VAR_2 names a finished one for the first-survey reward.
HabitatSurvey_EventScript_Rewards:
	setvar VAR_0x800A, 0
	call_if_set FLAG_HABITAT_SURVEY_VIRIDIAN, HabitatSurvey_EventScript_CountViridian
	call_if_set FLAG_HABITAT_SURVEY_ILEX, HabitatSurvey_EventScript_CountIlex
	call_if_set FLAG_HABITAT_SURVEY_PETALBURG, HabitatSurvey_EventScript_CountPetalburg
	goto_if_eq VAR_0x800A, 0, HabitatSurvey_EventScript_End
	goto_if_set FLAG_HABITAT_SURVEY_GREAT_BALL, HabitatSurvey_EventScript_AllForestsReward
	msgbox HabitatSurvey_Text_FirstSurveyReward, MSGBOX_DEFAULT
	giveitem ITEM_GREAT_BALL
	goto_if_eq VAR_RESULT, FALSE, HabitatSurvey_EventScript_BagFull
	setflag FLAG_HABITAT_SURVEY_GREAT_BALL
HabitatSurvey_EventScript_AllForestsReward:
	goto_if_set FLAG_HABITAT_SURVEY_PRETTY_FLOWERS, HabitatSurvey_EventScript_AllDone
	goto_if_ne VAR_0x800A, 3, HabitatSurvey_EventScript_Progress
	msgbox HabitatSurvey_Text_AllSurveysReward, MSGBOX_DEFAULT
	givedecoration DECOR_PRETTY_FLOWERS
	goto_if_eq VAR_RESULT, FALSE, HabitatSurvey_EventScript_NoDecorRoom
	setflag FLAG_HABITAT_SURVEY_PRETTY_FLOWERS
	release
	end

HabitatSurvey_EventScript_CountPetalburg:
	addvar VAR_0x800A, 1
	bufferstring STR_VAR_2, HabitatSurvey_Text_PetalburgName
	return

HabitatSurvey_EventScript_CountIlex:
	addvar VAR_0x800A, 1
	bufferstring STR_VAR_2, HabitatSurvey_Text_IlexName
	return

HabitatSurvey_EventScript_CountViridian:
	addvar VAR_0x800A, 1
	bufferstring STR_VAR_2, HabitatSurvey_Text_ViridianName
	return

HabitatSurvey_EventScript_BagFull:
	msgbox HabitatSurvey_Text_BagFull, MSGBOX_DEFAULT
	release
	end

HabitatSurvey_EventScript_NoDecorRoom:
	msgbox HabitatSurvey_Text_NoDecorRoom, MSGBOX_DEFAULT
	release
	end

HabitatSurvey_EventScript_Progress:
	buffernumberstring STR_VAR_1, VAR_0x800A
	msgbox HabitatSurvey_Text_Progress, MSGBOX_DEFAULT
	release
	end

HabitatSurvey_EventScript_AllDone:
	msgbox HabitatSurvey_Text_AllDone, MSGBOX_DEFAULT
	release
	end

HabitatSurvey_EventScript_End:
	release
	end

HabitatSurvey_Text_PetalburgName:
	.string "Petalburg Woods$"

HabitatSurvey_Text_IlexName:
	.string "Ilex Forest$"

HabitatSurvey_Text_ViridianName:
	.string "Viridian Forest$"

HabitatSurvey_Text_PetalburgIntro:
	.string "I'm a ranger with the habitat\n"
	.string "survey of Petalburg Woods.\p"
	.string "Help me document three ordinary\n"
	.string "Pokémon that live here:\l"
	.string "Wurmple, Shroomish and Poochyena.\p"
	.string "A catch from anywhere counts.\n"
	.string "Let me check your Pokédex.$"

HabitatSurvey_Text_IlexIntro:
	.string "I'm a ranger with the habitat\n"
	.string "survey of Ilex Forest.\p"
	.string "Help me document three ordinary\n"
	.string "Pokémon that live here:\l"
	.string "Caterpie, Paras and Oddish.\p"
	.string "A catch from anywhere counts.\n"
	.string "Let me check your Pokédex.$"

HabitatSurvey_Text_ViridianIntro:
	.string "I'm a ranger with the habitat\n"
	.string "survey of Viridian Forest.\p"
	.string "Help me document three ordinary\n"
	.string "Pokémon that live here:\l"
	.string "Caterpie, Weedle and Kakuna.\p"
	.string "A catch from anywhere counts.\n"
	.string "Let me check your Pokédex.$"

HabitatSurvey_Text_SpeciesRecorded:
	.string "{STR_VAR_1}: caught and on record.$"

HabitatSurvey_Text_SpeciesMissing:
	.string "{STR_VAR_1}: still missing.$"

HabitatSurvey_Text_ComeBackWhenCaught:
	.string "Catch the missing Pokémon and come\n"
	.string "see me again. There's no rush.$"

HabitatSurvey_Text_SurveyComplete:
	.string "That's all three! The survey of\n"
	.string "{STR_VAR_2} is complete.$"

HabitatSurvey_Text_AlreadyOnFile:
	.string "Your survey of {STR_VAR_2}\n"
	.string "is already on file. Thank you!$"

HabitatSurvey_Text_FirstSurveyReward:
	.string "Our records show you finished the\n"
	.string "survey of {STR_VAR_2}.\p"
	.string "Every helper gets a thank-you gift\n"
	.string "for a first survey.$"

HabitatSurvey_Text_BagFull:
	.string "Your Bag has no room for it.\p"
	.string "I'll hold on to it. Any ranger on\n"
	.string "the survey can hand it over later.$"

HabitatSurvey_Text_AllSurveysReward:
	.string "Petalburg Woods, Ilex Forest and\n"
	.string "Viridian Forest are all documented!\p"
	.string "Please take this for your\n"
	.string "Secret Base.$"

HabitatSurvey_Text_NoDecorRoom:
	.string "You have no room to store another\n"
	.string "plant.\p"
	.string "I'll hold on to it. Any ranger on\n"
	.string "the survey can hand it over later.$"

HabitatSurvey_Text_Progress:
	.string "Forest surveys finished: {STR_VAR_1} of 3.\p"
	.string "Rangers are also waiting in\n"
	.string "Petalburg Woods, Ilex Forest and\l"
	.string "Viridian Forest.$"

HabitatSurvey_Text_AllDone:
	.string "All three forest surveys are done\n"
	.string "and your gifts are claimed.\p"
	.string "Thank you for your help!$"

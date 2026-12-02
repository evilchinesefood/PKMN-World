TwoIsland_CapeBrink_House_Frlg_MapScripts::
	.byte 0

@ See move_tutors.inc

TwoIsland_CapeBrink_House_EventScript_Scroll::
	lockall
	msgbox TwoIsland_CapeBrink_House_Text_Scroll
	setvar VAR_0x8004, SCOPE_VIEW_ULTIMATE_SCROLL
	special OpenScopeView
	delay 20
	waitbuttonpress
	special CloseScopeView
	closemessage
	releaseall
	end

TwoIsland_CapeBrink_House_Text_Scroll::
	.string "A scroll of the three ultimate moves.\p"
	.string "FRENZY PLANT for VENUSAUR.\n"
	.string "BLAST BURN for CHARIZARD.\l"
	.string "HYDRO CANNON for BLASTOISE.\p"
	.string "The POKéMON must lead the party and\n"
	.string "trust its TRAINER completely.\p"
	.string "A leaf, a flame and a drop are inked\n"
	.string "in as each move is passed on.$"


Text_UltimateMoveThatMon::
	.string "I perfected the ultimate move of\n"
	.string "its type…\p"
	.string "But will no one take it for\n"
	.string "future use?\p"
	.string "…Hm? Hmmm!\p"
	.string "Y-you…\n"
	.string "Th-that {STR_VAR_1}…$"

Text_JustMistaken::
	.string "…No…\n"
	.string "I was just mistaken.$"

Text_AllowMeToTeachMonUltimateMove::
	.string "Oh! This is the one!\n"
	.string "This is the POKéMON!\p"
	.string "This {STR_VAR_1} is worthy of\n"
	.string "learning my ultimate move!\p"
	.string "Will you allow it?\p"
	.string "Will you allow your {STR_VAR_1} to\n"
	.string "learn my {STR_VAR_2}?$"

Text_YouRejectIt::
	.string "Gaah! You reject it?\n"
	.string "No, I won't be dissuaded!$"

Text_LetMeConferUltimateMove::
	.string "You will allow it?\p"
	.string "Then, let me confer my ultimate\n"
	.string "{STR_VAR_2} on your {STR_VAR_1}.\p"
	.string "Ggggrah-awooo!$"

Text_TaughtMove::
	.string "Gasp, gasp, gasp…\p"
	.string "I didn't think I could teach that\n"
	.string "move while I still lived…$"

Text_MakeBestUseOfMove::
	.string "I implore you to make the best\n"
	.string "use of that move and gain power!$"

Text_PassedOnEverythingIKnow::
	.string "Gasp, gasp, gasp…\p"
	.string "I have no regrets now.\n"
	.string "I've passed on everything I know.\p"
	.string "Now I can live out my life knowing\n"
	.string "my work is done.$"

PacifidlogTown_House5_MapScripts::
	.byte 0

PacifidlogTown_House5_EventScript_MirageIslandWatcher::
	lock
	faceplayer
	specialvar VAR_RESULT, IsMirageIslandPresent
	goto_if_eq VAR_RESULT, TRUE, PacifidlogTown_House5_EventScript_MirageIslandPresent
	msgbox PacifidlogTown_House5_Text_CantSeeMirageIslandToday, MSGBOX_DEFAULT
	release
	end

PacifidlogTown_House5_EventScript_MirageIslandPresent::
	msgbox PacifidlogTown_House5_Text_CanSeeMirageIslandToday, MSGBOX_DEFAULT
	release
	end

PacifidlogTown_House5_EventScript_Gentleman::
	msgbox PacifidlogTown_House5_Text_MirageIslandAppearDependingOnWeather, MSGBOX_NPC
	end

@ The telescope shows what Route 130 holds today. It asks the same question as the watcher and the route.
PacifidlogTown_House5_EventScript_Telescope::
	lockall
	msgbox PacifidlogTown_House5_Text_TelescopeAimedAtRoute130
	setvar VAR_0x8004, SCOPE_VIEW_SEA
	specialvar VAR_RESULT, IsMirageIslandPresent
	call_if_eq VAR_RESULT, TRUE, PacifidlogTown_House5_EventScript_TelescopeShowsIsland
	special OpenScopeView
	delay 20
	waitbuttonpress
	special CloseScopeView
	specialvar VAR_RESULT, IsMirageIslandPresent
	goto_if_eq VAR_RESULT, TRUE, PacifidlogTown_House5_EventScript_TelescopeSawIsland
	msgbox PacifidlogTown_House5_Text_TelescopeOnlySea
	closemessage
	releaseall
	end

PacifidlogTown_House5_EventScript_TelescopeShowsIsland::
	setvar VAR_0x8004, SCOPE_VIEW_MIRAGE_ISLAND
	return

PacifidlogTown_House5_EventScript_TelescopeSawIsland::
	msgbox PacifidlogTown_House5_Text_TelescopeIsland
	closemessage
	releaseall
	end

PacifidlogTown_House5_Text_TelescopeAimedAtRoute130:
	.string "A telescope aimed east,\n"
	.string "across ROUTE 130.$"

PacifidlogTown_House5_Text_TelescopeOnlySea:
	.string "Nothing but open sea today.$"

PacifidlogTown_House5_Text_TelescopeIsland:
	.string "An island shimmers in the haze!\n"
	.string "MIRAGE ISLAND is out there today.$"

PacifidlogTown_House5_Text_CantSeeMirageIslandToday:
	.string "I can't see MIRAGE ISLAND today…$"

PacifidlogTown_House5_Text_CanSeeMirageIslandToday:
	.string "Oh! Oh my!\n"
	.string "I can see MIRAGE ISLAND today!$"

PacifidlogTown_House5_Text_MirageIslandAppearDependingOnWeather:
	.string "MIRAGE ISLAND…\p"
	.string "It must become visible and invisible\n"
	.string "depending on the weather conditions\l"
	.string "that make mirages appear.\p"
	.string "Or is it really appearing and\n"
	.string "disappearing?$"


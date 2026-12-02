DesertUnderpass_MapScripts::
	map_script MAP_SCRIPT_ON_TRANSITION, DesertUnderpass_OnTransition
	.byte 0

DesertUnderpass_OnTransition:
	setflag FLAG_LANDMARK_DESERT_UNDERPASS
	call DesertUnderpass_EventScript_SetFossilGfx
	end

@ The fossil that survived the MIRAGE TOWER collapse is the one the player did not take.
DesertUnderpass_EventScript_SetFossilGfx::
	setvar VAR_OBJ_GFX_ID_0, OBJ_EVENT_GFX_FOSSIL
	goto_if_set FLAG_CHOSE_ROOT_FOSSIL, DesertUnderpass_EventScript_SetClawFossilGfx
	goto_if_set FLAG_CHOSE_CLAW_FOSSIL, DesertUnderpass_EventScript_SetRootFossilGfx
	return

DesertUnderpass_EventScript_SetClawFossilGfx::
	setvar VAR_OBJ_GFX_ID_0, OBJ_EVENT_GFX_CLAW_FOSSIL
	return

DesertUnderpass_EventScript_SetRootFossilGfx::
	setvar VAR_OBJ_GFX_ID_0, OBJ_EVENT_GFX_ROOT_FOSSIL
	return

DesertUnderpass_EventScript_Fossil::
	lock
	faceplayer
	goto_if_set FLAG_CHOSE_ROOT_FOSSIL, DesertUnderpass_EventScript_GiveClawFossil
	goto_if_set FLAG_CHOSE_CLAW_FOSSIL, DesertUnderpass_EventScript_GiveRootFossil
	release
	end

DesertUnderpass_EventScript_GiveClawFossil::
	giveitem ITEM_CLAW_FOSSIL
	goto_if_eq VAR_RESULT, FALSE, Common_EventScript_ShowBagIsFull
	removeobject LOCALID_UNDERPASS_FOSSIL
	release
	end

DesertUnderpass_EventScript_GiveRootFossil::
	giveitem ITEM_ROOT_FOSSIL
	goto_if_eq VAR_RESULT, FALSE, Common_EventScript_ShowBagIsFull
	removeobject LOCALID_UNDERPASS_FOSSIL
	release
	end

@ Unused
DesertUnderpass_Text_FoundRootFossil::
	.string "{PLAYER} found the ROOT FOSSIL.$"

@ Unused
DesertUnderpass_Text_FoundClawFossil::
	.string "{PLAYER} found the CLAW FOSSIL.$"


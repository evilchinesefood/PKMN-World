EventScript_UseSurf::
	checkfieldmove FIELD_MOVE_SURF
	goto_if_eq VAR_RESULT, PARTY_SIZE, EventScript_EndUseSurf
	bufferpartymonnick STR_VAR_1, VAR_RESULT
	setfieldeffectargument 0, VAR_RESULT
	lockall
	msgbox gText_WantToUseSurf, MSGBOX_YESNO
	goto_if_eq VAR_RESULT, NO, EventScript_ReleaseUseSurf
	msgbox gText_PlayerUsedSurf, MSGBOX_DEFAULT
	dofieldeffect FLDEFF_USE_SURF
EventScript_ReleaseUseSurf::
	releaseall
EventScript_EndUseSurf::
	end

@ The refusal belongs to the tile, not to the party: pokefirered, where the fast-water maps and
@ this line come from, prints it with no party check. The check this file used to carry compared
@ checkfieldmove's PARTY SLOT against FALSE, which is slot 0, so the one party it silenced was the
@ ordinary one -- a Surf user leading -- and pressing A at the sea did nothing at all.
EventScript_CurrentTooFast::
	lockall
	playse SE_SELECT
	msgbox Text_CurrentTooFast
	releaseall
	end

IcePath_B2F_MapScripts::
	map_script MAP_SCRIPT_ON_LOAD, IcePath_B2F_OnLoad
	.byte 0

IcePath_B2F_OnLoad:
	goto_if_unset FLAG_ICE_PATH_BOULDER_1_DROPPED, IcePath_B2F_CheckBoulder2
	setmetatile 13, 12, METATILE_IcePath_FrozenBoulder, TRUE
IcePath_B2F_CheckBoulder2:
	goto_if_unset FLAG_ICE_PATH_BOULDER_2_DROPPED, IcePath_B2F_CheckBoulder3
	setmetatile 12, 17, METATILE_IcePath_FrozenBoulder, TRUE
IcePath_B2F_CheckBoulder3:
	goto_if_unset FLAG_ICE_PATH_BOULDER_3_DROPPED, IcePath_B2F_CheckBoulder4
	setmetatile 18, 7, METATILE_IcePath_FrozenBoulder, TRUE
IcePath_B2F_CheckBoulder4:
	goto_if_unset FLAG_ICE_PATH_BOULDER_4_DROPPED, IcePath_B2F_End
	setmetatile 19, 18, METATILE_IcePath_FrozenBoulder, TRUE
IcePath_B2F_End:
	end

IcePath_B2F_EventScript_Item_FullHeal::
	finditem ITEM_FULL_HEAL
	end

IcePath_B2F_EventScript_Item_MaxPotion::
	finditem ITEM_MAX_POTION
	end

IcePath_B2F_EventScript_Item_Carbos::
	finditem ITEM_CARBOS
	end

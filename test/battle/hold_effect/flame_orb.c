#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Flame Orb inflicts burn at the end of the turn only on an eligible holder")
{
    enum Species species;
    u32 status;
    PARAMETRIZE { species = SPECIES_WOBBUFFET; status = STATUS1_NONE; }
    PARAMETRIZE { species = SPECIES_CHARMANDER; status = STATUS1_NONE; }
    PARAMETRIZE { species = SPECIES_WOBBUFFET; status = STATUS1_PARALYSIS; }

    GIVEN {
        PLAYER(species) { Item(ITEM_FLAME_ORB); Status1(status); }
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN {}
    } SCENE {
        if (species == SPECIES_WOBBUFFET && !status)
            STATUS_ICON(player, burn: TRUE);
        NOT HP_BAR(player);
    } THEN {
        EXPECT_EQ(player->item, ITEM_FLAME_ORB);
        if (species == SPECIES_WOBBUFFET && !status)
            EXPECT(player->status1 & STATUS1_BURN);
        else
            EXPECT_EQ(player->status1, status);
    }
}

SINGLE_BATTLE_TEST("Safeguard has no effect on Flame Orb or Toxic Orb")
{
    enum Item item;

    PARAMETRIZE { item = ITEM_FLAME_ORB; }
    PARAMETRIZE { item = ITEM_TOXIC_ORB; }

    GIVEN {
        ASSUME(gItemsInfo[ITEM_FLAME_ORB].holdEffect == HOLD_EFFECT_FLAME_ORB);
        ASSUME(gItemsInfo[ITEM_TOXIC_ORB].holdEffect == HOLD_EFFECT_TOXIC_ORB);
        PLAYER(SPECIES_WOBBUFFET) { Item(item); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_SAFEGUARD); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SAFEGUARD, player);
        if (item == ITEM_FLAME_ORB) {
            ANIMATION(ANIM_TYPE_STATUS, B_ANIM_STATUS_BRN, player);
            STATUS_ICON(player, burn: TRUE);
        } else {
            ANIMATION(ANIM_TYPE_STATUS, B_ANIM_STATUS_PSN, player);
            STATUS_ICON(player, badPoison: TRUE);
        }
    }
}

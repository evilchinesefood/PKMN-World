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

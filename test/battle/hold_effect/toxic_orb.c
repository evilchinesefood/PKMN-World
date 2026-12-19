#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Toxic Orb inflicts bad poison at the end of the turn only on an eligible holder")
{
    enum Species species;
    u32 status;
    PARAMETRIZE { species = SPECIES_WOBBUFFET; status = STATUS1_NONE; }
    PARAMETRIZE { species = SPECIES_EKANS; status = STATUS1_NONE; }
    PARAMETRIZE { species = SPECIES_WOBBUFFET; status = STATUS1_PARALYSIS; }

    GIVEN {
        PLAYER(species) { Item(ITEM_TOXIC_ORB); Status1(status); }
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN {}
    } SCENE {
        if (species == SPECIES_WOBBUFFET && !status)
            STATUS_ICON(player, badPoison: TRUE);
        NOT HP_BAR(player);
    } THEN {
        EXPECT_EQ(player->item, ITEM_TOXIC_ORB);
        if (species == SPECIES_WOBBUFFET && !status)
            EXPECT(player->status1 & STATUS1_TOXIC_POISON);
        else
            EXPECT_EQ(player->status1, status);
    }
}

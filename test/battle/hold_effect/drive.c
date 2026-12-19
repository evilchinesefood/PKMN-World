#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("A Drive cannot be stolen from Genesect but can be stolen from an unrelated holder")
{
    enum Item item;
    PARAMETRIZE { item = ITEM_DOUSE_DRIVE; }
    PARAMETRIZE { item = ITEM_SHOCK_DRIVE; }
    PARAMETRIZE { item = ITEM_BURN_DRIVE; }
    PARAMETRIZE { item = ITEM_CHILL_DRIVE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_GENESECT) { Item(item); }
        OPPONENT(SPECIES_WYNAUT) { Item(item); }
    } WHEN {
        TURN { MOVE(player, MOVE_THIEF); }
        TURN { SWITCH(opponent, 1); MOVE(player, MOVE_THIEF); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_THIEF, player);
        HP_BAR(opponent);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_THIEF, player);
        HP_BAR(opponent);
    } THEN {
        EXPECT_EQ(player->item, item);
        EXPECT_EQ(opponent->item, ITEM_NONE);
        EXPECT_EQ(GetMonData(&gParties[B_TRAINER_OPPONENT_A][0], MON_DATA_HELD_ITEM), item);
    }
}

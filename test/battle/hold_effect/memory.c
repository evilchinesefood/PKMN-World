#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("A Memory cannot be stolen from Silvally but can be stolen from an unrelated holder")
{
    enum Item item;
    PARAMETRIZE { item = ITEM_WATER_MEMORY; }
    PARAMETRIZE { item = ITEM_GRASS_MEMORY; }
    PARAMETRIZE { item = ITEM_FLYING_MEMORY; }
    PARAMETRIZE { item = ITEM_GHOST_MEMORY; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_SILVALLY) { Item(item); }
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

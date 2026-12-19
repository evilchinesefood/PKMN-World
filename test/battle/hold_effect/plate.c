#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("A Plate cannot be stolen from Arceus but can be stolen from an unrelated holder")
{
    enum Item item;
    PARAMETRIZE { item = ITEM_SPLASH_PLATE; }
    PARAMETRIZE { item = ITEM_MEADOW_PLATE; }
    PARAMETRIZE { item = ITEM_SKY_PLATE; }
    PARAMETRIZE { item = ITEM_SPOOKY_PLATE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_ARCEUS) { Item(item); }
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

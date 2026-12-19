#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Shell Smash changes five stages and White Herb resets only its drops")
{
    enum Item item;
    PARAMETRIZE { item = ITEM_NONE; }
    PARAMETRIZE { item = ITEM_WHITE_HERB; }

    GIVEN {
        PLAYER(SPECIES_CLOYSTER) { Item(item); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_SHELL_SMASH); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SHELL_SMASH, player);
    } THEN {
        EXPECT_EQ(player->statStages[STAT_ATK], DEFAULT_STAT_STAGE + 2);
        EXPECT_EQ(player->statStages[STAT_SPATK], DEFAULT_STAT_STAGE + 2);
        EXPECT_EQ(player->statStages[STAT_SPEED], DEFAULT_STAT_STAGE + 2);
        EXPECT_EQ(player->statStages[STAT_DEF], DEFAULT_STAT_STAGE - (item == ITEM_NONE));
        EXPECT_EQ(player->statStages[STAT_SPDEF], DEFAULT_STAT_STAGE - (item == ITEM_NONE));
        EXPECT_EQ(player->item, ITEM_NONE);
    }
}

#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Amulet Coin and Luck Incense double prize money once, even with Embargo and a switch")
{
    enum Item first, second;
    PARAMETRIZE { first = ITEM_NONE; second = ITEM_NONE; }
    PARAMETRIZE { first = ITEM_AMULET_COIN; second = ITEM_NONE; }
    PARAMETRIZE { first = ITEM_NONE; second = ITEM_LUCK_INCENSE; }
    PARAMETRIZE { first = ITEM_AMULET_COIN; second = ITEM_LUCK_INCENSE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Item(first); }
        PLAYER(SPECIES_WYNAUT) { Item(second); }
        OPPONENT(SPECIES_WOBBUFFET) { Item(ITEM_AMULET_COIN); }
    } WHEN {
        TURN { MOVE(opponent, MOVE_EMBARGO); }
        TURN { SWITCH(player, 1); MOVE(opponent, MOVE_EMBARGO); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_EMBARGO, opponent);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_EMBARGO, opponent);
    } THEN {
        EXPECT_EQ((u32)gBattleStruct->moneyMultiplier, first == ITEM_NONE && second == ITEM_NONE ? 1 : 2);
    }
}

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

SINGLE_BATTLE_TEST("Amulet Coin doubles prize money even if it enters under Embargo or Magic Room")
{
    enum Move move;
    PARAMETRIZE { move = MOVE_EMBARGO; }
    PARAMETRIZE { move = MOVE_MAGIC_ROOM; }

    GIVEN {
        ASSUME(gItemsInfo[ITEM_AMULET_COIN].holdEffect == HOLD_EFFECT_DOUBLE_PRIZE);
        ASSUME(GetMoveEffect(MOVE_BATON_PASS) == EFFECT_BATON_PASS);
        PLAYER(SPECIES_WOBBUFFET) { Speed(1); }
        PLAYER(SPECIES_WYNAUT) { Speed(1); Item(ITEM_AMULET_COIN); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(2); }
    } WHEN {
        TURN { MOVE(opponent, move); MOVE(player, MOVE_BATON_PASS); SEND_OUT(player, 1); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, opponent);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_BATON_PASS, player);
    } THEN {
        EXPECT_EQ((u32)gBattleStruct->moneyMultiplier, 2);
    }
}

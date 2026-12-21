#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Happy Hour doubles prize money once, stacks with Amulet Coin, and does nothing for a foe")
{
    enum Item item;
    u32 uses, multiplier;
    bool32 foe;

    PARAMETRIZE { foe = FALSE; uses = 0; item = ITEM_NONE; multiplier = 1; }
    PARAMETRIZE { foe = FALSE; uses = 1; item = ITEM_NONE; multiplier = 2; }
    PARAMETRIZE { foe = FALSE; uses = 2; item = ITEM_NONE; multiplier = 2; }
    PARAMETRIZE { foe = FALSE; uses = 1; item = ITEM_AMULET_COIN; multiplier = 4; }
    PARAMETRIZE { foe = TRUE; uses = 1; item = ITEM_NONE; multiplier = 1; }

    GIVEN {
        ASSUME(GetMoveEffect(MOVE_HAPPY_HOUR) == EFFECT_HAPPY_HOUR);
        PLAYER(SPECIES_WOBBUFFET) { Item(item); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN {}
        for (u32 j = 0; j < uses; j++) {
            if (foe)
                TURN { MOVE(opponent, MOVE_HAPPY_HOUR); }
            else
                TURN { MOVE(player, MOVE_HAPPY_HOUR); }
        }
    } SCENE {
        for (u32 j = 0; j < uses; j++) {
            if (foe)
                ANIMATION(ANIM_TYPE_MOVE, MOVE_HAPPY_HOUR, opponent);
            else
                ANIMATION(ANIM_TYPE_MOVE, MOVE_HAPPY_HOUR, player);
        }
    } THEN {
        EXPECT_EQ((u32)gBattleStruct->moneyMultiplier, multiplier);
    }
}

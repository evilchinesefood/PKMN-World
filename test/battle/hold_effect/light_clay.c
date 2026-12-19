#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Light Clay extends only the holder's Reflect, Light Screen and Aurora Veil to eight turns")
{
    enum Item item;
    PARAMETRIZE { item = ITEM_NONE; }
    PARAMETRIZE { item = ITEM_LIGHT_CLAY; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Item(item); }
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(player, MOVE_REFLECT); MOVE(opponent, MOVE_REFLECT); }
        TURN { MOVE(player, MOVE_LIGHT_SCREEN); }
        TURN { MOVE(opponent, MOVE_SNOWSCAPE); }
        TURN { MOVE(player, MOVE_AURORA_VEIL); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_REFLECT, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_LIGHT_SCREEN, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_AURORA_VEIL, player);
    } THEN {
        u32 duration = item == ITEM_LIGHT_CLAY ? 8 : 5;
        EXPECT_EQ(gSideTimers[B_SIDE_PLAYER].reflectTimerTotal, duration);
        EXPECT_EQ(gSideTimers[B_SIDE_PLAYER].reflectTimer, duration - 4);
        EXPECT_EQ(gSideTimers[B_SIDE_PLAYER].lightscreenTimerTotal, duration);
        EXPECT_EQ(gSideTimers[B_SIDE_PLAYER].lightscreenTimer, duration - 3);
        EXPECT_EQ(gSideTimers[B_SIDE_PLAYER].auroraVeilTimerTotal, duration);
        EXPECT_EQ(gSideTimers[B_SIDE_PLAYER].auroraVeilTimer, duration - 1);
        EXPECT_EQ(gSideTimers[B_SIDE_OPPONENT].reflectTimer, 1);
    }
}

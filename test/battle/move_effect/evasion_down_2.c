#include "global.h"
#include "test/battle.h"

DOUBLE_BATTLE_TEST("Sweet Scent lowers both foes' evasion by 2 stages (Gen 6+)")
{
    GIVEN {
        ASSUME(B_UPDATED_MOVE_DATA >= GEN_6);
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(playerLeft, MOVE_SWEET_SCENT); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SWEET_SCENT, playerLeft);
    } THEN {
        EXPECT_EQ(opponentLeft->statStages[STAT_EVASION], DEFAULT_STAT_STAGE - 2);
        EXPECT_EQ(opponentRight->statStages[STAT_EVASION], DEFAULT_STAT_STAGE - 2);
        EXPECT_EQ(playerRight->statStages[STAT_EVASION], DEFAULT_STAT_STAGE);
    }
}

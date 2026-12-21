#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_TOPSY_TURVY) == EFFECT_TOPSY_TURVY);
}


SINGLE_BATTLE_TEST("Topsy-Turvy turns the target's boosts into drops and its drops into boosts")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, MOVE_SHELL_SMASH); }
        TURN { MOVE(player, MOVE_TOPSY_TURVY); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_TOPSY_TURVY, player);
        MESSAGE("All stat changes on the opposing Wobbuffet were inverted!");
    } THEN {
        EXPECT_EQ(opponent->statStages[STAT_ATK], DEFAULT_STAT_STAGE - 2);
        EXPECT_EQ(opponent->statStages[STAT_DEF], DEFAULT_STAT_STAGE + 1);
        EXPECT_EQ(opponent->statStages[STAT_SPEED], DEFAULT_STAT_STAGE - 2);
        EXPECT_EQ(opponent->statStages[STAT_SPATK], DEFAULT_STAT_STAGE - 2);
        EXPECT_EQ(opponent->statStages[STAT_SPDEF], DEFAULT_STAT_STAGE + 1);
        EXPECT_EQ(opponent->statStages[STAT_ACC], DEFAULT_STAT_STAGE);
    }
}

SINGLE_BATTLE_TEST("Topsy-Turvy works if only accuracy or evasion changed and fails if nothing did")
{
    enum Move playerMove, opponentMove;
    s32 accuracy, evasion;

    PARAMETRIZE { playerMove = MOVE_CELEBRATE; opponentMove = MOVE_CELEBRATE; accuracy = 0; evasion = 0; }
    PARAMETRIZE { playerMove = MOVE_SAND_ATTACK; opponentMove = MOVE_CELEBRATE; accuracy = 1; evasion = 0; }
    PARAMETRIZE { playerMove = MOVE_CELEBRATE; opponentMove = MOVE_DOUBLE_TEAM; accuracy = 0; evasion = -1; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, playerMove); MOVE(opponent, opponentMove); }
        TURN { MOVE(player, MOVE_TOPSY_TURVY); }
    } SCENE {
        if (accuracy == 0 && evasion == 0) {
            NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_TOPSY_TURVY, player);
            MESSAGE("But it failed!");
        } else {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_TOPSY_TURVY, player);
        }
    } THEN {
        EXPECT_EQ(opponent->statStages[STAT_ACC], DEFAULT_STAT_STAGE + accuracy);
        EXPECT_EQ(opponent->statStages[STAT_EVASION], DEFAULT_STAT_STAGE + evasion);
    }
}

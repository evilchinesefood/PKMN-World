#include "global.h"
#include "test/battle.h"

DOUBLE_BATTLE_TEST("Snipe Shot bypasses Follow Me, Rage Powder and Storm Drain")
{
    enum Move redirect;
    PARAMETRIZE { redirect = MOVE_CELEBRATE; }
    PARAMETRIZE { redirect = MOVE_FOLLOW_ME; }
    PARAMETRIZE { redirect = MOVE_RAGE_POWDER; }

    GIVEN {
        ASSUME(GetMoveEffect(MOVE_SNIPE_SHOT) == EFFECT_SNIPE_SHOT);
        PLAYER(SPECIES_INTELEON);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_GASTRODON_EAST) { Ability(ABILITY_STORM_DRAIN); }
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(opponentLeft, redirect); MOVE(playerLeft, MOVE_SNIPE_SHOT, target: opponentRight); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, redirect, opponentLeft);
        NOT ABILITY_POPUP(opponentLeft, ABILITY_STORM_DRAIN);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SNIPE_SHOT, playerLeft);
        HP_BAR(opponentRight);
    } THEN {
        EXPECT_EQ(opponentLeft->hp, opponentLeft->maxHP);
        EXPECT_EQ(opponentLeft->statStages[STAT_SPATK], DEFAULT_STAT_STAGE);
    }
}

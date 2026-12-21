#include "global.h"
#include "test/battle.h"

DOUBLE_BATTLE_TEST("Telepathy blocks damaging moves from an ally only, except from Mold Breaker")
{
    enum Ability telepathyAbility, allyAbility;
    PARAMETRIZE { telepathyAbility = ABILITY_TELEPATHY;  allyAbility = ABILITY_HYPER_CUTTER; }
    PARAMETRIZE { telepathyAbility = ABILITY_SHADOW_TAG; allyAbility = ABILITY_HYPER_CUTTER; }
    PARAMETRIZE { telepathyAbility = ABILITY_TELEPATHY;  allyAbility = ABILITY_MOLD_BREAKER; }
    GIVEN {
        ASSUME(GetMoveTarget(MOVE_EARTHQUAKE) == TARGET_FOES_AND_ALLY);
        PLAYER(SPECIES_PINSIR) { Ability(allyAbility); }
        PLAYER(SPECIES_WOBBUFFET) { Ability(telepathyAbility); }
        OPPONENT(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(playerLeft, MOVE_EARTHQUAKE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_EARTHQUAKE, playerLeft);
    } THEN {
        EXPECT_LT(opponentLeft->hp, opponentLeft->maxHP);
        EXPECT_LT(opponentRight->hp, opponentRight->maxHP);
        if (telepathyAbility == ABILITY_TELEPATHY && allyAbility != ABILITY_MOLD_BREAKER)
            EXPECT_EQ(playerRight->hp, playerRight->maxHP);
        else
            EXPECT_LT(playerRight->hp, playerRight->maxHP);
    }
}

DOUBLE_BATTLE_TEST("Telepathy does not block an opponent's spread move or an ally's status move")
{
    GIVEN {
        ASSUME(GetMoveTarget(MOVE_EARTHQUAKE) == TARGET_FOES_AND_ALLY);
        ASSUME(GetMoveEffect(MOVE_CONFUSE_RAY) == EFFECT_CONFUSE);
        PLAYER(SPECIES_WYNAUT);
        PLAYER(SPECIES_WOBBUFFET) { Ability(ABILITY_TELEPATHY); }
        OPPONENT(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(playerLeft, MOVE_CONFUSE_RAY, target: playerRight); MOVE(opponentLeft, MOVE_EARTHQUAKE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_CONFUSE_RAY, playerLeft);
        MESSAGE("Wobbuffet became confused!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_EARTHQUAKE, opponentLeft);
        HP_BAR(playerRight);
    }
}

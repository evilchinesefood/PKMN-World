#include "global.h"
#include "test/battle.h"

DOUBLE_BATTLE_TEST("Propeller Tail bypasses both move and ability redirection")
{
    enum Move redirect;
    PARAMETRIZE { redirect = MOVE_CELEBRATE; }
    PARAMETRIZE { redirect = MOVE_FOLLOW_ME; }
    PARAMETRIZE { redirect = MOVE_RAGE_POWDER; }

    GIVEN {
        PLAYER(SPECIES_BARRASKEWDA) { Ability(ABILITY_PROPELLER_TAIL); }
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_RAICHU) { Ability(ABILITY_LIGHTNING_ROD); }
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(opponentLeft, redirect); MOVE(playerLeft, MOVE_THUNDER_SHOCK, target: opponentRight); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, redirect, opponentLeft);
        NOT ABILITY_POPUP(opponentLeft, ABILITY_LIGHTNING_ROD);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_THUNDER_SHOCK, playerLeft);
        HP_BAR(opponentRight);
    } THEN {
        EXPECT_EQ(opponentLeft->hp, opponentLeft->maxHP);
        EXPECT_EQ(opponentLeft->statStages[STAT_SPATK], DEFAULT_STAT_STAGE);
    }
}

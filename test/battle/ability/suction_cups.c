#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Suction Cups does not stop Roar or Dragon Tail from a Mold Breaker user")
{
    enum Move move;
    enum Ability ability;
    PARAMETRIZE { move = MOVE_ROAR;        ability = ABILITY_HYPER_CUTTER; }
    PARAMETRIZE { move = MOVE_ROAR;        ability = ABILITY_MOLD_BREAKER; }
    PARAMETRIZE { move = MOVE_DRAGON_TAIL; ability = ABILITY_HYPER_CUTTER; }
    PARAMETRIZE { move = MOVE_DRAGON_TAIL; ability = ABILITY_MOLD_BREAKER; }
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_ROAR) == EFFECT_ROAR);
        ASSUME(GetMoveEffect(MOVE_DRAGON_TAIL) == EFFECT_HIT_SWITCH_TARGET);
        PLAYER(SPECIES_PINSIR) { Ability(ability); }
        OPPONENT(SPECIES_OCTILLERY) { Ability(ABILITY_SUCTION_CUPS); }
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(player, move); }
    } SCENE {
        if (ability == ABILITY_MOLD_BREAKER) {
            ANIMATION(ANIM_TYPE_MOVE, move, player);
            NOT ABILITY_POPUP(opponent, ABILITY_SUCTION_CUPS);
            MESSAGE("The opposing Wynaut was dragged out!");
        } else {
            ABILITY_POPUP(opponent, ABILITY_SUCTION_CUPS);
            NOT MESSAGE("The opposing Wynaut was dragged out!");
        }
    } THEN {
        EXPECT_EQ(opponent->species, ability == ABILITY_MOLD_BREAKER ? SPECIES_WYNAUT : SPECIES_OCTILLERY);
    }
}

SINGLE_BATTLE_TEST("Suction Cups does not stop its user from switching or using U-turn")
{
    bool32 uTurn;
    PARAMETRIZE { uTurn = FALSE; }
    PARAMETRIZE { uTurn = TRUE; }
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_U_TURN) == EFFECT_HIT_ESCAPE);
        PLAYER(SPECIES_OCTILLERY) { Ability(ABILITY_SUCTION_CUPS); }
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_PIDGEY);
    } WHEN {
        if (uTurn)
            TURN { MOVE(player, MOVE_U_TURN); SEND_OUT(player, 1); }
        else
            TURN { SWITCH(player, 1); }
    } SCENE {
        NOT ABILITY_POPUP(player, ABILITY_SUCTION_CUPS);
        SEND_IN_MESSAGE("Wynaut");
    }
}

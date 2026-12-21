#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Vital Spirit prevents sleep")
{
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_SPORE) == EFFECT_NON_VOLATILE_STATUS);
        ASSUME(GetMoveNonVolatileStatus(MOVE_SPORE) == MOVE_EFFECT_SLEEP);
        PLAYER(SPECIES_MANKEY) { Ability(ABILITY_VITAL_SPIRIT); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, MOVE_SPORE); }
    } SCENE {
        ABILITY_POPUP(player, ABILITY_VITAL_SPIRIT);
        MESSAGE("Mankey made it ineffective!");
        NONE_OF {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_SPORE, opponent);
            ANIMATION(ANIM_TYPE_STATUS, B_ANIM_STATUS_SLP, player);
            STATUS_ICON(player, sleep: TRUE);
        }
    }
}

SINGLE_BATTLE_TEST("Vital Spirit makes the user's Rest fail and blocks sleep from Yawn")
{
    enum Move move;
    enum Ability ability;
    PARAMETRIZE { move = MOVE_REST; ability = ABILITY_VITAL_SPIRIT; }
    PARAMETRIZE { move = MOVE_REST; ability = ABILITY_ANGER_POINT; }
    PARAMETRIZE { move = MOVE_YAWN; ability = ABILITY_VITAL_SPIRIT; }
    PARAMETRIZE { move = MOVE_YAWN; ability = ABILITY_ANGER_POINT; }
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_REST) == EFFECT_REST);
        ASSUME(GetMoveEffect(MOVE_YAWN) == EFFECT_YAWN);
        PLAYER(SPECIES_MANKEY) { Ability(ability); HP(1); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        if (move == MOVE_REST)
            TURN { MOVE(player, MOVE_REST); }
        else
            TURN { MOVE(opponent, MOVE_YAWN); }
        TURN {}
    } SCENE {
        if (ability == ABILITY_VITAL_SPIRIT)
            NOT STATUS_ICON(player, sleep: TRUE);
        else
            STATUS_ICON(player, sleep: TRUE);
    } THEN {
        if (ability == ABILITY_VITAL_SPIRIT)
            EXPECT_EQ(player->status1, STATUS1_NONE);
    }
}

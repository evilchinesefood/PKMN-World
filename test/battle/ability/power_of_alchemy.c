#include "global.h"
#include "test/battle.h"

DOUBLE_BATTLE_TEST("Power of Alchemy copies a fainted ally's Ability unless it can't be copied")
{
    enum Ability allyAbility;
    PARAMETRIZE { allyAbility = ABILITY_CLEAR_BODY; }
    PARAMETRIZE { allyAbility = ABILITY_WONDER_GUARD; }
    GIVEN {
        ASSUME(!gAbilitiesInfo[ABILITY_CLEAR_BODY].cantBeCopied);
        ASSUME(gAbilitiesInfo[ABILITY_WONDER_GUARD].cantBeCopied);
        ASSUME(GetMoveType(MOVE_SHADOW_CLAW) == TYPE_GHOST);
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_MUK_ALOLA) { Ability(ABILITY_POWER_OF_ALCHEMY); }
        OPPONENT(SPECIES_SHEDINJA) { Ability(allyAbility); HP(1); }
    } WHEN {
        TURN { MOVE(playerLeft, MOVE_SHADOW_CLAW, target: opponentRight); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SHADOW_CLAW, playerLeft);
        if (allyAbility == ABILITY_CLEAR_BODY)
            ABILITY_POPUP(opponentLeft, ABILITY_POWER_OF_ALCHEMY);
        else
            NOT ABILITY_POPUP(opponentLeft, ABILITY_POWER_OF_ALCHEMY);
    } THEN {
        EXPECT_EQ(opponentLeft->ability, allyAbility == ABILITY_CLEAR_BODY ? ABILITY_CLEAR_BODY : ABILITY_POWER_OF_ALCHEMY);
    }
}

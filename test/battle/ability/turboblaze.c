#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Turboblaze is announced on entry and lets moves ignore the target's Ability")
{
    enum Ability ability;
    PARAMETRIZE { ability = ABILITY_TURBOBLAZE; }
    PARAMETRIZE { ability = ABILITY_TELEPATHY; }
    GIVEN {
        ASSUME(gAbilitiesInfo[ABILITY_LEVITATE].breakable);
        ASSUME(GetMoveType(MOVE_EARTHQUAKE) == TYPE_GROUND);
        PLAYER(SPECIES_RESHIRAM) { Ability(ability); }
        OPPONENT(SPECIES_GASTLY) { Ability(ABILITY_LEVITATE); MaxHP(900); HP(900); }
    } WHEN {
        TURN { MOVE(player, MOVE_EARTHQUAKE); }
    } SCENE {
        if (ability == ABILITY_TURBOBLAZE) {
            ABILITY_POPUP(player, ABILITY_TURBOBLAZE);
            MESSAGE("Reshiram is radiating a blazing aura!");
            NOT ABILITY_POPUP(opponent, ABILITY_LEVITATE);
            ANIMATION(ANIM_TYPE_MOVE, MOVE_EARTHQUAKE, player);
            HP_BAR(opponent);
        } else {
            NONE_OF {
                ANIMATION(ANIM_TYPE_MOVE, MOVE_EARTHQUAKE, player);
                HP_BAR(opponent);
            }
            ABILITY_POPUP(opponent, ABILITY_LEVITATE);
        }
    }
}

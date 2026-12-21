#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Long Reach stops the user's moves from making contact")
{
    enum Ability ability;
    PARAMETRIZE { ability = ABILITY_OVERGROW; }
    PARAMETRIZE { ability = ABILITY_LONG_REACH; }
    GIVEN {
        ASSUME(MoveMakesContact(MOVE_SCRATCH));
        PLAYER(SPECIES_DECIDUEYE) { Ability(ability); }
        OPPONENT(SPECIES_CARVANHA) { Ability(ABILITY_ROUGH_SKIN); }
    } WHEN {
        TURN { MOVE(player, MOVE_SCRATCH); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        HP_BAR(opponent);
        if (ability == ABILITY_LONG_REACH) {
            NOT ABILITY_POPUP(opponent, ABILITY_ROUGH_SKIN);
        } else {
            ABILITY_POPUP(opponent, ABILITY_ROUGH_SKIN);
            HP_BAR(player);
        }
    }
}

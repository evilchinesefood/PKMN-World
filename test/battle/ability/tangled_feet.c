#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Tangled Feet halves the accuracy of incoming moves while the user is confused")
{
    enum Ability ability;
    bool32 confused;
    PARAMETRIZE { ability = ABILITY_TANGLED_FEET; confused = TRUE; }
    PARAMETRIZE { ability = ABILITY_TANGLED_FEET; confused = FALSE; }
    PARAMETRIZE { ability = ABILITY_KEEN_EYE;     confused = TRUE; }
    PASSES_RANDOMLY(ability == ABILITY_TANGLED_FEET && confused ? 50 : 100, 100, RNG_ACCURACY);
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_CONFUSE_RAY) == EFFECT_CONFUSE);
        ASSUME(GetMoveAccuracy(MOVE_CONFUSE_RAY) == 100);
        ASSUME(GetMoveAccuracy(MOVE_SCRATCH) == 100);
        PLAYER(SPECIES_WOBBUFFET) { Speed(1); }
        OPPONENT(SPECIES_PIDGEY) { Ability(ability); Speed(2); }
    } WHEN {
        if (confused)
            TURN { MOVE(player, MOVE_CONFUSE_RAY); MOVE(opponent, MOVE_CELEBRATE, WITH_RNG(RNG_CONFUSION, FALSE)); }
        TURN { MOVE(player, MOVE_SCRATCH); MOVE(opponent, MOVE_CELEBRATE, WITH_RNG(RNG_CONFUSION, FALSE)); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
    }
}

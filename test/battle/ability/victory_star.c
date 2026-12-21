#include "global.h"
#include "test/battle.h"

DOUBLE_BATTLE_TEST("Victory Star raises the accuracy of its user and allies by 10%, stacking")
{
    enum Ability userAbility, allyAbility;
    u32 accuracy;
    PARAMETRIZE { userAbility = ABILITY_TELEPATHY;    allyAbility = ABILITY_TELEPATHY;    accuracy = 75; }
    PARAMETRIZE { userAbility = ABILITY_VICTORY_STAR; allyAbility = ABILITY_TELEPATHY;    accuracy = 82; }
    PARAMETRIZE { userAbility = ABILITY_TELEPATHY;    allyAbility = ABILITY_VICTORY_STAR; accuracy = 82; }
    PARAMETRIZE { userAbility = ABILITY_VICTORY_STAR; allyAbility = ABILITY_VICTORY_STAR; accuracy = 90; }
    PARAMETRIZE { userAbility = ABILITY_MOLD_BREAKER; allyAbility = ABILITY_VICTORY_STAR; accuracy = 82; }
    PASSES_RANDOMLY(accuracy, 100, RNG_ACCURACY);
    GIVEN {
        ASSUME(GetMoveAccuracy(MOVE_IRON_TAIL) == 75);
        PLAYER(SPECIES_VICTINI) { Ability(userAbility); }
        PLAYER(SPECIES_VICTINI) { Ability(allyAbility); }
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(playerLeft, MOVE_IRON_TAIL, target: opponentLeft); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_IRON_TAIL, playerLeft);
    }
}

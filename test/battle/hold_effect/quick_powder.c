#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Quick Powder doubles Ditto's Speed without speeding up other species")
{
    u32 speed;
    enum Species species;
    PARAMETRIZE { speed = 199; species = SPECIES_DITTO; }
    PARAMETRIZE { speed = 201; species = SPECIES_DITTO; }
    PARAMETRIZE { speed = 199; species = SPECIES_WOBBUFFET; }

    GIVEN {
        PLAYER(species) { Speed(100); Item(ITEM_QUICK_POWDER); }
        OPPONENT(SPECIES_WYNAUT) { Speed(speed); }
    } WHEN {
        TURN { MOVE(player, MOVE_SCRATCH); }
    } SCENE {
        if (species == SPECIES_DITTO && speed == 199) {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
            ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, opponent);
        } else {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, opponent);
            ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        }
    }
}

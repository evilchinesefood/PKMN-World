#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Wide Lens multiplies the accuracy of moves by 1.1")
{
    enum Item item;
    PARAMETRIZE { item = ITEM_NONE; }
    PARAMETRIZE { item = ITEM_WIDE_LENS; }
    PASSES_RANDOMLY(item == ITEM_NONE ? 70 : 77, 100, RNG_ACCURACY);

    GIVEN {
        ASSUME(GetMoveAccuracy(MOVE_THUNDER) == 70);
        PLAYER(SPECIES_WOBBUFFET) { Item(item); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_THUNDER); }
    } SCENE {
        HP_BAR(opponent);
    }
}

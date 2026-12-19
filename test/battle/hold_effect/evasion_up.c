#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Bright Powder and Lax Incense lower incoming move accuracy by 10 percent")
{
    enum Item item;
    PARAMETRIZE { item = ITEM_NONE; }
    PARAMETRIZE { item = ITEM_BRIGHT_POWDER; }
    PARAMETRIZE { item = ITEM_LAX_INCENSE; }
    PASSES_RANDOMLY(item == ITEM_NONE ? 70 : 63, 100, RNG_ACCURACY);

    GIVEN {
        ASSUME(GetMoveAccuracy(MOVE_THUNDER) == 70);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET) { Item(item); }
    } WHEN {
        TURN { MOVE(player, MOVE_THUNDER); }
    } SCENE {
        HP_BAR(opponent);
    }
}

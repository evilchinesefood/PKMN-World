#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Loaded Dice leaves the fixed hit count of Double Kick and Triple Dive unchanged")
{
    enum Move move;
    PARAMETRIZE { move = MOVE_DOUBLE_KICK; }
    PARAMETRIZE { move = MOVE_TRIPLE_DIVE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Item(ITEM_LOADED_DICE); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, move); }
    } SCENE {
        HP_BAR(opponent);
        HP_BAR(opponent);
        if (move == MOVE_TRIPLE_DIVE)
            HP_BAR(opponent);
        NOT HP_BAR(opponent);
    }
}

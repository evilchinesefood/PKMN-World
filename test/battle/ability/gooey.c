#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Gooey lowers the Speed of attackers that make contact")
{
    enum Move move;
    PARAMETRIZE { move = MOVE_SCRATCH; }
    PARAMETRIZE { move = MOVE_SWIFT; }
    GIVEN {
        ASSUME(MoveMakesContact(MOVE_SCRATCH));
        ASSUME(!MoveMakesContact(MOVE_SWIFT));
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_GOODRA) { Ability(ABILITY_GOOEY); }
    } WHEN {
        TURN { MOVE(player, move); }
    } SCENE {
        HP_BAR(opponent);
        if (move == MOVE_SCRATCH) {
            ABILITY_POPUP(opponent, ABILITY_GOOEY);
            MESSAGE("Wobbuffet's Speed fell!");
        } else {
            NOT ABILITY_POPUP(opponent, ABILITY_GOOEY);
        }
    } THEN {
        EXPECT_EQ(player->statStages[STAT_SPEED], DEFAULT_STAT_STAGE - (move == MOVE_SCRATCH ? 1 : 0));
    }
}

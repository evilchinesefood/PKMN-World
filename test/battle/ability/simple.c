#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Simple doubles both positive and negative stat changes")
{
    GIVEN {
        PLAYER(SPECIES_BIBAREL) { Ability(ABILITY_SIMPLE); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_SWORDS_DANCE); MOVE(opponent, MOVE_LEER); }
    } THEN {
        EXPECT_EQ(player->statStages[STAT_ATK], DEFAULT_STAT_STAGE + 4);
        EXPECT_EQ(player->statStages[STAT_DEF], DEFAULT_STAT_STAGE - 2);
    }
}

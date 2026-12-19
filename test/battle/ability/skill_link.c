#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Skill Link leaves the fixed hit count of Double Kick and Triple Dive unchanged")
{
    enum Move move;
    PARAMETRIZE { move = MOVE_DOUBLE_KICK; }
    PARAMETRIZE { move = MOVE_TRIPLE_DIVE; }

    GIVEN {
        PLAYER(SPECIES_PIKIPEK) { Ability(ABILITY_SKILL_LINK); }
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

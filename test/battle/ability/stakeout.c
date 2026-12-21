#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Stakeout doubles damage against a target that switched in this turn", s16 switched, s16 normal)
{
    enum Ability ability;
    PARAMETRIZE { ability = ABILITY_STAKEOUT; }
    PARAMETRIZE { ability = ABILITY_ADAPTABILITY; }
    GIVEN {
        PLAYER(SPECIES_YUNGOOS) { Ability(ability); }
        OPPONENT(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { SWITCH(opponent, 1); MOVE(player, MOVE_KARATE_CHOP); }
        TURN { MOVE(player, MOVE_KARATE_CHOP); }
    } SCENE {
        HP_BAR(opponent, captureDamage: &results[i].switched);
        HP_BAR(opponent, captureDamage: &results[i].normal);
    } THEN {
        if (ability == ABILITY_STAKEOUT)
            EXPECT_MUL_EQ(results[i].normal, UQ_4_12(2.0), results[i].switched);
        else
            EXPECT_EQ(results[i].normal, results[i].switched);
    }
}

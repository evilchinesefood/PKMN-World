#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Technician boosts moves of up to 60 base power by 50%", s16 damage)
{
    enum Move move;
    enum Ability ability;
    PARAMETRIZE { move = MOVE_SCRATCH;   ability = ABILITY_LIMBER; }
    PARAMETRIZE { move = MOVE_SCRATCH;   ability = ABILITY_TECHNICIAN; }
    PARAMETRIZE { move = MOVE_SWIFT;     ability = ABILITY_LIMBER; }
    PARAMETRIZE { move = MOVE_SWIFT;     ability = ABILITY_TECHNICIAN; }
    PARAMETRIZE { move = MOVE_LOW_SWEEP; ability = ABILITY_LIMBER; }
    PARAMETRIZE { move = MOVE_LOW_SWEEP; ability = ABILITY_TECHNICIAN; }
    GIVEN {
        ASSUME(GetMovePower(MOVE_SCRATCH) == 40);
        ASSUME(GetMovePower(MOVE_SWIFT) == 60);
        ASSUME(GetMovePower(MOVE_LOW_SWEEP) == 65);
        PLAYER(SPECIES_PERSIAN) { Ability(ability); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, move); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, player);
        HP_BAR(opponent, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_MUL_EQ(results[0].damage, UQ_4_12(1.5), results[1].damage);
        EXPECT_MUL_EQ(results[2].damage, UQ_4_12(1.5), results[3].damage);
        EXPECT_EQ(results[4].damage, results[5].damage);
    }
}

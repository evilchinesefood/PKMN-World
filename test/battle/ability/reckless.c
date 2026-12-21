#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Reckless boosts recoil and crash moves by 20%", s16 damage)
{
    enum Move move;
    enum Ability ability;
    PARAMETRIZE { move = MOVE_DOUBLE_EDGE;    ability = ABILITY_LIMBER; }
    PARAMETRIZE { move = MOVE_DOUBLE_EDGE;    ability = ABILITY_RECKLESS; }
    PARAMETRIZE { move = MOVE_HIGH_JUMP_KICK; ability = ABILITY_LIMBER; }
    PARAMETRIZE { move = MOVE_HIGH_JUMP_KICK; ability = ABILITY_RECKLESS; }
    PARAMETRIZE { move = MOVE_SCRATCH;        ability = ABILITY_LIMBER; }
    PARAMETRIZE { move = MOVE_SCRATCH;        ability = ABILITY_RECKLESS; }
    PARAMETRIZE { move = MOVE_STRUGGLE;       ability = ABILITY_LIMBER; }
    PARAMETRIZE { move = MOVE_STRUGGLE;       ability = ABILITY_RECKLESS; }
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_DOUBLE_EDGE) == EFFECT_RECOIL);
        ASSUME(GetMoveEffect(MOVE_HIGH_JUMP_KICK) == EFFECT_RECOIL_IF_MISS);
        ASSUME(GetMoveEffect(MOVE_SCRATCH) == EFFECT_HIT);
        ASSUME(GetMoveEffect(MOVE_STRUGGLE) == EFFECT_STRUGGLE);
        PLAYER(SPECIES_HITMONLEE) { Ability(ability); }
        OPPONENT(SPECIES_WOBBUFFET) { MaxHP(900); HP(900); }
    } WHEN {
        TURN { MOVE(player, move); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, player);
        HP_BAR(opponent, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_MUL_EQ(results[0].damage, UQ_4_12(1.2), results[1].damage);
        EXPECT_MUL_EQ(results[2].damage, UQ_4_12(1.2), results[3].damage);
        EXPECT_EQ(results[4].damage, results[5].damage);
        EXPECT_EQ(results[6].damage, results[7].damage);
    }
}

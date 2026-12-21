#include "global.h"
#include "test/battle.h"

DOUBLE_BATTLE_TEST("Steely Spirit boosts the Steel-type moves of its user and allies by 50%, and stacks", s16 damage)
{
    enum Move move;
    enum Ability userAbility, allyAbility;
    PARAMETRIZE { move = MOVE_IRON_HEAD; userAbility = ABILITY_BATTLE_ARMOR;  allyAbility = ABILITY_BATTLE_ARMOR; }
    PARAMETRIZE { move = MOVE_IRON_HEAD; userAbility = ABILITY_STEELY_SPIRIT; allyAbility = ABILITY_BATTLE_ARMOR; }
    PARAMETRIZE { move = MOVE_IRON_HEAD; userAbility = ABILITY_BATTLE_ARMOR;  allyAbility = ABILITY_STEELY_SPIRIT; }
    PARAMETRIZE { move = MOVE_IRON_HEAD; userAbility = ABILITY_STEELY_SPIRIT; allyAbility = ABILITY_STEELY_SPIRIT; }
    PARAMETRIZE { move = MOVE_SCRATCH;      userAbility = ABILITY_BATTLE_ARMOR;  allyAbility = ABILITY_BATTLE_ARMOR; }
    PARAMETRIZE { move = MOVE_SCRATCH;      userAbility = ABILITY_STEELY_SPIRIT; allyAbility = ABILITY_STEELY_SPIRIT; }
    GIVEN {
        ASSUME(GetMoveType(MOVE_IRON_HEAD) == TYPE_STEEL);
        PLAYER(SPECIES_PERRSERKER) { Ability(userAbility); }
        PLAYER(SPECIES_PERRSERKER) { Ability(allyAbility); }
        OPPONENT(SPECIES_WOBBUFFET) { MaxHP(900); HP(900); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(playerLeft, move, target: opponentLeft); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, playerLeft);
        HP_BAR(opponentLeft, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_MUL_EQ(results[0].damage, UQ_4_12(1.5), results[1].damage);
        EXPECT_MUL_EQ(results[0].damage, UQ_4_12(1.5), results[2].damage);
        EXPECT_MUL_EQ(results[1].damage, UQ_4_12(1.5), results[3].damage); // 80, 120 and 180 power
        EXPECT_EQ(results[4].damage, results[5].damage);
    }
}

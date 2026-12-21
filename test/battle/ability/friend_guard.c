#include "global.h"
#include "test/battle.h"

DOUBLE_BATTLE_TEST("Friend Guard reduces the damage an ally takes by 25%, except from Mold Breaker", s16 damage)
{
    enum Ability allyAbility, atkAbility;
    PARAMETRIZE { allyAbility = ABILITY_CUTE_CHARM;   atkAbility = ABILITY_HYPER_CUTTER; }
    PARAMETRIZE { allyAbility = ABILITY_FRIEND_GUARD; atkAbility = ABILITY_HYPER_CUTTER; }
    PARAMETRIZE { allyAbility = ABILITY_FRIEND_GUARD; atkAbility = ABILITY_MOLD_BREAKER; }
    GIVEN {
        PLAYER(SPECIES_PINSIR) { Ability(atkAbility); }
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_CLEFAIRY) { Ability(allyAbility); }
    } WHEN {
        TURN { MOVE(playerLeft, MOVE_SCRATCH, target: opponentLeft); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, playerLeft);
        HP_BAR(opponentLeft, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_MUL_EQ(results[0].damage, UQ_4_12(0.75), results[1].damage);
        EXPECT_EQ(results[0].damage, results[2].damage);
    }
}

DOUBLE_BATTLE_TEST("Friend Guard does not reduce the damage its own user takes", s16 damage)
{
    enum Ability ability;
    PARAMETRIZE { ability = ABILITY_CUTE_CHARM; }
    PARAMETRIZE { ability = ABILITY_FRIEND_GUARD; }
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_CLEFAIRY) { Ability(ability); }
    } WHEN {
        TURN { MOVE(playerLeft, MOVE_SWIFT); }
    } SCENE {
        HP_BAR(opponentRight, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_EQ(results[0].damage, results[1].damage);
    }
}

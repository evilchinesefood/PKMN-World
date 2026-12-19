#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Facade doubles in power for poison and paralysis, and ignores the burn penalty from Gen 6", s16 damage)
{
    u32 status, gen;
    PARAMETRIZE { status = STATUS1_NONE; gen = GEN_6; }
    PARAMETRIZE { status = STATUS1_POISON; gen = GEN_6; }
    PARAMETRIZE { status = STATUS1_TOXIC_POISON; gen = GEN_6; }
    PARAMETRIZE { status = STATUS1_PARALYSIS; gen = GEN_6; }
    PARAMETRIZE { status = STATUS1_BURN; gen = GEN_5; }
    PARAMETRIZE { status = STATUS1_BURN; gen = GEN_6; }

    GIVEN {
        WITH_CONFIG(B_BURN_FACADE_DMG, gen);
        ASSUME(GetMovePower(MOVE_FACADE) == 70);
        PLAYER(SPECIES_WOBBUFFET) { Status1(status); Level(100); Attack(250); }
        OPPONENT(SPECIES_WOBBUFFET) { Defense(210); }
    } WHEN {
        TURN { MOVE(player, MOVE_FACADE, WITH_RNG(RNG_DAMAGE_MODIFIER, 0)); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FACADE, player);
        HP_BAR(opponent, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_EQ(results[0].damage, 72);
        EXPECT_EQ(results[1].damage, 142);
        EXPECT_EQ(results[2].damage, 142);
        EXPECT_EQ(results[3].damage, 142);
        EXPECT_EQ(results[4].damage, 71);
        EXPECT_EQ(results[5].damage, 142);
    }
}

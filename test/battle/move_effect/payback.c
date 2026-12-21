#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_PAYBACK) == EFFECT_PAYBACK);
}


SINGLE_BATTLE_TEST("Payback doubles its power only if the target already moved", s16 damage)
{
    u32 speed;

    PARAMETRIZE { speed = 3; }
    PARAMETRIZE { speed = 1; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(speed); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(2); }
    } WHEN {
        TURN { MOVE(player, MOVE_PAYBACK); MOVE(opponent, MOVE_CELEBRATE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_PAYBACK, player);
        HP_BAR(opponent, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_MUL_EQ(results[0].damage, Q_4_12(2.0), results[1].damage);
    }
}

SINGLE_BATTLE_TEST("Payback is not boosted against a target that switched in this turn (Gen 5+)", s16 damage)
{
    bool32 switches;

    PARAMETRIZE { switches = TRUE; }
    PARAMETRIZE { switches = FALSE; }

    GIVEN {
        ASSUME(B_PAYBACK_SWITCH_BOOST >= GEN_5);
        PLAYER(SPECIES_WOBBUFFET) { Speed(1); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(2); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(2); }
    } WHEN {
        if (switches)
            TURN { SWITCH(opponent, 1); MOVE(player, MOVE_PAYBACK); }
        else
            TURN { MOVE(player, MOVE_PAYBACK); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_PAYBACK, player);
        HP_BAR(opponent, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_MUL_EQ(results[0].damage, Q_4_12(2.0), results[1].damage);
    }
}

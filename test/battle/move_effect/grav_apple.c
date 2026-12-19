#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Grav Apple lowers Defense by one stage and gains 50 percent power in Gravity", s16 damage)
{
    bool32 gravity;
    PARAMETRIZE { gravity = FALSE; }
    PARAMETRIZE { gravity = TRUE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        if (gravity)
            TURN { MOVE(player, MOVE_GRAVITY); }
        TURN { MOVE(player, MOVE_GRAV_APPLE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_GRAV_APPLE, player);
        HP_BAR(opponent, captureDamage: &results[i].damage);
        MESSAGE("The opposing Wobbuffet's Defense fell!");
    } THEN {
        EXPECT_EQ(opponent->statStages[STAT_DEF], DEFAULT_STAT_STAGE - 1);
    } FINALLY {
        EXPECT_MUL_EQ(results[0].damage, UQ_4_12(1.5), results[1].damage);
    }
}

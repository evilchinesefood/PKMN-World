#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(MoveHasAdditionalEffectSelf(MOVE_BADDY_BAD, MOVE_EFFECT_REFLECT) == TRUE);
}

SINGLE_BATTLE_TEST("Baddy Bad sets up Reflect when it was succesful")
{
    bool32 moveSuccess;
    PARAMETRIZE { moveSuccess = FALSE; }
    PARAMETRIZE { moveSuccess = TRUE; }

    GIVEN {
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN {
            MOVE(opponent, MOVE_SAND_ATTACK);
            MOVE(player, MOVE_BADDY_BAD, hit: moveSuccess);
        }
    } SCENE {
        if (moveSuccess == TRUE) {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_BADDY_BAD, player);
            MESSAGE("Reflect made your team stronger against physical moves!");
        } else {
            NONE_OF {
                ANIMATION(ANIM_TYPE_MOVE, MOVE_BADDY_BAD, player);
                MESSAGE("Reflect made your team stronger against physical moves!");
            }
        }
    }
}

SINGLE_BATTLE_TEST("Baddy Bad damages the target without resetting an active Reflect")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_REFLECT); }
        TURN { MOVE(player, MOVE_BADDY_BAD); }
    } SCENE {
        MESSAGE("Reflect made your team stronger against physical moves!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_BADDY_BAD, player);
        HP_BAR(opponent);
        NOT MESSAGE("Reflect made your team stronger against physical moves!");
    } THEN {
        EXPECT_EQ(gSideTimers[B_SIDE_PLAYER].reflectTimer, 3);
    }
}

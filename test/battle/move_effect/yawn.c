#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Yawn puts the target to sleep after one more turn unless it leaves by Baton Pass")
{
    bool32 pass;
    PARAMETRIZE { pass = FALSE; }
    PARAMETRIZE { pass = TRUE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, MOVE_YAWN); }
        if (pass)
            TURN { MOVE(player, MOVE_BATON_PASS); SEND_OUT(player, 1); }
        else
            TURN {}
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_YAWN, opponent);
        if (pass) {
            SEND_IN_MESSAGE("Wynaut");
            NOT STATUS_ICON(player, sleep: TRUE);
        } else {
            STATUS_ICON(player, sleep: TRUE);
        }
    } THEN {
        EXPECT(!player->volatiles.yawn);
        EXPECT(!!(player->status1 & STATUS1_SLEEP) == !pass);
    }
}

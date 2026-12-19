#include "global.h"
#include "test/battle.h"
#include "battle_util.h"

SINGLE_BATTLE_TEST("Imprison blocks shared moves until the user leaves by Baton Pass")
{
    bool32 pass;
    PARAMETRIZE { pass = FALSE; }
    PARAMETRIZE { pass = TRUE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Moves(MOVE_IMPRISON, MOVE_SCRATCH, MOVE_BATON_PASS, MOVE_PROTECT); }
        PLAYER(SPECIES_WYNAUT) { Moves(MOVE_SCRATCH, MOVE_PROTECT, MOVE_CELEBRATE); }
        OPPONENT(SPECIES_WOBBUFFET) { Moves(MOVE_CELEBRATE, MOVE_SCRATCH, MOVE_PROTECT, MOVE_POUND); }
    } WHEN {
        TURN { MOVE(player, MOVE_IMPRISON); }
        if (pass) {
            TURN { MOVE(player, MOVE_BATON_PASS); SEND_OUT(player, 1); }
            TURN { MOVE(opponent, MOVE_SCRATCH); }
        }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_IMPRISON, player);
        if (pass) {
            SEND_IN_MESSAGE("Wynaut");
            ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, opponent);
            HP_BAR(player);
        }
    } THEN {
        enum BattlerId battler = GetBattlerAtPosition(B_POSITION_OPPONENT_LEFT);
        EXPECT(player->volatiles.imprison == !pass);
        EXPECT_EQ(CheckMoveLimitations(battler, 0, MOVE_LIMITATION_IMPRISON), pass ? 0 : (1 << 1) | (1 << 2));
    }
}

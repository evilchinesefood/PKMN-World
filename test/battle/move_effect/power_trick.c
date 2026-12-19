#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Baton Pass applies Power Trick to the recipient's full Attack and Defense")
{
    bool32 undo;
    PARAMETRIZE { undo = FALSE; }
    PARAMETRIZE { undo = TRUE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_TYRANITAR) { Attack(350); Defense(270); }
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(player, MOVE_POWER_TRICK); }
        TURN { MOVE(player, MOVE_BATON_PASS); SEND_OUT(player, 1); }
        if (undo)
            TURN { MOVE(player, MOVE_POWER_TRICK); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_POWER_TRICK, player);
        SEND_IN_MESSAGE("Tyranitar");
    } THEN {
        EXPECT_EQ(player->attack, undo ? 350 : 270);
        EXPECT_EQ(player->defense, undo ? 270 : 350);
        EXPECT(player->volatiles.powerTrick == !undo);
    }
}

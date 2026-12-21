#include "global.h"
#include "test/battle.h"

DOUBLE_BATTLE_TEST("Mat Block stops damaging moves but not status moves, and only on the user's first turn")
{
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_MAT_BLOCK) == EFFECT_MAT_BLOCK);
        PLAYER(SPECIES_GRENINJA) { Speed(4); }
        PLAYER(SPECIES_WOBBUFFET) { Speed(1); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(3); }
        OPPONENT(SPECIES_WYNAUT) { Speed(2); }
    } WHEN {
        TURN {
            MOVE(playerLeft, MOVE_MAT_BLOCK);
            MOVE(opponentLeft, MOVE_SCRATCH, target: playerRight);
            MOVE(opponentRight, MOVE_THUNDER_WAVE, target: playerRight);
        }
        TURN {
            MOVE(playerLeft, MOVE_MAT_BLOCK);
            MOVE(opponentLeft, MOVE_SCRATCH, target: playerRight);
        }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_MAT_BLOCK, playerLeft);
        NONE_OF {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, opponentLeft);
            HP_BAR(playerRight);
        }
        ANIMATION(ANIM_TYPE_MOVE, MOVE_THUNDER_WAVE, opponentRight);
        STATUS_ICON(playerRight, paralysis: TRUE);
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_MAT_BLOCK, playerLeft);
        MESSAGE("But it failed!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, opponentLeft);
        HP_BAR(playerRight);
    }
}

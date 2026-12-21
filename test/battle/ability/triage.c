#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Triage gives healing moves +3 priority")
{
    enum Move foeMove, move;
    bool32 first;
    PARAMETRIZE { move = MOVE_ABSORB;     foeMove = MOVE_EXTREME_SPEED; first = TRUE; }  // +3 against +2
    PARAMETRIZE { move = MOVE_ABSORB;     foeMove = MOVE_FAKE_OUT;      first = FALSE; } // +3 against +3, slower
    PARAMETRIZE { move = MOVE_RECOVER;    foeMove = MOVE_EXTREME_SPEED; first = TRUE; }
    PARAMETRIZE { move = MOVE_WATER_GUN;  foeMove = MOVE_SCRATCH;       first = FALSE; }
    GIVEN {
        ASSUME(IsHealingMove(MOVE_ABSORB));
        ASSUME(IsHealingMove(MOVE_RECOVER));
        ASSUME(!IsHealingMove(MOVE_WATER_GUN));
        ASSUME(GetMovePriority(MOVE_EXTREME_SPEED) == 2);
        ASSUME(GetMovePriority(MOVE_FAKE_OUT) == 3);
        PLAYER(SPECIES_COMFEY) { Ability(ABILITY_TRIAGE); Speed(1); HP(50); Item(ITEM_COVERT_CLOAK); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(2); }
    } WHEN {
        TURN { MOVE(player, move); MOVE(opponent, foeMove); }
    } SCENE {
        if (first) {
            ANIMATION(ANIM_TYPE_MOVE, move, player);
            ANIMATION(ANIM_TYPE_MOVE, foeMove, opponent);
        } else {
            ANIMATION(ANIM_TYPE_MOVE, foeMove, opponent);
            ANIMATION(ANIM_TYPE_MOVE, move, player);
        }
    }
}

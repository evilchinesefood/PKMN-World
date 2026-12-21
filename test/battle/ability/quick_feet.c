#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Quick Feet raises Speed by 50% while the user has any non-volatile status")
{
    u32 status1, foeSpeed;
    bool32 movesFirst;
    PARAMETRIZE { status1 = STATUS1_NONE;         foeSpeed = 101; movesFirst = FALSE; }
    PARAMETRIZE { status1 = STATUS1_POISON;       foeSpeed = 149; movesFirst = TRUE; }
    PARAMETRIZE { status1 = STATUS1_POISON;       foeSpeed = 151; movesFirst = FALSE; }
    PARAMETRIZE { status1 = STATUS1_TOXIC_POISON; foeSpeed = 149; movesFirst = TRUE; }
    PARAMETRIZE { status1 = STATUS1_BURN;         foeSpeed = 149; movesFirst = TRUE; }
    PARAMETRIZE { status1 = STATUS1_FROSTBITE;    foeSpeed = 149; movesFirst = TRUE; }
    PARAMETRIZE { status1 = STATUS1_PARALYSIS;    foeSpeed = 149; movesFirst = TRUE; } // Also ignores the paralysis Speed drop
    PARAMETRIZE { status1 = STATUS1_PARALYSIS;    foeSpeed = 151; movesFirst = FALSE; }
    GIVEN {
        PLAYER(SPECIES_URSARING) { Ability(ABILITY_QUICK_FEET); Speed(100); Status1(status1); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(foeSpeed); }
    } WHEN {
        TURN { MOVE(player, MOVE_CELEBRATE); MOVE(opponent, MOVE_CELEBRATE); }
    } SCENE {
        if (movesFirst) {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, player);
            ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, opponent);
        } else {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, opponent);
            ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, player);
        }
    }
}

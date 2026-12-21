#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_WONDER_ROOM) == EFFECT_WONDER_ROOM);
}


SINGLE_BATTLE_TEST("Wonder Room swaps Defense and Sp. Def until it is used again")
{
    enum Move move;
    s16 damage[3];

    PARAMETRIZE { move = MOVE_SCRATCH; }
    PARAMETRIZE { move = MOVE_SWIFT; }

    GIVEN {
        ASSUME(GetMoveCategory(MOVE_SCRATCH) == DAMAGE_CATEGORY_PHYSICAL);
        ASSUME(GetMoveCategory(MOVE_SWIFT) == DAMAGE_CATEGORY_SPECIAL);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET) { HP(999); MaxHP(999); Defense(50); SpDefense(100); }
    } WHEN {
        TURN { MOVE(player, move); }
        TURN { MOVE(player, MOVE_WONDER_ROOM); }
        TURN { MOVE(player, move); }
        TURN { MOVE(player, MOVE_WONDER_ROOM); }
        TURN { MOVE(player, move); }
    } SCENE {
        HP_BAR(opponent, captureDamage: &damage[0]);
        MESSAGE("It created a bizarre area in which Defense and Sp. Def stats are swapped!");
        HP_BAR(opponent, captureDamage: &damage[1]);
        MESSAGE("Wonder Room wore off, and Defense and Sp. Def stats returned to normal!");
        HP_BAR(opponent, captureDamage: &damage[2]);
    } THEN {
        if (move == MOVE_SCRATCH)
            EXPECT_MUL_EQ(damage[0], Q_4_12(0.5), damage[1]);
        else
            EXPECT_MUL_EQ(damage[0], Q_4_12(2.0), damage[1]);
        EXPECT_EQ(damage[0], damage[2]);
    }
}

SINGLE_BATTLE_TEST("Wonder Room wears off after five turns")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(2); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(1); }
    } WHEN {
        TURN { MOVE(player, MOVE_WONDER_ROOM); }
        TURN {}
        TURN {}
        TURN {}
        TURN { MOVE(player, MOVE_SPLASH); }
        TURN {}
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_WONDER_ROOM, player);
        NOT MESSAGE("Wonder Room wore off, and Defense and Sp. Def stats returned to normal!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SPLASH, player);
        MESSAGE("Wonder Room wore off, and Defense and Sp. Def stats returned to normal!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, player);
    }
}

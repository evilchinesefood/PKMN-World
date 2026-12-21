#include "global.h"
#include "test/battle.h"

DOUBLE_BATTLE_TEST("Jungle Healing and Lunar Blessing heal 1/4 and cure the status of the user and its ally")
{
    enum Move move;

    PARAMETRIZE { move = MOVE_JUNGLE_HEALING; }
    PARAMETRIZE { move = MOVE_LUNAR_BLESSING; }

    GIVEN {
        ASSUME(GetMoveEffect(move) == EFFECT_JUNGLE_HEALING);
        PLAYER(SPECIES_WOBBUFFET) { HP(1); MaxHP(100); Status1(STATUS1_BURN); }
        PLAYER(SPECIES_WYNAUT) { HP(90); MaxHP(100); Status1(STATUS1_POISON); }
        OPPONENT(SPECIES_WOBBUFFET) { HP(1); MaxHP(100); Status1(STATUS1_PARALYSIS); }
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(playerLeft, move); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, playerLeft);
        HP_BAR(playerLeft, hp: 26);
        STATUS_ICON(playerLeft, none: TRUE);
        HP_BAR(playerRight, hp: 100);
        STATUS_ICON(playerRight, none: TRUE);
    } THEN {
        EXPECT_EQ(playerLeft->hp, 26);
        EXPECT_EQ(playerRight->hp, 100);
        EXPECT_EQ(playerLeft->status1, STATUS1_NONE);
        EXPECT_EQ(playerRight->status1, STATUS1_NONE);
        EXPECT_EQ(opponentLeft->hp, 1);
        EXPECT_EQ(opponentLeft->status1, STATUS1_PARALYSIS);
    }
}

DOUBLE_BATTLE_TEST("Jungle Healing fails only if neither the user nor its ally needs healing")
{
    u32 hp, status;

    PARAMETRIZE { hp = 100; status = STATUS1_NONE; }
    PARAMETRIZE { hp = 100; status = STATUS1_PARALYSIS; }
    PARAMETRIZE { hp = 99;  status = STATUS1_NONE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WYNAUT) { HP(hp); MaxHP(100); Status1(status); }
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(playerLeft, MOVE_JUNGLE_HEALING); }
    } SCENE {
        if (hp == 100 && status == STATUS1_NONE) {
            NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_JUNGLE_HEALING, playerLeft);
            MESSAGE("But it failed!");
        } else {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_JUNGLE_HEALING, playerLeft);
        }
    } THEN {
        EXPECT_EQ(playerRight->hp, 100);
        EXPECT_EQ(playerRight->status1, STATUS1_NONE);
    }
}

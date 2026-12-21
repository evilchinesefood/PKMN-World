#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_SKETCH) == EFFECT_SKETCH);
}


SINGLE_BATTLE_TEST("Sketch permanently becomes the target's last move with full PP")
{
    GIVEN {
        PLAYER(SPECIES_SMEARGLE) { Moves(MOVE_SPLASH, MOVE_SKETCH); Speed(1); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(2); }
    } WHEN {
        TURN { MOVE(opponent, MOVE_WATER_GUN); MOVE(player, MOVE_SKETCH); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_WATER_GUN, opponent);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SKETCH, player);
        MESSAGE("Smeargle sketched Water Gun!");
    } THEN {
        struct Pokemon *mon = &gParties[B_TRAINER_PLAYER][0];
        EXPECT_EQ(player->moves[0], MOVE_SPLASH);
        EXPECT_EQ(player->moves[1], MOVE_WATER_GUN);
        EXPECT_EQ(player->pp[1], GetMovePP(MOVE_WATER_GUN));
        EXPECT_EQ(GetMonData(mon, MON_DATA_MOVE1), MOVE_SPLASH);
        EXPECT_EQ(GetMonData(mon, MON_DATA_MOVE2), MOVE_WATER_GUN);
        EXPECT_EQ(GetMonData(mon, MON_DATA_PP2), GetMovePP(MOVE_WATER_GUN));
    }
}

SINGLE_BATTLE_TEST("Sketch fails if the target has not moved, used Struggle, or used a move the user knows")
{
    enum Move move;
    u32 userSpeed;

    PARAMETRIZE { move = MOVE_WATER_GUN; userSpeed = 3; }
    PARAMETRIZE { move = MOVE_STRUGGLE;  userSpeed = 1; }
    PARAMETRIZE { move = MOVE_SPLASH;    userSpeed = 1; }

    GIVEN {
        PLAYER(SPECIES_SMEARGLE) { Moves(MOVE_SPLASH, MOVE_SKETCH); Speed(userSpeed); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(2); }
    } WHEN {
        TURN { MOVE(opponent, move); MOVE(player, MOVE_SKETCH); }
    } SCENE {
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_SKETCH, player);
        MESSAGE("But it failed!");
    } THEN {
        EXPECT_EQ(player->moves[1], MOVE_SKETCH);
        EXPECT_EQ(GetMonData(&gParties[B_TRAINER_PLAYER][0], MON_DATA_MOVE2), MOVE_SKETCH);
    }
}

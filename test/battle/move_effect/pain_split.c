#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_PAIN_SPLIT) == EFFECT_PAIN_SPLIT);
}

SINGLE_BATTLE_TEST("Pain Split sets both battlers to their rounded-down average HP, up to each one's max HP")
{
    u32 playerHP, playerMax, opponentHP, playerAfter, opponentAfter;

    PARAMETRIZE { playerHP = 1;   playerMax = 400; opponentHP = 301; playerAfter = 151; opponentAfter = 151; }
    PARAMETRIZE { playerHP = 2;   playerMax = 400; opponentHP = 301; playerAfter = 151; opponentAfter = 151; }
    PARAMETRIZE { playerHP = 300; playerMax = 400; opponentHP = 100; playerAfter = 200; opponentAfter = 200; }
    PARAMETRIZE { playerHP = 1;   playerMax = 50;  opponentHP = 301; playerAfter = 50;  opponentAfter = 151; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { HP(playerHP); MaxHP(playerMax); }
        OPPONENT(SPECIES_WOBBUFFET) { HP(opponentHP); MaxHP(400); }
    } WHEN {
        TURN { MOVE(player, MOVE_PAIN_SPLIT); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_PAIN_SPLIT, player);
        HP_BAR(player, hp: playerAfter);
        HP_BAR(opponent, hp: opponentAfter);
        MESSAGE("The battlers shared their pain!");
    } THEN {
        EXPECT_EQ(player->hp, playerAfter);
        EXPECT_EQ(opponent->hp, opponentAfter);
    }
}

SINGLE_BATTLE_TEST("Pain Split fails against a Substitute but works on a Ghost-type")
{
    enum Move move;

    PARAMETRIZE { move = MOVE_SUBSTITUTE; }
    PARAMETRIZE { move = MOVE_CELEBRATE; }

    GIVEN {
        ASSUME(GetSpeciesType(SPECIES_DUSKULL, 0) == TYPE_GHOST);
        PLAYER(SPECIES_WOBBUFFET) { HP(100); MaxHP(400); }
        OPPONENT(SPECIES_DUSKULL) { HP(400); MaxHP(400); }
    } WHEN {
        TURN { MOVE(opponent, move); MOVE(player, MOVE_PAIN_SPLIT); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, opponent);
        if (move == MOVE_SUBSTITUTE) {
            NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_PAIN_SPLIT, player);
            MESSAGE("But it failed!");
        } else {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_PAIN_SPLIT, player);
        }
    } THEN {
        EXPECT_EQ(player->hp, move == MOVE_SUBSTITUTE ? 100 : 250);
        EXPECT_EQ(opponent->hp, move == MOVE_SUBSTITUTE ? 300 : 250);
    }
}

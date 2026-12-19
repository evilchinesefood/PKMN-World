#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_FORESIGHT) == EFFECT_FORESIGHT);
}

SINGLE_BATTLE_TEST("Foresight removes Ghost's type immunity to Normal and Fighting types")
{
    GIVEN {
        ASSUME(GetMoveType(MOVE_SCRATCH) == TYPE_NORMAL);
        ASSUME(GetMoveType(MOVE_LOW_KICK) == TYPE_FIGHTING);
        ASSUME(GetSpeciesType(SPECIES_GENGAR, 0) == TYPE_GHOST);
        PLAYER(SPECIES_WOBBUFFET) { Moves(MOVE_FORESIGHT, MOVE_SCRATCH, MOVE_LOW_KICK); }
        OPPONENT(SPECIES_GENGAR) { Moves(MOVE_SPLASH); }
    } WHEN {
        TURN { MOVE(player, MOVE_FORESIGHT); MOVE(opponent, MOVE_SPLASH); }
        TURN { MOVE(player, MOVE_SCRATCH); MOVE(opponent, MOVE_SPLASH); }
        TURN { MOVE(player, MOVE_LOW_KICK); MOVE(opponent, MOVE_SPLASH); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FORESIGHT, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        HP_BAR(opponent);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_LOW_KICK, player);
        HP_BAR(opponent);
    }
}

SINGLE_BATTLE_TEST("Foresight always hits unless the target is semi-invulnerable")
{
    bool32 semiInvulnerable = FALSE;
    PARAMETRIZE { semiInvulnerable = FALSE; }
    PARAMETRIZE { semiInvulnerable = TRUE; }

    GIVEN {
        ASSUME_STAT_CHANGE(MOVE_DOUBLE_TEAM, evasion: +1);
        ASSUME(GetMoveEffect(MOVE_FLY) == EFFECT_SEMI_INVULNERABLE);
        PLAYER(SPECIES_WOBBUFFET) { Moves(MOVE_FORESIGHT, MOVE_SPLASH); Speed(10); }
        OPPONENT(SPECIES_SQUAWKABILLY) { Moves(MOVE_DOUBLE_TEAM, MOVE_FLY); Speed(20); }
    } WHEN {
        if (semiInvulnerable)
            TURN { MOVE(player, MOVE_FORESIGHT); MOVE(opponent, MOVE_FLY); }
        else
            TURN { MOVE(player, MOVE_FORESIGHT); MOVE(opponent, MOVE_DOUBLE_TEAM); }

        if (semiInvulnerable)
            TURN { MOVE(player, MOVE_SPLASH); SKIP_TURN(opponent); }
    } SCENE {
        if (semiInvulnerable) {
            MESSAGE("The opposing Squawkabilly avoided the attack!");
        } else {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_DOUBLE_TEAM, opponent);
            ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_STATS_CHANGE, opponent);
            ANIMATION(ANIM_TYPE_MOVE, MOVE_FORESIGHT, player);
        }
    }
}

SINGLE_BATTLE_TEST("Foresight causes moves against the target to ignore positive evasion stat stages")
{
    PASSES_RANDOMLY(100, 100, RNG_ACCURACY);
    GIVEN {
        ASSUME_STAT_CHANGE(MOVE_DOUBLE_TEAM, evasion: +1);
        PLAYER(SPECIES_WOBBUFFET) { Moves(MOVE_FORESIGHT, MOVE_SCRATCH); Speed(10); }
        OPPONENT(SPECIES_WOBBUFFET) { Moves(MOVE_DOUBLE_TEAM, MOVE_SPLASH); Speed(20); }
    } WHEN {
        TURN { MOVE(player, MOVE_FORESIGHT); MOVE(opponent, MOVE_DOUBLE_TEAM); }
        TURN { MOVE(player, MOVE_SCRATCH); MOVE(opponent, MOVE_SPLASH); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_DOUBLE_TEAM, opponent);
        ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_STATS_CHANGE, opponent);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FORESIGHT, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        HP_BAR(opponent);
    }
}

SINGLE_BATTLE_TEST("Foresight fails if the target is already under its effect (Gen 2 and Gen5+)")
{
    u32 genConfig = GEN_2;
    PARAMETRIZE { genConfig = GEN_2; }
    PARAMETRIZE { genConfig = GEN_5; }
    GIVEN {
        WITH_CONFIG(B_FORESIGHT_FAIL, genConfig);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_FORESIGHT); }
        TURN { MOVE(player, MOVE_FORESIGHT); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FORESIGHT, player);
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_FORESIGHT, player);
        MESSAGE("But it failed!");
    }
}

SINGLE_BATTLE_TEST("Foresight doesn't fail if the target is already under its effect (Gen 3-4)")
{
    u32 genConfig = GEN_3;
    PARAMETRIZE { genConfig = GEN_3; }
    PARAMETRIZE { genConfig = GEN_4; }
    GIVEN {
        WITH_CONFIG(B_FORESIGHT_FAIL, genConfig);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_FORESIGHT); }
        TURN { MOVE(player, MOVE_FORESIGHT); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FORESIGHT, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FORESIGHT, player);
        NOT MESSAGE("But it failed!");
    }
}

TO_DO_BATTLE_TEST("Foresight causes accuracy/evasion stat changes only between the user/target when the user's accuracy stage is less than the target's evasion stage (Gen 2)")
TO_DO_BATTLE_TEST("Baton Pass passes Foresight's effect (Gen 2)");

SINGLE_BATTLE_TEST("Baton Pass clears Foresight so a Ghost recipient is immune to Normal moves again")
{
    GIVEN {
        PLAYER(SPECIES_GASTLY);
        PLAYER(SPECIES_HAUNTER);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, MOVE_FORESIGHT); }
        TURN { MOVE(opponent, MOVE_SCRATCH); }
        TURN { MOVE(player, MOVE_BATON_PASS); SEND_OUT(player, 1); MOVE(opponent, MOVE_SCRATCH); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FORESIGHT, opponent);
        HP_BAR(player);
        SEND_IN_MESSAGE("Haunter");
        MESSAGE("It doesn't affect Haunter…");
        NOT HP_BAR(player);
    } THEN {
        EXPECT(!player->volatiles.foresight);
    }
}

SINGLE_BATTLE_TEST("Foresight and Miracle Eye keep the accuracy benefit of reducing evasion from Gen 4 onward")
{
    enum Move identify;
    u32 gen;
    PARAMETRIZE { identify = MOVE_NONE; gen = GEN_4; }
    PARAMETRIZE { identify = MOVE_FORESIGHT; gen = GEN_3; }
    PARAMETRIZE { identify = MOVE_FORESIGHT; gen = GEN_4; }
    PARAMETRIZE { identify = MOVE_MIRACLE_EYE; gen = GEN_4; }
    PASSES_RANDOMLY(gen == GEN_3 ? 55 : 55 * 5 / 3, 100, RNG_ACCURACY);

    GIVEN {
        WITH_CONFIG(B_FORESIGHT_EVASION, gen);
        ASSUME_STAT_CHANGE(MOVE_SWEET_SCENT, evasion: -2);
        ASSUME(GetMoveAccuracy(MOVE_SING) == 55);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        if (identify != MOVE_NONE)
            TURN { MOVE(player, identify); }
        TURN { MOVE(player, MOVE_SWEET_SCENT); }
        TURN { MOVE(player, MOVE_SING); }
    } SCENE {
        if (identify != MOVE_NONE)
            ANIMATION(ANIM_TYPE_MOVE, identify, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SWEET_SCENT, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SING, player);
        STATUS_ICON(opponent, sleep: TRUE);
    }
}

#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME_STAT_CHANGE(MOVE_DEFENSE_CURL, defense: +1);
}

SINGLE_BATTLE_TEST("Defense Curl raises Defense by 1 stage", s16 damage)
{
    bool32 raiseDefense;
    PARAMETRIZE { raiseDefense = FALSE; }
    PARAMETRIZE { raiseDefense = TRUE; }
    GIVEN {
        ASSUME(GetMoveCategory(MOVE_SCRATCH) == DAMAGE_CATEGORY_PHYSICAL);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        if (raiseDefense) TURN { MOVE(player, MOVE_DEFENSE_CURL); }
        TURN { MOVE(opponent, MOVE_SCRATCH); }
    } SCENE {
        if (raiseDefense) {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_DEFENSE_CURL, player);
            ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_STATS_CHANGE, player);
            MESSAGE("Wobbuffet's Defense rose!");
        }
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, opponent);
        HP_BAR(player, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_MUL_EQ(results[1].damage, Q_4_12(1.5), results[0].damage);
    }
}

SINGLE_BATTLE_TEST("Defense Curl doubles the power of Rollout even if stat couldn't be changed", s16 damage)
{
    bool32 acidArmor = FALSE;

    PARAMETRIZE { acidArmor = TRUE; }
    PARAMETRIZE { acidArmor = FALSE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        if (acidArmor) {
            TURN { MOVE(player, MOVE_ACID_ARMOR); }
            TURN { MOVE(player, MOVE_ACID_ARMOR); }
            TURN { MOVE(player, MOVE_ACID_ARMOR); }
        }
        TURN { MOVE(player, MOVE_DEFENSE_CURL); }
        TURN { MOVE(player, MOVE_ROLLOUT); }
    } SCENE {
        if (acidArmor) {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_ACID_ARMOR, player);
            ANIMATION(ANIM_TYPE_MOVE, MOVE_ACID_ARMOR, player);
            ANIMATION(ANIM_TYPE_MOVE, MOVE_ACID_ARMOR, player);
        }

        if (acidArmor) {
            NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_DEFENSE_CURL, player);
        } else {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_DEFENSE_CURL, player);
        }

        ANIMATION(ANIM_TYPE_MOVE, MOVE_ROLLOUT, player);
        HP_BAR(opponent, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_EQ(results[0].damage, results[1].damage);
    }
}

SINGLE_BATTLE_TEST("Defense Curl doubles Rollout and Ice Ball only once and the bonus ends on switching or Baton Pass", s16 damage)
{
    enum Move move;
    u32 curls;
    bool32 pass, switchOut;
    static const enum Move moves[] = { MOVE_ROLLOUT, MOVE_ICE_BALL };

    for (u32 j = 0; j < ARRAY_COUNT(moves); j++) {
        PARAMETRIZE { move = moves[j]; curls = 0; pass = FALSE; switchOut = FALSE; }
        PARAMETRIZE { move = moves[j]; curls = 1; pass = FALSE; switchOut = FALSE; }
        PARAMETRIZE { move = moves[j]; curls = 2; pass = FALSE; switchOut = FALSE; }
        PARAMETRIZE { move = moves[j]; curls = 1; pass = FALSE; switchOut = TRUE; }
        PARAMETRIZE { move = moves[j]; curls = 1; pass = TRUE; switchOut = FALSE; }
    }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        for (u32 j = 0; j < curls; j++)
            TURN { MOVE(player, MOVE_DEFENSE_CURL); }
        if (pass)
            TURN { MOVE(player, MOVE_BATON_PASS); SEND_OUT(player, 1); }
        if (switchOut) {
            TURN { SWITCH(player, 1); }
            TURN { SWITCH(player, 0); }
        }
        TURN { MOVE(player, move); }
    } SCENE {
        for (u32 j = 0; j < curls; j++)
            ANIMATION(ANIM_TYPE_MOVE, MOVE_DEFENSE_CURL, player);
        if (pass)
            ANIMATION(ANIM_TYPE_MOVE, MOVE_BATON_PASS, player);
        ANIMATION(ANIM_TYPE_MOVE, move, player);
        HP_BAR(opponent, captureDamage: &results[i].damage);
    } FINALLY {
        for (u32 j = 0; j < ARRAY_COUNT(moves) * 5; j += 5) {
            EXPECT_MUL_EQ(results[j].damage, UQ_4_12(2.0), results[j + 1].damage);
            EXPECT_EQ(results[j + 1].damage, results[j + 2].damage);
            EXPECT_EQ(results[j].damage, results[j + 3].damage);
            EXPECT_EQ(results[j].damage, results[j + 4].damage);
        }
    }
}

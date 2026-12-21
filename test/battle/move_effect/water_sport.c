#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Water Sport reduces the damage of Fire Type moves by 50% (Gen3-4) or 67% (Gen5+)")
{
    u32 config;
    s16 playerDmg[2];
    s16 opponentDmg[2];
    PARAMETRIZE { config = GEN_4; }
    PARAMETRIZE { config = GEN_5; }
    GIVEN {
        WITH_CONFIG(B_SPORT_DMG_REDUCTION, config);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_FIRE_PLEDGE); MOVE(opponent, MOVE_FIRE_PLEDGE); }
        TURN { MOVE(player, MOVE_WATER_SPORT); }
        TURN { MOVE(player, MOVE_FIRE_PLEDGE); MOVE(opponent, MOVE_FIRE_PLEDGE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FIRE_PLEDGE, player);
        HP_BAR(opponent, captureDamage: &opponentDmg[0]);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FIRE_PLEDGE, opponent);
        HP_BAR(player, captureDamage: &playerDmg[0]);

        ANIMATION(ANIM_TYPE_MOVE, MOVE_WATER_SPORT, player);

        ANIMATION(ANIM_TYPE_MOVE, MOVE_FIRE_PLEDGE, player);
        HP_BAR(opponent, captureDamage: &opponentDmg[1]);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FIRE_PLEDGE, opponent);
        HP_BAR(player, captureDamage: &playerDmg[1]);

    } THEN {
        if (config >= GEN_5) {
            EXPECT_MUL_EQ(opponentDmg[0], Q_4_12(0.33), opponentDmg[1]);
            EXPECT_MUL_EQ(playerDmg[0], Q_4_12(0.33), playerDmg[1]);
        }
        else {
            EXPECT_MUL_EQ(opponentDmg[0], Q_4_12(0.5), opponentDmg[1]);
            EXPECT_MUL_EQ(playerDmg[0], Q_4_12(0.5), playerDmg[1]);
        }
    }
}

SINGLE_BATTLE_TEST("Water Sport lasts five turns and fails without restarting the count while it is active")
{
    s16 damage[2];

    GIVEN {
        ASSUME(B_SPORT_TURNS >= GEN_6);
        PLAYER(SPECIES_WOBBUFFET) { HP(999); MaxHP(999); Speed(2); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(1); }
    } WHEN {
        TURN { MOVE(player, MOVE_WATER_SPORT); }
        TURN {}
        TURN { MOVE(player, MOVE_WATER_SPORT); }
        TURN {}
        TURN { MOVE(opponent, MOVE_EMBER); }
        TURN { MOVE(opponent, MOVE_EMBER); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_WATER_SPORT, player);
        MESSAGE("Fire's power was weakened!");
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_WATER_SPORT, player);
        MESSAGE("But it failed!");
        NOT MESSAGE("The effects of Water Sport have faded.");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_EMBER, opponent);
        HP_BAR(player, captureDamage: &damage[0]);
        MESSAGE("The effects of Water Sport have faded.");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_EMBER, opponent);
        HP_BAR(player, captureDamage: &damage[1]);
    } THEN {
        EXPECT_MUL_EQ(damage[1], Q_4_12(0.33), damage[0]);
    }
}

SINGLE_BATTLE_TEST("Water Sport stays after its user switches out and leaves other types alone", s16 damage)
{
    enum Move sport, attack;

    PARAMETRIZE { sport = MOVE_CELEBRATE; attack = MOVE_EMBER; }
    PARAMETRIZE { sport = MOVE_WATER_SPORT; attack = MOVE_EMBER; }
    PARAMETRIZE { sport = MOVE_CELEBRATE; attack = MOVE_SHOCK_WAVE; }
    PARAMETRIZE { sport = MOVE_WATER_SPORT; attack = MOVE_SHOCK_WAVE; }

    GIVEN {
        ASSUME(B_SPORT_TURNS >= GEN_6);
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WYNAUT) { HP(999); MaxHP(999); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, sport); }
        TURN { SWITCH(player, 1); }
        TURN { MOVE(opponent, attack); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, sport, player);
        ANIMATION(ANIM_TYPE_MOVE, attack, opponent);
        HP_BAR(player, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_MUL_EQ(results[0].damage, Q_4_12(0.33), results[1].damage);
        EXPECT_EQ(results[2].damage, results[3].damage);
    }
}

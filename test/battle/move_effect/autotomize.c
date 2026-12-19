#include "global.h"
#include "test/battle.h"
#include "battle_util.h"

SINGLE_BATTLE_TEST("Autotomize decreases weight by 100kg (220 lbs.) each time it's used")
{
    s16 damage[3];

    GIVEN {
        ASSUME(GetSpeciesWeight(SPECIES_METANG) == 2025);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_METANG);
    } WHEN {
        TURN { MOVE(player, MOVE_LOW_KICK); }
        TURN { MOVE(opponent, MOVE_AUTOTOMIZE); MOVE(player, MOVE_LOW_KICK); }
        TURN { MOVE(opponent, MOVE_AUTOTOMIZE); MOVE(player, MOVE_LOW_KICK); }
    } SCENE {
        // 200.0 kg or more (120 power)
        ANIMATION(ANIM_TYPE_MOVE, MOVE_LOW_KICK, player);
        HP_BAR(opponent, captureDamage: &damage[0]);

        // 100.0 - 199.9 kg (100 power)
        ANIMATION(ANIM_TYPE_MOVE, MOVE_AUTOTOMIZE, opponent);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_LOW_KICK, player);
        HP_BAR(opponent, captureDamage: &damage[1]);

        //   0.1 - 9.9 kg   (20 power)
        ANIMATION(ANIM_TYPE_MOVE, MOVE_AUTOTOMIZE, opponent);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_LOW_KICK, player);
        HP_BAR(opponent, captureDamage: &damage[2]);
    } THEN {
        EXPECT_MUL_EQ(damage[2], Q_4_12(6.0), damage[0]);
        EXPECT_MUL_EQ(damage[2], Q_4_12(5.0), damage[1]);
    }
}

SINGLE_BATTLE_TEST("Autotomize raises Speed by two stages and never lowers weight below 0.1 kg")
{
    bool32 haze;
    PARAMETRIZE { haze = FALSE; }
    PARAMETRIZE { haze = TRUE; }

    GIVEN {
        ASSUME(GetSpeciesWeight(SPECIES_PIKACHU) < 1000);
        PLAYER(SPECIES_PIKACHU);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_AUTOTOMIZE); }
        if (haze)
            TURN { MOVE(opponent, MOVE_HAZE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_AUTOTOMIZE, player);
        if (haze)
            ANIMATION(ANIM_TYPE_MOVE, MOVE_HAZE, opponent);
    } THEN {
        EXPECT_EQ(player->statStages[STAT_SPEED], DEFAULT_STAT_STAGE + (haze ? 0 : 2));
        EXPECT_EQ(GetBattlerWeight(GetBattlerAtPosition(B_POSITION_PLAYER_LEFT)), 1);
    }
}

SINGLE_BATTLE_TEST("Autotomize weight is reset by switching or fainting and never transferred by Baton Pass")
{
    enum Move move;
    PARAMETRIZE { move = MOVE_NONE; }
    PARAMETRIZE { move = MOVE_BATON_PASS; }
    PARAMETRIZE { move = MOVE_MEMENTO; }

    GIVEN {
        PLAYER(SPECIES_METANG);
        PLAYER(SPECIES_METAGROSS);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_AUTOTOMIZE); }
        if (move == MOVE_NONE) {
            TURN { SWITCH(player, 1); }
            TURN { SWITCH(player, 0); }
        } else if (move == MOVE_MEMENTO) {
            TURN { MOVE(player, MOVE_MEMENTO); SEND_OUT(player, 1); }
            TURN { MOVE(player, MOVE_REVIVAL_BLESSING, partyIndex: 0); }
            TURN { SWITCH(player, 0); }
        } else {
            TURN { MOVE(player, MOVE_BATON_PASS); SEND_OUT(player, 1); }
        }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_AUTOTOMIZE, player);
        if (move != MOVE_NONE)
            ANIMATION(ANIM_TYPE_MOVE, move, player);
        SEND_IN_MESSAGE("Metagross");
        if (move != MOVE_BATON_PASS)
            SEND_IN_MESSAGE("Metang");
    } THEN {
        EXPECT_EQ(player->statStages[STAT_SPEED], DEFAULT_STAT_STAGE + (move == MOVE_BATON_PASS ? 2 : 0));
        EXPECT_EQ(GetBattlerWeight(GetBattlerAtPosition(B_POSITION_PLAYER_LEFT)), GetSpeciesWeight(player->species));
    }
}

SINGLE_BATTLE_TEST("Autotomize weight resets on Mega Evolution while the Speed boost remains")
{
    GIVEN {
        WITH_CONFIG(B_AUTOTOMIZE_FORM_CHANGE, GEN_6);
        PLAYER(SPECIES_AGGRON) { Item(ITEM_AGGRONITE); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_AUTOTOMIZE); }
        TURN { MOVE(player, MOVE_CELEBRATE, gimmick: GIMMICK_MEGA); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_AUTOTOMIZE, player);
        ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_MEGA_EVOLUTION, player);
    } THEN {
        EXPECT_EQ(player->species, SPECIES_AGGRON_MEGA);
        EXPECT_EQ(player->statStages[STAT_SPEED], DEFAULT_STAT_STAGE + 2);
        EXPECT_EQ(GetBattlerWeight(GetBattlerAtPosition(B_POSITION_PLAYER_LEFT)), GetSpeciesWeight(SPECIES_AGGRON_MEGA));
    }
}

WILD_BATTLE_TEST("Autotomize does not reduce Heavy Ball's catch bonus", u32 odds)
{
    bool32 reduce;
    PARAMETRIZE { reduce = FALSE; }
    PARAMETRIZE { reduce = TRUE; }

    GIVEN {
        WITH_CONFIG(B_MISSING_BADGE_CATCH_MALUS, GEN_7);
        ASSUME(GetSpeciesWeight(SPECIES_METANG) == 2025);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_METANG);
    } WHEN {
        if (reduce)
            TURN { MOVE(opponent, MOVE_AUTOTOMIZE); }
        TURN { USE_ITEM(player, ITEM_HEAVY_BALL); }
    } SCENE {
        if (reduce)
            ANIMATION(ANIM_TYPE_MOVE, MOVE_AUTOTOMIZE, opponent);
        CATCHING_CHANCE(&results[i].odds);
    } FINALLY {
        EXPECT(results[0].odds > 1);
        EXPECT_EQ(results[0].odds, results[1].odds);
    }
}

SINGLE_BATTLE_TEST("Autotomize's weight change persists through Forecast only in Gen 5")
{
    u32 gen;
    PARAMETRIZE { gen = GEN_5; }
    PARAMETRIZE { gen = GEN_6; }

    GIVEN {
        WITH_CONFIG(B_AUTOTOMIZE_FORM_CHANGE, gen);
        PLAYER(SPECIES_CASTFORM) { Ability(ABILITY_FORECAST); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_AUTOTOMIZE); }
        TURN { MOVE(player, MOVE_RAIN_DANCE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_AUTOTOMIZE, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_RAIN_DANCE, player);
    } THEN {
        EXPECT_EQ(player->species, SPECIES_CASTFORM_RAINY);
        EXPECT_EQ(GetBattlerWeight(GetBattlerAtPosition(B_POSITION_PLAYER_LEFT)), gen == GEN_5 ? 1 : GetSpeciesWeight(SPECIES_CASTFORM_RAINY));
        EXPECT_EQ(player->statStages[STAT_SPEED], DEFAULT_STAT_STAGE + 2);
    }
}

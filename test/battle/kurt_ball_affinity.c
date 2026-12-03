#include "global.h"
#include "test/battle.h"

// Every target is at full HP, so the odds before the Ball are the catch rate divided by three.
// The affinity rate is 4x with no flat bonus. The throw uses the better of it and the Ball's own effect.

ASSUMPTIONS
{
    ASSUME(B_HEAVY_BALL_MODIFIER >= GEN_7);
    ASSUME(gSpeciesInfo[SPECIES_RATTATA].catchRate == 255);
    ASSUME(gSpeciesInfo[SPECIES_CATERPIE].catchRate == 255);
    ASSUME(gSpeciesInfo[SPECIES_ZUBAT].catchRate == 255);
    ASSUME(gSpeciesInfo[SPECIES_GEODUDE].catchRate == 255);
    ASSUME(gSpeciesInfo[SPECIES_MAGIKARP].catchRate == 255);
    ASSUME(gSpeciesInfo[SPECIES_PIKACHU].catchRate == 190);
    ASSUME(gSpeciesInfo[SPECIES_GRIMER].catchRate == 190);
    ASSUME(gSpeciesInfo[SPECIES_ABRA].catchRate == 200);
    ASSUME(gSpeciesInfo[SPECIES_RALTS].catchRate == 235);
    ASSUME(gSpeciesInfo[SPECIES_NIDORINA].catchRate == 120);
    ASSUME(gSpeciesInfo[SPECIES_JOLTEON].catchRate == 45);
    ASSUME(gSpeciesInfo[SPECIES_ONIX].catchRate == 45);
    ASSUME(gSpeciesInfo[SPECIES_SNORLAX].catchRate == 25);
    ASSUME(gSpeciesInfo[SPECIES_STEELIX].catchRate == 25);
    ASSUME(gSpeciesInfo[SPECIES_GROUDON].catchRate == 3);
    ASSUME(gSpeciesInfo[SPECIES_REGISTEEL].catchRate == 3);
}

WILD_BATTLE_TEST("Kurt Ball affinity: a matching single type is caught at 4x")
{
    enum Item item;
    enum Species species;
    u32 expectedOdds, recordedOdds;

    PARAMETRIZE { item = ITEM_FAST_BALL;   species = SPECIES_PIKACHU;  expectedOdds = 252; }
    PARAMETRIZE { item = ITEM_FRIEND_BALL; species = SPECIES_CATERPIE; expectedOdds = 340; }
    PARAMETRIZE { item = ITEM_LOVE_BALL;   species = SPECIES_ABRA;     expectedOdds = 264; }
    PARAMETRIZE { item = ITEM_LURE_BALL;   species = SPECIES_MAGIKARP; expectedOdds = 340; }
    PARAMETRIZE { item = ITEM_LEVEL_BALL;  species = SPECIES_RATTATA;  expectedOdds = 340; }
    PARAMETRIZE { item = ITEM_MOON_BALL;   species = SPECIES_GRIMER;   expectedOdds = 252; }

    GIVEN {
        ASSUME(GetSpeciesBaseSpeed(SPECIES_PIKACHU) < 100);
        WITH_CONFIG(B_MISSING_BADGE_CATCH_MALUS, GEN_7);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(species);
    } WHEN {
        TURN { USE_ITEM(player, item); }
    } SCENE {
        CATCHING_CHANCE(&recordedOdds);
    } THEN {
        EXPECT_EQ(expectedOdds, recordedOdds);
    }
}

WILD_BATTLE_TEST("Kurt Ball affinity: either type of a dual-type target counts")
{
    enum Item item;
    u32 recordedOdds;

    PARAMETRIZE { item = ITEM_MOON_BALL; }
    PARAMETRIZE { item = ITEM_LEVEL_BALL; }

    GIVEN {
        ASSUME(GetSpeciesType(SPECIES_ZUBAT, 0) == TYPE_POISON);
        ASSUME(GetSpeciesType(SPECIES_ZUBAT, 1) == TYPE_FLYING);
        WITH_CONFIG(B_MISSING_BADGE_CATCH_MALUS, GEN_7);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_ZUBAT);
    } WHEN {
        TURN { USE_ITEM(player, item); }
    } SCENE {
        CATCHING_CHANCE(&recordedOdds);
    } THEN {
        EXPECT_EQ(340, recordedOdds);
    }
}

WILD_BATTLE_TEST("Kurt Ball affinity: a non-matching target gets only the Ball's own result")
{
    enum Item item;
    enum Species species;
    u32 expectedOdds, recordedOdds;

    PARAMETRIZE { item = ITEM_FAST_BALL;   species = SPECIES_RATTATA;  expectedOdds = 85; }
    PARAMETRIZE { item = ITEM_FRIEND_BALL; species = SPECIES_RATTATA;  expectedOdds = 85; }
    PARAMETRIZE { item = ITEM_LOVE_BALL;   species = SPECIES_RATTATA;  expectedOdds = 85; }
    PARAMETRIZE { item = ITEM_LURE_BALL;   species = SPECIES_RATTATA;  expectedOdds = 85; }
    PARAMETRIZE { item = ITEM_LEVEL_BALL;  species = SPECIES_CATERPIE; expectedOdds = 85; }
    PARAMETRIZE { item = ITEM_MOON_BALL;   species = SPECIES_RATTATA;  expectedOdds = 85; }
    PARAMETRIZE { item = ITEM_HEAVY_BALL;  species = SPECIES_CATERPIE; expectedOdds = 78; }
    PARAMETRIZE { item = ITEM_HEAVY_BALL;  species = SPECIES_SNORLAX;  expectedOdds = 18; }

    GIVEN {
        ASSUME(GetSpeciesBaseSpeed(SPECIES_RATTATA) < 100);
        ASSUME(GetSpeciesWeight(SPECIES_CATERPIE) < 1000);
        ASSUME(GetSpeciesWeight(SPECIES_SNORLAX) >= 3000);
        WITH_CONFIG(B_MISSING_BADGE_CATCH_MALUS, GEN_7);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(species);
    } WHEN {
        TURN { USE_ITEM(player, item); }
    } SCENE {
        CATCHING_CHANCE(&recordedOdds);
    } THEN {
        EXPECT_EQ(expectedOdds, recordedOdds);
    }
}

WILD_BATTLE_TEST("Kurt Ball affinity: a target meeting both conditions gets the better one, not both")
{
    enum Item item;
    enum Species playerSpecies, species;
    u32 level, expectedOdds, recordedOdds;

    // Fast Ball: 4x for base Speed 100 and 4x for Electric stay 4x.
    PARAMETRIZE { item = ITEM_FAST_BALL;  playerSpecies = SPECIES_WOBBUFFET; species = SPECIES_JOLTEON;  level = 100; expectedOdds = 60; }
    // Moon Ball: 4x for a Moon Stone evolution and 4x for Poison stay 4x.
    PARAMETRIZE { item = ITEM_MOON_BALL;  playerSpecies = SPECIES_WOBBUFFET; species = SPECIES_NIDORINA; level = 100; expectedOdds = 160; }
    // Level Ball: its own 2x loses to the 4x for Normal.
    PARAMETRIZE { item = ITEM_LEVEL_BALL; playerSpecies = SPECIES_WOBBUFFET; species = SPECIES_RATTATA;  level = 60;  expectedOdds = 340; }
    // Level Ball: its own 8x beats the 4x for Normal and is not raised further.
    PARAMETRIZE { item = ITEM_LEVEL_BALL; playerSpecies = SPECIES_WOBBUFFET; species = SPECIES_RATTATA;  level = 25;  expectedOdds = 680; }
    // Love Ball: its own 8x for the same species and opposite gender beats the 4x for Psychic.
    PARAMETRIZE { item = ITEM_LOVE_BALL;  playerSpecies = SPECIES_RALTS;     species = SPECIES_RALTS;    level = 100; expectedOdds = 624; }

    GIVEN {
        ASSUME(GetSpeciesBaseSpeed(SPECIES_JOLTEON) >= 100);
        WITH_CONFIG(B_MISSING_BADGE_CATCH_MALUS, GEN_7);
        WITH_CONFIG(B_LOW_LEVEL_CATCH_BONUS, GEN_7);
        PLAYER(playerSpecies) { Gender(MON_MALE); }
        OPPONENT(species) { Level(level); Gender(MON_FEMALE); }
    } WHEN {
        TURN { USE_ITEM(player, item); }
    } SCENE {
        CATCHING_CHANCE(&recordedOdds);
    } THEN {
        EXPECT_EQ(expectedOdds, recordedOdds);
    }
}

WILD_BATTLE_TEST("Kurt Ball affinity: Heavy Ball uses its flat bonus or the 4x affinity, whichever is better")
{
    enum Species species;
    u32 expectedOdds, recordedOdds;

    // Light and matching: the -20 penalty (78) loses to the affinity.
    PARAMETRIZE { species = SPECIES_GEODUDE;   expectedOdds = 340; }
    // Heavy and matching: +20 gives 21, the affinity gives 60.
    PARAMETRIZE { species = SPECIES_ONIX;      expectedOdds = 60; }
    // Heavy and matching: +30 gives 18, the affinity gives 32.
    PARAMETRIZE { species = SPECIES_STEELIX;   expectedOdds = 32; }
    // Heavy, matching and hard to catch: +30 gives 11, the affinity only 4.
    PARAMETRIZE { species = SPECIES_GROUDON;   expectedOdds = 11; }
    // +20 gives 7, the affinity only 4.
    PARAMETRIZE { species = SPECIES_REGISTEEL; expectedOdds = 7; }

    GIVEN {
        ASSUME(GetSpeciesWeight(SPECIES_GEODUDE) < 1000);
        ASSUME(GetSpeciesWeight(SPECIES_ONIX) >= 2000 && GetSpeciesWeight(SPECIES_ONIX) < 3000);
        ASSUME(GetSpeciesWeight(SPECIES_STEELIX) >= 3000);
        ASSUME(GetSpeciesWeight(SPECIES_GROUDON) >= 3000);
        ASSUME(GetSpeciesWeight(SPECIES_REGISTEEL) >= 2000 && GetSpeciesWeight(SPECIES_REGISTEEL) < 3000);
        WITH_CONFIG(B_MISSING_BADGE_CATCH_MALUS, GEN_7);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(species);
    } WHEN {
        TURN { USE_ITEM(player, ITEM_HEAVY_BALL); }
    } SCENE {
        CATCHING_CHANCE(&recordedOdds);
    } THEN {
        EXPECT_EQ(expectedOdds, recordedOdds);
    }
}

WILD_BATTLE_TEST("Kurt Ball affinity: other Balls ignore the target's type")
{
    enum Item item;
    enum Species species;
    u32 expectedOdds, recordedOdds;

    PARAMETRIZE { item = ITEM_POKE_BALL;  species = SPECIES_ZUBAT;    expectedOdds = 85; }
    PARAMETRIZE { item = ITEM_GREAT_BALL; species = SPECIES_PIKACHU;  expectedOdds = 94; }
    PARAMETRIZE { item = ITEM_ULTRA_BALL; species = SPECIES_GEODUDE;  expectedOdds = 170; }
    PARAMETRIZE { item = ITEM_NET_BALL;   species = SPECIES_GRIMER;   expectedOdds = 63; } // Not the Dusk Ball: its bonus follows the clock

    GIVEN {
        WITH_CONFIG(B_MISSING_BADGE_CATCH_MALUS, GEN_7);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(species);
    } WHEN {
        TURN { USE_ITEM(player, item); }
    } SCENE {
        CATCHING_CHANCE(&recordedOdds);
    } THEN {
        EXPECT_EQ(expectedOdds, recordedOdds);
    }
}

WILD_BATTLE_TEST("Kurt Ball affinity: Friend Ball still sets friendship on a matching target")
{
    GIVEN {
        ASSUME(B_FRIEND_BALL_MODIFIER >= GEN_8);
        WITH_CONFIG(B_MISSING_BADGE_CATCH_MALUS, GEN_7);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_CATERPIE);
    } WHEN {
        TURN { USE_ITEM(player, ITEM_FRIEND_BALL); }
    } THEN {
        EXPECT_EQ(GetMonData(&gParties[B_TRAINER_PLAYER][1], MON_DATA_POKEBALL), BALL_FRIEND);
        EXPECT_EQ(GetMonData(&gParties[B_TRAINER_PLAYER][1], MON_DATA_FRIENDSHIP), 150);
    }
}

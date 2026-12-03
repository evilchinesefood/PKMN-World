#include "global.h"
#include "test/battle.h"

// Every target is at full HP, so the odds are the catch rate after the Ball's flat bonus, divided by three.

ASSUMPTIONS
{
    ASSUME(B_HEAVY_BALL_MODIFIER >= GEN_7);
    ASSUME(gSpeciesInfo[SPECIES_LATIAS].catchRate == 3);
    ASSUME(gSpeciesInfo[SPECIES_ARTICUNO].catchRate == 3);
    ASSUME(gSpeciesInfo[SPECIES_CHANSEY].catchRate == 30);
    ASSUME(GetSpeciesWeight(SPECIES_LATIAS) < 1000);
    ASSUME(GetSpeciesWeight(SPECIES_ARTICUNO) < 1000);
    ASSUME(GetSpeciesWeight(SPECIES_CHANSEY) < 1000);
}

WILD_BATTLE_TEST("Heavy Ball: the penalty on a light target never drops the catch rate below 1")
{
    enum Species species;
    u32 recordedOdds;

    PARAMETRIZE { species = SPECIES_LATIAS; }
    PARAMETRIZE { species = SPECIES_ARTICUNO; }

    GIVEN {
        WITH_CONFIG(B_MISSING_BADGE_CATCH_MALUS, GEN_7);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(species);
    } WHEN {
        TURN { USE_ITEM(player, ITEM_HEAVY_BALL); }
    } SCENE {
        CATCHING_CHANCE(&recordedOdds);
    } THEN {
        EXPECT_EQ(1, recordedOdds); // Odds never reach 0, which no Ball could catch with
    }
}

WILD_BATTLE_TEST("Heavy Ball: a light target is never easier to catch than with a Poke Ball")
{
    enum Item item;
    enum Species species;
    u32 expectedOdds, recordedOdds;

    PARAMETRIZE { item = ITEM_POKE_BALL;  species = SPECIES_LATIAS;  expectedOdds = 1; }
    PARAMETRIZE { item = ITEM_HEAVY_BALL; species = SPECIES_LATIAS;  expectedOdds = 1; }
    PARAMETRIZE { item = ITEM_POKE_BALL;  species = SPECIES_CHANSEY; expectedOdds = 10; }
    PARAMETRIZE { item = ITEM_HEAVY_BALL; species = SPECIES_CHANSEY; expectedOdds = 3; }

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

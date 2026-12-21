#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Super Luck increases the critical hit ratio by 1 stage")
{
    u32 j, genConfig = 0, passes = 0, trials = 0;

    PARAMETRIZE { genConfig = GEN_1; passes = 5; trials = 32; } // ~15.6% with Togepi's base speed
    for (j = GEN_2; j <= GEN_9; j++)
        PARAMETRIZE { genConfig = j; passes = 1; trials = 8; }  // 12.5%
    PASSES_RANDOMLY(passes, trials, RNG_CRITICAL_HIT);
    GIVEN {
        ASSUME(GetSpeciesBaseSpeed(SPECIES_TOGEPI) == 20);
        WITH_CONFIG(B_CRIT_CHANCE, genConfig);
        PLAYER(SPECIES_TOGEPI) { Ability(ABILITY_SUPER_LUCK); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_SCRATCH); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        MESSAGE("A critical hit!");
    }
}

static void CountWildHeldItems(enum Ability leadAbility, u32 *common, u32 *rare)
{
    enum Item none = ITEM_NONE;

    ZeroPlayerPartyMons();
    CreateRandomMon(&gParties[B_TRAINER_PLAYER][0], SPECIES_TOGEPI, 10);
    for (u32 slot = 0; slot < NUM_ABILITY_SLOTS; slot++)
    {
        SetMonData(&gParties[B_TRAINER_PLAYER][0], MON_DATA_ABILITY_NUM, &slot);
        if (GetMonAbility(&gParties[B_TRAINER_PLAYER][0]) == leadAbility)
            break;
    }
    ASSUME(GetMonAbility(&gParties[B_TRAINER_PLAYER][0]) == leadAbility);
    CreateRandomMon(&gParties[B_TRAINER_OPPONENT_A][0], SPECIES_SHELLDER, 10);
    gBattleTypeFlags = 0;

    *common = *rare = 0;
    for (u32 j = 0; j < 1000; j++)
    {
        SetMonData(&gParties[B_TRAINER_OPPONENT_A][0], MON_DATA_HELD_ITEM, &none);
        SetWildMonHeldItem();
        enum Item item = GetMonData(&gParties[B_TRAINER_OPPONENT_A][0], MON_DATA_HELD_ITEM);
        if (item == gSpeciesInfo[SPECIES_SHELLDER].itemRare)
            (*rare)++;
        else if (item == gSpeciesInfo[SPECIES_SHELLDER].itemCommon)
            (*common)++;
    }
}

TEST("Super Luck in the lead raises wild held item chances from 50%/5% to 60%/20% (Gen8+)")
{
    u32 common, rare;

    ASSUME(OW_SUPER_LUCK >= GEN_8);
    ASSUME(gSpeciesInfo[SPECIES_SHELLDER].itemCommon != ITEM_NONE);
    ASSUME(gSpeciesInfo[SPECIES_SHELLDER].itemRare != ITEM_NONE);
    ASSUME(gSpeciesInfo[SPECIES_SHELLDER].itemCommon != gSpeciesInfo[SPECIES_SHELLDER].itemRare);

    CountWildHeldItems(ABILITY_HUSTLE, &common, &rare);
    EXPECT(common > 450 && common < 550);
    EXPECT(rare > 20 && rare < 80);

    CountWildHeldItems(ABILITY_SUPER_LUCK, &common, &rare);
    EXPECT(common > 550 && common < 650);
    EXPECT(rare > 160 && rare < 240);
}

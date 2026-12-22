#include "global.h"
#include "battle_factory.h"
#include "battle_frontier.h"
#include "battle_tower.h"
#include "event_data.h"
#include "pokemon.h"
#include "test/test.h"
#include "constants/battle_frontier.h"
#include "constants/battle_frontier_mons.h"
#include "constants/battle_factory.h"

TEST("Every Battle Frontier Pokémon has the nature its set names")
{
    u32 wrong = 0;
    struct Pokemon *mon = &gParties[B_TRAINER_PLAYER][0];

    for (u32 i = 0; i < NUM_FRONTIER_MONS; i++)
    {
        CreateFacilityMon(&gBattleFrontierMons[i], 50, 31, 0, 0, mon);
        if (GetNature(mon) != gBattleFrontierMons[i].nature)
            wrong++;
    }
    EXPECT_EQ(wrong, 0);
}

TEST("The same Battle Frontier set can have either gender and either ability")
{
    u32 male = 0, secondAbility = 0;
    const u32 count = 64;
    const struct TrainerMon *set = &gBattleFrontierMons[FRONTIER_MON_AZURILL];
    struct Pokemon *mon = &gParties[B_TRAINER_PLAYER][0];

    ASSUME(gSpeciesInfo[set->species].genderRatio == 191); // Three in four are female
    ASSUME(gSpeciesInfo[set->species].abilities[1] != ABILITY_NONE);
    for (u32 i = 0; i < count; i++)
    {
        CreateFacilityMon(set, 50, 31, 0, 0, mon);
        EXPECT_EQ(GetNature(mon), set->nature);
        if (GetMonGender(mon) == MON_MALE)
            male++;
        if (GetMonData(mon, MON_DATA_ABILITY_NUM) == 1)
            secondAbility++;
    }
    EXPECT_GT(male, 0);
    EXPECT_LT(male, count);
    EXPECT_GT(secondAbility, 0);
    EXPECT_LT(secondAbility, count);
}

TEST("Resuming a Battle Factory challenge brings back the same rentals")
{
    enum FrontierLevelMode lvlMode;
    PARAMETRIZE { lvlMode = FRONTIER_LVL_50; }
    PARAMETRIZE { lvlMode = FRONTIER_LVL_OPEN; }
    PARAMETRIZE { lvlMode = FRONTIER_LVL_TENT; }

    const struct TrainerMon *sets = lvlMode == FRONTIER_LVL_TENT ? gSlateportBattleTentMons : gBattleFrontierMons;
    struct RentalMon *rentals = gSaveBlock2Ptr->frontier.rentalMons;
    struct Pokemon *mon = &gParties[B_TRAINER_PLAYER][0];
    u32 personality[FRONTIER_PARTY_SIZE * 2], abilityNum[FRONTIER_PARTY_SIZE * 2];

    gSaveBlock2Ptr->frontier.lvlMode = lvlMode;
    for (u32 i = 0; i < ARRAY_COUNT(personality); i++)
    {
        CreateFacilityMon(&sets[i], 50, 21, 0, FLAG_FRONTIER_MON_FACTORY, mon);
        rentals[i].monId = i;
        rentals[i].ivs = 21;
        rentals[i].personality = personality[i] = GetMonData(mon, MON_DATA_PERSONALITY);
        // Not the one the personality gives, as after a set that names its ability
        rentals[i].abilityNum = abilityNum[i] = !GetMonData(mon, MON_DATA_ABILITY_NUM);
    }

    gSpecialVar_0x8004 = BATTLE_FACTORY_FUNC_SET_PARTIES;
    gSpecialVar_0x8005 = 0;
    CallBattleFactoryFunction();

    for (u32 i = 0; i < ARRAY_COUNT(personality); i++)
    {
        mon = &gParties[i < FRONTIER_PARTY_SIZE ? B_TRAINER_PLAYER : B_TRAINER_OPPONENT_A][i % FRONTIER_PARTY_SIZE];
        EXPECT_EQ(GetMonData(mon, MON_DATA_SPECIES), sets[i].species);
        EXPECT_EQ(GetMonData(mon, MON_DATA_PERSONALITY), personality[i]);
        EXPECT_EQ(GetMonData(mon, MON_DATA_ABILITY_NUM), abilityNum[i]);
        EXPECT_EQ(GetMonData(mon, MON_DATA_ATK_IV), 21);
        EXPECT_EQ(GetMonData(mon, MON_DATA_HELD_ITEM), sets[i].heldItem);
    }
}

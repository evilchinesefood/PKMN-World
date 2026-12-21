#include "global.h"
#include "fieldmap.h"
#include "field_player_avatar.h"
#include "overworld.h"
#include "item.h"
#include "pokemon.h"
#include "random.h"
#include "wild_encounter.h"
#include "test/test.h"
#include "constants/items.h"
#include "constants/maps.h"
#include "constants/metatile_behaviors.h"

extern u32 Test_GetLastEncounterRate(void);

// The Cleanse Tag acts on the field, so this is a plain test on the check each step in grass makes.
TEST("Cleanse Tag cuts the wild encounter rate by a third when the first party member holds it")
{
    u32 holder = 0;
    enum Item item = ITEM_NONE;
    struct WarpData savedLocation = gSaveBlock1Ptr->location;
    struct MapHeader savedHeader = gMapHeader;
    u32 savedFlags = gPlayerAvatar.flags;
    u32 rates[2];

    PARAMETRIZE { holder = 0; }
    PARAMETRIZE { holder = 1; }

    ASSUME(GetItemHoldEffect(ITEM_CLEANSE_TAG) == HOLD_EFFECT_REPEL);

    ZeroPlayerPartyMons();
    for (u32 j = 0; j < 2; j++)
        CreateMon(&gParties[B_TRAINER_PLAYER][j], SPECIES_PIKACHU, 20, 0, OTID_STRUCT_PLAYER_ID);
    CalculatePlayerPartyCount();
    gSaveBlock1Ptr->location.mapGroup = MAP_GROUP(MAP_ROUTE102);
    gSaveBlock1Ptr->location.mapNum = MAP_NUM(MAP_ROUTE102);
    gMapHeader = *Overworld_GetMapHeaderByGroupAndId(MAP_GROUP(MAP_ROUTE102), MAP_NUM(MAP_ROUTE102));
    gPlayerAvatar.flags = PLAYER_AVATAR_FLAG_ON_FOOT;
    DisableWildEncounters(FALSE);

    for (u32 j = 0; j < 2; j++)
    {
        item = j == 0 ? ITEM_NONE : ITEM_CLEANSE_TAG;
        SetMonData(&gParties[B_TRAINER_PLAYER][holder], MON_DATA_HELD_ITEM, &item);
        u16 ime = REG_IME;
        REG_IME = 0;
        gRngValue = (rng_value_t){.a = 2879u << 16}; // Rolls the highest value, so no battle starts
        StandardWildEncounter(MB_TALL_GRASS, MB_TALL_GRASS);
        REG_IME = ime;
        rates[j] = Test_GetLastEncounterRate();
    }

    gSaveBlock1Ptr->location = savedLocation;
    gMapHeader = savedHeader;
    gPlayerAvatar.flags = savedFlags;

    EXPECT_GT(rates[0], 0);
    EXPECT_EQ(rates[1], holder == 0 ? rates[0] * 2 / 3 : rates[0]);
}

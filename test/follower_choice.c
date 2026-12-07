#include "global.h"
#include "event_object_movement.h"
#include "item.h"
#include "pokemon.h"
#include "test/test.h"
#include "constants/items.h"

void TestCreateShedinja(enum Species preEvoSpecies, enum Species postEvoSpecies, struct Pokemon *mon);

// Party Pidgey, then a Nincada chosen with Follow that evolves into Ninjask. The Shedinja lands in
// slot 3 as a copy of the Ninjask, with the same personality and OT ID.
static void EvolveChosenNincada(void)
{
    enum Species ninjask = SPECIES_NINJASK;
    struct Pokemon *nincada = &gParties[B_TRAINER_PLAYER][1];

    memset(gSaveBlock1Ptr, 0, sizeof(*gSaveBlock1Ptr));
    ZeroPlayerPartyMons();
    CreateMon(&gParties[B_TRAINER_PLAYER][0], SPECIES_PIDGEY, 20, 1, OTID_STRUCT_PRESET(54321));
    CreateMon(nincada, SPECIES_NINCADA, 20, 12345, OTID_STRUCT_PRESET(54321));
    CalculatePlayerPartyCount();
    ASSUME(AddBagItem(ITEM_POKE_BALL, 1));
    SetFollowerSlot(2);
    SetMonData(nincada, MON_DATA_SPECIES, &ninjask);
    TestCreateShedinja(SPECIES_NINCADA, SPECIES_NINJASK, nincada);
    ASSUME(GetMonData(&gParties[B_TRAINER_PLAYER][2], MON_DATA_SPECIES) == SPECIES_SHEDINJA);
}

static void SwapPartyMons(u32 a, u32 b)
{
    struct Pokemon mon = gParties[B_TRAINER_PLAYER][a];

    gParties[B_TRAINER_PLAYER][a] = gParties[B_TRAINER_PLAYER][b];
    gParties[B_TRAINER_PLAYER][b] = mon;
}

TEST("A chosen Nincada that evolves keeps the follow on the Ninjask, not its Shedinja copy")
{
    EvolveChosenNincada();
    SwapPartyMons(1, 2);
    EXPECT_EQ(GetFollowerSlot(), 3);
}

TEST("A chosen Shedinja keeps the follow when its Ninjask twin moves ahead of it")
{
    EvolveChosenNincada();
    SetFollowerSlot(3);
    SwapPartyMons(0, 2);
    SwapPartyMons(1, 2);
    EXPECT_EQ(GetFollowerSlot(), 1);
}

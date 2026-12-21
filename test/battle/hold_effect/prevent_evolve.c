#include "global.h"
#include "daycare.h"
#include "event_data.h"
#include "item.h"
#include "pokemon.h"
#include "test/test.h"
#include "constants/items.h"

// The Everstone acts after battles, on item use and at the Day Care, so these are plain tests. The
// regional form it passes to an Egg is covered in test/daycare.c.

ASSUMPTIONS
{
    ASSUME(GetItemHoldEffect(ITEM_EVERSTONE) == HOLD_EFFECT_PREVENT_EVOLVE);
}

TEST("Everstone stops evolution by level and by stone, except for Kadabra (Gen4+)")
{
    struct Pokemon mon;
    enum Species species = SPECIES_NONE, target = SPECIES_NONE;
    enum EvolutionMode mode = EVO_MODE_NORMAL;
    enum Item stone = ITEM_NONE, everstone = ITEM_EVERSTONE;

    PARAMETRIZE { species = SPECIES_BULBASAUR; target = SPECIES_IVYSAUR; }
    PARAMETRIZE { species = SPECIES_VULPIX;    target = SPECIES_NINETALES; mode = EVO_MODE_ITEM_USE; stone = ITEM_FIRE_STONE; }
    PARAMETRIZE { species = SPECIES_KADABRA;   target = SPECIES_ALAKAZAM; mode = EVO_MODE_ITEM_USE; stone = ITEM_LINKING_CORD; }

    CreateMon(&mon, species, 50, 0, OTID_STRUCT_PLAYER_ID);
    EXPECT_EQ(GetEvolutionTargetSpecies(&mon, mode, stone, NULL, NULL, CHECK_EVO), target);
    SetMonData(&mon, MON_DATA_HELD_ITEM, &everstone);
    if (species == SPECIES_KADABRA && P_KADABRA_EVERSTONE >= GEN_4)
        EXPECT_EQ(GetEvolutionTargetSpecies(&mon, mode, stone, NULL, NULL, CHECK_EVO), target);
    else
        EXPECT_EQ(GetEvolutionTargetSpecies(&mon, mode, stone, NULL, NULL, CHECK_EVO), SPECIES_NONE);
}

TEST("Everstone holder passes its Nature to the Egg whichever parent it is (Gen5+)")
{
    u32 holder = 0;
    enum Item item = ITEM_NONE;

    PARAMETRIZE { item = ITEM_NONE; }
    PARAMETRIZE { item = ITEM_EVERSTONE; holder = 0; }
    PARAMETRIZE { item = ITEM_EVERSTONE; holder = 1; }

    ASSUME(P_NATURE_INHERITANCE > GEN_4);

    u32 matches = 0;
    for (u32 nature = 0; nature < NUM_NATURES; nature++)
    {
        for (u32 slot = 0; slot < DAYCARE_MON_COUNT; slot++)
        {
            struct Pokemon parent;
            // Its partner always has another Nature
            u32 parentNature = slot == holder ? nature : (nature + 1) % NUM_NATURES;
            CreateMon(&parent, SPECIES_WOBBUFFET, 50, NUM_NATURES * 4 + parentNature, OTID_STRUCT_PLAYER_ID);
            EXPECT_EQ(GetNature(&parent), parentNature);
            if (slot == holder)
                SetMonData(&parent, MON_DATA_HELD_ITEM, &item);
            gSaveBlock1Ptr->daycare.mons[slot].mon = parent.box;
        }
        TriggerPendingDaycareEgg();
        if (GetNatureFromPersonality(gSaveBlock1Ptr->daycare.offspringPersonality) == nature)
            matches++;
    }
    if (item == ITEM_EVERSTONE)
        EXPECT_EQ(matches, NUM_NATURES);
    else
        EXPECT_LT(matches, NUM_NATURES);
}

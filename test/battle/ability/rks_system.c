#include "global.h"
#include "test/battle.h"

TEST("RKS System changes Silvally's form to match its held Memory, and back without one")
{
    struct Pokemon mon;
    struct { enum Item item; enum Species species; } forms[] =
    {
        { ITEM_FIRE_MEMORY, SPECIES_SILVALLY_FIRE },
        { ITEM_WATER_MEMORY, SPECIES_SILVALLY_WATER },
        { ITEM_POTION, SPECIES_SILVALLY_NORMAL },
        { ITEM_NONE, SPECIES_SILVALLY_NORMAL },
    };

    CreateRandomMon(&mon, SPECIES_SILVALLY_NORMAL, 100);
    ASSUME(GetMonAbility(&mon) == ABILITY_RKS_SYSTEM);
    for (u32 j = 0; j < ARRAY_COUNT(forms); j++)
    {
        SetMonData(&mon, MON_DATA_HELD_ITEM, &forms[j].item);
        enum Species species = GetFormChangeTargetSpecies(&mon, FORM_CHANGE_ITEM_HOLD);
        EXPECT_EQ(species, forms[j].species);
        SetMonData(&mon, MON_DATA_SPECIES, &species);
    }
}

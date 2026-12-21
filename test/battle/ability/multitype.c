#include "global.h"
#include "test/battle.h"

TEST("Multitype changes Arceus's form to match its held Plate, and back without one")
{
    struct Pokemon mon;
    struct { enum Item item; enum Species species; } forms[] =
    {
        { ITEM_FLAME_PLATE, SPECIES_ARCEUS_FIRE },
        { ITEM_SPLASH_PLATE, SPECIES_ARCEUS_WATER },
        { ITEM_POTION, SPECIES_ARCEUS_NORMAL },
        { ITEM_NONE, SPECIES_ARCEUS_NORMAL },
    };

    CreateRandomMon(&mon, SPECIES_ARCEUS_NORMAL, 100);
    ASSUME(GetMonAbility(&mon) == ABILITY_MULTITYPE);
    for (u32 j = 0; j < ARRAY_COUNT(forms); j++)
    {
        SetMonData(&mon, MON_DATA_HELD_ITEM, &forms[j].item);
        enum Species species = GetFormChangeTargetSpecies(&mon, FORM_CHANGE_ITEM_HOLD);
        EXPECT_EQ(species, forms[j].species);
        SetMonData(&mon, MON_DATA_SPECIES, &species);
    }
}

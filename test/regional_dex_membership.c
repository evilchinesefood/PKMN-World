#include "global.h"
#include "pokemon.h"
#include "regions.h"
#include "test/test.h"

// The trade gates that run before the National Dex is enabled (src/trade.c: the link trade menu,
// the Union Room trading board and Spin Trade) ask IsSpeciesInRegionalDex whether a species belongs
// to the player's own dex. Two things have to hold for that answer to mean anything: it must follow
// the campaign region, Johto included, and it must be able to say no.
TEST("A species is in the regional dex only when the campaign region's dex lists it")
{
    static const struct
    {
        enum Species species;
        bool32 inKanto;
        bool32 inJohto;
        bool32 inHoenn;
    } sCases[] =
    {
        { SPECIES_BULBASAUR,  TRUE,  FALSE, FALSE },
        { SPECIES_CHARMANDER, TRUE,  FALSE, FALSE },
        { SPECIES_MEW,        TRUE,  FALSE, FALSE },
        { SPECIES_CHIKORITA,  FALSE, TRUE,  FALSE },
        { SPECIES_TOTODILE,   FALSE, TRUE,  FALSE },
        { SPECIES_CELEBI,     FALSE, TRUE,  FALSE },
        { SPECIES_TREECKO,    FALSE, FALSE, TRUE  },
        { SPECIES_MUDKIP,     FALSE, FALSE, TRUE  },
    };
    enum Region savedRegion = gCurrentRegion;
    u32 i;

    for (i = 0; i < ARRAY_COUNT(sCases); i++)
    {
        gCurrentRegion = REGION_KANTO;
        EXPECT_EQ(IsSpeciesInRegionalDex(sCases[i].species), sCases[i].inKanto);
        gCurrentRegion = REGION_JOHTO;
        EXPECT_EQ(IsSpeciesInRegionalDex(sCases[i].species), sCases[i].inJohto);
        gCurrentRegion = REGION_HOENN;
        EXPECT_EQ(IsSpeciesInRegionalDex(sCases[i].species), sCases[i].inHoenn);
    }

    gCurrentRegion = savedRegion;
}

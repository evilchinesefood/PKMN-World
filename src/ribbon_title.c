#include "global.h"
#include "pokemon.h"
#include "ribbon_title.h"

// Battle titles adapted from Kobazco and Syreldar (pokeemerald-expansion #10722).
// The order is part of the save format.
static const struct
{
    u8 ribbon;
    const u8 *title;
} sRibbonTitles[] =
{
    {MON_DATA_CHAMPION_RIBBON, COMPOUND_STRING("the Champion")},
    {MON_DATA_WINNING_RIBBON, COMPOUND_STRING("the Veteran")},
    {MON_DATA_VICTORY_RIBBON, COMPOUND_STRING("the Veteran Victor")},
    {MON_DATA_ARTIST_RIBBON, COMPOUND_STRING("the Model for Paintings")},
    {MON_DATA_EFFORT_RIBBON, COMPOUND_STRING("the Once Well-Trained")},
    {MON_DATA_MARINE_RIBBON, COMPOUND_STRING("the Battle Champion")},
    {MON_DATA_LAND_RIBBON, COMPOUND_STRING("the Regional Champion")},
    {MON_DATA_SKY_RIBBON, COMPOUND_STRING("the National Champion")},
    {MON_DATA_COUNTRY_RIBBON, COMPOUND_STRING("the Victor")},
    {MON_DATA_NATIONAL_RIBBON, COMPOUND_STRING("the Triumphant")},
    {MON_DATA_EARTH_RIBBON, COMPOUND_STRING("the 100x Victorious")},
    {MON_DATA_WORLD_RIBBON, COMPOUND_STRING("the World Conqueror")},
};

STATIC_ASSERT(ARRAY_COUNT(sRibbonTitles) == RIBBON_TITLE_COUNT, RibbonTitleCount);

const u8 *GetRibbonTitle(struct BoxPokemon *mon, u32 id)
{
    if (id == 0 || id > ARRAY_COUNT(sRibbonTitles))
        return NULL;
    if (!GetBoxMonData(mon, sRibbonTitles[id - 1].ribbon))
        return NULL;
    return sRibbonTitles[id - 1].title;
}

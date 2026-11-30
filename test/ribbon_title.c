#include "global.h"
#include "pokemon.h"
#include "ribbon_title.h"
#include "string_util.h"
#include "test/test.h"

TEST("Ribbon titles require the matching earned ribbon and leave the nickname intact")
{
    struct Pokemon mon;
    u32 id = 0;
    u8 name[POKEMON_NAME_LENGTH + 1];
    static const u8 nickname[] = _("WWWWWWWWWWWW");
    for (u32 i = 1; i <= RIBBON_TITLE_COUNT; i++)
        PARAMETRIZE { id = i; }

    CreateMon(&mon, SPECIES_PIKACHU, 20, 12345, OTID_STRUCT_PRESET(54321));
    SetMonData(&mon, MON_DATA_NICKNAME, nickname);
    SetMonData(&mon, MON_DATA_COOL_RIBBON, &(u8){4});
    EXPECT_EQ(GetMonData(&mon, MON_DATA_ASSIGNED_TITLE), 0);
    EXPECT(GetRibbonTitle(&mon.box, id) == NULL);
    SetMonData(&mon, MON_DATA_ASSIGNED_TITLE, &id);
    EXPECT_EQ(GetMonData(&mon, MON_DATA_ASSIGNED_TITLE), 0);

    SetMonData(&mon, MON_DATA_CHAMPION_RIBBON + id - 1, &(u8){TRUE});
    EXPECT(GetRibbonTitle(&mon.box, id) != NULL);
    SetMonData(&mon, MON_DATA_ASSIGNED_TITLE, &id);
    EXPECT_EQ(GetMonData(&mon, MON_DATA_ASSIGNED_TITLE), id);
    EXPECT(GetRibbonTitle(&mon.box, 0) == NULL);
    EXPECT(GetRibbonTitle(&mon.box, RIBBON_TITLE_COUNT + 1) == NULL);
    EXPECT(GetRibbonTitle(&mon.box, 0xFFFFFFFF) == NULL);
    SetMonData(&mon, MON_DATA_CHAMPION_RIBBON + id - 1, &(u8){FALSE});
    EXPECT(GetRibbonTitle(&mon.box, GetMonData(&mon, MON_DATA_ASSIGNED_TITLE)) == NULL);
    SetMonData(&mon, MON_DATA_ASSIGNED_TITLE, &(u8){0});
    EXPECT_EQ(GetMonData(&mon, MON_DATA_ASSIGNED_TITLE), 0);
    GetMonData(&mon, MON_DATA_NICKNAME, name);
    EXPECT_EQ(StringCompare(name, nickname), 0);
}

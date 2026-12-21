#include "global.h"
#include "item.h"
#include "pokemon.h"
#include "test/test.h"
#include "constants/items.h"
#include "constants/pokemon.h"

// Nothing about the Soothe Bell happens on the battle screen, so this is a plain test on the function
// every friendship event goes through.
TEST("Soothe Bell raises friendship gains by half and leaves losses alone")
{
    struct Pokemon mon;
    u32 event = 0, start = 0, plain = 0, bell = 0;
    metloc_u8_t metLocation = METLOC_IN_GAME_TRADE; // Rules out the bonus for the place it was met

    PARAMETRIZE { event = FRIENDSHIP_EVENT_GROW_LEVEL;  start = 50;  plain = 55;  bell = 57; }
    PARAMETRIZE { event = FRIENDSHIP_EVENT_GROW_LEVEL;  start = 150; plain = 153; bell = 154; }
    PARAMETRIZE { event = FRIENDSHIP_EVENT_GROW_LEVEL;  start = 210; plain = 212; bell = 213; }
    PARAMETRIZE { event = FRIENDSHIP_EVENT_GROW_LEVEL;  start = 254; plain = 255; bell = 255; }
    PARAMETRIZE { event = FRIENDSHIP_EVENT_FAINT_SMALL; start = 50;  plain = 49;  bell = 49; }
    PARAMETRIZE { event = FRIENDSHIP_EVENT_FAINT_LARGE; start = 210; plain = 200; bell = 200; }

    ASSUME(GetItemHoldEffect(ITEM_SOOTHE_BELL) == HOLD_EFFECT_FRIENDSHIP_UP);

    for (u32 j = 0; j < 2; j++)
    {
        u32 friendship = start;
        enum Item item = j == 0 ? ITEM_NONE : ITEM_SOOTHE_BELL;
        CreateMon(&mon, SPECIES_WOBBUFFET, 20, 0, OTID_STRUCT_PLAYER_ID);
        SetMonData(&mon, MON_DATA_MET_LOCATION, &metLocation);
        SetMonData(&mon, MON_DATA_FRIENDSHIP, &friendship);
        SetMonData(&mon, MON_DATA_HELD_ITEM, &item);
        AdjustFriendship(&mon, event);
        EXPECT_EQ(GetMonData(&mon, MON_DATA_FRIENDSHIP), j == 0 ? plain : bell);
    }
}

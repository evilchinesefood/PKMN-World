#include "global.h"
#include "event_data.h"
#include "pokemon.h"
#include "string_util.h"
#include "constants/trade.h"
#include "test/test.h"

void Test_BufferInGameTradeMonName(void);

TEST("In-game trade completion buffers the requested and received species independently of party order")
{
    gSpecialVar_0x8004 = 1;
    gSpecialVar_0x8005 = INGAME_TRADE_SEEDOT;
    CreateMon(&gParties[B_TRAINER_PLAYER][0], SPECIES_MAGIKARP, 10, 0, OTID_STRUCT_PRESET(0));
    Test_BufferInGameTradeMonName();
    EXPECT_EQ(StringCompare(gStringVar1, GetSpeciesName(SPECIES_RALTS)), 0);
    EXPECT_EQ(StringCompare(gStringVar2, GetSpeciesName(SPECIES_SEEDOT)), 0);

    // This trader's ID is larger than every valid party index.
    gSpecialVar_0x8005 = INGAME_TRADE_ONIX;
    Test_BufferInGameTradeMonName();
    EXPECT_EQ(StringCompare(gStringVar1, GetSpeciesName(SPECIES_BELLSPROUT)), 0);
    EXPECT_EQ(StringCompare(gStringVar2, GetSpeciesName(SPECIES_ONIX)), 0);
}

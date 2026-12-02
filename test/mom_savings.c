#include "global.h"
#include "event_data.h"
#include "mom_savings.h"
#include "test/test.h"

static void SetBalance(u32 balance)
{
    VarSet(VAR_MOM_SAVINGS_LO, balance & 0xFFFF);
    VarSet(VAR_MOM_SAVINGS_HI, balance >> 16);
}

TEST("Mom savings: nothing is taken while saving is off")
{
    FlagClear(FLAG_MOM_SAVINGS_ON);
    SetBalance(500);
    EXPECT_EQ(MomSavings_TakeShareOfWinnings(1000), 0);
    EXPECT_EQ(MomSavings_GetBalance(), 500);
}

TEST("Mom savings: a quarter of the winnings is taken, rounded down")
{
    u32 winnings, share;

    PARAMETRIZE { winnings = 1000; share = 250; }
    PARAMETRIZE { winnings = 64;   share = 16; }
    PARAMETRIZE { winnings = 7;    share = 1; }
    PARAMETRIZE { winnings = 4;    share = 1; }
    PARAMETRIZE { winnings = 3;    share = 0; }
    PARAMETRIZE { winnings = 0;    share = 0; }

    FlagSet(FLAG_MOM_SAVINGS_ON);
    SetBalance(100);
    EXPECT_EQ(MomSavings_TakeShareOfWinnings(winnings), share);
    EXPECT_EQ(MomSavings_GetBalance(), 100 + share);
}

TEST("Mom savings: the share stops at the account limit")
{
    u32 balance, share;

    PARAMETRIZE { balance = 999900; share = 99; }
    PARAMETRIZE { balance = 999999; share = 0; }

    FlagSet(FLAG_MOM_SAVINGS_ON);
    SetBalance(balance);
    EXPECT_EQ(MomSavings_TakeShareOfWinnings(1000), share);
    EXPECT_EQ(MomSavings_GetBalance(), 999999);
}

TEST("Mom savings: the balance carries past 65535")
{
    FlagSet(FLAG_MOM_SAVINGS_ON);
    SetBalance(65000);
    EXPECT_EQ(MomSavings_TakeShareOfWinnings(4000), 1000);
    EXPECT_EQ(MomSavings_GetBalance(), 66000);
    EXPECT_EQ(VarGet(VAR_MOM_SAVINGS_HI), 1);
}

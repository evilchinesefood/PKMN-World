#include "global.h"
#include "mom_savings.h"
#include "event_data.h"
#include "main.h"
#include "menu.h"
#include "money.h"
#include "script.h"
#include "script_menu.h"
#include "sound.h"
#include "string_util.h"
#include "task.h"
#include "text.h"
#include "window.h"
#include "constants/songs.h"

// The balance is a 20-bit number kept in two Johto vars, so it needs no save field of its own
// and is readable from every region.
u32 MomSavings_GetBalance(void)
{
    return VarGet(VAR_MOM_SAVINGS_LO) | (VarGet(VAR_MOM_SAVINGS_HI) << 16);
}

static void SetBalance(u32 balance)
{
    VarSet(VAR_MOM_SAVINGS_LO, balance & 0xFFFF);
    VarSet(VAR_MOM_SAVINGS_HI, balance >> 16);
}

// Returns the part of a trainer's prize money that went to Mom. The caller pays the rest out.
u32 MomSavings_TakeShareOfWinnings(u32 winnings)
{
    u32 balance, share;

    if (!FlagGet(FLAG_MOM_SAVINGS_ON))
        return 0;

    balance = MomSavings_GetBalance();
    share = winnings * MOM_SAVINGS_SHARE_PERCENT / 100;
    if (share > MOM_SAVINGS_MAX - balance)
        share = MOM_SAVINGS_MAX - balance;

    SetBalance(balance + share);
    return share;
}

static u32 GetTransferLimit(bool32 isWithdrawal)
{
    u32 wallet = GetMoney(&gSaveBlock1Ptr->money);
    u32 balance = MomSavings_GetBalance();

    if (isWithdrawal)
        return min(balance, MAX_MONEY - wallet);
    return min(wallet, MOM_SAVINGS_MAX - balance);
}

void MomSavings_BufferBalance(void)
{
    u32 balance = MomSavings_GetBalance();

    ConvertIntToDecimalStringN(gStringVar1, balance, STR_CONV_MODE_LEFT_ALIGN, 6);
    gSpecialVar_Result = (balance != 0);
}

// VAR_0x8004: FALSE for a deposit, TRUE for a withdrawal.
void MomSavings_CheckTransfer(void)
{
    bool32 isWithdrawal = gSpecialVar_0x8004;
    u32 source = isWithdrawal ? MomSavings_GetBalance() : GetMoney(&gSaveBlock1Ptr->money);

    if (source == 0)
        gSpecialVar_Result = MOM_TRANSFER_SOURCE_EMPTY;
    else if (GetTransferLimit(isWithdrawal) == 0)
        gSpecialVar_Result = MOM_TRANSFER_DEST_FULL;
    else
        gSpecialVar_Result = MOM_TRANSFER_OK;
}

#define NUM_AMOUNT_DIGITS 6
#define DIGIT_WIDTH       8

#define tWindowId     data[0]
#define tDigit        data[1] // 0 is the ones digit
#define tIsWithdrawal data[2]

static EWRAM_DATA u32 sAmount = 0;
static EWRAM_DATA u32 sMaxAmount = 0;

static const u32 sPlaceValues[NUM_AMOUNT_DIGITS] = {1, 10, 100, 1000, 10000, 100000};
static const u8 sTextColor_Digit[] = {TEXT_COLOR_WHITE, TEXT_COLOR_DARK_GRAY, TEXT_COLOR_LIGHT_GRAY};
static const u8 sTextColor_SelectedDigit[] = {TEXT_COLOR_WHITE, TEXT_COLOR_RED, TEXT_COLOR_LIGHT_RED};

static void PrintAmount(u8 taskId)
{
    s16 *data = gTasks[taskId].data;
    u8 digits[NUM_AMOUNT_DIGITS + 1];
    u8 glyph[2] = {EOS, EOS};

    FillWindowPixelBuffer(tWindowId, PIXEL_FILL(TEXT_COLOR_WHITE));
    AddTextPrinterParameterized3(tWindowId, FONT_NORMAL, 2, 1, sTextColor_Digit, TEXT_SKIP_DRAW, COMPOUND_STRING("¥"));
    ConvertIntToDecimalStringN(digits, sAmount, STR_CONV_MODE_LEADING_ZEROS, NUM_AMOUNT_DIGITS);
    for (u32 i = 0; i < NUM_AMOUNT_DIGITS; i++)
    {
        bool32 selected = (NUM_AMOUNT_DIGITS - 1 - i == (u32)tDigit);
        glyph[0] = digits[i];
        AddTextPrinterParameterized3(tWindowId, FONT_NORMAL, 12 + i * DIGIT_WIDTH, 1,
                                     selected ? sTextColor_SelectedDigit : sTextColor_Digit, TEXT_SKIP_DRAW, glyph);
    }
    CopyWindowToVram(tWindowId, COPYWIN_FULL);
}

static void CloseAmountInput(u8 taskId, bool32 moved)
{
    ConvertIntToDecimalStringN(gStringVar2, sAmount, STR_CONV_MODE_LEFT_ALIGN, NUM_AMOUNT_DIGITS);
    gSpecialVar_Result = moved;
    ClearToTransparentAndRemoveWindow(gTasks[taskId].tWindowId);
    DestroyTask(taskId);
    ScriptContext_Enable();
}

static void Task_AmountInput(u8 taskId)
{
    s16 *data = gTasks[taskId].data;
    u32 place = sPlaceValues[tDigit];

    if (JOY_REPEAT(DPAD_UP))
    {
        sAmount = min(sAmount + place, sMaxAmount);
        PlaySE(SE_SELECT);
        PrintAmount(taskId);
    }
    else if (JOY_REPEAT(DPAD_DOWN))
    {
        sAmount = (sAmount > place) ? sAmount - place : 0;
        PlaySE(SE_SELECT);
        PrintAmount(taskId);
    }
    else if (JOY_NEW(DPAD_LEFT))
    {
        if (tDigit < NUM_AMOUNT_DIGITS - 1)
        {
            tDigit++;
            PlaySE(SE_SELECT);
            PrintAmount(taskId);
        }
    }
    else if (JOY_NEW(DPAD_RIGHT))
    {
        if (tDigit > 0)
        {
            tDigit--;
            PlaySE(SE_SELECT);
            PrintAmount(taskId);
        }
    }
    else if (JOY_NEW(A_BUTTON))
    {
        if (sAmount == 0)
        {
            PlaySE(SE_SELECT);
            CloseAmountInput(taskId, FALSE);
        }
        else
        {
            u32 balance = MomSavings_GetBalance();

            if (tIsWithdrawal)
            {
                SetBalance(balance - sAmount);
                AddMoney(&gSaveBlock1Ptr->money, sAmount);
            }
            else
            {
                RemoveMoney(&gSaveBlock1Ptr->money, sAmount);
                SetBalance(balance + sAmount);
            }
            PlaySE(SE_SHOP);
            CloseAmountInput(taskId, TRUE);
        }
    }
    else if (JOY_NEW(B_BUTTON))
    {
        sAmount = 0;
        PlaySE(SE_SELECT);
        CloseAmountInput(taskId, FALSE);
    }
}

// Opens the amount picker and waits. VAR_RESULT is TRUE when money moved, and STR_VAR_2 holds the amount
// (not STR_VAR_1: updatemoneybox prints the wallet through it while Mom names the amount).
static void OpenAmountInput(bool32 isWithdrawal)
{
    u8 taskId = CreateTask(Task_AmountInput, 8);
    s16 *data = gTasks[taskId].data;

    sAmount = 0;
    sMaxAmount = GetTransferLimit(isWithdrawal);
    tIsWithdrawal = isWithdrawal;
    tDigit = 0;
    while (tDigit < NUM_AMOUNT_DIGITS - 1 && sPlaceValues[tDigit + 1] <= sMaxAmount)
        tDigit++;

    tWindowId = CreateWindowFromRect(19, 9, 8, 2);
    SetStandardWindowBorderStyle(tWindowId, FALSE);
    PrintAmount(taskId);
}

void MomSavings_OpenDepositInput(void)
{
    OpenAmountInput(FALSE);
}

void MomSavings_OpenWithdrawInput(void)
{
    OpenAmountInput(TRUE);
}

#undef tWindowId
#undef tDigit
#undef tIsWithdrawal

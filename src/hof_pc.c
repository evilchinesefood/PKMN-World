#include "global.h"
#include "hall_of_fame.h"
#include "hall_of_fame_frlg.h"
#include "main.h"
#include "palette.h"
#include "overworld.h"
#include "regions.h"
#include "script.h"
#include "script_menu.h"
#include "task.h"
#include "constants/rgb.h"

static void ReshowPCMenuAfterHallOfFamePC(void);
static void Task_WaitForPaletteFade(u8);

void AccessHallOfFamePC(void)
{
    // The Hall of Fame is the player's own record, so the screen that shows it belongs to their
    // CAMPAIGN, not to the map the PC stands on. Every Battle Frontier map reads as Hoenn under
    // GetCurrentRegion(), which handed a Kanto champion Emerald's Hall of Fame there.
    if (GetActiveRegion() == REGION_KANTO)
        SetMainCallback2(CB2_InitHofPC);
    else
        SetMainCallback2(CB2_DoHallOfFamePC);
    LockPlayerFieldControls();
}

void ReturnFromHallOfFamePC(void)
{
    SetMainCallback2(CB2_ReturnToField);
    gFieldCallback = ReshowPCMenuAfterHallOfFamePC;
}

static void ReshowPCMenuAfterHallOfFamePC(void)
{
    LockPlayerFieldControls();
    Overworld_PlaySpecialMapMusic();
    ScriptMenu_CreatePCMultichoice();
    ScriptMenu_DisplayPCStartupPrompt();
    BeginNormalPaletteFade(PALETTES_ALL, 0, 0x10, 0, RGB_BLACK);
    CreateTask(Task_WaitForPaletteFade, 10);
}

static void Task_WaitForPaletteFade(u8 taskId)
{
    if (!gPaletteFade.active)
        DestroyTask(taskId);
}

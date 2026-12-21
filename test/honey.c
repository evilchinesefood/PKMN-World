#include "global.h"
#include "event_data.h"
#include "field_weather.h"
#include "item.h"
#include "item_menu.h"
#include "main.h"
#include "malloc.h"
#include "menu.h"
#include "overworld.h"
#include "task.h"
#include "text.h"
#include "window.h"
#include "test/test.h"
#include "constants/field_weather.h"
#include "constants/flags.h"
#include "constants/items.h"

static void Task_HoneyBag(u8 taskId)
{
}

TEST("Honey keeps a Safari Game, Strength and Flash going")
{
    enum Item item = ITEM_HONEY;
    u32 savedWeatherState = gWeatherPtr->palProcessingState;
    MainCallback savedCallback = gFieldCallback;
    u32 bagTask, fieldTask;

    ASSUME(GetItemFieldFunc(ITEM_HONEY) != NULL);
    EXPECT(AddBagItem(item, 2));
    FlagSet(FLAG_SYS_SAFARI_MODE);
    FlagSet(FLAG_SYS_USE_STRENGTH);
    FlagSet(FLAG_SYS_USE_FLASH);

    // Use it from the Bag, then let the field run what the Bag left for it
    ResetTasks();
    InitStandardTextBoxWindows();
    gBagMenu = AllocZeroed(sizeof(*gBagMenu));
    gSpecialVar_ItemId = item;
    bagTask = CreateTask(Task_HoneyBag, 0);
    GetItemFieldFunc(item)(bagTask);
    EXPECT(gBagMenu->newScreenCallback == CB2_ReturnToField);
    Free(gBagMenu);
    gBagMenu = NULL;
    ResetTasks();
    gFieldCallback();
    gWeatherPtr->palProcessingState = WEATHER_PAL_STATE_IDLE;
    for (fieldTask = 0; fieldTask < NUM_TASKS && !gTasks[fieldTask].isActive; fieldTask++)
        ;
    ASSUME(fieldTask < NUM_TASKS);
    gTasks[fieldTask].func(fieldTask);

    EXPECT_EQ(CountTotalItemQuantityInBag(item), 1);
    EXPECT(FlagGet(FLAG_SYS_SAFARI_MODE));
    EXPECT(FlagGet(FLAG_SYS_USE_STRENGTH));
    EXPECT(FlagGet(FLAG_SYS_USE_FLASH));

    ResetTasks();
    DeactivateAllTextPrinters();
    FreeAllWindowBuffers();
    gFieldCallback = savedCallback;
    gWeatherPtr->palProcessingState = savedWeatherState;
}

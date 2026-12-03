#include "global.h"
#include "battle.h"
#include "event_data.h"
#include "field_player_avatar.h"
#include "overworld.h"
#include "regions.h"
#include "main.h"
#include "pokeblock.h"
#include "safari_zone.h"
#include "script.h"
#include "string_util.h"
#include "tv.h"
#include "constants/game_stat.h"
#include "field_screen_effect.h"
#include "field_camera.h"
#include "fieldmap.h"
#include "tilesets.h"
#include "constants/metatile_labels.h"

struct PokeblockFeeder
{
    /*0x00*/ s16 x;
    /*0x02*/ s16 y;
    /*0x04*/ s8 mapNum;
    /*0x05*/ u8 stepCounter;
    /*0x08*/ struct Pokeblock pokeblock;
};

// One entry per feeder tile in the six areas. ValidateSafariFeeders.py checks the count.
#define NUM_POKEBLOCK_FEEDERS 11

extern const u8 SafariZone_EventScript_TimesUp[];
extern const u8 SafariZone_EventScript_RetirePrompt[];
extern const u8 SafariZone_EventScript_OutOfBalls[];

EWRAM_DATA u8 gNumSafariBalls = 0;
EWRAM_DATA u16 gSafariZoneStepCounter = 0;
EWRAM_DATA static u8 sSafariZoneCaughtMons = 0;
EWRAM_DATA static u8 sSafariZonePkblkUses = 0;
EWRAM_DATA static struct PokeblockFeeder sPokeblockFeeders[NUM_POKEBLOCK_FEEDERS] = {0};

static void ClearAllPokeblockFeeders(void);
static void DecrementFeederStepCounters(void);

bool32 GetSafariZoneFlag(void)
{
    return FlagGet(FLAG_SYS_SAFARI_MODE);
}

void SetSafariZoneFlag(void)
{
    FlagSet(FLAG_SYS_SAFARI_MODE);
}

void ResetSafariZoneFlag(void)
{
    FlagClear(FLAG_SYS_SAFARI_MODE);
}

void EnterSafariMode(void)
{
    IncrementGameStat(GAME_STAT_ENTERED_SAFARI_ZONE);
    SetSafariZoneFlag();
    ClearAllPokeblockFeeders();
    gNumSafariBalls = 30;
    if (GetCurrentRegion() == REGION_KANTO)
        gSafariZoneStepCounter = 600;
    else
        gSafariZoneStepCounter = 500;
    sSafariZoneCaughtMons = 0;
    sSafariZonePkblkUses = 0;
}

void ExitSafariMode(void)
{
    TryPutSafariFanClubOnAir(sSafariZoneCaughtMons, sSafariZonePkblkUses);
    ResetSafariZoneFlag();
    ClearAllPokeblockFeeders();
    gNumSafariBalls = 0;
    gSafariZoneStepCounter = 0;
}

// #5: pay-to-continue extension - refill balls + steps to a fresh session (region-aware,
// matching EnterSafariMode) instead of ejecting when the step counter hits 0.
void ExtendSafariZone(void)
{
    gNumSafariBalls = 30;
    if (GetCurrentRegion() == REGION_KANTO)
        gSafariZoneStepCounter = 600;
    else
        gSafariZoneStepCounter = 500;
}

// Read by the trail boards inside each park so their step count is the live budget.
u16 GetSafariZoneStepsRemaining(void)
{
    return gSafariZoneStepCounter;
}

bool8 SafariZoneTakeStep(void)
{
    if (GetSafariZoneFlag() == FALSE)
    {
        return FALSE;
    }

    DecrementFeederStepCounters();
    gSafariZoneStepCounter--;
    if (gSafariZoneStepCounter == 0)
    {
        ScriptContext_SetupScript(SafariZone_EventScript_TimesUp);
        return TRUE;
    }
    return FALSE;
}

void SafariZoneRetirePrompt(void)
{
    ScriptContext_SetupScript(SafariZone_EventScript_RetirePrompt);
}

void CB2_EndSafariBattle(void)
{
    sSafariZonePkblkUses += gBattleResults.pokeblockThrows;
    if (gBattleOutcome == B_OUTCOME_CAUGHT)
        sSafariZoneCaughtMons++;
    if (gNumSafariBalls != 0)
    {
        SetMainCallback2(CB2_ReturnToField);
    }
    else if (gBattleOutcome == B_OUTCOME_NO_SAFARI_BALLS || gBattleOutcome == B_OUTCOME_CAUGHT)
    {
        // Out of balls: back to the field for the pay-to-continue prompt (mirrors times-up)
        // instead of the old instant warp-out.
        ScriptContext_SetupScript(SafariZone_EventScript_OutOfBalls);
        ScriptContext_Stop();
        SetMainCallback2(CB2_ReturnToFieldContinueScriptPlayMapMusic);
    }
}

static void ClearPokeblockFeeder(u8 index)
{
    memset(&sPokeblockFeeders[index], 0, sizeof(struct PokeblockFeeder));
}

static bool32 IsLoadedFeederMetatile(u32 metatileId)
{
    return metatileId >= METATILE_Lilycove_PokeblockFeeder_Loaded
        && metatileId < METATILE_Lilycove_PokeblockFeeder_Loaded + PBLOCK_CLR_GOLD;
}

// Shows a feeder as empty (PBLOCK_CLR_NONE) or holding a block of the given color.
// Returns FALSE if the tile is not a Hoenn Safari Zone feeder.
static bool32 SetPokeblockFeederMetatile(s32 x, s32 y, u32 color)
{
    u32 current = MapGridGetMetatileIdAt(x, y);
    u32 wanted = (color == PBLOCK_CLR_NONE) ? METATILE_Lilycove_PokeblockFeeder : METATILE_Lilycove_PokeblockFeeder_Loaded + color - 1;

    if (gMapHeader.mapLayout->secondaryTileset != &gTileset_Lilycove
     || (current != METATILE_Lilycove_PokeblockFeeder && !IsLoadedFeederMetatile(current)))
        return FALSE;

    MapGridSetMetatileIdAt(x, y, wanted | (MapGridGetCollisionAt(x, y) << MAPGRID_COLLISION_SHIFT));
    return TRUE;
}

// Finds a feeder's cell in the loaded map grid. A feeder of a connected area lies in the border
// strip drawn from that area, where the player can see it across the boundary and where the
// map view carried over a crossing is copied from. Returns FALSE if the feeder is on neither.
static bool32 GetPokeblockFeederGridPos(const struct PokeblockFeeder *feeder, s32 *x, s32 *y)
{
    const struct MapConnections *connections = gMapHeader.connections;
    s32 i;

    *x = feeder->x;
    *y = feeder->y;
    if (feeder->mapNum == gSaveBlock1Ptr->location.mapNum)
        return TRUE;
    if (connections == NULL)
        return FALSE;

    for (i = 0; i < connections->count; i++)
    {
        const struct MapConnection *connection = &connections->connections[i];
        const struct MapLayout *layout;

        if (connection->mapGroup != gSaveBlock1Ptr->location.mapGroup || connection->mapNum != feeder->mapNum)
            continue;

        layout = GetMapHeaderFromConnection(connection)->mapLayout;
        switch (connection->direction)
        {
        case CONNECTION_SOUTH:
            *x += connection->offset;
            *y += gMapHeader.mapLayout->height;
            return TRUE;
        case CONNECTION_NORTH:
            *x += connection->offset;
            *y -= layout->height;
            return TRUE;
        case CONNECTION_WEST:
            *x -= layout->width;
            *y += connection->offset;
            return TRUE;
        case CONNECTION_EAST:
            *x += gMapHeader.mapLayout->width;
            *y += connection->offset;
            return TRUE;
        }
    }
    return FALSE;
}

// Run when a map loads. A saved map view can hold a block whose feeder has since emptied,
// so every loaded tile is cleared before the live feeders in the grid are drawn.
void SafariZoneRefreshPokeblockFeederTiles(void)
{
    s32 x, y;
    u32 i;

    if (gMapHeader.mapLayout->secondaryTileset != &gTileset_Lilycove)
        return;

    for (y = 0; y < gBackupMapLayout.height; y++)
    {
        for (x = 0; x < gBackupMapLayout.width; x++)
        {
            if (IsLoadedFeederMetatile(MapGridGetMetatileIdAt(x, y)))
                SetPokeblockFeederMetatile(x, y, PBLOCK_CLR_NONE);
        }
    }

    for (i = 0; i < NUM_POKEBLOCK_FEEDERS; i++)
    {
        if (sPokeblockFeeders[i].stepCounter != 0 && GetPokeblockFeederGridPos(&sPokeblockFeeders[i], &x, &y))
            SetPokeblockFeederMetatile(x, y, sPokeblockFeeders[i].pokeblock.color);
    }
}

static void ClearAllPokeblockFeeders(void)
{
    memset(sPokeblockFeeders, 0, sizeof(sPokeblockFeeders));
}

void GetPokeblockFeederInFront(void)
{
    s16 x, y;
    u16 i;

    GetXYCoordsOneStepInFrontOfPlayer(&x, &y);

    for (i = 0; i < NUM_POKEBLOCK_FEEDERS; i++)
    {
        if (gSaveBlock1Ptr->location.mapNum == sPokeblockFeeders[i].mapNum
         && sPokeblockFeeders[i].x == x
         && sPokeblockFeeders[i].y == y)
        {
            gSpecialVar_Result = i;
            StringCopy(gStringVar1, gPokeblockNames[sPokeblockFeeders[i].pokeblock.color]);
            ConvertIntToDecimalStringN(gStringVar2, sPokeblockFeeders[i].stepCounter, STR_CONV_MODE_LEFT_ALIGN, 3);
            return;
        }
    }

    gSpecialVar_Result = -1;
}

void GetPokeblockFeederWithinRange(void)
{
    s16 x, y;
    u16 i;

    PlayerGetDestCoords(&x, &y);

    for (i = 0; i < NUM_POKEBLOCK_FEEDERS; i++)
    {
        if (gSaveBlock1Ptr->location.mapNum == sPokeblockFeeders[i].mapNum)
        {
            // Each feeder is measured from the player's own tile, so one out of range does not
            // throw off the next.
            s32 distX = x - sPokeblockFeeders[i].x;
            s32 distY = y - sPokeblockFeeders[i].y;
            if (distX < 0)
                distX *= -1;
            if (distY < 0)
                distY *= -1;
            if ((distX + distY) <= 5)
            {
                gSpecialVar_Result = i;
                return;
            }
        }
    }

    gSpecialVar_Result = -1;
}

struct Pokeblock *SafariZoneGetActivePokeblock(void)
{
    GetPokeblockFeederWithinRange();

    if (gSpecialVar_Result == 0xFFFF)
        return NULL;
    else
        return &sPokeblockFeeders[gSpecialVar_Result].pokeblock;
}

void SafariZoneActivatePokeblockFeeder(u8 pkblId)
{
    s16 x, y;
    u8 i;

    for (i = 0; i < NUM_POKEBLOCK_FEEDERS; i++)
    {
        // Find free entry in sPokeblockFeeders
        if (sPokeblockFeeders[i].mapNum == 0
         && sPokeblockFeeders[i].x == 0
         && sPokeblockFeeders[i].y == 0)
        {
            // Initialize Pokeblock feeder
            GetXYCoordsOneStepInFrontOfPlayer(&x, &y);
            sPokeblockFeeders[i].mapNum = gSaveBlock1Ptr->location.mapNum;
            sPokeblockFeeders[i].pokeblock = gSaveBlock1Ptr->pokeblocks[pkblId];
            sPokeblockFeeders[i].stepCounter = 100;
            sPokeblockFeeders[i].x = x;
            sPokeblockFeeders[i].y = y;
            SetPokeblockFeederMetatile(x, y, sPokeblockFeeders[i].pokeblock.color);
            break;
        }
    }
}

static void DecrementFeederStepCounters(void)
{
    u8 i;

    for (i = 0; i < NUM_POKEBLOCK_FEEDERS; i++)
    {
        if (sPokeblockFeeders[i].stepCounter != 0)
        {
            sPokeblockFeeders[i].stepCounter--;
            if (sPokeblockFeeders[i].stepCounter == 0)
            {
                s32 x, y;

                if (GetPokeblockFeederGridPos(&sPokeblockFeeders[i], &x, &y)
                 && SetPokeblockFeederMetatile(x, y, PBLOCK_CLR_NONE))
                    CurrentMapDrawMetatileAt(x, y);
                ClearPokeblockFeeder(i);
            }
        }
    }
}

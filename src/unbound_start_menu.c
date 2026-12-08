// Unbound-style graphical start menu, ported from miriamlefae/pokeemerald-expansion
// branch feat/usm/upcoming (tip 340662ce). Port changes for PKMN-World:
//  - gated behind PW_GRAPHICAL_START_MENU (config/start_menu.h)
//  - clock/date row stripped (play-time display was deliberately removed from this game)
//  - Quests icon added, wired to the classic menu's Task_QuestMenu_OpenFromStartMenu
//  - sUsmModeCallbacks const-ified and sUsmMenuCallback moved to EWRAM (no IWRAM growth)
//  - gSaveBlock3Ptr->region.usmSaved fully validated before use (count, item range,
//    duplicates) - it lives in un-checksummed flash, so any bad byte wipes the list
#include "global.h"
#include "config/start_menu.h"

#if PW_GRAPHICAL_START_MENU

#include "assertf.h"
#include "battle_pike.h"
#include "battle_pyramid.h"
#include "battle_pyramid_bag.h"
#include "bg.h"
#include "config/debug.h"
#include "config/dexnav.h"
#include "constants/battle_frontier.h"
#include "constants/battle_pyramid.h"
#include "constants/characters.h"
#include "constants/field_weather.h"
#include "constants/unbound_start_menu.h"
#include "constants/rgb.h"
#include "constants/songs.h"
#include "debug.h"
#include "decompress.h"
#include "dexnav.h"
#include "even_sprite.h"
#include "event_data.h"
#include "event_object_movement.h"
#include "field_player_avatar.h"
#include "field_screen_effect.h"
#include "field_specials.h"
#include "field_weather.h"
#include "frontier_pass.h"
#include "gpu_regs.h"
#include "international_string_util.h"
#include "item_menu.h"
#include "link.h"
#include "main.h"
#include "malloc.h"
#include "map_name_popup.h"
#include "menu.h"
#include "option_menu.h"
#include "overworld.h"
#include "palette.h"
#include "party_menu.h"
#include "pokedex.h"
#include "pokenav.h"
#include "story_progress.h"
#include "bug_contest.h"
#include "safari_zone.h"
#include "save_dialog.h"
#include "script.h"
#include "sound.h"
#include "sprite.h"
#include "start_menu.h"
#include "string_util.h"
#include "strings.h"
#include "task.h"
#include "text.h"
#include "trainer_card.h"
#include "trig.h"
#include "unbound_start_menu.h"
#include "util.h"
#include "window.h"
#include <stdint.h>

typedef bool32 (*Usm_MenuCB)(u32 state);
typedef void (*Usm_ModeCB)(void);
typedef void (*Usm_DeferredCB)(void);

#define USM_MAX_ICON_COUNT 6
#define USM_ICON_WIDTH 32
#define USM_BANNER_WIDTH 224
#define USM_ICON_YPOS 128

enum Usm_IconTiletags {
    USM_TILETAG_POKEDEX = 0x1000,
    USM_TILETAG_PARTY,
    USM_TILETAG_BAG,
    USM_TILETAG_POKENAV,
    USM_TILETAG_DEXNAV,
    USM_TILETAG_TRAINER,
    USM_TILETAG_QUESTS,
    USM_TILETAG_SAVE,
    USM_TILETAG_OPTIONS,
    USM_TILETAG_RETIRE,
    USM_TILETAG_DEBUG,
    USM_TILETAG_HAND,
    USM_TILETAG_ARROW,
};

enum Usm_Paltags {
    USM_PALTAG_ICON = 0x1000 | BLEND_IMMUNE_FLAG,
};

enum Usm_Activation {
    USM_INACTIVE,
    USM_ACTIVE,
};

enum Usm_Mode
{
    USM_MODE_NORMAL,
    USM_MODE_MOVE,
    USM_MODE_SELECT,
};

enum Usm_Windows {
    USM_WIN_NAME,
    USM_WIN_HINTS,
    USM_WIN_INFO,
    USM_WIN_COUNT,
};

struct Usm_VisibleIcons {
    u8 iconIndex[USM_MAX_ICON_COUNT];
    u8 count;
};

struct Usm_MoveState
{
    u8 grabIndex;
    u8 handSpriteId;
};

struct Usm_State {
    MainCallback savedCb;
    u8 loadState;
    u8 selectedVisibleIdx;
    u8 windowCount;
    u8 frameCounter;
    u8 dpadHeldFrames;
    u8 mainTaskId;
    u8 itemOffset;
    u8 items[USM_ICO_COUNT];
    u8 itemCount;
    enum Usm_Mode mode;
    struct Usm_MoveState move;
    struct Usm_VisibleIcons visible;
};

struct Usm_Memory {
    struct Usm_State state;
    u8 spriteIds[USM_MAX_ICON_COUNT];
    u8 windowIds[USM_WIN_COUNT];
    u8 leftArrowId;
    u8 rightArrowId;
};

struct Usm_MenuItem {
    const struct SpriteTemplate* template;
    const struct CompressedSpriteSheet* sheet;
    const u8* label;
    Usm_MenuCB callback;
};

// Graphics
static const u32 sPokedexIconGfx[] = INCBIN_U32("graphics/unbound_start_menu/sprites/pokedex.4bpp.smol");
static const u32 sPartyIconGfx[] = INCBIN_U32("graphics/unbound_start_menu/sprites/party.4bpp.smol");
static const u32 sBagIconGfx[] = INCBIN_U32("graphics/unbound_start_menu/sprites/bag.4bpp.smol");
static const u32 sPokenavIconGfx[] = INCBIN_U32("graphics/unbound_start_menu/sprites/pokenav.4bpp.smol");
static const u32 sDexnavIconGfx[] = INCBIN_U32("graphics/unbound_start_menu/sprites/dexnav.4bpp.smol");
static const u32 sTrainerIconGfx[] = INCBIN_U32("graphics/unbound_start_menu/sprites/trainer.4bpp.smol");
static const u32 sQuestsIconGfx[] = INCBIN_U32("graphics/unbound_start_menu/sprites/quests.4bpp.smol");
static const u32 sSaveIconGfx[] = INCBIN_U32("graphics/unbound_start_menu/sprites/save.4bpp.smol");
static const u32 sOptionsIconGfx[] = INCBIN_U32("graphics/unbound_start_menu/sprites/options.4bpp.smol");
static const u32 sDebugIconGfx[] = INCBIN_U32("graphics/unbound_start_menu/sprites/debug.4bpp.smol");
static const u32 sRetireIconGfx[] = INCBIN_U32("graphics/unbound_start_menu/sprites/retire.4bpp.smol");

static const u32 sUsmHandGfx[] = INCBIN_U32("graphics/unbound_start_menu/sprites/hand.4bpp.smol");
static const u32 sUsmArrowGfx[] = INCBIN_U32("graphics/unbound_start_menu/sprites/arrow.4bpp.smol");

static const u8 sUsmStepGfx[] = INCBIN_U8("graphics/unbound_start_menu/step.4bpp");
static const u8 sUsmBallGfx[] = INCBIN_U8("graphics/unbound_start_menu/ball.4bpp");
static const u8 sUsmFloorGfx[] = INCBIN_U8("graphics/unbound_start_menu/floor.4bpp");

static const u16 sIconPal[] = INCBIN_U16("graphics/unbound_start_menu/sprites/icons.gbapal");

static const u32 sUsmBgTiles[] = INCBIN_U32("graphics/unbound_start_menu/bg/tiles.4bpp.smol");
static const u32 sUsmBgTilemap[] = INCBIN_U32("graphics/unbound_start_menu/bg/map.bin.smolTM");
static const u16 sUsmBgPalette[] = INCBIN_U16("graphics/unbound_start_menu/bg/background_bank14.gbapal");

enum FontColor {
    FONT_WHITE,
};

static const struct WindowTemplate sUsmWindowTemplates[] = {
    [USM_WIN_NAME] =
        {.bg = 0, .tilemapLeft = 0, .tilemapTop = 11, .width = 7, .height = 2, .paletteNum = 14, .baseBlock = 48},
    [USM_WIN_HINTS] =
        {.bg = 0, .tilemapLeft = 0, .tilemapTop = 18, .width = 8, .height = 2, .paletteNum = 14, .baseBlock = 84},
    [USM_WIN_INFO] =
        {.bg = 0, .tilemapLeft = 24, .tilemapTop = 18, .width = 6, .height = 2, .paletteNum = 14, .baseBlock = 124},
    DUMMY_WIN_TEMPLATE};

static const u8 sUsmWinFontColors[][3] = {
    [FONT_WHITE] = {TEXT_COLOR_TRANSPARENT, TEXT_COLOR_WHITE, TEXT_COLOR_DARK_GRAY},
};

static const struct OamData sIconOam = {
    .x = 0,
    .y = 0,
    .objMode = ST_OAM_OBJ_NORMAL,
    .affineMode = ST_OAM_AFFINE_OFF,
    .affineParam = 0,
    .mosaic = FALSE,
    .bpp = ST_OAM_4BPP,
    .shape = SPRITE_SHAPE(32x32),
    .size = SPRITE_SIZE(32x32),
    .matrixNum = 0,
    .tileNum = 0,
    .priority = 0,
    .paletteNum = 0,
};

static const union AnimCmd sAnim_Icon_Frame1[] = {ANIMCMD_FRAME(0, 30), ANIMCMD_END};

static const union AnimCmd sAnim_Icon_Frame2[] = {ANIMCMD_FRAME(16, 30), ANIMCMD_END};

static const union AnimCmd* const sIconAnimTable[] = {
    sAnim_Icon_Frame1,
    sAnim_Icon_Frame2,
};

static const union AffineAnimCmd sAffineAnim_RotateAndScale[] = {
    AFFINEANIMCMD_FRAME(10, 10, 0, 5),
    AFFINEANIMCMD_FRAME(-5, -5, 0, 10),
    AFFINEANIMCMD_FRAME(0, 0, 1, 4),

    AFFINEANIMCMD_FRAME(0, 0, -1, 4),
    AFFINEANIMCMD_FRAME(0, 0, 0, 2),
    AFFINEANIMCMD_FRAME(0, 0, -1, 4),
    AFFINEANIMCMD_FRAME(0, 0, 0, 2),
    AFFINEANIMCMD_FRAME(0, 0, -1, 4),

    AFFINEANIMCMD_FRAME(0, 0, 1, 4),
    AFFINEANIMCMD_FRAME(0, 0, 0, 2),
    AFFINEANIMCMD_FRAME(0, 0, 1, 4),
    AFFINEANIMCMD_FRAME(0, 0, 0, 2),
    AFFINEANIMCMD_FRAME(0, 0, 1, 4),

    AFFINEANIMCMD_JUMP(3),
};

static const union AffineAnimCmd* const sIconAffineAnimTable[] = {
    sAffineAnim_RotateAndScale
};

#define ICON_TEMPLATE(_icon, name)                                    \
    static const struct SpriteTemplate sSpriteTemplate_##name = {     \
        .tileTag = USM_TILETAG_##_icon,                               \
        .paletteTag = USM_PALTAG_ICON,                                \
        .oam = &sIconOam,                                             \
        .anims = sIconAnimTable,                                      \
        .affineAnims = sIconAffineAnimTable,                          \
        .callback = SpriteCallbackDummy,                              \
    };                                                                \
    static const struct CompressedSpriteSheet sSpriteSheet_##name = { \
        .data = s##name##IconGfx, .size = 0x400, .tag = USM_TILETAG_##_icon};

ICON_TEMPLATE(POKEDEX, Pokedex)
ICON_TEMPLATE(PARTY, Party)
ICON_TEMPLATE(BAG, Bag)
ICON_TEMPLATE(POKENAV, Pokenav)
ICON_TEMPLATE(DEXNAV, Dexnav)
ICON_TEMPLATE(TRAINER, Trainer)
ICON_TEMPLATE(QUESTS, Quests)
ICON_TEMPLATE(SAVE, Save)
ICON_TEMPLATE(OPTIONS, Options)
ICON_TEMPLATE(DEBUG, Debug)
ICON_TEMPLATE(RETIRE, Retire)

static const struct SpritePalette sSpritePalette_Icons = {.data = sIconPal, .tag = USM_PALTAG_ICON};

// Static Variables
static EWRAM_DATA bool32 (*sUsmMenuCallback)(u32) = NULL;
static EWRAM_DATA struct Usm_Memory* sUsmMemory = NULL;
static EWRAM_DATA struct Usm_State* sUsmState = NULL;
static EWRAM_DATA u8 sUsmSavedIcon = 0;
static EWRAM_DATA u8 sUsmSavedOffset = 0;

// Tasks
static void Task_UsmMain(u8 taskId);
static void Usm_RunMenuCallbackAndExit(u8 taskId);

// Static Functions
static void Usm_LoadBgGfx(void);
static void Usm_CreateIcons(s16 x, s16 y);
static void Usm_LoadIconGfx(void);
static void Usm_ShowSafariText(void);
static void Usm_ShowPyramidText(void);
static enum Usm_Icons Usm_GetSelectedIconId(void);
static struct Sprite* Usm_GetSelectedSprite(void);
static void Usm_BuildVisibleList(void);
static void Usm_SetupWindows(void);
static bool32 Usm_IsWindowVisible(enum Usm_Windows win);
static struct WindowTemplate Usm_GetDynamicWinTemplate(enum Usm_Windows);
static u8 Usm_GetWindowBaseColor(u8 winId);
static void Usm_PrintText(u8 winId, u8 fontId, s16 x, s16 y, const u8* color, const u8* str);
static void Usm_PrintIconLabel(void);
static void Usm_PrintButtonHints(void);
static void Usm_AnimateSelectedIcon(void);
static struct Sprite* Usm_GetIconSprite(u8 iconId);
static void Usm_ExitStartMenu(void);
static void Usm_SwitchSelectedIcon(enum Usm_Icons iconId);
static void Usm_HandleDPadInput(void);
static enum Usm_Icons Usm_GetNextIcon(s8 change);
static void Usm_BuildPyramidFloorText(u8* buf);
static void Usm_BuildMenuItems(void);
static void Usm_AddMenuItem(enum Usm_Icons icon);
static u32 Usm_CreateHandSprite(s16 x, s16 y);
static u32 Usm_CreateArrowSprite(s16 x, s16 y, bool32 flip);
static void Usm_SwapIconPos(u8 grabIndex, u8 targetIndex);
static void Usm_RedrawIcons(void);
static void Usm_DestroyVisibleIcons(void);
static void Usm_SetIconFrame(u8 visibleIndex, enum Usm_Activation activation);
static void Usm_StartIconAffineAnim(u8 visibleIndex);
static void Usm_StopIconAffineAnim(u8 visibleIndex);
static void Usm_StopIconAnim(u8 visibleIndex);
static void Usm_SaveItems(void);
static bool32 Usm_IsItemAvailable(enum Usm_Icons item);
static bool32 Usm_IsPlayerInBattlePyramid(void);
static void Usm_CreateScrollingArrows(void);
static bool32 Usm_IsFlashObscured(void);
static void Usm_DeferCallback(Usm_DeferredCB func);

// Menu Callbacks
static bool32 UsmMenuCB_Pokedex(u32 state);
static bool32 UsmMenuCB_Party(u32 state);
static bool32 UsmMenuCB_Bag(u32 state);
static bool32 UsmMenuCB_Pokenav(u32 state);
static bool32 UsmMenuCB_Trainer(u32 state);
static bool32 UsmMenuCB_Quests(u32 state);
static bool32 UsmMenuCB_Save(u32 state);
static bool32 UsmMenuCB_Options(u32 state);
static bool32 UsmMenuCB_Exit(u32 state);
static bool32 UsmMenuCB_Retire(u32 state);
static bool32 UsmMenuCB_DeferRetirePrompt(Usm_DeferredCB prompt);
static bool32 UsmMenuCB_TrainerLinkMode(u32 state);
static bool32 UsmMenuCB_RetireBattlePyramid(u32 state);
static bool32 UsmMenuCB_BagBattlePyramid(u32 state);
static bool32 UsmMenuCB_Debug(u32 state);
static bool32 UsmMenuCB_Dexnav(u32 state);

static void Usm_HandleMainInput(void);
static void Usm_HandleMoveInput(void);
static void Usm_HandleSelection(void);

// const so the table stays in ROM - IWRAM is at its ceiling in this repo.
static const Usm_ModeCB sUsmModeCallbacks[] = {
    [USM_MODE_NORMAL] = Usm_HandleMainInput,
    [USM_MODE_MOVE]   = Usm_HandleMoveInput,
    [USM_MODE_SELECT] = Usm_HandleSelection,
};

#define USM_MENU_ITEM(name, ...)  \
    {.template = &sSpriteTemplate_##name,  \
     .sheet = &sSpriteSheet_##name,        \
     .label = COMPOUND_STRING(DEFAULT(STR(name), __VA_ARGS__)), \
     .callback = UsmMenuCB_##name}

static const struct Usm_MenuItem sUsmMenuItems[USM_ICO_COUNT] = {
    [USM_ICO_POKEDEX] = USM_MENU_ITEM(Pokedex, "Pokédex"),
    [USM_ICO_PARTY]   = USM_MENU_ITEM(Party),
    [USM_ICO_BAG]     = USM_MENU_ITEM(Bag),
    [USM_ICO_POKENAV] = USM_MENU_ITEM(Pokenav, "PokéNav"),
    [USM_ICO_DEXNAV]  = USM_MENU_ITEM(Dexnav, "DexNav"),
    [USM_ICO_TRAINER] = USM_MENU_ITEM(Trainer),
    [USM_ICO_QUESTS]  = USM_MENU_ITEM(Quests, "Story"),
    [USM_ICO_SAVE]    = USM_MENU_ITEM(Save),
    [USM_ICO_REST]    = USM_MENU_ITEM(Save, "Rest"),
    [USM_ICO_OPTIONS] = USM_MENU_ITEM(Options),
    [USM_ICO_DEBUG]   = USM_MENU_ITEM(Debug),
    [USM_ICO_RETIRE]  = USM_MENU_ITEM(Retire),
};

static bool32 UsmMenuCB_Pokedex(u32 state)
{
    switch (state) {
    case 0:
        FadeScreen(FADE_TO_BLACK, 0);
        return FALSE;
    default:
        if (!gPaletteFade.active) {
            IncrementGameStat(GAME_STAT_CHECKED_POKEDEX);
            PlayRainStoppingSoundEffect();
            CleanupOverworldWindowsAndTilemaps();
            SetMainCallback2(CB2_OpenPokedex);
            return TRUE;
        }
    }
    return FALSE;
}

static bool32 UsmMenuCB_Party(u32 state)
{
    switch (state) {
    case 0:
        FadeScreen(FADE_TO_BLACK, 0);
        return FALSE;
    default:
        if (!gPaletteFade.active) {
            PlayRainStoppingSoundEffect();
            CleanupOverworldWindowsAndTilemaps();
            SetMainCallback2(CB2_PartyMenuFromStartMenu); // Display party menu
            return TRUE;
        }
    }
    return FALSE;
}

static bool32 UsmMenuCB_Bag(u32 state)
{
    if (Usm_IsPlayerInBattlePyramid())
        return UsmMenuCB_BagBattlePyramid(state);

    switch (state) {
    case 0:
        FadeScreen(FADE_TO_BLACK, 0);
        return FALSE;
    default:
        if (!gPaletteFade.active) {
            PlayRainStoppingSoundEffect();
            CleanupOverworldWindowsAndTilemaps();
            SetMainCallback2(CB2_BagMenuFromStartMenu); // Display bag menu
            return TRUE;
        }
    }

    return FALSE;
}

static bool32 UsmMenuCB_BagBattlePyramid(u32 state)
{
    switch (state) {
    case 0:
        FadeScreen(FADE_TO_BLACK, 0);
        return FALSE;
    default:
        if (!gPaletteFade.active) {
            PlayRainStoppingSoundEffect();
            CleanupOverworldWindowsAndTilemaps();
            SetMainCallback2(CB2_PyramidBagMenuFromStartMenu);
            return TRUE;
        }
    }
    return FALSE;
}

static bool32 UsmMenuCB_Pokenav(u32 state)
{
    switch (state) {
    case 0:
        FadeScreen(FADE_TO_BLACK, 0);
        return FALSE;
    default:
        if (!gPaletteFade.active) {
            PlayRainStoppingSoundEffect();
            CleanupOverworldWindowsAndTilemaps();
            SetMainCallback2(CB2_InitPokeNav); // Display PokéNav
            return TRUE;
        }
    }
    return FALSE;
}

static bool32 UsmMenuCB_Trainer(u32 state)
{
    if (IsOverworldLinkActive())
        return UsmMenuCB_TrainerLinkMode(state);

    switch (state) {
    case 0:
        FadeScreen(FADE_TO_BLACK, 0);
        return FALSE;
    default:
        if (!gPaletteFade.active) {
            PlayRainStoppingSoundEffect();
            CleanupOverworldWindowsAndTilemaps();
            if (FlagGet(FLAG_SYS_FRONTIER_PASS))
                ShowFrontierPass(CB2_ReturnToFieldWithOpenMenu);
            else
                ShowPlayerTrainerCard(CB2_ReturnToFieldWithOpenMenu);
            return TRUE;
        }
    }
    return FALSE;
}

static bool32 UsmMenuCB_TrainerLinkMode(u32 state)
{
    if (!gPaletteFade.active)
    {
        PlayRainStoppingSoundEffect();
        CleanupOverworldWindowsAndTilemaps();
        ShowTrainerCardInLink(gLocalLinkPlayerId, CB2_ReturnToFieldWithOpenMenu);

        return TRUE;
    }
    return FALSE;
}

// Reuse the retired quest icon's slot so saved icon IDs/layout never move.
static bool32 UsmMenuCB_Quests(u32 state)
{
    switch (state) {
    case 0:
        FadeScreen(FADE_TO_BLACK, 0);
        return FALSE;
    default:
        if (!gPaletteFade.active) {
            PlayRainStoppingSoundEffect();
            CleanupOverworldWindowsAndTilemaps();
            ShowStoryProgress(CB2_ReturnToFieldWithOpenMenu);
            return TRUE;
        }
    }
    return FALSE;
}

// Save, Rest and the Pyramid's Retire keep the saved cursor: a NO reopens the menu on the item that
// asked, and the dialog clears it when it closes the menu for good.
static bool32 UsmMenuCB_Save(u32 state)
{
    SaveDialog_InitSave();
    LockPlayerFieldControls();
    FreezeObjectEvents();
    CreateTask(Task_SaveDialogHandleSave, 0);
    return TRUE;
}

static bool32 UsmMenuCB_Options(u32 state)
{
    switch (state) {
    case 0:
        FadeScreen(FADE_TO_BLACK, 0);
        return FALSE;
    default:
        if (!gPaletteFade.active) {
            PlayRainStoppingSoundEffect();
            CleanupOverworldWindowsAndTilemaps();
            SetMainCallback2(CB2_InitOptionMenu); // Display option menu
            gMain.savedCallback = CB2_ReturnToFieldWithOpenMenu;
            return TRUE;
        }
    }
    return FALSE;
}

static bool32 UsmMenuCB_Retire(u32 state)
{
    if (GetSafariZoneFlag())
        return UsmMenuCB_DeferRetirePrompt(SafariZoneRetirePrompt);
    else if (GetBugContestFlag())
        return UsmMenuCB_DeferRetirePrompt(BugContestRetirePrompt);
    else if (Usm_IsPlayerInBattlePyramid())
        return UsmMenuCB_RetireBattlePyramid(state);
    else
        return FALSE;
}

static bool32 UsmMenuCB_DeferRetirePrompt(Usm_DeferredCB prompt)
{
    // Wait out a fade-in instead of exiting: returning TRUE with nothing deferred closes the menu
    // without unlocking the field controls that Usm_InitStartMenu locked.
    if (gPaletteFade.active)
        return FALSE;
    Usm_DeferCallback(prompt);
    return TRUE;
}

static bool32 UsmMenuCB_RetireBattlePyramid(u32 state)
{
    SaveDialog_InitBattlePyramidRetire();
    LockPlayerFieldControls();
    FreezeObjectEvents();
    CreateTask(Task_SaveDialogHandleBattlePyramidRetire, 0);
    return TRUE;
}

void Usm_ClearSavedCursor(void)
{
    sUsmSavedIcon = 0;
    sUsmSavedOffset = 0;
}

static bool32 UsmMenuCB_Debug(u32 state)
{
    sUsmSavedOffset = 0;
    sUsmSavedIcon = 0;
    Usm_DeferCallback(Debug_ShowMainMenu);
    return TRUE;
}

static bool32 UsmMenuCB_Dexnav(u32 state)
{
    sUsmSavedIcon = 0;
    sUsmSavedOffset = 0;
    CreateTask(Task_OpenDexNavFromStartMenu, 0);
    return TRUE;
}

static bool32 UsmMenuCB_Exit(u32 state)
{
    UnlockPlayerFieldControls();
    UnfreezeObjectEvents();
    return TRUE;
}

static void Usm_DeferCallback(Usm_DeferredCB func)
{
    SetWordTaskArg(sUsmState->mainTaskId, 14, (uintptr_t)func);
}

static void SpriteCB_UsmArrow(struct Sprite *sprite)
{
    s32 maxOffset = SubtractClamped(0, USM_ICO_COUNT, sUsmState->itemCount, USM_MAX_ICON_COUNT);
    bool32 show;

    if (sprite->hFlip)
        show = (sUsmState->itemOffset > 0);
    else
        show = (sUsmState->itemOffset < maxOffset);

    u32 phase = (sUsmState->frameCounter * 5) % 256;
    s32 dis = Sin(phase, 2);
    s32 dir = sprite->hFlip ? -1 : 1;

    sprite->x2 = dis * dir;
    sprite->invisible = !show;
}

static void Usm_LoadBgGfx(void)
{
    u8* buffer = GetBgTilemapBuffer(0);
    CpuFastFill(0, buffer, BG_SCREEN_SIZE)
    LoadBgTilemap(0, 0, 0, 0);
    DecompressAndLoadBgGfxUsingHeap(0, sUsmBgTiles, 0, 0, 0);
    DecompressDataWithHeaderWram(sUsmBgTilemap, buffer);
    // Blank the white plate that backed the upstream clock row (stripped in the port).
    FillBgTilemapBufferRect(0, 0, 17, 11, 13, 2, 14);
    LoadPalette(gStandardMenuPalette, BG_PLTT_ID(15), PLTT_SIZE_4BPP);
    LoadPalette(sUsmBgPalette, BG_PLTT_ID(14), PLTT_SIZE_4BPP);
    SetBgTilemapBuffer(0, buffer);
    ScheduleBgCopyTilemapToVram(0);
}

static void Usm_LoadIconGfx(void)
{
    for (u32 i = 0; i < USM_ICO_COUNT; i++) {
        LoadCompressedSpriteSheet(sUsmMenuItems[i].sheet);
    }
}

void Usm_LoadIconPalette(void)
{
    LoadSpritePalette(&sSpritePalette_Icons);
    PreservePaletteInWeather(IndexOfSpritePaletteTag(USM_PALTAG_ICON) + 16);
}

void Usm_InitStartMenu(void)
{
    if (!IsOverworldLinkActive()) {
        FreezeObjectEvents();
        PlayerFreeze();
        StopPlayerAvatar();
    }
    LockPlayerFieldControls();

    sUsmMemory = AllocZeroed(sizeof(struct Usm_Memory));

    if (sUsmMemory == NULL) {
        SetMainCallback2(CB2_ReturnToField);
        return;
    }

    // Take down a map-name pop-up first: hiding a GEN_8 pop-up rewrites WINOUT to the field
    // default, which would drop the OBJ-window bit the dark-area icons are drawn through.
    HideMapNamePopUpWindow();
    if (Usm_IsFlashObscured())
    {
        SetGpuRegBits(REG_OFFSET_DISPCNT, DISPCNT_OBJWIN_ON);
        SetGpuRegBits(REG_OFFSET_WINOUT, WINOUT_WINOBJ_OBJ);
    }

    sUsmState = &sUsmMemory->state;

    sUsmState->itemOffset = sUsmSavedOffset;
    sUsmState->selectedVisibleIdx = sUsmSavedIcon;
    sUsmSavedOffset = 0;
    sUsmSavedIcon = 0;
    Usm_BuildMenuItems();
    // The saved cursor can come from a context with more icons (a Bag or Party exit to the field
    // does not clear it), so clamp it to the list just built before anything indexes it.
    {
        s32 maxOffset = SubtractClamped(0, USM_ICO_COUNT, sUsmState->itemCount, USM_MAX_ICON_COUNT);
        s32 visibleCount;

        if (sUsmState->itemOffset > maxOffset)
            sUsmState->itemOffset = maxOffset;
        visibleCount = sUsmState->itemCount - sUsmState->itemOffset;
        if (visibleCount > USM_MAX_ICON_COUNT)
            visibleCount = USM_MAX_ICON_COUNT;
        if (sUsmState->selectedVisibleIdx >= visibleCount)
            sUsmState->selectedVisibleIdx = (visibleCount > 0) ? visibleCount - 1 : 0;
    }

    Usm_LoadBgGfx();
    Usm_SetupWindows();
    Usm_BuildVisibleList();
    Usm_PrintButtonHints();
    Usm_PrintIconLabel();
    Usm_LoadIconGfx();
    Usm_LoadIconPalette();
    sUsmState->mode = USM_MODE_NORMAL;
    Usm_CreateIcons(0, USM_ICON_YPOS);
    Usm_AnimateSelectedIcon();
    Usm_CreateScrollingArrows();
    Usm_ShowSafariText();
    Usm_ShowPyramidText();
    sUsmState->mainTaskId = CreateTask(Task_UsmMain, 1);
}

static void Task_UsmMain(u8 taskId)
{
    if (JOY_HELD(DPAD_ANY))
        sUsmState->dpadHeldFrames++;
    else
        sUsmState->dpadHeldFrames = 0;

    sUsmState->frameCounter++;
    // Like the classic menu, take no input until the field has faded back in. A screen picked
    // during the fade-in cannot fade out first and takes over from a half-lit field.
    if (!IsWeatherNotFadingIn())
        return;
    sUsmModeCallbacks[sUsmState->mode]();
}

static void Usm_CreateScrollingArrows(void)
{
    sUsmMemory->leftArrowId = Usm_CreateArrowSprite(12, USM_ICON_YPOS, TRUE);
    sUsmMemory->rightArrowId = Usm_CreateArrowSprite(DISPLAY_WIDTH - 12, USM_ICON_YPOS, FALSE);
}

static void Usm_PrintText(u8 winId, u8 fontId, s16 x, s16 y, const u8* color, const u8* str)
{
    AddTextPrinterParameterized4(winId, fontId, x, y, 0, 0, color, TEXT_SKIP_DRAW, str);
}

static void Usm_PrintIconLabel(void)
{
    u8 iconId = Usm_GetSelectedIconId();
    const u8* text = sUsmMenuItems[iconId].label;
    u8 winId = sUsmMemory->windowIds[USM_WIN_NAME];
    s16 x = GetStringCenterAlignXOffset(FONT_SMALL, text, GetWindowAttribute(winId, WINDOW_WIDTH) * 8);
    FillWindowPixelBuffer(winId, PIXEL_FILL(Usm_GetWindowBaseColor(USM_WIN_NAME)));
    Usm_PrintText(winId, FONT_SMALL, x, 0, sUsmWinFontColors[FONT_WHITE], text);
    CopyWindowToVram(winId, COPYWIN_GFX);
}

static void Usm_PrintButtonHints(void)
{
    u8 winId = sUsmMemory->windowIds[USM_WIN_HINTS];
    const u8 *text = sUsmState->mode == USM_MODE_MOVE
        ? COMPOUND_STRING("{SELECT_BUTTON} Done")
        : COMPOUND_STRING("{SELECT_BUTTON} Move");
    s16 x = GetStringCenterAlignXOffset(FONT_SMALL_NARROWER, text, GetWindowAttribute(winId, WINDOW_WIDTH) * 8);
    FillWindowPixelBuffer(winId, PIXEL_FILL(Usm_GetWindowBaseColor(USM_WIN_HINTS)));
    Usm_PrintText(winId, FONT_SMALL_NARROWER, x, 0, sUsmWinFontColors[FONT_WHITE], text);
    CopyWindowToVram(winId, COPYWIN_GFX);
}

static void Usm_ShowSafariText(void)
{
    if (!GetSafariZoneFlag())
        return;

    u8 winId = sUsmMemory->windowIds[USM_WIN_INFO];
    FillWindowPixelBuffer(winId, PIXEL_FILL(Usm_GetWindowBaseColor(USM_WIN_INFO)));

    BlitBitmapToWindow(winId, sUsmStepGfx, 2, 5, 8, 8);
    ConvertIntToDecimalStringN(gStringVar1, gSafariZoneStepCounter, STR_CONV_MODE_LEFT_ALIGN, 3);
    Usm_PrintText(winId, FONT_SMALL, 10, 1, sUsmWinFontColors[FONT_WHITE], gStringVar1);

    u32 len = GetStringWidth(FONT_SMALL, gStringVar1, 0) + 12;

    BlitBitmapToWindow(winId, sUsmBallGfx, len, 5, 8, 8);
    ConvertIntToDecimalStringN(gStringVar2, gNumSafariBalls, STR_CONV_MODE_LEFT_ALIGN, 2);
    Usm_PrintText(winId, FONT_SMALL, len + 8, 1, sUsmWinFontColors[FONT_WHITE], gStringVar2);
    CopyWindowToVram(winId, COPYWIN_FULL);
}

static void Usm_ShowPyramidText(void)
{
    if (!Usm_IsPlayerInBattlePyramid())
        return;

    u8 winId = sUsmMemory->windowIds[USM_WIN_INFO];
    FillWindowPixelBuffer(winId, PIXEL_FILL(Usm_GetWindowBaseColor(USM_WIN_INFO)));

    BlitBitmapToWindow(winId, sUsmFloorGfx, 2, 5, 8, 8);
    Usm_BuildPyramidFloorText(gStringVar1);
    Usm_PrintText(winId, FONT_SMALL_NARROWER, 10, 1, sUsmWinFontColors[FONT_WHITE], gStringVar1);
    CopyWindowToVram(winId, COPYWIN_FULL);
}

static void Usm_BuildPyramidFloorText(u8* buf)
{
    u32 floor = gSaveBlock2Ptr->frontier.curChallengeBattleNum;
    if (floor >= FRONTIER_STAGES_PER_CHALLENGE) {
            StringCopy(buf, COMPOUND_STRING("Peak"));
            return;
    }
    buf[0] = EOS;
    u8* bufEnd = &buf[0];
    bufEnd = StringAppend(bufEnd, COMPOUND_STRING("Floor "));
    bufEnd = ConvertIntToDecimalStringN(bufEnd, floor + 1, STR_CONV_MODE_LEFT_ALIGN, 1);
}

static void Usm_SetupWindows(void)
{
    DeactivateAllTextPrinters();

    for (u32 i = 0; i < USM_WIN_COUNT; i++) {
        if (!Usm_IsWindowVisible(i))
            continue;
        struct WindowTemplate templ = Usm_GetDynamicWinTemplate(i);
        u8 winId = AddWindow(&templ);
        FillWindowPixelBuffer(winId, PIXEL_FILL(Usm_GetWindowBaseColor(i)));
        sUsmMemory->windowIds[i] = winId;
        sUsmState->windowCount++;
        PutWindowTilemap(winId);
        CopyWindowToVram(winId, COPYWIN_GFX);
    }
}

static bool32 Usm_IsWindowVisible(enum Usm_Windows win)
{
    switch (win) {
     case USM_WIN_INFO: return (GetSafariZoneFlag() || Usm_IsPlayerInBattlePyramid());
     default: return TRUE;
    }
}

static struct WindowTemplate Usm_GetDynamicWinTemplate(enum Usm_Windows win)
{
    struct WindowTemplate templ = sUsmWindowTemplates[win];

    switch (win) {
    case USM_WIN_INFO:
    case USM_WIN_HINTS:
        if (!GetSafariZoneFlag() && !Usm_IsPlayerInBattlePyramid())
            templ.tilemapLeft = 11;
    default:
        return templ;
    }
}

static u8 Usm_GetWindowBaseColor(u8 winId)
{
    switch (winId) {
        case USM_WIN_INFO:
            return 10;
        case USM_WIN_NAME:
            return 11;
        case USM_WIN_HINTS:
            return (GetSafariZoneFlag() || Usm_IsPlayerInBattlePyramid()) ? 11 : 10;
        default:
            return 1;
    }
}

static void Usm_AddMenuItem(enum Usm_Icons icon)
{
    if (sUsmState->itemCount >= USM_ICO_COUNT)
        return;

    sUsmState->items[sUsmState->itemCount++] = icon;
}

static bool32 Usm_ListContains(enum Usm_Icons item, u8 *list, u8 count)
{
    for (u32 i = 0; i < count; i++)
        if (list[i] == item)
            return TRUE;
    return FALSE;
}

static const enum Usm_Icons sUsmDefaultItems[] = {
    USM_ICO_DEBUG,   USM_ICO_POKEDEX, USM_ICO_PARTY, USM_ICO_BAG,
    USM_ICO_POKENAV, USM_ICO_DEXNAV, USM_ICO_TRAINER, USM_ICO_QUESTS,
    USM_ICO_SAVE, USM_ICO_REST, USM_ICO_OPTIONS, USM_ICO_RETIRE
};

static u32 Usm_GetDefaultIndex(enum Usm_Icons item)
{
    for (u32 i = 0; i < ARRAY_COUNT(sUsmDefaultItems); i++)
    {
        if (sUsmDefaultItems[i] == item)
            return i;
    }

    errorf("Unknown default menu item: %d", item);
    return ARRAY_COUNT(sUsmDefaultItems);
}

static void Usm_InsertSavedItem(enum Usm_Icons item)
{
    struct Usm_SavedItems *saved = &gSaveBlock3Ptr->region.usmSaved;
    u32 insertIndex = saved->count;
    u32 defaultIndex = Usm_GetDefaultIndex(item);

    u32 arrayCount = ARRAY_COUNT(saved->items);

    assertf(saved->count < arrayCount, "Saved menu full (count=%u, capacity=%u)", saved->count, arrayCount)
    {
        return;
    }

    for (u32 i = 0; i < saved->count; i++)
    {
        if (saved->items[i] >= USM_ICO_COUNT)
            continue;

        if (Usm_GetDefaultIndex(saved->items[i]) > defaultIndex)
        {
            insertIndex = i;
            break;
        }
    }

    u8* to = &saved->items[insertIndex + 1];
    u8* from = &saved->items[insertIndex];
    u32 size = (saved->count - insertIndex) * sizeof(saved->items[0]);

    memmove(to, from, size);

    saved->items[insertIndex] = item;
    saved->count++;
}

// usmSaved lives in un-checksummed flash, so every field can be garbage. Any
// bad count, out-of-range item, or duplicate wipes the whole struct - the list
// rebuilds from defaults, losing only the player's custom icon order.
// Availability is deliberately NOT checked: legit saved lists can hold
// currently-unavailable icons (e.g. REST); the render loop filters those.
static void Usm_SanitizeSavedItems(struct Usm_SavedItems *saved)
{
    bool32 valid = saved->count <= ARRAY_COUNT(saved->items);

    for (u32 i = 0; valid && i < saved->count; i++)
        valid = saved->items[i] < USM_ICO_COUNT
             && !Usm_ListContains(saved->items[i], saved->items, i);

    if (!valid)
        memset(saved, 0, sizeof(*saved));
}

static void Usm_BuildMenuItems(void)
{
    struct Usm_SavedItems* saved = &gSaveBlock3Ptr->region.usmSaved;

    Usm_SanitizeSavedItems(saved);

    sUsmState->itemCount = 0;

    if (!saved->count)
    {
        for (u32 i = 0; i < ARRAY_COUNT(sUsmDefaultItems); i++)
        {
            enum Usm_Icons item = sUsmDefaultItems[i];

            if (!Usm_IsItemAvailable(item))
                continue;

            saved->items[saved->count++] = item;
        }
    }

    for (u32 i = 0; i < ARRAY_COUNT(sUsmDefaultItems); i++)
    {
        enum Usm_Icons item = sUsmDefaultItems[i];

        if (!Usm_IsItemAvailable(item))
            continue;

        if (Usm_ListContains(item, saved->items, saved->count))
            continue;

        Usm_InsertSavedItem(item);
    }

    for (u32 i = 0; i < saved->count; i++)
    {
        enum Usm_Icons item = saved->items[i];

        if (item >= USM_ICO_COUNT)
            continue;

        if (!Usm_IsItemAvailable(item))
            continue;

        Usm_AddMenuItem(item);
    }
}

enum Usm_Context {
    USM_CONTEXT_NORMAL,
    USM_CONTEXT_LINK,
    USM_CONTEXT_UNION_ROOM,
    USM_CONTEXT_SAFARI,
    USM_CONTEXT_BUG_CONTEST,
    USM_CONTEXT_BATTLE_PIKE,
    USM_CONTEXT_BATTLE_PYRAMID,
    USM_CONTEXT_MULTI_PARTNER_ROOM,
};

#define USM_ITEM(name) (1 << USM_ICO_##name)

// The icons each context's vanilla menu offers (BuildStartMenuActions). A frontier challenge keeps
// the rest of the party in SaveBlock1's copy until it ends, so a Save there overwrites that copy.
// The Pike's end reloads the party and its held items, so a Bag > Give there loses the given item
// and duplicates the one it replaced.
static const u16 sUsmContextItems[] = {
    [USM_CONTEXT_NORMAL]             = USM_ITEM(POKEDEX) | USM_ITEM(DEXNAV) | USM_ITEM(PARTY) | USM_ITEM(BAG) | USM_ITEM(POKENAV)
                                     | USM_ITEM(TRAINER) | USM_ITEM(QUESTS) | USM_ITEM(SAVE) | USM_ITEM(OPTIONS) | USM_ITEM(DEBUG),
    [USM_CONTEXT_LINK]               = USM_ITEM(PARTY) | USM_ITEM(BAG) | USM_ITEM(POKENAV) | USM_ITEM(TRAINER) | USM_ITEM(OPTIONS),
    [USM_CONTEXT_UNION_ROOM]         = USM_ITEM(PARTY) | USM_ITEM(BAG) | USM_ITEM(POKENAV) | USM_ITEM(TRAINER) | USM_ITEM(OPTIONS),
    [USM_CONTEXT_SAFARI]             = USM_ITEM(RETIRE) | USM_ITEM(POKEDEX) | USM_ITEM(PARTY) | USM_ITEM(BAG) | USM_ITEM(TRAINER)
                                     | USM_ITEM(QUESTS) | USM_ITEM(OPTIONS),
    [USM_CONTEXT_BUG_CONTEST]        = USM_ITEM(POKEDEX) | USM_ITEM(DEXNAV) | USM_ITEM(PARTY) | USM_ITEM(BAG) | USM_ITEM(POKENAV)
                                     | USM_ITEM(TRAINER) | USM_ITEM(QUESTS) | USM_ITEM(OPTIONS) | USM_ITEM(RETIRE),
    [USM_CONTEXT_BATTLE_PIKE]        = USM_ITEM(POKEDEX) | USM_ITEM(PARTY) | USM_ITEM(TRAINER) | USM_ITEM(QUESTS) | USM_ITEM(OPTIONS),
    [USM_CONTEXT_BATTLE_PYRAMID]     = USM_ITEM(PARTY) | USM_ITEM(BAG) | USM_ITEM(TRAINER) | USM_ITEM(QUESTS) | USM_ITEM(REST)
                                     | USM_ITEM(RETIRE) | USM_ITEM(OPTIONS),
    [USM_CONTEXT_MULTI_PARTNER_ROOM] = USM_ITEM(PARTY) | USM_ITEM(TRAINER) | USM_ITEM(QUESTS) | USM_ITEM(OPTIONS),
};

static enum Usm_Context Usm_GetContext(void)
{
    if (IsOverworldLinkActive())
        return USM_CONTEXT_LINK;
    if (InUnionRoom())
        return USM_CONTEXT_UNION_ROOM;
    if (GetSafariZoneFlag())
        return USM_CONTEXT_SAFARI;
    if (GetBugContestFlag())
        return USM_CONTEXT_BUG_CONTEST;
    if (InBattlePike())
        return USM_CONTEXT_BATTLE_PIKE;
    if (Usm_IsPlayerInBattlePyramid())
        return USM_CONTEXT_BATTLE_PYRAMID;
    if (InMultiPartnerRoom())
        return USM_CONTEXT_MULTI_PARTNER_ROOM;
    return USM_CONTEXT_NORMAL;
}

static bool32 Usm_IsItemAvailable(enum Usm_Icons item)
{
    if (!(sUsmContextItems[Usm_GetContext()] & (1 << item)))
        return FALSE;

    switch (item) {
        case USM_ICO_POKEDEX: return FlagGet(FLAG_SYS_POKEDEX_GET);
        // A hub gate boxes the whole party on entering a new region but keeps this flag, so the
        // player walks with no Pokemon until that region's starter; an empty party screen's
        // summary hangs (AdvanceMonIndex takes a modulo by the party size).
        case USM_ICO_PARTY:   return FlagGet(FLAG_SYS_POKEMON_GET) && CalculatePlayerPartyCount() != 0;
        case USM_ICO_POKENAV: return FlagGet(FLAG_SYS_POKENAV_GET);
        case USM_ICO_DEXNAV:  return DEXNAV_ENABLED && DN_FLAG_DEXNAV_GET != 0 && FlagGet(DN_FLAG_DEXNAV_GET);
        case USM_ICO_DEBUG:   return DEBUG_OVERWORLD_MENU && DEBUG_OVERWORLD_IN_MENU;
        default:              return TRUE;
    }
}

static void Usm_RedrawIcons(void)
{
    Usm_BuildVisibleList();
    Usm_DestroyVisibleIcons();
    Usm_CreateIcons(0, USM_ICON_YPOS);
    Usm_AnimateSelectedIcon();
}

static void Usm_BuildVisibleList(void)
{
    u8 start = sUsmState->itemOffset;
    u8 end = start + USM_MAX_ICON_COUNT;

    if (end > sUsmState->itemCount)
        end = sUsmState->itemCount;

    sUsmState->visible.count = 0;

    for (u8 i = start; i < end; i++) {
        u8 itemId = sUsmState->items[i];
        sUsmState->visible.iconIndex[sUsmState->visible.count++] = itemId;
    }
}

static void Usm_DestroyVisibleIcons(void)
{
    for (u32 i = 0; i < sUsmState->visible.count; i++) {
        struct Sprite* sprite = &gSprites[sUsmMemory->spriteIds[i]];
        FreeSpriteOamMatrix(sprite);
        DestroySprite(sprite);
    }
}

static void Usm_CreateIcons(s16 x, s16 y)
{
    u8 count = sUsmState->visible.count;

    s16 startX = 24 + (USM_BANNER_WIDTH - (count * USM_ICON_WIDTH)) / 2;

    for (u32 i = 0; i < count; i++) {
        s16 posX = startX + i * USM_ICON_WIDTH;

        u8 iconId = sUsmState->visible.iconIndex[i];

        u8 id = CreateSpriteUnchecked(sUsmMenuItems[iconId].template, posX, y, 1);
        if (Usm_IsFlashObscured())
            gSprites[id].copyToObjWin = TRUE;
        sUsmMemory->spriteIds[i] = id;
    }
}

static void Usm_AnimateSelectedIcon(void)
{
    for (u32 i = 0; i < sUsmState->visible.count; i++)
    {
        if (i != sUsmState->selectedVisibleIdx)
        {
            Usm_StopIconAnim(i);
        }
        else
        {
            Usm_SetIconFrame(i, USM_ACTIVE);

            if (sUsmState->mode == USM_MODE_NORMAL)
                Usm_StartIconAffineAnim(i);
        }
    }
}

static void Usm_StartIconAffineAnim(u8 visibleIndex)
{
    struct Sprite *sprite = Usm_GetIconSprite(visibleIndex);
    sprite->oam.affineMode = ST_OAM_AFFINE_NORMAL;
    u8 matrixNum = AllocOamMatrix();
    sprite->oam.matrixNum = matrixNum;
    StartSpriteAffineAnim(sprite, 0);
}

static void Usm_StopIconAffineAnim(u8 visibleIndex)
{
    struct Sprite* sprite = Usm_GetIconSprite(visibleIndex);
    FreeSpriteOamMatrix(sprite);
}

static void Usm_SetIconFrame(u8 visibleIndex, enum Usm_Activation activation)
{
    struct Sprite* sprite = Usm_GetIconSprite(visibleIndex);
    StartSpriteAnim(sprite, activation);
}

static void Usm_StopIconAnim(u8 visibleIndex)
{
    Usm_SetIconFrame(visibleIndex, USM_INACTIVE);
    Usm_StopIconAffineAnim(visibleIndex);
}

static struct Sprite* Usm_GetIconSprite(u8 iconId)
{
    struct Sprite* sprite = &gSprites[sUsmMemory->spriteIds[iconId]];
    return sprite;
}

static enum Usm_Icons Usm_GetSelectedIconId(void)
{
    return sUsmState->visible.iconIndex[sUsmState->selectedVisibleIdx];
}

static struct Sprite* Usm_GetSelectedSprite(void)
{
    u8 selectedId = sUsmMemory->spriteIds[sUsmState->selectedVisibleIdx];
    struct Sprite* sprite = &gSprites[selectedId];
    return sprite;
}

// The menu shows only the icons this context allows (the Bug Contest hides Save, the Pike the Bag),
// and Usm_BuildMenuItems took them from the saved order. Write the shown icons back into their own
// slots, in the menu's order, so the hidden ones keep their place in the player's order.
static void Usm_SaveItems(void)
{
    struct Usm_SavedItems* saved = &gSaveBlock3Ptr->region.usmSaved;
    u32 next = 0;

    for (u32 i = 0; i < saved->count && next < sUsmState->itemCount; i++)
    {
        if (Usm_ListContains(saved->items[i], sUsmState->items, sUsmState->itemCount))
            saved->items[i] = sUsmState->items[next++];
    }
}

static void Usm_HandleMainInput(void)
{
    if (JOY_NEW(A_BUTTON))
    {
        u8 iconId = Usm_GetSelectedIconId();
        PlaySE(SE_SELECT);
        sUsmMenuCallback = sUsmMenuItems[iconId].callback;
        sUsmSavedIcon = sUsmState->selectedVisibleIdx;
        sUsmSavedOffset = sUsmState->itemOffset;
        sUsmState->mode = USM_MODE_SELECT;
        return;
    }

    if (JOY_NEW(B_BUTTON))
    {
        PlaySE(SE_PC_OFF);
        sUsmMenuCallback = UsmMenuCB_Exit;
        sUsmState->mode = USM_MODE_SELECT;
        return;
    }

    if (JOY_NEW(SELECT_BUTTON))
    {
        PlaySE(SE_SELECT);

        sUsmState->mode = USM_MODE_MOVE;
        Usm_PrintButtonHints();
        sUsmState->move.grabIndex = sUsmState->itemOffset + sUsmState->selectedVisibleIdx;

        struct Sprite *sprite = Usm_GetSelectedSprite();
        Usm_StopIconAffineAnim(sUsmState->selectedVisibleIdx);

        sUsmState->move.handSpriteId =
            Usm_CreateHandSprite(sprite->x, sprite->y - 8);

        return;
    }

    Usm_HandleDPadInput();
}

static void Usm_HandleSelection(void)
{
    struct Task* task = &gTasks[sUsmState->mainTaskId];
    task->data[0] = 0;
    Usm_DeferCallback(NULL);
    task->func = Usm_RunMenuCallbackAndExit;
}

static void Usm_HandleMoveInput(void)
{
    if (JOY_NEW(B_BUTTON | SELECT_BUTTON))
    {
        DestroySprite(&gSprites[sUsmState->move.handSpriteId]);
        FreeSpriteTilesByTag(USM_TILETAG_HAND);

        sUsmState->mode = USM_MODE_NORMAL;
        Usm_PrintButtonHints();

        Usm_RedrawIcons();
        return;
    }

    s8 dir = 0;
    u16 dpad = JOY_NEW(DPAD_ANY);

    if (dpad & (DPAD_UP | DPAD_LEFT))
        dir = -1;
    else if (dpad & (DPAD_DOWN | DPAD_RIGHT))
        dir = 1;

    if (dir != 0)
    {
        s16 targetIndex = sUsmState->move.grabIndex + dir;

        if (targetIndex >= 0 && targetIndex < sUsmState->itemCount)
        {
            u8 curr = sUsmState->selectedVisibleIdx;
            u8 lastVisible = sUsmState->visible.count - 1;

            if (dir > 0 && curr == lastVisible)
                sUsmState->itemOffset++;
            else if (dir < 0 && curr == 0)
                sUsmState->itemOffset--;

            Usm_SwapIconPos(sUsmState->move.grabIndex, targetIndex);
            sUsmState->move.grabIndex = targetIndex;
        }
    }

    struct Sprite *hand = &gSprites[sUsmState->move.handSpriteId];
    struct Sprite *target = Usm_GetSelectedSprite();

    hand->x = target->x;
    hand->y = target->y - 8;
}

static void Usm_HandleDPadInput(void)
{
    u8 input = 0;
    u8 curr = sUsmState->selectedVisibleIdx;
    u8 lastVisble = sUsmState->visible.count - 1;
    u8 last = sUsmState->itemCount - 1;

    input = JOY_NEW(DPAD_ANY);

    if (!input && (sUsmState->dpadHeldFrames % 8 == 1) && sUsmState->dpadHeldFrames > 30)
        input = JOY_HELD(DPAD_ANY);

    if (!input)
        return;

    PlaySE(SE_SELECT);

    if (input & (DPAD_DOWN | DPAD_RIGHT))
    {
        if (curr == lastVisble)
        {
            if (curr + sUsmState->itemOffset < last)
            {
                sUsmState->itemOffset++;
                Usm_RedrawIcons();
                Usm_PrintIconLabel();
            }
            return;
        }

        Usm_SwitchSelectedIcon(Usm_GetNextIcon(1));
    }

    else if (input & (DPAD_UP | DPAD_LEFT))
    {
        if (curr == 0)
        {
            if (sUsmState->itemOffset > 0)
            {
                sUsmState->itemOffset--;
                Usm_RedrawIcons();
                Usm_PrintIconLabel();
            }
            return;
        }

        Usm_SwitchSelectedIcon(Usm_GetNextIcon(-1));
    }
}

static void Usm_RunMenuCallbackAndExit(u8 taskId)
{
    if (!sUsmMenuCallback(gTasks[taskId].data[0]))
        gTasks[taskId].data[0]++;
    else
    {
        Usm_DeferredCB func = (Usm_DeferredCB)GetWordTaskArg(taskId, 14);
        Usm_ExitStartMenu();
        if (func != NULL)
            func();
        DestroyTask(taskId);
    }
}

static void Usm_SwapIconPos(u8 grabIndex, u8 targetIndex)
{
    Swap(sUsmState->items[grabIndex], sUsmState->items[targetIndex]);
    sUsmState->selectedVisibleIdx = targetIndex - sUsmState->itemOffset;
    Usm_RedrawIcons();
    Usm_PrintIconLabel();
}

static enum Usm_Icons Usm_GetNextIcon(s8 change)
{
    u8 count = sUsmState->visible.count;
    s8 val = sUsmState->selectedVisibleIdx + change;
    if (val >= count)
    {
        val = 0;
    }
    else if (val < 0)
        val = count - 1;
    return val;
}

static void Usm_SwitchSelectedIcon(enum Usm_Icons iconId)
{
    sUsmState->selectedVisibleIdx = iconId;
    Usm_AnimateSelectedIcon();
    Usm_PrintIconLabel();
}

static u32 Usm_CreateArrowSprite(s16 x, s16 y, bool32 flip)
{
    u8 spriteId = Even_CreateSpriteParametrized(
        sUsmArrowGfx, USM_TILETAG_ARROW, sIconPal, USM_PALTAG_ICON,
        SPRITE_SIZE(32x32), SPRITE_SHAPE(32x32), x, y, 0, SpriteCB_UsmArrow,
        TRUE);
    gSprites[spriteId].oam.priority = 0;
    if (Usm_IsFlashObscured())
        gSprites[spriteId].copyToObjWin = TRUE;
    gSprites[spriteId].hFlip = flip;
    gSprites[spriteId].invisible = TRUE;
    return spriteId;
}

static u32 Usm_CreateHandSprite(s16 x, s16 y)
{
    u8 spriteId = Even_CreateSpriteParametrized(
        sUsmHandGfx, USM_TILETAG_HAND, sIconPal, USM_PALTAG_ICON,
        SPRITE_SIZE(32x32), SPRITE_SHAPE(32x32), x, y, 0, SpriteCallbackDummy,
        TRUE);
    gSprites[spriteId].oam.priority = 0;
    if (Usm_IsFlashObscured())
        gSprites[spriteId].copyToObjWin = TRUE;
    return spriteId;
}

static void Task_UsmWaitForFade(u8 taskId)
{
    if (IsWeatherNotFadingIn()) {
        DestroyTask(taskId);
        Usm_InitStartMenu();
        FadeInFromBlack();
    }
}

void Usm_ReturnToFieldOpenMenu(void)
{
    CreateTask(Task_UsmWaitForFade, 0x50);
    LockPlayerFieldControls();
}

static void Task_UsmOpenAfterScript(u8 taskId)
{
    if (ScriptContext_IsEnabled())
        return;
    DestroyTask(taskId);
    Usm_InitStartMenu();
}

// The end of a script unlocks the field controls, so a menu opened inside one would sit
// under a player who can walk and open a second menu.
void Usm_InitStartMenuAfterScript(void)
{
    CreateTask(Task_UsmOpenAfterScript, 0x50);
}

bool8 FieldCB_UsmReturnToField(void)
{
    Usm_ReturnToFieldOpenMenu();
    return TRUE;
}

static void Usm_ExitStartMenu(void)
{
    Usm_SaveItems();
    u8* buf = GetBgTilemapBuffer(0);

    Usm_DestroyVisibleIcons();

    for (u32 i = 0; i < USM_ICO_COUNT; i++) {
        FreeSpriteTilesByTag(sUsmMenuItems[i].template->tileTag);
    }

    for (u32 i = 0; i < sUsmState->windowCount; i++) {
        u8 winId = sUsmMemory->windowIds[i];
        FillWindowPixelBuffer(winId, PIXEL_FILL(0));
        ClearWindowTilemap(winId);
        CopyWindowToVram(winId, COPYWIN_FULL);
        RemoveWindow(winId);
    }
    FreeSpritePaletteByTag(USM_PALTAG_ICON);
    ResetPreservedPalettesInWeather();

    DestroySprite(&gSprites[sUsmMemory->leftArrowId]);
    DestroySprite(&gSprites[sUsmMemory->rightArrowId]);
    // Each arrow loaded its own copy of the sheet (LoadSpriteSheet does not share tags), and
    // FreeSpriteTilesByTag frees one range per call.
    FreeSpriteTilesByTag(USM_TILETAG_ARROW);
    FreeSpriteTilesByTag(USM_TILETAG_ARROW);

    CpuFastFill(0, buf, BG_SCREEN_SIZE);
    CpuFastFill(0, (void*)BG_CHAR_ADDR(2), BG_CHAR_SIZE);
    ScheduleBgCopyTilemapToVram(0);

    TRY_FREE_AND_SET_NULL(sUsmMemory);
}

static bool32 Usm_IsPlayerInBattlePyramid(void)
{
    return CurrentBattlePyramidLocation() != PYRAMID_LOCATION_NONE;
}

static bool32 Usm_IsFlashObscured(void)
{
    return Usm_IsPlayerInBattlePyramid() || GetFlashLevel();
}

#else // PW_GRAPHICAL_START_MENU

// Classic-menu build: keep the initusm script callnative (safari retire decline) a no-op,
// matching vanilla behavior where declining just closes out the script.
void Usm_InitStartMenuAfterScript(void)
{
}

#endif // PW_GRAPHICAL_START_MENU

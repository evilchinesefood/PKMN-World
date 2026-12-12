#include "global.h"
#include "util.h"
#include "bg.h"
#include "palette.h"
#include "text.h"
#include "window.h"
#include "sprite.h"
#include "string_util.h"
#include "international_string_util.h"
#include "menu.h"
#include "graphics.h"
#include "decompress.h"
#include "event_data.h"
#include "battle.h"
#include "battle_controllers.h"
#include "battle_gimmick.h"
#include "battle_z_move.h"
#include "safari_zone.h"
#include "battle_interface.h"
#include "pokedex.h"
#include "regions.h"
#include "task.h"
#include "sound.h"
#include "gpu_regs.h"
#include "item_icon.h"
#include "malloc.h"
#include "test_runner.h"
#include "bw_battle_ui.h"
#include "constants/songs.h"
#include "constants/rgb.h"
#include "constants/bw_battle_ui.h"
#include "config/bw_battle_ui.h"

static EWRAM_INIT struct {
    u8 cursorSpriteId;
    u8 abilityPopUpTaskId[MAX_BATTLERS_COUNT];
    u8 mosaicTaskId;
    u16 savedObjMosaic;
} sBWBattleUI_Resources =
{
    .cursorSpriteId = SPRITE_NONE,
    .abilityPopUpTaskId = { TASK_NONE, TASK_NONE, TASK_NONE, TASK_NONE },
    .mosaicTaskId = TASK_NONE,
};

// declarations
static void SpriteCB_BattleUICursor(struct Sprite *);
static void SpriteCB_GimmickTrigger(struct Sprite *);
static void SpriteCB_MoveInfoTrigger(struct Sprite *);
static void SpriteCB_BattleInfoTrigger(struct Sprite *);
static void SpriteCB_LastBallTrigger(struct Sprite *);
static void SpriteCB_LastBallIcon(struct Sprite *);
static void SpriteCB_BounceLastBallIcon(struct Sprite *);

static void BattleUI_ReleaseAbilityPopUp(enum BattlerId);
static void Task_BattleUIHandleAbilityPopUp(u8);

static inline u32 BattleUI_LoadBlankHealthbarGfx(enum BattlerPosition);

static void BattleUI_SetCursorBattler(enum BattlerId);
static u32 BattleUI_GetCursorBattler(void);

static void BattleUI_DisplayMoveBoxGraphics(enum BattlerId, u32);
static void BattleUI_DisplayNormalMoveBox(enum BattlerId, struct ChooseMoveStruct *);
static void BattleUI_DisplayZMoveBox(enum BattlerId, struct ChooseMoveStruct *);

static void BattleUI_UpdateHealthboxLvlText(u32, struct Pokemon *);
static void BattleUI_UpdateHealthboxNickText(u32, struct Pokemon *);
static void BattleUI_UpdateHealthboxStatusIcon(u32, struct Pokemon *);
static void BattleUI_UpdateFoeHpPercent(u32, s32, s32);
static void BattleUI_UpdateHealthboxCaughtMonIndicator(u32, struct Pokemon *);
static void BattleUI_PrintSafariBallText(u32);
static void BattleUI_PrintNumOfSafariBallsText(u32);

static s16 BattleUI_GetAbilityPopUpCoords(enum BattleCoordTypes, enum BattlerPosition, u32);
static void BattleUI_PrepareTextForAbilityPopUp(enum BattlerId, enum Ability, u32);
static void BattleUI_PrepareBattlerTextForAbilityPopUp(enum BattlerId, u32, u32);
static void BattleUI_BufferBattlerTextForAbilityPopUp(enum BattlerId);
static void BattleUI_PrepareAbilityTextForAbilityPopUp(enum BattlerId, enum Ability, u32, u32);

static void BattleUI_CopyElementToSprite(u32, const u32 *, u32, u32);
static void BattleUI_AddTextPrinter(u32, u32, u32, u32, enum BattleUITextColors, const u8 *);
static void BattleUI_AddSpriteTextPrinter(u32, u32, u32, u32, enum BattleUITextColors, const u8 *);
static bool32 BattleUI_PlayVerticalSlideAnim(bool32, s16 *, s32, s32);

#include "data/bw_battle_ui.h"

// code
const u32 *BattleUI_GetTextboxTiles(void)
{
    if (BW_BATTLE_UI && BW_BATTLE_UI_TEXTBOX)
    {
        return sBWBattleUI_TextboxTiles;
    }
    else
    {
        return gBattleTextboxTiles;
    }
}

const u16 *BattleUI_GetTextboxPalette(void)
{
    if (BW_BATTLE_UI && BW_BATTLE_UI_TEXTBOX)
    {
        return sBWBattleUI_TextboxPalette;
    }
    else
    {
        return gBattleTextboxPalette;
    }
}

const u32 *BattleUI_GetTextboxTilemap(void)
{
    if (BW_BATTLE_UI && BW_BATTLE_UI_TEXTBOX)
    {
        return sBWBattleUI_TextboxTilemap;
    }
    else
    {
        return gBattleTextboxTilemap;
    }
}

bool32 BattleUI_LoadAllHealthboxGfx(u32 state)
{
    enum
    {
        LOAD_STATE_MISC,
        LOAD_STATE_HPBOX_PLAYER_LEFT,
        LOAD_STATE_HPBOX_OPPONENT_LEFT,
        LOAD_STATE_HPBAR_PLAYER_LEFT,
        LOAD_STATE_HPBAR_OPPONENT_LEFT,
        LOAD_STATE_HPBOX_PLAYER_RIGHT,
        LOAD_STATE_HPBOX_OPPONENT_RIGHT,
        LOAD_STATE_HPBAR_PLAYER_RIGHT,
        LOAD_STATE_HPBAR_OPPONENT_RIGHT,
        LOAD_STATE_FINISH
    };

    switch (state)
    {
    case LOAD_STATE_MISC:
        BattleUI_SetCursorSpriteId(SPRITE_NONE);
        BattleUI_CreateCursorSprite(GetBattlerAtPosition(B_POSITION_PLAYER_LEFT));
        BattleUI_LoadSpritePalette(BUI_SPRITE_PAL_HEALTH_BOX, TAG_HEALTHBOX_PAL);
        BattleUI_LoadSpritePalette(BUI_SPRITE_PAL_HEALTH_BAR, TAG_HEALTHBAR_PAL);
        CategoryIcons_LoadSpritesGfx();
        break;
    case LOAD_STATE_HPBOX_PLAYER_LEFT:
        {
            enum BWBattleUISpriteGraphicsType type;
            u32 tag;
            if (gBattleTypeFlags & BATTLE_TYPE_SAFARI)
                type = BUI_SPRITE_GFX_HPBOX_SAFARI, tag = TAG_HEALTHBOX_SAFARI_TILE;
            else if (GetBattlerCoordsIndex(GetBattlerAtPosition(B_POSITION_PLAYER_LEFT)) != BATTLE_COORDS_SINGLES)
                type = BUI_SPRITE_GFX_HPBOX_D_PLAYER, tag = TAG_HEALTHBOX_PLAYER1_TILE;
            else
                type = BUI_SPRITE_GFX_HPBOX_S_PLAYER, tag = TAG_HEALTHBOX_PLAYER1_TILE;

            BattleUI_LoadSpriteSheet(type, tag);
            break;
        }
    case LOAD_STATE_HPBOX_OPPONENT_LEFT:
        {
            enum BWBattleUISpriteGraphicsType type;
            if (GetBattlerCoordsIndex(GetBattlerAtPosition(B_POSITION_OPPONENT_LEFT)) != BATTLE_COORDS_SINGLES)
                type = BUI_SPRITE_GFX_HPBOX_D_OPPONENT;
            else
                type = BUI_SPRITE_GFX_HPBOX_S_OPPONENT;

            BattleUI_LoadSpriteSheet(type, TAG_HEALTHBOX_OPPONENT1_TILE);
            break;
        }
    case LOAD_STATE_HPBAR_PLAYER_LEFT:
        BattleUI_LoadBlankHealthbarGfx(B_POSITION_PLAYER_LEFT);
        break;
    case LOAD_STATE_HPBAR_OPPONENT_LEFT:
        BattleUI_LoadBlankHealthbarGfx(B_POSITION_OPPONENT_LEFT);
        break;
    case LOAD_STATE_HPBOX_PLAYER_RIGHT:
        if (!IsDoubleBattle())
            return TRUE;
        BattleUI_LoadSpriteSheet(BUI_SPRITE_GFX_HPBOX_D_PLAYER, TAG_HEALTHBOX_PLAYER2_TILE);
        break;
    case LOAD_STATE_HPBOX_OPPONENT_RIGHT:
        BattleUI_LoadSpriteSheet(BUI_SPRITE_GFX_HPBOX_D_OPPONENT, TAG_HEALTHBOX_OPPONENT2_TILE);
        break;
    case LOAD_STATE_HPBAR_PLAYER_RIGHT:
        BattleUI_LoadBlankHealthbarGfx(B_POSITION_PLAYER_RIGHT);
        break;
    case LOAD_STATE_HPBAR_OPPONENT_RIGHT:
        BattleUI_LoadBlankHealthbarGfx(B_POSITION_OPPONENT_RIGHT);
        break;
    case LOAD_STATE_FINISH:
    default:
        return TRUE;
    }

    return FALSE;
}

void BattleUI_PopulateActionBox(void)
{
    u32 windowId = B_WIN_ACTION_MENU;

    BlitBitmapToWindow(windowId, sBWBattleUI_ActionBox, 0, 0, TILE_TO_PIXELS(17), TILE_TO_PIXELS(6));

    enum ActionBoxLabels labels = ACTION_BOX_BATTLE;
    u32 fontId = FONT_BATTLE_UI_ELEMENTS;

    if (gBattleTypeFlags & BATTLE_TYPE_SAFARI)
        labels = GetCurrentRegion() == REGION_KANTO ? ACTION_BOX_SAFARI_FRLG : ACTION_BOX_SAFARI;

    for (u32 i = 0; i < BUI_ACTION_BOX_ENTRY_COUNT; i++)
    {
        const u8 *action = sBWBattleUI_ActionBoxFields[labels][i];
        u32 x = GetStringCenterAlignXOffset(fontId, action, TILE_TO_PIXELS(6));
        x += (i & 1) ? TILE_TO_PIXELS(10) : (TILE_TO_PIXELS(2) - 2);
        u32 y = ((i & 2) ? TILE_TO_PIXELS(4) : TILE_TO_PIXELS(1)) - 1;

        BattleUI_AddTextPrinter(windowId, fontId, x, y, BUI_TXTCLR_ABOX_1 + i, action);
    }

    PutWindowTilemap(windowId);
    CopyWindowToVram(windowId, COPYWIN_GFX);
}

void BattleUI_CreateCursorSprite(enum BattlerId battler)
{
    u32 spriteId = BattleUI_GetCursorSpriteId();

    if (!(BW_BATTLE_UI && BW_BATTLE_UI_TEXTBOX && BW_BATTLE_UI_INPUTBOX))
    {
        return;
    }

    if (spriteId < MAX_SPRITES)
    {
        BattleUI_SetCursorBattler(battler);
        return;
    }

    if (BattleUI_LoadSpriteSheet(BUI_SPRITE_GFX_CURSOR, TAG_CURSOR) == 0xFFFF
     || BattleUI_LoadSpritePalette(BUI_SPRITE_PAL_CURSOR, TAG_CURSOR) == 0xFF)
    {
        FreeSpriteTilesByTag(TAG_CURSOR);
        FreeSpritePaletteByTag(TAG_CURSOR);
        return;
    }

    spriteId = CreateSpriteUnchecked(&sBWBattleUI_CursorTemplate, 0, 0, 0);
    if (spriteId >= MAX_SPRITES)
    {
        FreeSpriteTilesByTag(TAG_CURSOR);
        FreeSpritePaletteByTag(TAG_CURSOR);
        return;
    }

    BattleUI_SetCursorSpriteId(spriteId);
    BattleUI_SetCursorMode(BUI_CURSOR_MODE_HIDDEN);
    BattleUI_SetCursorBattler(battler);
}

void BattleUI_DestroyCursorSprite(void)
{
    u32 spriteId = BattleUI_GetCursorSpriteId();

    if (spriteId == SPRITE_NONE)
    {
        return;
    }

    if (spriteId < MAX_SPRITES && gSprites[spriteId].inUse
     && gSprites[spriteId].callback == SpriteCB_BattleUICursor)
        DestroySpriteAndFreeResources(&gSprites[spriteId]);
    BattleUI_SetCursorSpriteId(SPRITE_NONE);
}

u32 BattleUI_GetCursorSpriteId(void)
{
    return sBWBattleUI_Resources.cursorSpriteId;
}

void BattleUI_SetCursorSpriteId(u32 spriteId)
{
    sBWBattleUI_Resources.cursorSpriteId = spriteId;
}

void BattleUI_SetCursorMode(enum BWBattleUICursorMode mode)
{
    if (BattleUI_GetCursorSpriteId() >= MAX_SPRITES)
    {
        return;
    }
    else if (mode == NUM_BUI_CURSOR_MODES)
    {
        BattleUI_DestroyCursorSprite();
        return;
    }

    struct Sprite *sprite = &gSprites[BattleUI_GetCursorSpriteId()];

    sprite->sCursorMode = mode;
}

enum BWBattleUICursorMode BattleUI_GetCursorMode(void)
{
    if (BattleUI_GetCursorSpriteId() >= MAX_SPRITES)
        return BUI_CURSOR_MODE_HIDDEN;
    // filter out BUI_CURSOR_CONVERT_FLAG
    return (gSprites[BattleUI_GetCursorSpriteId()].sCursorMode & 0xFF);
}

void BattleUI_DisplayMoveBox(enum BattlerId battler)
{
    u32 *tilemap = malloc_and_decompress(BattleUI_GetTextboxTilemap(), NULL);
    if (tilemap == NULL)
        return;
    CopyRectToBgTilemapBufferRect(0, tilemap,
        0, 0,
        32, DISPLAY_TILE_HEIGHT, // we only need top-most part
        0, 40,
        DISPLAY_TILE_WIDTH, DISPLAY_TILE_HEIGHT,
        0, 0, 0);
    Free(tilemap);

    struct ChooseMoveStruct *moveInfo = (struct ChooseMoveStruct *)(&gBattleResources->bufferA[battler][4]);
    bool32 hasZMove = (gBattleStruct->zmove.viable && IsGimmickSelected(battler, GIMMICK_Z_MOVE));

    if (hasZMove)
    {
        BattleUI_DisplayZMoveBox(battler, moveInfo);
        BattleUI_SetCursorMode(BUI_CURSOR_MODE_Z_MOVE);
    }
    else
    {
        gNumberOfMovesToChoose = 0;
        BattleUI_DisplayNormalMoveBox(battler, moveInfo);
        BattleUI_SetCursorMode(BUI_CURSOR_MODE_MOVES);
    }

    CopyBgTilemapBufferToVram(0);
}

u32 BattleUI_LoadSpriteSheet(enum BWBattleUISpriteGraphicsType type, u32 tag)
{
    if (IndexOfSpriteTileTag(tag) != 0xFF)
        return GetSpriteTileStartByTag(tag);

    return LoadCompressedSpriteSheet(&(const struct CompressedSpriteSheet){
        .data = sBWBattleUI_SpriteGraphics[type],
        .size = GetDecompressedDataSize(sBWBattleUI_SpriteGraphics[type]),
        .tag = tag
    });
}

u32 BattleUI_LoadSpritePalette(enum BWBattleUISpritePaletteType type, u32 tag)
{
    return LoadSpritePalette(&(const struct SpritePalette){
        .data = sBWBattleUI_SpritePalettes[type],
        .tag = tag
    });
}

s16 BattleUI_GetHealthboxCoords(enum BattleCoordTypes index, enum BattlerPosition position, u32 coord)
{
    // the base sprite size is typically 64x32 (spawned as two sprites so 128x32).
    // for x/y coords, we divide them by 2 to get proper offset on the screen
    // despite the player's base sprite size being 64x64 instead, it only works
    // using 64x32 math.. and GetSpriteWidth/Height does not seem to work either
    s16 offset;

    if (coord == 0) // x
        offset = TILE_TO_PIXELS(4);
    else
        offset = TILE_TO_PIXELS(2);

    enum BattlerId battler = GetBattlerAtPosition(position);
    if (!!(gBattleTypeFlags & BATTLE_TYPE_SAFARI) && IsOnPlayerSide(battler))
        return sBWBattleUI_SafariPlayerHealthboxCoords[coord] + offset;

    return sBWBattleUI_HealthboxCoords[index][position][coord] + offset;
}

void BattleUI_UpdateHealthbox(u8 spriteId, struct Pokemon *mon, enum BattleHealthboxElements element)
{
    if (spriteId >= MAX_SPRITES)
        return;
    enum BattlerId battler = gSprites[spriteId].hMain_Battler;
    s32 maxHp = GetMonData(mon, MON_DATA_MAX_HP);
    s32 currHp = GetMonData(mon, MON_DATA_HP);
    u32 flag;

    if (element == HEALTHBOX_ALL)
        flag = HEALTHBOX_FLAG_ALL;
    else if (element == HEALTHBOX_SAFARI_ALL_TEXT || element == HEALTHBOX_SAFARI_BALLS_TEXT)
        flag = HEALTHBOX_FLAG_SAFARI_ALL_TEXT;
    else
        flag = 1 << element;

    if (flag & (HEALTHBOX_FLAG_CURRENT_HP | HEALTHBOX_FLAG_MAX_HP))
        BattleUI_UpdateHealthboxHPText(spriteId, currHp, maxHp);

    if (flag & (HEALTHBOX_FLAG_LEVEL | HEALTHBOX_FLAG_NICK))
        BattleUI_UpdateHealthboxLvlText(spriteId, mon);

    if (flag & HEALTHBOX_FLAG_HEALTH_BAR)
    {
        SetBattleBarStruct(battler, spriteId, maxHp, currHp, 0);
        MoveBattleBar(battler, spriteId, HEALTH_BAR, 0);
    }

    bool32 isDoubles = GetBattlerCoordsIndex(battler) == BATTLE_COORDS_DOUBLES;

    if (!isDoubles && (flag & HEALTHBOX_FLAG_EXP_BAR))
    {
        u32 species = GetMonData(mon, MON_DATA_SPECIES);
        u32 level = GetMonData(mon, MON_DATA_LEVEL);
        u32 exp = GetMonData(mon, MON_DATA_EXP);
        enum GrowthRate growthRate = gSpeciesInfo[species].growthRate;
        u32 currLevelExp = gExperienceTables[growthRate][level];

        s32 currExpBarValue = exp - currLevelExp;
        s32 maxExpBarValue = gExperienceTables[growthRate][level + 1] - currLevelExp;

        SetBattleBarStruct(battler, spriteId, maxExpBarValue, currExpBarValue, isDoubles);
        MoveBattleBar(battler, spriteId, EXP_BAR, 0);
    }

    if (flag & HEALTHBOX_FLAG_STATUS_ICON)
        BattleUI_UpdateHealthboxStatusIcon(spriteId, mon);

    if (flag & HEALTHBOX_FLAG_NICK)
        BattleUI_UpdateHealthboxNickText(spriteId, mon);

    if (!IsOnPlayerSide(battler))
        return;

    if (flag & HEALTHBOX_FLAG_SAFARI_ALL_TEXT)
    {
        u32 *gfx = malloc_and_decompress(sBWBattleUI_SpriteGraphics[BUI_SPRITE_GFX_HPBOX_SAFARI], 0);
        if (gfx == NULL)
            return;
        BattleUI_CopyElementToSprite(spriteId, gfx, 0, 128);
        Free(gfx);

        BattleUI_PrintSafariBallText(spriteId);
        BattleUI_PrintNumOfSafariBallsText(spriteId);
    }
}

void BattleUI_UpdateHealthboxHPText(u32 spriteId, s32 currHp, s32 maxHp)
{
    if (spriteId >= MAX_SPRITES)
        return;
    struct Sprite *sprite = &gSprites[spriteId];
    enum BattlerId battler = sprite->hMain_Battler;
    bool32 isDoubles = GetBattlerCoordsIndex(battler) == BATTLE_COORDS_DOUBLES;

    if (!IsOnPlayerSide(battler))
    {
        BattleUI_UpdateFoeHpPercent(spriteId, currHp, maxHp);
        return;
    }

    if (isDoubles && !gBattleSpritesDataPtr->battlerData[battler].hpNumbersNoBars)
        return;

    u8 *strbuf = gDisplayedStringBattle, *txtPtr;
    u32 maxDigits = MAX_DIGITS(9999);

    txtPtr = ConvertIntToDecimalStringN(strbuf, currHp, STR_CONV_MODE_RIGHT_ALIGN, maxDigits);
    *txtPtr++ = CHAR_SLASH;
    ConvertIntToDecimalStringN(txtPtr, maxHp, STR_CONV_MODE_LEFT_ALIGN, maxDigits);

    u32 spriteId2 = sprite->oam.affineParam;
    struct Sprite *sprite2 = &gSprites[spriteId2];

    // backup data[1] for sprite printer
    s16 data1 = sprite->data[1];
    s16 data2 = sprite2->data[1];

    sprite->data[1] = spriteId2;
    sprite2->data[1] = SPRITE_NONE;

    u32 yOffset, fontId;
    if (isDoubles)
    {
        yOffset = TILE_TO_PIXELS(2);
        fontId = FONT_BATTLE_UI_ELEMENTS;

        BattleUI_CopyElementToSprite(spriteId,  sBWBattleUI_HPBoxEndFrames + TILE_TO_PIXELS(1), 20, BUI_FILL_ELEMENT(4));
        BattleUI_CopyElementToSprite(spriteId2, sBWBattleUI_HPBoxEndFrames + TILE_TO_PIXELS(1), 16, BUI_FILL_ELEMENT(6));
        BattleUI_CopyElementToSprite(sprite->hMain_HealthBarSpriteId, sBWBattleUI_HPBoxEndFrames, 0, BUI_FILL_ELEMENT(8));
    }
    else
    {
        yOffset = TILE_TO_PIXELS(3) - 2;
        fontId = FONT_SMALL;

        FillSpriteRectColor(spriteId, TILE_TO_PIXELS(7), yOffset, TILE_TO_PIXELS(7), 8, 2);
        yOffset -= 3; // text offset
    }

    u32 strWidth = GetStringWidth(fontId, strbuf, 0);
    s32 letterSpacing = GetFontAttribute(fontId, FONTATTR_LETTER_SPACING);
    s32 xOffset = TILE_TO_PIXELS(8) + (TILE_TO_PIXELS(4) - (strWidth + letterSpacing));

    BattleUI_AddSpriteTextPrinter(spriteId, fontId, xOffset, yOffset, BUI_TXTCLR_HEALTHBOX, strbuf);

    sprite->data[1] = data1;
    sprite2->data[1] = data2;
}

void BattleUI_UpdateHpBarText(void)
{
    if (gBattleTypeFlags & BATTLE_TYPE_SAFARI)
        return;

    for (enum BattlerId i = 0; i < gBattlersCount; i++)
    {
        if (GetBattlerCoordsIndex(i) == BATTLE_COORDS_SINGLES)
            continue;

        u32 boxSpriteId = gBattleSpritesDataPtr->battleBars[i].healthboxSpriteId;
        struct Pokemon *mon = GetBattlerMon(i);

        if (!IsOnPlayerSide(i))
        {
            // The foe keeps its bar. The toggle only adds or removes the percentage.
            gBattleSpritesDataPtr->battlerData[i].hpNumbersNoBars ^= 1;
            UpdateHealthboxAttribute(boxSpriteId, mon, HEALTHBOX_CURRENT_HP);
            continue;
        }

        gBattleSpritesDataPtr->battlerData[i].hpNumbersNoBars ^= 1;

        BattleUI_CopyElementToSprite(boxSpriteId,                           sBWBattleUI_HPBoxEndFrames + TILE_TO_PIXELS(1), 20, BUI_FILL_ELEMENT(4));
        BattleUI_CopyElementToSprite(gSprites[boxSpriteId].oam.affineParam, sBWBattleUI_HPBoxEndFrames + TILE_TO_PIXELS(1), 16, BUI_FILL_ELEMENT(6));

        UpdateHealthboxAttribute(boxSpriteId, mon, HEALTHBOX_CURRENT_HP);
        UpdateHealthboxAttribute(boxSpriteId, mon, HEALTHBOX_HEALTH_BAR);
    }
}

void BattleUI_UpdateHpBarGraphically(enum BattlerId battler, u32 currVal, u32 maxVal, u8 *pixelCountArray)
{
    u32 hpLevel = GetHPBarLevel(currVal, maxVal);

    if (maxVal == 1 || hpLevel == HP_BAR_FULL)
        hpLevel = HP_BAR_GREEN;

    hpLevel *= 9;

    const u32 *hpBarGfx = sBWBattleUI_HPBarAnims + TILE_TO_PIXELS(hpLevel);
    u32 hpboxSpriteId = gBattleSpritesDataPtr->battleBars[battler].healthboxSpriteId;
    u32 hpbarSpriteId = gSprites[hpboxSpriteId].hMain_HealthBarSpriteId;

    BattleUI_CopyElementToSprite(hpbarSpriteId, sBWBattleUI_HPBarText, 0, 2); // HP |

    // the redundant copies needs to be done manually for pixelCountArray
    for (u32 i = 0; i < 6; i++)
        BattleUI_CopyElementToSprite(hpbarSpriteId, hpBarGfx + TILE_TO_PIXELS(pixelCountArray[i]), 2 + i, 1);

    if (IsOnPlayerSide(battler) && !gBattleSpritesDataPtr->battlerData[battler].hpNumbersNoBars)
    {
        BattleUI_CopyElementToSprite(gSprites[hpboxSpriteId].oam.affineParam, sBWBattleUI_HPBoxEndFrames + TILE_TO_PIXELS(2), 20, 1);
    }
}

void BattleUI_UpdateExpBarGraphically(enum BattlerId battler, u8 *pixelCountArray)
{
    if (!IsOnPlayerSide(battler))
        return;

    if (GetBattlerCoordsIndex(battler) != BATTLE_COORDS_SINGLES)
        return;

    u32 hpboxSpriteId = gBattleSpritesDataPtr->battleBars[battler].healthboxSpriteId;
    const u32 *expBarGfx = sBWBattleUI_EXPBarAnims;

    for (u32 i = 0, tileNum = 36; i < 8; i++, tileNum++)
    {
        if (i == 4)
            tileNum = 96;

        BattleUI_CopyElementToSprite(hpboxSpriteId, expBarGfx + TILE_TO_PIXELS(pixelCountArray[i]), tileNum, 1);
    }
}

void SpriteCB_BWBattleUI_HPBar(struct Sprite *sprite)
{
    u32 healthboxSpriteId = sprite->hBar_HealthBoxSpriteId;
    enum BattlerId battler = sprite->hBar_Data6;
    enum BattleCoordTypes coords = GetBattlerCoordsIndex(battler);

    sprite->x = sBWBattleUI_HealthbarCoords[coords][GetBattlerPosition(battler)][0] + 16;
    sprite->y = sBWBattleUI_HealthbarCoords[coords][GetBattlerPosition(battler)][1] + 4;

    sprite->x2 = gSprites[healthboxSpriteId].x2;
    sprite->y2 = gSprites[healthboxSpriteId].y2;
}

void BattleUI_CreateAbilityPopUp(enum BattlerId battler, enum Ability ability)
{
    if (gTestRunnerEnabled)
    {
        TestRunner_Battle_RecordAbilityPopUp(battler, gBattleScripting.abilityPopupOverwrite ? gBattleScripting.abilityPopupOverwrite : ability);
        if (gTestRunnerHeadless)
            return;
    }

    // Task allocation returns slot zero on exhaustion; check capacity first.
    BattleUI_ReleaseAbilityPopUp(battler);
    bool32 hasTaskSlot = FALSE;
    for (u32 i = 0; i < NUM_TASKS; i++)
        if (!gTasks[i].isActive)
            hasTaskSlot = TRUE;
    if (!hasTaskSlot)
        return;

    bool32 playerSide = IsOnPlayerSide(battler);
    u32 tileTag = TAG_ABILITY_POP_UP_PLAYER1 + battler;
    const u32 *gfx = sBWBattleUI_AbilityPopUpGfx;
    if (!playerSide) gfx += TILE_TO_PIXELS(64);

    if (BattleUI_LoadSpritePalette(BUI_SPRITE_PAL_ABILITY_POP_UP, TAG_ABILITY_POP_UP) == 0xFF)
        return;
    if (IndexOfSpriteTileTag(tileTag) == 0xFF)
    {
        LoadSpriteSheet(&(const struct SpriteSheet){ .data = gfx, .size = TILE_OFFSET_4BPP(64), .tag = tileTag, });
    }

    if (GetSpriteTileStartByTag(tileTag) == 0xFFFF)
    {
        BattleUI_ReleaseAbilityPopUp(battler);
        return;
    }
    struct SpriteTemplate template = sBWBattleUI_AbilityPopUpTemplate;
    template.tileTag = tileTag;

    enum BattleCoordTypes coords = GetBattlerCoordsIndex(battler);
    enum BattlerPosition position = GetBattlerPosition(battler);

    u32 xCoord = BattleUI_GetAbilityPopUpCoords(coords, position, 0);
    u32 yCoord = BattleUI_GetAbilityPopUpCoords(coords, position, 1);
    u32 xSlide = playerSide ? (TILE_TO_PIXELS(-16)) : TILE_TO_PIXELS(16);

    u8 *spriteIds = gBattleStruct->abilityPopUpSpriteIds[battler];
    spriteIds[0] = CreateSpriteUnchecked(&template, xCoord + xSlide,                     yCoord, 0);
    spriteIds[1] = CreateSpriteUnchecked(&template, xCoord + xSlide + TILE_TO_PIXELS(8), yCoord, 0);
    if (spriteIds[0] == MAX_SPRITES || spriteIds[1] == MAX_SPRITES)
    {
        if (spriteIds[0] != MAX_SPRITES)
            DestroySprite(&gSprites[spriteIds[0]]);
        if (spriteIds[1] != MAX_SPRITES)
            DestroySprite(&gSprites[spriteIds[1]]);
        spriteIds[0] = spriteIds[1] = MAX_SPRITES;
        BattleUI_ReleaseAbilityPopUp(battler);
        return;
    }
    gSprites[spriteIds[1]].oam.tileNum += 32;

    gBattleStruct->battlerState[battler].activeAbilityPopUps = TRUE;

    const u32 *spriteSrc[2] = { gfx, gfx + TILE_TO_PIXELS(32) };
    SetupSpritesForTextPrinting(spriteIds, spriteSrc, 2, 1);

    u32 taskId = CreateTask(Task_BattleUIHandleAbilityPopUp, 0);
    struct Task *task = &gTasks[taskId];
    task->tAPU_Battler = battler;
    task->tAPU_SpriteId1 = spriteIds[0];
    task->tAPU_SpriteId2 = spriteIds[1];
    if (gBattleScripting.abilityPopupOverwrite)
    {
        task->tAPU_Ability = gBattleScripting.abilityPopupOverwrite;
        task->tAPU_NewAbility = ability;
    }
    else
    {
        task->tAPU_Ability = ability;
    }

    sBWBattleUI_Resources.abilityPopUpTaskId[battler] = taskId;
}

void BattleUI_DestroyAbilityPopUp(enum BattlerId battler)
{
    u32 taskId = sBWBattleUI_Resources.abilityPopUpTaskId[battler];
    if (taskId >= NUM_TASKS || !gTasks[taskId].isActive
     || gTasks[taskId].func != Task_BattleUIHandleAbilityPopUp)
        return;

    gTasks[taskId].tAPU_AutoDestroy = TRUE;
}

u32 BattleUI_CreateGimmickTriggerSprite(enum BattlerId battler)
{
    enum BWBattleUISpriteGraphicsType gfx;
    enum BWBattleUISpritePaletteType pal;
    // Match named mechanics rather than assuming the donor's enum ordering.
    switch (gBattleStruct->gimmick.usableGimmick[battler])
    {
    case GIMMICK_MEGA: gfx = BUI_SPRITE_GFX_GIMMICK_TRIGGER_MEGA; pal = BUI_SPRITE_PAL_GIMMICK_TRIGGER_MEGA; break;
    case GIMMICK_Z_MOVE: gfx = BUI_SPRITE_GFX_GIMMICK_TRIGGER_Z_MOVE; pal = BUI_SPRITE_PAL_GIMMICK_TRIGGER_Z_MOVE; break;
    case GIMMICK_ULTRA_BURST: gfx = BUI_SPRITE_GFX_GIMMICK_TRIGGER_BURST; pal = BUI_SPRITE_PAL_GIMMICK_TRIGGER_BURST; break;
    case GIMMICK_DYNAMAX: gfx = BUI_SPRITE_GFX_GIMMICK_TRIGGER_DYNAMAX; pal = BUI_SPRITE_PAL_GIMMICK_TRIGGER_DYNAMAX; break;
    case GIMMICK_TERA: gfx = BUI_SPRITE_GFX_GIMMICK_TRIGGER_TERA; pal = BUI_SPRITE_PAL_GIMMICK_TRIGGER_TERA; break;
    default: return 0xFF;
    }
    if (BattleUI_LoadSpritePalette(pal, TAG_GIMMICK_TRIGGER_PAL) == 0xFF
     || BattleUI_LoadSpriteSheet(gfx, TAG_GIMMICK_TRIGGER_TILE) == 0xFFFF)
    {
        FreeSpritePaletteByTag(TAG_GIMMICK_TRIGGER_PAL);
        FreeSpriteTilesByTag(TAG_GIMMICK_TRIGGER_TILE);
        return 0xFF;
    }
    u32 sprite = CreateSpriteUnchecked(&sBWBattleUI_GimmickTriggerTemplate, TILE_TO_PIXELS(4) + 16, TILE_TO_PIXELS(14) + 16, 0);
    if (sprite == MAX_SPRITES)
    {
        FreeSpritePaletteByTag(TAG_GIMMICK_TRIGGER_PAL);
        FreeSpriteTilesByTag(TAG_GIMMICK_TRIGGER_TILE);
        return 0xFF;
    }
    return sprite;
}

void BattleUI_GetGimmickIndicatorCoords(enum BattlerPosition position, s16 *x, s16 *y)
{
    *x = sBWBattleUI_GimmickIndicatorCoords[position][0];
    *y = sBWBattleUI_GimmickIndicatorCoords[position][1];
}

s32 BattleUI_GetGimmickIndicatorXOffset(enum BattlerId battler)
{
    s32 x = 0;
    u32 lvl = GetMonData(GetBattlerMon(battler), MON_DATA_LEVEL);

    if (lvl < 10)
        x += 8;
    else if (lvl < 100)
        x += 4;

    return x;
}

u32 BattleUI_CreateMoveInfoTriggerSprite(void)
{
    if (BattleUI_LoadSpriteSheet(BUI_SPRITE_GFX_MOVE_INFO_TRIGGER, MOVE_INFO_WINDOW_TAG) == 0xFFFF
     || BattleUI_LoadSpritePalette(BUI_SPRITE_PAL_TEXTBOX_0, TAG_BW_UI_TRIGGER_PAL) == 0xFF)
    {
        FreeSpriteTilesByTag(MOVE_INFO_WINDOW_TAG);
        return MAX_SPRITES;
    }
    u32 sprite = CreateSpriteUnchecked(&sBWBattleUI_MoveInfoTriggerTemplate, 16, TILE_TO_PIXELS(14) + 16, 0);
    if (sprite == MAX_SPRITES)
    {
        FreeSpriteTilesByTag(MOVE_INFO_WINDOW_TAG);
        if (GetSpriteTileStartByTag(MOVE_INFO_WINDOW_TAG) == 0xFFFF
         && GetSpriteTileStartByTag(TAG_LAST_BALL_WINDOW) == 0xFFFF
         && GetSpriteTileStartByTag(BATTLE_INFO_TRIGGER_TAG) == 0xFFFF)
            FreeSpritePaletteByTag(TAG_BW_UI_TRIGGER_PAL);
    }
    return sprite;
}

u32 BattleUI_CreateLastBallTriggerSprite(void)
{
    if (BattleUI_LoadSpriteSheet(BUI_SPRITE_GFX_LAST_BALL_TRIGGER, TAG_LAST_BALL_WINDOW) == 0xFFFF
     || BattleUI_LoadSpritePalette(BUI_SPRITE_PAL_TEXTBOX_0, TAG_BW_UI_TRIGGER_PAL) == 0xFF)
    {
        FreeSpriteTilesByTag(TAG_LAST_BALL_WINDOW);
        return MAX_SPRITES;
    }
    u32 sprite = CreateSpriteUnchecked(&sBWBattleUI_LastBallTriggerTemplate, 16, TILE_TO_PIXELS(14) + 32, 0);
    if (sprite == MAX_SPRITES)
    {
        FreeSpriteTilesByTag(TAG_LAST_BALL_WINDOW);
        if (GetSpriteTileStartByTag(MOVE_INFO_WINDOW_TAG) == 0xFFFF
         && GetSpriteTileStartByTag(TAG_LAST_BALL_WINDOW) == 0xFFFF
         && GetSpriteTileStartByTag(BATTLE_INFO_TRIGGER_TAG) == 0xFFFF)
            FreeSpritePaletteByTag(TAG_BW_UI_TRIGGER_PAL);
    }
    return sprite;
}

// The tab slides in from the left edge. Its sprite is parked off screen and x2 carries it in.
#define BATTLE_INFO_TRIGGER_SLIDE 32

u32 BattleUI_CreateBattleInfoTriggerSprite(void)
{
    if (BattleUI_LoadSpriteSheet(BUI_SPRITE_GFX_BATTLE_INFO_TRIGGER, BATTLE_INFO_TRIGGER_TAG) == 0xFFFF
     || BattleUI_LoadSpritePalette(BUI_SPRITE_PAL_TEXTBOX_0, TAG_BW_UI_TRIGGER_PAL) == 0xFF)
    {
        FreeSpriteTilesByTag(BATTLE_INFO_TRIGGER_TAG);
        return MAX_SPRITES;
    }
    u32 sprite = CreateSpriteUnchecked(&sBWBattleUI_BattleInfoTriggerTemplate, 16 - BATTLE_INFO_TRIGGER_SLIDE, 0, 0);
    if (sprite == MAX_SPRITES)
    {
        FreeSpriteTilesByTag(BATTLE_INFO_TRIGGER_TAG);
        if (GetSpriteTileStartByTag(MOVE_INFO_WINDOW_TAG) == 0xFFFF
         && GetSpriteTileStartByTag(TAG_LAST_BALL_WINDOW) == 0xFFFF)
            FreeSpritePaletteByTag(TAG_BW_UI_TRIGGER_PAL);
    }
    return sprite;
}

void BattleUI_SetLastBallIconAttributes(struct Sprite *sprite)
{
    sprite->x = (-1) + 16;
    sprite->y = TILE_TO_PIXELS(14) + 16;
    sprite->sWT_Hide = FALSE;
    sprite->callback = SpriteCB_LastBallIcon;
}

void Task_BattleUIBounceLastBallIcon(u8 taskId)
{
    s16 *data = gTasks[taskId].data;
    if (gBattleStruct->ballSpriteIds[0] >= MAX_SPRITES)
    {
        DestroyTask(taskId);
        return;
    }
    struct Sprite *sprite = &gSprites[gBattleStruct->ballSpriteIds[0]];

    switch (tLBI_State)
    {
    case LBI_STATE_BOUNCE_UP:
        sprite->sLBI_Y2 = sprite->y2;
        sprite->sLBI_Bounce = TRUE;
        sprite->sLBI_Moving = TRUE;
        sprite->callback = SpriteCB_BounceLastBallIcon;
        if (tLBI_SameBall)
            tLBI_State = LBI_STATE_BOUNCE_DOWN;
        else
            tLBI_State = LBI_STATE_DESTROY;
        break;
    case LBI_STATE_DESTROY:
        if (sprite->sLBI_Moving) return;
        tLBI_Y2 = sprite->sLBI_Y2;
        DestroyLastUsedBallGfx(sprite);
        // The menu was hidden while the old icon bounced up (the check below is skipped while a
        // state returns early). Its window is already gone, so don't create a new icon.
        if (!gLastUsedBallMenuPresent)
        {
            DestroyTask(taskId);
            return;
        }
        // fallthrough
    case LBI_STATE_CREATE:
        gBattleStruct->ballSpriteIds[0] = AddItemIconSprite(102, 102, gBallToDisplay);
        if (gBattleStruct->ballSpriteIds[0] >= MAX_SPRITES)
        {
            gLastUsedBallMenuPresent = FALSE;
            DestroyTask(taskId);
            return;
        }
        sprite = &gSprites[gBattleStruct->ballSpriteIds[0]];
        BattleUI_SetLastBallIconAttributes(sprite);
        sprite->sLBI_Y2 = tLBI_Y2;
        sprite->y2 = tLBI_Y2 - 2; // bounced up
        sprite->callback = SpriteCallbackDummy;
        // fallthrough
    case LBI_STATE_BOUNCE_DOWN:
        if (sprite->sLBI_Moving) return;
        sprite->sLBI_Bounce = FALSE;
        sprite->sLBI_Moving = TRUE;
        sprite->callback = SpriteCB_BounceLastBallIcon;
        tLBI_State = LBI_STATE_FINISH;
        break;
    case LBI_STATE_FINISH:
        if (sprite->sLBI_Moving) return;
        sprite->y2 = sprite->sLBI_Y2;
        sprite->callback = SpriteCB_LastBallIcon;
        DestroyTask(taskId);
        break;
    }

    // Check if the R button was released before the animation was complete
    if (!gLastUsedBallMenuPresent)
    {
        sprite->y2 = sprite->sLBI_Y2;
        sprite->callback = SpriteCB_LastBallIcon;
        DestroyTask(taskId);
    }
}

// local
static void SpriteCB_BattleUICursor(struct Sprite *sprite)
{
    enum BWBattleUICursorMode mode = BattleUI_GetCursorMode();
    enum BattlerId battler = BattleUI_GetCursorBattler();
    bool32 hasSubsprite = (sprite->sCursorMode >> BUI_CURSOR_CONVERT_FLAG);

    switch (gBattle_BG0_Y)
    {
    case 0: // textbox
    default:
        mode = BUI_CURSOR_MODE_HIDDEN;
        break;
    case DISPLAY_HEIGHT: // action menu
        mode = BUI_CURSOR_MODE_ACTION;
        break;
    case DISPLAY_HEIGHT * 2:
        if (gBattleStruct->zmove.viable && IsGimmickSelected(battler, GIMMICK_Z_MOVE))
            mode = BUI_CURSOR_MODE_Z_MOVE;
        else
            mode = BUI_CURSOR_MODE_MOVES;
        break;
    }

    if (mode != BattleUI_GetCursorMode())
    {
        BattleUI_SetCursorMode(mode);
        hasSubsprite = FALSE;
    }

    u32 cursor = 0;

    switch (mode)
    {
    default:
    case BUI_CURSOR_MODE_HIDDEN:
        sprite->invisible = TRUE;
        break;
    case BUI_CURSOR_MODE_ACTION:
        cursor = gActionSelectionCursor[battler];
        sprite->x = TILE_TO_PIXELS(13) + 3;
        sprite->y = TILE_TO_PIXELS(14) - 1;
        sprite->x2 = (cursor & 1) ? (TILE_TO_PIXELS(8) + 2) : 0;
        sprite->y2 = (cursor & 2) ? (TILE_TO_PIXELS(3) + 0) : 0;
        goto SET_SUBSPRITE;
    case BUI_CURSOR_MODE_MOVES:
        cursor = gMoveSelectionCursor[battler];
        sprite->x = 5;
        sprite->y = TILE_TO_PIXELS(14) - 2;
        sprite->x2 = (cursor & 1) ? (TILE_TO_PIXELS(14) + 0) : 0;
        sprite->y2 = (cursor & 2) ? (TILE_TO_PIXELS( 3) - 1) : 0;
        goto SET_SUBSPRITE;
    case BUI_CURSOR_MODE_Z_MOVE:
        sprite->x = 5 + 112;
        sprite->y = TILE_TO_PIXELS(14) - 2;
        sprite->x2 = 0;
        sprite->y2 = 0;
    SET_SUBSPRITE:
        if (!hasSubsprite)
        {
            sprite->invisible = FALSE;
            SetSubspriteTables(sprite, &sBWBattleUI_CursorSubspritesTable[mode - 1]);
        }
        break;
    }

    if (!hasSubsprite)
    {
        sprite->sCursorMode |= (TRUE << BUI_CURSOR_CONVERT_FLAG);
    }
}

static void SpriteCB_GimmickTrigger(struct Sprite *sprite)
{
    BattleUI_PlayVerticalSlideAnim(sprite->sGT_Hide, &sprite->y2, TILE_TO_PIXELS(-3), -12);
}

static void SpriteCB_MoveInfoTrigger(struct Sprite *sprite)
{
    bool32 res = BattleUI_PlayVerticalSlideAnim(sprite->sWT_Hide, &sprite->y2, TILE_TO_PIXELS(-3), -12);
    if (sprite->sWT_Hide && res)
        DestroyMoveInfoWinGfx(sprite);
}

static void SpriteCB_BattleInfoTrigger(struct Sprite *sprite)
{
    bool32 res = BattleUI_PlayVerticalSlideAnim(sprite->sWT_Hide, &sprite->x2, BATTLE_INFO_TRIGGER_SLIDE, 8);
    if (sprite->sWT_Hide && res)
        DestroyBattleStatusHintGfx(sprite);
}

static void SpriteCB_LastBallTrigger(struct Sprite *sprite)
{
    bool32 res = BattleUI_PlayVerticalSlideAnim(sprite->sWT_Hide, &sprite->y2, TILE_TO_PIXELS(-5), -20);
    if (sprite->sWT_Hide && res)
        DestroyLastUsedBallWinGfx(sprite);
}

static void SpriteCB_LastBallIcon(struct Sprite *sprite)
{
    bool32 res = BattleUI_PlayVerticalSlideAnim(sprite->sWT_Hide, &sprite->y2, TILE_TO_PIXELS(-3), -12);
    if (sprite->sWT_Hide && res)
        DestroyLastUsedBallGfx(sprite);
}

static void SpriteCB_BounceLastBallIcon(struct Sprite *sprite)
{
    if (!sprite->sLBI_Moving) return;

    // can't use BattleUI_PlayVerticalSlideAnim as the target cannot be 0
    s32 target = sprite->sLBI_Y2 - (2 * sprite->sLBI_Bounce);
    s32 speed = sprite->sLBI_Bounce ? -1 : 1;

    if (sprite->y2 == target)
        sprite->sLBI_Moving = FALSE;
    else
        sprite->y2 += speed;
}

static void BattleUI_ReleaseAbilityPopUp(enum BattlerId battler)
{
    u32 taskId = sBWBattleUI_Resources.abilityPopUpTaskId[battler];
    if (taskId < NUM_TASKS && gTasks[taskId].isActive
     && gTasks[taskId].func == Task_BattleUIHandleAbilityPopUp)
    {
        if (sBWBattleUI_Resources.mosaicTaskId == taskId)
        {
            SetGpuReg(REG_OFFSET_MOSAIC, (GetGpuReg(REG_OFFSET_MOSAIC) & 0xFF) | sBWBattleUI_Resources.savedObjMosaic);
            sBWBattleUI_Resources.mosaicTaskId = TASK_NONE;
        }
        u32 first = gTasks[taskId].tAPU_SpriteId1;
        u32 second = gTasks[taskId].tAPU_SpriteId2;
        if (first < MAX_SPRITES)
        {
            while (IsTextPrinterActiveOnSprite(first))
                DeactivateSingleTextPrinter(first, SPRITE_TEXT_PRINTER);
            DestroySprite(&gSprites[first]);
        }
        if (second < MAX_SPRITES)
        {
            while (IsTextPrinterActiveOnSprite(second))
                DeactivateSingleTextPrinter(second, SPRITE_TEXT_PRINTER);
            DestroySprite(&gSprites[second]);
        }
        DestroyTask(taskId);
    }
    sBWBattleUI_Resources.abilityPopUpTaskId[battler] = TASK_NONE;
    gBattleStruct->battlerState[battler].activeAbilityPopUps = FALSE;
    FreeSpriteTilesByTag(TAG_ABILITY_POP_UP_PLAYER1 + battler);
    if (!IsAnyAbilityPopUpActive())
        FreeSpritePaletteByTag(TAG_ABILITY_POP_UP);
}

void BattleUI_ResetGraphics(void)
{
    if (!BW_BATTLE_UI)
        return;
    BattleUI_DestroyCursorSprite();
    if (gBattleStruct == NULL)
        return;
    for (enum BattlerId battler = 0; battler < MAX_BATTLERS_COUNT; battler++)
        BattleUI_ReleaseAbilityPopUp(battler);
    for (u32 task = 0; task < NUM_TASKS; task++)
        if (gTasks[task].isActive && gTasks[task].func == Task_BattleUIBounceLastBallIcon)
            DestroyTask(task);
    for (u32 i = 0; i < MAX_SPRITES; i++)
    {
        struct Sprite *sprite = &gSprites[i];
        if (!sprite->inUse)
            continue;
        if (sprite->callback == SpriteCB_MoveInfoTrigger)
            DestroyMoveInfoWinGfx(sprite);
        else if (sprite->callback == SpriteCB_LastBallTrigger)
            DestroyLastUsedBallWinGfx(sprite);
        else if (sprite->callback == SpriteCB_BattleInfoTrigger)
            DestroyBattleStatusHintGfx(sprite);
        else if (sprite->callback == SpriteCB_LastBallIcon || sprite->callback == SpriteCB_BounceLastBallIcon)
            DestroyLastUsedBallGfx(sprite);
        else if (sprite->callback == SpriteCB_GimmickTrigger)
        {
            DestroySpriteAndFreeResources(sprite);
            gBattleStruct->gimmick.triggerSpriteId = 0xFF;
        }
    }
    gLastUsedBallMenuPresent = FALSE;
}

static void Task_BattleUIHandleAbilityPopUp(u8 taskId)
{
    s16 *data = gTasks[taskId].data;
    enum BattlerId battler = tAPU_Battler;
    bool32 isPlayerSide = IsOnPlayerSide(battler);

    struct Sprite *sprite1 = &gSprites[tAPU_SpriteId1];
    struct Sprite *sprite2 = &gSprites[tAPU_SpriteId2];

    switch (tAPU_State)
    {
    case APU_STATE_SLIDE_IN:
    {
        if (++tAPU_Timer == 4)
            PlaySE(SE_M_MIST);

        u32 xCoord = BattleUI_GetAbilityPopUpCoords(
                        GetBattlerCoordsIndex(battler), GetBattlerPosition(battler), 0);
        u32 fullX = sprite1->x + sprite1->x2;

        if (fullX == xCoord)
        {
            tAPU_Timer = 0;
            tAPU_State = APU_STATE_PRINT;
            break;
        }

        u32 speed = isPlayerSide ? TILE_TO_PIXELS(2) : TILE_TO_PIXELS(-2);
        sprite1->x2 += speed, sprite2->x2 += speed;
        break;
    }
    case APU_STATE_PRINT:
    {
        BattleUI_PrepareTextForAbilityPopUp(battler, tAPU_Ability, OPTIONS_TEXT_SPEED_INSTANT);
        tAPU_State = tAPU_NewAbility ? APU_STATE_MOSAIC : APU_STATE_GLOW;
        break;
    }

    // default
    case APU_STATE_GLOW:
    {
        RunTextPrinters();
        RunTextPrinters();
        if (IsTextPrinterActiveOnSprite(tAPU_SpriteId1))
            break;

        PlaySE(SE_M_HARDEN);
        tAPU_Timer = 0;
        tAPU_State = APU_STATE_FADE;
        // fallthrough
    }
    case APU_STATE_FADE:
    {
        if (gPaletteFade.active)
            break;
        BlendPalette(OBJ_PLTT_ID(sprite1->oam.paletteNum), 16, ++tAPU_Timer * 2, RGB_WHITE);
        if (tAPU_Timer < 8)
            break;
        tAPU_State = APU_STATE_WAIT;
        break;
    }

    // ability overwrite
    case APU_STATE_MOSAIC:
    {
        RunTextPrinters();
        RunTextPrinters();
        if (IsTextPrinterActiveOnSprite(tAPU_SpriteId1))
            break;

        tAPU_Timer++;
        if (tAPU_Timer < 8)
            break;

        if (sBWBattleUI_Resources.mosaicTaskId != TASK_NONE)
            break;
        sBWBattleUI_Resources.mosaicTaskId = taskId;
        sBWBattleUI_Resources.savedObjMosaic = GetGpuReg(REG_OFFSET_MOSAIC) & 0xFF00;
        PlaySE(SE_M_TELEPORT);
        sprite1->oam.mosaic = TRUE;
        sprite2->oam.mosaic = TRUE;
        tAPU_Mosaic = 10;
        SetGpuReg(REG_OFFSET_MOSAIC, (GetGpuReg(REG_OFFSET_MOSAIC) & 0xFF) | (tAPU_Mosaic << 12) | (tAPU_Mosaic << 8));
        tAPU_State = APU_STATE_REPRINT;
        break;
    }
    case APU_STATE_REPRINT:
    {
        tAPU_Mosaic--;
        SetGpuReg(REG_OFFSET_MOSAIC, (GetGpuReg(REG_OFFSET_MOSAIC) & 0xFF) | (tAPU_Mosaic << 12) | (tAPU_Mosaic << 8));
        if (tAPU_Mosaic > 5)
            break;

        BattleUI_PrepareTextForAbilityPopUp(battler, tAPU_NewAbility, TEXT_SKIP_DRAW);
        tAPU_State = APU_STATE_WAIT;
        break;
    }

    case APU_STATE_WAIT:
    {
        if (tAPU_NewAbility)
        {
            tAPU_Mosaic--;
            SetGpuReg(REG_OFFSET_MOSAIC, (GetGpuReg(REG_OFFSET_MOSAIC) & 0xFF) | (tAPU_Mosaic << 12) | (tAPU_Mosaic << 8));
            if (tAPU_Mosaic > 0)
                break;

            tAPU_Mosaic = 0;
            SetGpuReg(REG_OFFSET_MOSAIC, (GetGpuReg(REG_OFFSET_MOSAIC) & 0xFF) | sBWBattleUI_Resources.savedObjMosaic);
            sBWBattleUI_Resources.mosaicTaskId = TASK_NONE;
            sprite1->oam.mosaic = FALSE;
            sprite2->oam.mosaic = FALSE;
        }
        else
        {
            if (gPaletteFade.active)
                break;
            BlendPalette(OBJ_PLTT_ID(sprite1->oam.paletteNum), 16, --tAPU_Timer * 2, RGB_WHITE);
            if (tAPU_Timer > 0)
                break;
        }

        tAPU_Timer = 12;
        tAPU_State = APU_STATE_IDLE;
        break;
    }
    case APU_STATE_IDLE:
    {
        if (tAPU_Timer == 0 || tAPU_AutoDestroy)
        {
            tAPU_State = APU_STATE_END;
            break;
        }

        if (!gBattleScripting.fixedPopup)
            tAPU_Timer--;

        break;
    }
    case APU_STATE_END:
    {
        BattleUI_ReleaseAbilityPopUp(battler);
        break;
    }
    }
}

static inline u32 BattleUI_LoadBlankHealthbarGfx(enum BattlerPosition position)
{
    u32 tileSize = 8 + (position % 2);
    return LoadCompressedSpriteSheet(&(const struct CompressedSpriteSheet){
        .data = gBlankGfxCompressed,
        .size = TILE_OFFSET_4BPP(tileSize),
        .tag = TAG_HEALTHBAR_PLAYER1_TILE + position,
    });
}

static void BattleUI_SetCursorBattler(enum BattlerId battler)
{
    gSprites[BattleUI_GetCursorSpriteId()].sBattler = battler;
}

static u32 BattleUI_GetCursorBattler(void)
{
    return gSprites[BattleUI_GetCursorSpriteId()].sBattler;
}

static void BattleUI_DisplayMoveBoxGraphics(enum BattlerId battler, u32 windowId)
{
    if (windowId == B_WIN_MOVE_NAME_1 && IsGimmickSelected(battler, GIMMICK_Z_MOVE))
    {
        BlitBitmapToWindow(windowId, sBWBattleUI_MoveBoxGraphicsZ,
            0, 0,
            TILE_TO_PIXELS(28), TILE_TO_PIXELS(6));

        return;
    }

    u32 slot = windowId - B_WIN_MOVE_NAME_1;
    BlitBitmapRectToWindow(windowId, sBWBattleUI_MoveBoxGraphics,
        (slot & 1) ? TILE_TO_PIXELS(14) : 0, (slot & 2) ? TILE_TO_PIXELS(3) : 0,
        TILE_TO_PIXELS(28), TILE_TO_PIXELS(6),
        0, 0,
        TILE_TO_PIXELS(14), TILE_TO_PIXELS(3));
}

static void BattleUI_DisplayNormalMoveBox(enum BattlerId battler, struct ChooseMoveStruct *moveInfo)
{
    gBattleStruct->zmove.viewing = FALSE;
    bool32 hasDynamax = (IsGimmickSelected(battler, GIMMICK_DYNAMAX) || GetActiveGimmick(battler) == GIMMICK_DYNAMAX);

    for (u32 i = 0; i < MAX_MON_MOVES; i++)
    {
        u32 windowId = B_WIN_MOVE_NAME_1 + i;
        u32 moveId = (hasDynamax) ? GetMaxMove(battler, moveInfo->moves[i]) : moveInfo->moves[i];

        // Clear old names/PP when a slot becomes empty or changes layout.
        FillWindowPixelBuffer(windowId, PIXEL_FILL(0));
        BattleUI_DisplayMoveBoxGraphics(battler, windowId);

        // type
        enum Type type = (moveId == MOVE_NONE) ? TYPE_MYSTERY : BattleUI_GetMoveType(battler, moveId);
        LoadPalette(sBWBattleUI_MoveBoxPalette, BG_PLTT_ID(10 + i), PLTT_SIZE_4BPP);
        LoadPalette(&sBWBattleUI_MoveBoxTypePalettes[type * 3], BG_PLTT_ID(10 + i) + 10, PLTT_SIZEOF(3));

        if (moveId != MOVE_NONE)
        {
            // Reserve PP and effectiveness independently before fitting the complete name.
            const u8 *name = GetMoveName(moveId);
            const u8 *effect = BattleUI_GetTypeEffectivenessSymbol(battler, moveId);
            u8 ppText[8];
            bool32 showPP = gBattleResources->bufferA[battler][2] != TRUE;
            u8 *end = ConvertIntToDecimalStringN(ppText, moveInfo->currentPP[i], STR_CONV_MODE_LEFT_ALIGN, 2);
            *end++ = CHAR_SLASH;
            ConvertIntToDecimalStringN(end, moveInfo->maxPP[i], STR_CONV_MODE_LEFT_ALIGN, 2);
            u32 ppWidth = showPP ? GetStringWidth(FONT_SMALL, ppText, 0) : 0;
            u32 ppX = 104 - ppWidth;
            // Fit the name against full PP, so the box keeps one layout while its PP runs down.
            u8 fullPPText[8];
            end = ConvertIntToDecimalStringN(fullPPText, moveInfo->maxPP[i], STR_CONV_MODE_LEFT_ALIGN, 2);
            *end++ = CHAR_SLASH;
            ConvertIntToDecimalStringN(end, moveInfo->maxPP[i], STR_CONV_MODE_LEFT_ALIGN, 2);
            u32 fullPPX = 104 - (showPP ? GetStringWidth(FONT_SMALL, fullPPText, 0) : 0);
            u32 iconWidth = GetStringWidth(FONT_SMALL, effect, 0);
            u32 nameBudget = (showPP ? fullPPX - 4 : 104) - 8 - iconWidth - (iconWidth ? 2 : 0);
            u32 font = GetFontIdToFit(name, FONT_SMALL, 0, nameBudget);
            u32 nameWidth = GetStringWidth(font, name, 0);
            bool32 twoRows = nameWidth > nameBudget;
            // Two rows reach the corners the cursor pulses over, so they sit 4 pixels further in.
            u32 inset = twoRows ? 4 : 0;
            if (twoRows)
            {
                font = GetFontIdToFit(name, FONT_SMALL, 0, 96 - 2 * inset);
                nameWidth = GetStringWidth(font, name, 0);
            }
            BattleUI_AddTextPrinter(windowId, font, 8 + inset, twoRows ? 0 : 4, BUI_TXTCLR_MOVE_BOX, name);
            BattleUI_AddTextPrinter(windowId, FONT_SMALL, twoRows ? 8 + inset : 8 + nameWidth + 2,
                                   twoRows ? 10 : 4, BUI_TXTCLR_MOVE_BOX, effect);
            if (showPP)
            {
                union TextColor clr = sBWBattleUI_TextColors[BUI_TXTCLR_MOVE_BOX];
                clr.foreground = GetCurrentPPToMaxPPState(moveInfo->currentPP[i], moveInfo->maxPP[i]) + 1;
                AddTextPrinterParameterized6(windowId, FONT_SMALL, ppX - inset, twoRows ? 10 : 4,
                                             0, 0, clr, TEXT_SKIP_DRAW, ppText);
            }
        }

        if (windowId != B_WIN_MOVE_NAME_1)
        {
            PutWindowTilemap(windowId);
            CopyWindowToVram(windowId, COPYWIN_GFX);
        }

        if (moveId != MOVE_NONE)
        {
            gNumberOfMovesToChoose++;
        }
    }

    // must be copied separately, otherwise you can see this gets shown on screen before the z move box gets cleared.
    PutWindowRectTilemap(B_WIN_MOVE_NAME_1, 0, 0, 14, 3);
    CopyWindowRectToVram(B_WIN_MOVE_NAME_1, COPYWIN_GFX, 0, 0, 14, 3);
}

static void BattleUI_DisplayZMoveBox(enum BattlerId battler, struct ChooseMoveStruct *moveInfo)
{
    u32 windowId = B_WIN_MOVE_NAME_1;
    u32 move = moveInfo->moves[gMoveSelectionCursor[battler]];
    u32 zMove = GetUsableZMove(battler, move);

    gBattleStruct->zmove.viewing = TRUE;

    bool32 isStatusMove = IsBattleMoveStatus(move);

    // template
    BattleUI_DisplayMoveBoxGraphics(battler, windowId);

    // type
    enum Type type = (zMove == MOVE_NONE) ? TYPE_MYSTERY : GetMoveType(zMove);
    LoadPalette(sBWBattleUI_MoveBoxPalette, BG_PLTT_ID(10), PLTT_SIZE_4BPP);
    LoadPalette(&sBWBattleUI_MoveBoxTypePalettes[type * 3], BG_PLTT_ID(10) + 10, PLTT_SIZEOF(3));

    // name
    if (isStatusMove)
    {
        gDisplayedStringBattle[0] = CHAR_Z;
        gDisplayedStringBattle[1] = CHAR_HYPHEN;
        StringCopy(gDisplayedStringBattle + 2, GetMoveName(move));
    }
    else
    {
        StringCopy(gDisplayedStringBattle, GetMoveName(zMove));
    }

    if (B_SHOW_EFFECTIVENESS && !isStatusMove)
    {
        StringAppend(gDisplayedStringBattle, BattleUI_GetTypeEffectivenessSymbol(battler, zMove));
    }

    u32 x = GetStringCenterAlignXOffset(FONT_SMALL, gDisplayedStringBattle, TILE_TO_PIXELS(28));

    BattleUI_AddTextPrinter(windowId, FONT_SMALL, x, 6, BUI_TXTCLR_MOVE_BOX, gDisplayedStringBattle);

    // description
    u8 *txtPtr = NULL;

    if (isStatusMove)
    {
        u8 zEffect = GetMoveZEffect(move);

        gDisplayedStringBattle[0] = EOS;

        if (zEffect == Z_EFFECT_CURSE)
        {
            if (moveInfo->monTypes[0] == TYPE_GHOST
             || moveInfo->monTypes[1] == TYPE_GHOST
             || moveInfo->monTypes[2] == TYPE_GHOST)
            {
                zEffect = Z_EFFECT_RECOVER_HP;
            }
            else
            {
                zEffect = Z_EFFECT_ATK_UP_1;
            }
        }

        switch (zEffect)
        {
        case Z_EFFECT_RESET_STATS:
            StringCopy(gDisplayedStringBattle, COMPOUND_STRING("Reset Lowered Stats"));
            break;
        case Z_EFFECT_ALL_STATS_UP_1:
            StringCopy(gDisplayedStringBattle, COMPOUND_STRING("+ All Stats"));
            break;
        case Z_EFFECT_BOOST_CRITS:
            StringCopy(gDisplayedStringBattle, COMPOUND_STRING("+ Critical Hit Chance"));
            break;
        case Z_EFFECT_FOLLOW_ME:
            StringCopy(gDisplayedStringBattle, COMPOUND_STRING("Follow Me"));
            break;
        case Z_EFFECT_RECOVER_HP:
            StringCopy(gDisplayedStringBattle, COMPOUND_STRING("Recover HP"));
            break;
        case Z_EFFECT_RESTORE_REPLACEMENT_HP:
            StringCopy(gDisplayedStringBattle, COMPOUND_STRING("Heal Replacement HP"));
            break;
        case Z_EFFECT_ATK_UP_1:
        case Z_EFFECT_DEF_UP_1:
        case Z_EFFECT_SPD_UP_1:
        case Z_EFFECT_SPATK_UP_1:
        case Z_EFFECT_SPDEF_UP_1:
        case Z_EFFECT_ACC_UP_1:
        case Z_EFFECT_EVSN_UP_1:
            gDisplayedStringBattle[0] = CHAR_PLUS;
            gDisplayedStringBattle[1] = 0;
            gDisplayedStringBattle[2] = EOS;
            PREPARE_STAT_BUFFER(gBattleTextBuff1, zEffect - Z_EFFECT_ATK_UP_1 + 1);
            ExpandBattleTextBuffPlaceholders(gBattleTextBuff1, gDisplayedStringBattle + 2);
            break;
        case Z_EFFECT_ATK_UP_2:
        case Z_EFFECT_DEF_UP_2:
        case Z_EFFECT_SPD_UP_2:
        case Z_EFFECT_SPATK_UP_2:
        case Z_EFFECT_SPDEF_UP_2:
        case Z_EFFECT_ACC_UP_2:
        case Z_EFFECT_EVSN_UP_2:
            gDisplayedStringBattle[0] = CHAR_PLUS;
            gDisplayedStringBattle[1] = CHAR_PLUS;
            gDisplayedStringBattle[2] = 0;
            gDisplayedStringBattle[3] = EOS;
            PREPARE_STAT_BUFFER(gBattleTextBuff1, zEffect - Z_EFFECT_ATK_UP_2 + 1);
            ExpandBattleTextBuffPlaceholders(gBattleTextBuff1, gDisplayedStringBattle + 3);
            break;
        case Z_EFFECT_ATK_UP_3:
        case Z_EFFECT_DEF_UP_3:
        case Z_EFFECT_SPD_UP_3:
        case Z_EFFECT_SPATK_UP_3:
        case Z_EFFECT_SPDEF_UP_3:
        case Z_EFFECT_ACC_UP_3:
        case Z_EFFECT_EVSN_UP_3:
            gDisplayedStringBattle[0] = CHAR_PLUS;
            gDisplayedStringBattle[1] = CHAR_PLUS;
            gDisplayedStringBattle[2] = CHAR_PLUS;
            gDisplayedStringBattle[3] = 0;
            gDisplayedStringBattle[4] = EOS;
            PREPARE_STAT_BUFFER(gBattleTextBuff1, zEffect - Z_EFFECT_ATK_UP_3 + 1);
            ExpandBattleTextBuffPlaceholders(gBattleTextBuff1, gDisplayedStringBattle + 4);
            break;
        default:
            if (B_SHOW_USELESS_Z_MOVE_INFO == TRUE)
            {
                StringCopy(gDisplayedStringBattle, COMPOUND_STRING("No Additional Effect"));
            }
            break;
        }
    }
    else if (GetMoveEffect(zMove) == EFFECT_EXTREME_EVOBOOST) // Damaging move -> status z move
    {
        StringCopy(gDisplayedStringBattle, COMPOUND_STRING("++ All Stats"));
    }
    else
    {
        u32 power = GetZMovePower(move);

        if (zMove >= MOVE_CATASTROPIKA)
        {
            power = GetMovePower(zMove);
        }

        txtPtr = StringCopy(gDisplayedStringBattle, COMPOUND_STRING("Power: "));
        txtPtr = ConvertIntToDecimalStringN(txtPtr, power, STR_CONV_MODE_LEFT_ALIGN, 3);
    }

    bool32 showMovePp = gBattleResources->bufferA[battler][2] != TRUE || move != MOVE_NONE;

    u32 tile = showMovePp ? 14 : 28;
    x = GetStringCenterAlignXOffset(FONT_SMALL, gDisplayedStringBattle, TILE_TO_PIXELS(tile));
    BattleUI_AddTextPrinter(windowId, FONT_SMALL, x, TILE_TO_PIXELS(3) + 2, BUI_TXTCLR_MOVE_BOX, gDisplayedStringBattle);

    if (showMovePp)
    {
        txtPtr = StringCopy(gDisplayedStringBattle, COMPOUND_STRING("PP: "));
        txtPtr = ConvertIntToDecimalStringN(txtPtr, 1, STR_CONV_MODE_RIGHT_ALIGN, 2);
        *(txtPtr)++ = CHAR_SLASH;
        ConvertIntToDecimalStringN(txtPtr, 1, STR_CONV_MODE_RIGHT_ALIGN, 1);

        x = TILE_TO_PIXELS(14) + GetStringCenterAlignXOffset(FONT_SMALL, gDisplayedStringBattle, TILE_TO_PIXELS(14));

        BattleUI_AddTextPrinter(windowId, FONT_SMALL, x, TILE_TO_PIXELS(3) + 2, BUI_TXTCLR_MOVE_BOX, gDisplayedStringBattle);
    }

    PutWindowTilemap(windowId);
    CopyWindowToVram(windowId, COPYWIN_GFX);
}

static void BattleUI_UpdateHealthboxLvlText(u32 spriteId, struct Pokemon *mon)
{
    struct Sprite *sprite = &gSprites[spriteId];
    u32 spriteId2 = sprite->oam.affineParam;
    struct Sprite *sprite2 = &gSprites[spriteId2];
    u32 battler = sprite->hMain_Battler;

    // Illusion disguises the name and gender, but never the actual level.
    u32 lvl = GetMonData(mon, MON_DATA_LEVEL);
    struct Pokemon *illusionMon = GetIllusionMonPtr(battler);
    if (illusionMon != NULL)
        mon = illusionMon;
    u32 species = GetMonData(mon, MON_DATA_SPECIES);
    u32 gender = GetMonGender(mon);

    GetMonData(mon, MON_DATA_NICKNAME, gDisplayedStringBattle);
    StringGet_Nickname(gDisplayedStringBattle);
    if (((species == SPECIES_NIDORAN_F || species == SPECIES_NIDORAN_M) && !StringCompare(gDisplayedStringBattle, GetSpeciesName(species)))
     || (GetBattlerSide(battler) == B_SIDE_OPPONENT && IsGhostBattleWithoutScope()))
    {
        gender = 100;
    }

    // use StringCopy to override StringGet_Nickname
    switch (gender)
    {
    case MON_MALE:
        StringCopy(gDisplayedStringBattle, COMPOUND_STRING("{COLOR 11}♂"));
        break;
    case MON_FEMALE:
        StringCopy(gDisplayedStringBattle, COMPOUND_STRING("{COLOR 10}♀"));
        break;
    default:
        StringCopy(gDisplayedStringBattle, gText_EmptyString3);
        break;
    }

    u8 *strbuf = StringAppend(gDisplayedStringBattle, COMPOUND_STRING("{COLOR 8}{LV_2}{COLOR 1}"));
    ConvertIntToDecimalStringN(strbuf, lvl, STR_CONV_MODE_LEFT_ALIGN, MAX_DIGITS(MAX_LEVEL));

    u32 data1 = sprite->data[1];
    u32 data2 = sprite2->data[1];

    sprite->data[1] = spriteId2;
    sprite2->data[1] = SPRITE_NONE;

    u32 fontId = FONT_OUTLINED_NARROW;
    u32 x = 0;
    if (IsOnPlayerSide(battler))
        x += TILE_TO_PIXELS(2) - 2;

    FillSpriteRectColor(spriteId2, x, 0, TILE_TO_PIXELS(4), TILE_TO_PIXELS(2) - 2, 0);

    x += GetStringRightAlignXOffset(fontId, gDisplayedStringBattle, TILE_TO_PIXELS(4) - 1);
    BattleUI_AddSpriteTextPrinter(spriteId2, fontId, x, 0, BUI_TXTCLR_HBOX_NAME, gDisplayedStringBattle);

    sprite->data[1] = data1;
    sprite2->data[1] = data2;
}

// Prints the opposing HP percentage above the arrow tip of the foe's healthbox, right of the
// level. Always shown in singles. In doubles the HP display toggle shows and hides it.
static void BattleUI_UpdateFoeHpPercent(u32 spriteId, s32 currHp, s32 maxHp)
{
    struct Sprite *sprite = &gSprites[spriteId];
    u32 spriteId2 = sprite->oam.affineParam;
    struct Sprite *sprite2 = &gSprites[spriteId2];
    enum BattlerId battler = sprite->hMain_Battler;
    u32 x = TILE_TO_PIXELS(5);
    u32 width = TILE_TO_PIXELS(3);

    FillSpriteRectColor(spriteId2, x, 0, width, TILE_TO_PIXELS(2) - 2, 0);

    if (!FlagGet(FLAG_QOL_FOE_HP_PERCENT) || maxHp <= 0)
        return;
    if (GetBattlerCoordsIndex(battler) == BATTLE_COORDS_DOUBLES && !gBattleSpritesDataPtr->battlerData[battler].hpNumbersNoBars)
        return;

    // A living foe never reads 0%.
    u32 percent = currHp <= 0 ? 0 : max(1, (u32)currHp * 100 / (u32)maxHp);
    u8 *txtPtr = ConvertIntToDecimalStringN(gDisplayedStringBattle, percent, STR_CONV_MODE_LEFT_ALIGN, 3);
    *txtPtr++ = CHAR_PERCENT;
    *txtPtr = EOS;

    s16 data1 = sprite->data[1];
    s16 data2 = sprite2->data[1];

    sprite->data[1] = spriteId2;
    sprite2->data[1] = SPRITE_NONE;

    u32 fontId = FONT_OUTLINED_NARROW;
    x += GetStringRightAlignXOffset(fontId, gDisplayedStringBattle, width);
    BattleUI_AddSpriteTextPrinter(spriteId2, fontId, x, 0, BUI_TXTCLR_HBOX_NAME, gDisplayedStringBattle);

    sprite->data[1] = data1;
    sprite2->data[1] = data2;
}

static void BattleUI_UpdateHealthboxNickText(u32 spriteId, struct Pokemon *mon)
{
    struct Sprite *sprite = &gSprites[spriteId];
    u32 spriteId2 = sprite->oam.affineParam;
    struct Sprite *sprite2 = &gSprites[spriteId2];
    enum BattlerId battler = sprite->hMain_Battler;

    struct Pokemon *illusionMon = GetIllusionMonPtr(battler);
    if (illusionMon != NULL)
        mon = illusionMon;

    GetMonData(mon, MON_DATA_NICKNAME, gDisplayedStringBattle);
    StringGet_Nickname(gDisplayedStringBattle);

    // backup data[1] for sprite printer
    s16 data1 = sprite->data[1];
    s16 data2 = sprite2->data[1];

    sprite->data[1] = spriteId2;
    sprite2->data[1] = SPRITE_NONE;

    u32 x;
    if (IsOnPlayerSide(battler))
        x = TILE_TO_PIXELS(2);
    else
        x = TILE_TO_PIXELS(1);

    FillSpriteRectColor(spriteId, x, 0, TILE_TO_PIXELS(7), TILE_TO_PIXELS(2) - 2, 0);

    // Twelve wide symbols can still reach the gender marker in FONT_OUTLINED_NARROW.
    u32 fontId = GetNicknameFontIdToFit(gDisplayedStringBattle, FONT_OUTLINED, TILE_TO_PIXELS(7));
    if (fontId == FONT_SMALL_NARROWER)
    {
        // The fallback has a drop shadow instead of an outline. Use dark ink on light scenes.
        union TextColor colors = { .foreground = 2, .shadow = 1 };
        AddSpriteTextPrinterParameterized6(spriteId, fontId, x, 0, 0, 0, colors, TEXT_SKIP_DRAW, gDisplayedStringBattle);
    }
    else
    {
        BattleUI_AddSpriteTextPrinter(spriteId, fontId, x, 0, BUI_TXTCLR_HBOX_NAME, gDisplayedStringBattle);
    }

    sprite->data[1] = data1;
    sprite2->data[1] = data2;
}

static void BattleUI_UpdateHealthboxStatusIcon(u32 spriteId, struct Pokemon *mon)
{
    struct Sprite *sprite = &gSprites[spriteId];
    u32 spriteId2 = sprite->oam.affineParam;
    struct Sprite *sprite2 = &gSprites[spriteId2];
    enum BattlerId battler = sprite->hMain_Battler;

    u32 battlerPalIdx = 12 + battler;
    const u8 colorCode[5] = { EXT_CTRL_CODE_BEGIN, EXT_CTRL_CODE_COLOR, battlerPalIdx, EOS };
    StringCopy(gDisplayedStringBattle, colorCode);

    u32 statusTileNum = 17 + IsOnPlayerSide(battler);
    BattleUI_CopyElementToSprite(spriteId, sBWBattleUI_HPBoxEndFrames + TILE_TO_PIXELS(1), statusTileNum, BUI_FILL_ELEMENT(2));
    BattleUI_UpdateHealthboxCaughtMonIndicator(spriteId, mon);

    u32 status = GetMonData(mon, MON_DATA_STATUS);
    u32 statusPalIdx = 0;

    if (status & STATUS1_SLEEP)
    {
        StringAppend(gDisplayedStringBattle, COMPOUND_STRING("{STATUS_SLP}"));
        statusPalIdx = 7;
    }
    else if (status & STATUS1_PSN_ANY)
    {
        StringAppend(gDisplayedStringBattle, COMPOUND_STRING("{STATUS_PSN}"));
        statusPalIdx = 5;
    }
    else if (status & STATUS1_BURN)
    {
        StringAppend(gDisplayedStringBattle, COMPOUND_STRING("{STATUS_BRN}"));
        statusPalIdx = 9;
    }
    else if (status & STATUS1_FREEZE)
    {
        StringAppend(gDisplayedStringBattle, COMPOUND_STRING("{STATUS_FRZ}"));
        statusPalIdx = 8;
    }
    else if (status & STATUS1_FROSTBITE)
    {
        StringAppend(gDisplayedStringBattle, COMPOUND_STRING("{STATUS_FBT}"));
        statusPalIdx = 8;
    }
    else if (status & STATUS1_PARALYSIS)
    {
        StringAppend(gDisplayedStringBattle, COMPOUND_STRING("{STATUS_PAR}"));
        statusPalIdx = 6;
    }
    else
    {
        return;
    }

    LoadPalette(&sBWBattleUI_StatusIconPalette[statusPalIdx],
        OBJ_PLTT_ID(sprite->oam.paletteNum) + battlerPalIdx, PLTT_SIZEOF(1));

    // backup data[1] for sprite printer
    s16 data1 = sprite->data[1];
    s16 data2 = sprite2->data[1];

    sprite->data[1] = spriteId2;
    sprite2->data[1] = SPRITE_NONE;

    u32 x;
    if (IsOnPlayerSide(battler))
        x = TILE_TO_PIXELS(2) + 1;
    else
        x = TILE_TO_PIXELS(1);

    BattleUI_AddSpriteTextPrinter(spriteId, FONT_BATTLE_UI_ELEMENTS,
        x, TILE_TO_PIXELS(2),
        BUI_TXTCLR_HBOX_STATUS, gDisplayedStringBattle);

    sprite->data[1] = data1;
    sprite2->data[1] = data2;
}

static void BattleUI_UpdateHealthboxCaughtMonIndicator(u32 spriteId, struct Pokemon *mon)
{
    if (gBattleTypeFlags & BATTLE_TYPE_CATCH_TUTORIAL)
        return;

    if (gBattleTypeFlags & BATTLE_TYPE_TRAINER)
        return;

    u32 battler = gSprites[spriteId].hMain_Battler;

    if (IsOnPlayerSide(battler))
        return;

    BattleUI_CopyElementToSprite(spriteId, sBWBattleUI_HPBoxEndFrames, 0, 1);
    BattleUI_CopyElementToSprite(spriteId, sBWBattleUI_HPBoxEndFrames + TILE_TO_PIXELS(3), 8, 1);

    if (GetBattlerSide(battler) == B_SIDE_OPPONENT && IsGhostBattleWithoutScope())
        return;

    if (!GetSetPokedexFlag(SpeciesToNationalPokedexNum(GetMonData(mon, MON_DATA_SPECIES)), FLAG_GET_CAUGHT))
        return;

    BattleUI_CopyElementToSprite(spriteId, sBWBattleUI_HPBoxCaughtIndicator, 0, 1);
    BattleUI_CopyElementToSprite(spriteId, sBWBattleUI_HPBoxCaughtIndicator + TILE_TO_PIXELS(1), 8, 1);
}

static void BattleUI_PrintSafariBallText(u32 spriteId)
{
    struct Sprite *sprite1 = &gSprites[spriteId];
    struct Sprite *sprite2 = &gSprites[sprite1->oam.affineParam];

    s16 data1 = sprite1->data[1], data2 = sprite2->data[1];
    sprite1->data[1] = sprite1->oam.affineParam, sprite2->data[1] = SPRITE_NONE;

    CopyItemNameHandlePlural(ITEM_SAFARI_BALL, gDisplayedStringBattle, gNumSafariBalls);
    BattleUI_AddSpriteTextPrinter(spriteId, FONT_OUTLINED_NARROW, TILE_TO_PIXELS(2), 0, BUI_TXTCLR_HBOX_SAFARI, gDisplayedStringBattle);

    sprite1->data[1] = data1, sprite2->data[1] = data2;
}

static void BattleUI_PrintNumOfSafariBallsText(u32 spriteId)
{
    struct Sprite *sprite1 = &gSprites[spriteId];
    u32 spriteId2 = sprite1->oam.affineParam;
    struct Sprite *sprite2 = &gSprites[spriteId2];

    s16 data1 = sprite1->data[1], data2 = sprite2->data[1];
    sprite1->data[1] = spriteId2, sprite2->data[1] = SPRITE_NONE;

    ConvertIntToDecimalStringN(gDisplayedStringBattle, gNumSafariBalls, STR_CONV_MODE_RIGHT_ALIGN, 2);
    u32 x = GetStringRightAlignXOffset(FONT_OUTLINED, gDisplayedStringBattle, TILE_TO_PIXELS(2));

    BattleUI_AddSpriteTextPrinter(spriteId2, FONT_OUTLINED,
                                    x, TILE_TO_PIXELS(1) + 1,
                                    BUI_TXTCLR_HBOX_SAFARI, gDisplayedStringBattle);

    BattleUI_AddSpriteTextPrinter(spriteId2, FONT_OUTLINED_NARROW,
                                    TILE_TO_PIXELS(2), TILE_TO_PIXELS(1) + 2,
                                    BUI_TXTCLR_HBOX_SAFARI, COMPOUND_STRING("/30"));

    sprite1->data[1] = data1, sprite2->data[1] = data2;
}

static s16 BattleUI_GetAbilityPopUpCoords(enum BattleCoordTypes index, enum BattlerPosition position, u32 coord)
{
    // the base sprite size is 64x32 (spawned as two sprites so 128x32).
    // for x/y coords, we divide them by 2 to get proper offset on the screen
    u32 offset;
    if (coord == 0) // x
        offset = TILE_TO_PIXELS(4);
    else
        offset = TILE_TO_PIXELS(2);

    return sBWBattleUI_AbilityPopUpCoords[index][position][coord] + offset;
}

static void BattleUI_PrepareTextForAbilityPopUp(enum BattlerId battler, enum Ability ability, u32 speed)
{
    u8 *spriteIds = gBattleStruct->abilityPopUpSpriteIds[battler];

    FillSpriteRectSprite(spriteIds[0], 0, 0, TILE_TO_PIXELS(14) - 1, TILE_TO_PIXELS(4));
    BattleUI_PrepareBattlerTextForAbilityPopUp(battler, spriteIds[0], speed);
    BattleUI_PrepareAbilityTextForAbilityPopUp(battler, ability, spriteIds[0], speed);
}

static void BattleUI_PrepareBattlerTextForAbilityPopUp(enum BattlerId battler, u32 spriteId, u32 speed)
{
    BattleUI_BufferBattlerTextForAbilityPopUp(battler);
    AddSpriteTextPrinterParameterized6(
            spriteId, GetFontIdToFit(gStringVar1, FONT_OUTLINED, 0, 104),
            TILE_TO_PIXELS(1) - 1, 0,
            0, 0,
            sBWBattleUI_TextColors[BUI_TXTCLR_ABILITY_POP_UP],
            speed, gStringVar1);
}

static void BattleUI_BufferBattlerTextForAbilityPopUp(enum BattlerId battler)
{
    struct Pokemon *illusionMon = GetIllusionMonPtr(battler);
    if (illusionMon != NULL)
        GetMonData(illusionMon, MON_DATA_NICKNAME, gStringVar1);
    else
        GetMonData(GetBattlerMon(battler), MON_DATA_NICKNAME, gStringVar1);

    // Always "'s", as every battle message writes the same name ("The wild Gyarados's Attack fell!").
    StringAppend(gStringVar1, COMPOUND_STRING("'s"));
}

static void BattleUI_PrepareAbilityTextForAbilityPopUp(enum BattlerId battler, enum Ability ability, u32 spriteId, u32 speed)
{
    u32 x = TILE_TO_PIXELS(3) - 1;
    if (!IsOnPlayerSide(battler))
        x += TILE_TO_PIXELS(1);

    AddSpriteTextPrinterParameterized6(
            spriteId, GetFontIdToFit(gAbilitiesInfo[ability].name, FONT_OUTLINED, 0, 112 - x),
            x, TILE_TO_PIXELS(1) + 3,
            0, 0,
            sBWBattleUI_TextColors[BUI_TXTCLR_ABILITY_POP_UP],
            speed, gAbilitiesInfo[ability].name);
}

static void BattleUI_CopyElementToSprite(u32 spriteId, const u32 *element, u32 tileNum, u32 tileTotal)
{
    tileNum = TILE_OFFSET_4BPP(gSprites[spriteId].oam.tileNum + tileNum);

    if (tileTotal & BUI_FILL_ELEMENT_FLAG)
    {
        tileTotal &= ~(BUI_FILL_ELEMENT_FLAG);

        for (u32 i = 0; i < tileTotal; i++)
            CpuCopy32(element, (void *)(OBJ_VRAM0 + tileNum + TILE_OFFSET_4BPP(i)), TILE_SIZE_4BPP);
    }
    else
    {
        tileTotal *= TILE_SIZE_4BPP;
        CpuCopy32(element, (void *)(OBJ_VRAM0 + tileNum), tileTotal);
    }
}

static void BattleUI_AddTextPrinter(u32 windowId, u32 fontId, u32 x, u32 y, enum BattleUITextColors color, const u8 *str)
{
    AddTextPrinterParameterized6(windowId, fontId, x, y, 0, 0, sBWBattleUI_TextColors[color], TEXT_SKIP_DRAW, str);
}

static void BattleUI_AddSpriteTextPrinter(u32 spriteId, u32 fontId, u32 x, u32 y, enum BattleUITextColors color, const u8 *str)
{
    AddSpriteTextPrinterParameterized6(spriteId, fontId, x, y, 0, 0, sBWBattleUI_TextColors[color], TEXT_SKIP_DRAW, str);
}

static bool32 BattleUI_PlayVerticalSlideAnim(bool32 hide, s16 *y, s32 target, s32 speed)
{
    if (hide)
    {
        target = 0;
        speed = -speed;
    }

    if (*y == target)
        return TRUE;
    else
        (*y) += speed;

    // check again if we finally reached the target
    if (*y == target)
        return TRUE;

    return FALSE;
}

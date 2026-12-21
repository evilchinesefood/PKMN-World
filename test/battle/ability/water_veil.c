#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Water Veil lets Rawst and Lum Berries cure Mold Breaker burns first")
{
    enum Item item;

    PARAMETRIZE { item = ITEM_RAWST_BERRY; }
    PARAMETRIZE { item = ITEM_LUM_BERRY; }

    GIVEN {
        ASSUME(GetMoveEffect(MOVE_WILL_O_WISP) == EFFECT_NON_VOLATILE_STATUS);
        ASSUME(GetMoveNonVolatileStatus(MOVE_WILL_O_WISP) == MOVE_EFFECT_BURN);
        ASSUME(gItemsInfo[ITEM_RAWST_BERRY].holdEffect == HOLD_EFFECT_CURE_BRN);
        ASSUME(gItemsInfo[ITEM_LUM_BERRY].holdEffect == HOLD_EFFECT_CURE_STATUS);
        PLAYER(SPECIES_BUIZEL) { Ability(ABILITY_WATER_VEIL); Item(item); }
        OPPONENT(SPECIES_VELUZA) { Ability(ABILITY_MOLD_BREAKER); }
    } WHEN {
        TURN { MOVE(opponent, MOVE_WILL_O_WISP); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_WILL_O_WISP, opponent);
        STATUS_ICON(player, burn: TRUE);
        ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_HELD_ITEM_BERRY, player);
        STATUS_ICON(player, burn: FALSE);
        NOT ABILITY_POPUP(player, ABILITY_WATER_VEIL);
    } THEN {
        EXPECT_EQ(player->item, ITEM_NONE);
        EXPECT_EQ(player->status1, STATUS1_NONE);
    }
}

SINGLE_BATTLE_TEST("Water Veil prevents burns but not other statuses")
{
    enum Move move;
    PARAMETRIZE { move = MOVE_WILL_O_WISP; }
    PARAMETRIZE { move = MOVE_THUNDER_WAVE; }
    GIVEN {
        ASSUME(GetMoveNonVolatileStatus(MOVE_WILL_O_WISP) == MOVE_EFFECT_BURN);
        ASSUME(GetMoveNonVolatileStatus(MOVE_THUNDER_WAVE) == MOVE_EFFECT_PARALYSIS);
        PLAYER(SPECIES_GOLDEEN) { Ability(ABILITY_WATER_VEIL); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, move); }
    } SCENE {
        if (move == MOVE_WILL_O_WISP) {
            NONE_OF {
                ANIMATION(ANIM_TYPE_MOVE, MOVE_WILL_O_WISP, opponent);
                STATUS_ICON(player, burn: TRUE);
            }
            ABILITY_POPUP(player, ABILITY_WATER_VEIL);
        } else {
            NOT ABILITY_POPUP(player, ABILITY_WATER_VEIL);
            STATUS_ICON(player, paralysis: TRUE);
        }
    }
}

SINGLE_BATTLE_TEST("Water Veil cures an existing burn when obtained with Skill Swap")
{
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_SKILL_SWAP) == EFFECT_SKILL_SWAP);
        PLAYER(SPECIES_WOBBUFFET) { Ability(ABILITY_TELEPATHY); Status1(STATUS1_BURN); }
        OPPONENT(SPECIES_GOLDEEN) { Ability(ABILITY_WATER_VEIL); }
    } WHEN {
        TURN { MOVE(player, MOVE_SKILL_SWAP); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SKILL_SWAP, player);
        ABILITY_POPUP(player, ABILITY_WATER_VEIL);
        STATUS_ICON(player, burn: FALSE);
    } THEN {
        EXPECT_EQ(player->status1, STATUS1_NONE);
    }
}

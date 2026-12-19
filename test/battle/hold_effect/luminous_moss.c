#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Luminous Moss raises Special Defense once after a damaging Water move")
{
    bool32 trigger;
    PARAMETRIZE { trigger = FALSE; }
    PARAMETRIZE { trigger = TRUE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET) { Item(ITEM_LUMINOUS_MOSS); }
    } WHEN {
        TURN { MOVE(player, MOVE_SCRATCH); }
        if (trigger) {
            TURN { MOVE(player, MOVE_WATER_GUN); }
            TURN { MOVE(player, MOVE_WATER_GUN); }
        }
    } SCENE {
        HP_BAR(opponent);
        if (trigger) {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_WATER_GUN, player);
            ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_HELD_ITEM_EFFECT, opponent);
            ANIMATION(ANIM_TYPE_MOVE, MOVE_WATER_GUN, player);
        }
        NOT ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_HELD_ITEM_EFFECT, opponent);
    } THEN {
        EXPECT_EQ(opponent->statStages[STAT_SPDEF], DEFAULT_STAT_STAGE + trigger);
        EXPECT_EQ(opponent->item, trigger ? ITEM_NONE : ITEM_LUMINOUS_MOSS);
    }
}

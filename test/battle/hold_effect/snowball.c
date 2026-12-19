#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Snowball raises Attack once after a damaging Ice move")
{
    bool32 trigger;
    PARAMETRIZE { trigger = FALSE; }
    PARAMETRIZE { trigger = TRUE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET) { Item(ITEM_SNOWBALL); }
    } WHEN {
        TURN { MOVE(player, MOVE_SCRATCH); }
        if (trigger) {
            TURN { MOVE(player, MOVE_POWDER_SNOW); }
            TURN { MOVE(player, MOVE_POWDER_SNOW); }
        }
    } SCENE {
        HP_BAR(opponent);
        if (trigger) {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_POWDER_SNOW, player);
            ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_HELD_ITEM_EFFECT, opponent);
            ANIMATION(ANIM_TYPE_MOVE, MOVE_POWDER_SNOW, player);
        }
        NOT ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_HELD_ITEM_EFFECT, opponent);
    } THEN {
        EXPECT_EQ(opponent->statStages[STAT_ATK], DEFAULT_STAT_STAGE + trigger);
        EXPECT_EQ(opponent->item, trigger ? ITEM_NONE : ITEM_SNOWBALL);
    }
}

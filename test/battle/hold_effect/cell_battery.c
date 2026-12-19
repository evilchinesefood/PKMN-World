#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Cell Battery raises Attack once after a damaging Electric move")
{
    bool32 trigger;
    PARAMETRIZE { trigger = FALSE; }
    PARAMETRIZE { trigger = TRUE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET) { Item(ITEM_CELL_BATTERY); }
    } WHEN {
        TURN { MOVE(player, MOVE_SCRATCH); }
        if (trigger) {
            TURN { MOVE(player, MOVE_THUNDER_SHOCK); }
            TURN { MOVE(player, MOVE_THUNDER_SHOCK); }
        }
    } SCENE {
        HP_BAR(opponent);
        if (trigger) {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_THUNDER_SHOCK, player);
            ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_HELD_ITEM_EFFECT, opponent);
            ANIMATION(ANIM_TYPE_MOVE, MOVE_THUNDER_SHOCK, player);
        }
        NOT ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_HELD_ITEM_EFFECT, opponent);
    } THEN {
        EXPECT_EQ(opponent->statStages[STAT_ATK], DEFAULT_STAT_STAGE + trigger);
        EXPECT_EQ(opponent->item, trigger ? ITEM_NONE : ITEM_CELL_BATTERY);
    }
}

#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Focus Sash saves a full-health holder once and fails after chip damage")
{
    bool32 full, secondHit;
    PARAMETRIZE { full = TRUE; secondHit = FALSE; }
    PARAMETRIZE { full = TRUE; secondHit = TRUE; }
    PARAMETRIZE { full = FALSE; secondHit = FALSE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { MaxHP(50); HP(full ? 50 : 49); Item(ITEM_FOCUS_SASH); }
        OPPONENT(SPECIES_WYNAUT) { Level(100); }
    } WHEN {
        TURN { MOVE(opponent, MOVE_SEISMIC_TOSS); }
        if (secondHit)
            TURN { MOVE(opponent, MOVE_SEISMIC_TOSS); }
    } SCENE {
        if (full) {
            HP_BAR(player, hp: 1);
            ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_HANGED_ON, player);
            MESSAGE("Wobbuffet hung on using its Focus Sash!");
        }
        if (!full || secondHit) {
            HP_BAR(player, hp: 0);
            MESSAGE("Wobbuffet fainted!");
        }
    } THEN {
        if (full && !secondHit) {
            EXPECT_EQ(player->hp, 1);
            EXPECT_EQ(player->item, ITEM_NONE);
        } else if (B_RESTORE_HELD_BATTLE_ITEMS >= GEN_9) {
            EXPECT_EQ(GetMonData(&gParties[B_TRAINER_PLAYER][0], MON_DATA_HELD_ITEM), ITEM_FOCUS_SASH);
        }
    }
}

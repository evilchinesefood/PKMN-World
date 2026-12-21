#include "global.h"
#include "test/battle.h"

// That the holder is paid without fighting, and how much, is covered in test/battle/exp.c.

WILD_BATTLE_TEST("Exp. Share pays nothing to a holder that has fainted")
{
    u32 hp;
    PARAMETRIZE { hp = 1; }
    PARAMETRIZE { hp = 0; }
    GIVEN {
        ASSUME(GetItemHoldEffect(ITEM_EXP_SHARE) == HOLD_EFFECT_EXP_SHARE);
        PLAYER(SPECIES_WOBBUFFET) { Level(25); }
        PLAYER(SPECIES_WOBBUFFET) { Level(25); HP(hp); Item(ITEM_EXP_SHARE); }
        OPPONENT(SPECIES_CATERPIE) { Level(10); HP(1); }
    } WHEN {
        TURN { MOVE(player, MOVE_SCRATCH); }
    } THEN {
        u32 startExp = gExperienceTables[gSpeciesInfo[SPECIES_WOBBUFFET].growthRate][25];
        EXPECT_GT(GetMonData(&gParties[B_TRAINER_PLAYER][0], MON_DATA_EXP), startExp);
        if (hp != 0)
            EXPECT_GT(GetMonData(&gParties[B_TRAINER_PLAYER][1], MON_DATA_EXP), startExp);
        else
            EXPECT_EQ(GetMonData(&gParties[B_TRAINER_PLAYER][1], MON_DATA_EXP), startExp);
    }
}

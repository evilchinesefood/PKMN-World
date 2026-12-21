#include "global.h"
#include "test/battle.h"

// The 1.5x boost for a Pokemon that fought is covered in test/battle/exp.c, and Embargo leaving it
// alone in test/battle/move_effect/embargo.c.

WILD_BATTLE_TEST("Lucky Egg boosts only its own holder's experience", s32 fought, s32 benched)
{
    enum Item item;
    PARAMETRIZE { item = ITEM_NONE; }
    PARAMETRIZE { item = ITEM_LUCKY_EGG; }
    GIVEN {
        ASSUME(GetItemHoldEffect(ITEM_LUCKY_EGG) == HOLD_EFFECT_LUCKY_EGG);
        PLAYER(SPECIES_WOBBUFFET) { Level(25); Item(item); }
        PLAYER(SPECIES_WOBBUFFET) { Level(25); Item(ITEM_EXP_SHARE); }
        OPPONENT(SPECIES_CATERPIE) { Level(20); HP(1); }
    } WHEN {
        TURN { MOVE(player, MOVE_SCRATCH); }
    } THEN {
        u32 startExp = gExperienceTables[gSpeciesInfo[SPECIES_WOBBUFFET].growthRate][25];
        results[i].fought = GetMonData(&gParties[B_TRAINER_PLAYER][0], MON_DATA_EXP) - startExp;
        results[i].benched = GetMonData(&gParties[B_TRAINER_PLAYER][1], MON_DATA_EXP) - startExp;
    } FINALLY {
        EXPECT_GT(results[0].benched, 0);
        EXPECT_MUL_EQ(results[0].fought, Q_4_12(1.5), results[1].fought);
        EXPECT_EQ(results[0].benched, results[1].benched);
    }
}

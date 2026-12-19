#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("(Z-MOVE) Prankster gives Extreme Evoboost priority despite Last Resort being physical")
{
    enum Move move;
    PARAMETRIZE { move = MOVE_QUICK_ATTACK; }
    PARAMETRIZE { move = MOVE_SCRATCH; }

    GIVEN {
        PLAYER(SPECIES_EEVEE) { Speed(1); Item(ITEM_EEVIUM_Z); }
        OPPONENT(SPECIES_VOLBEAT) { Speed(2); Ability(ABILITY_PRANKSTER); }
    } WHEN {
        TURN { MOVE(opponent, MOVE_SKILL_SWAP); }
        TURN { MOVE(player, MOVE_LAST_RESORT, gimmick: GIMMICK_Z_MOVE); MOVE(opponent, move); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SKILL_SWAP, opponent);
        if (move == MOVE_QUICK_ATTACK)
            ANIMATION(ANIM_TYPE_MOVE, move, opponent);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_EXTREME_EVOBOOST, player);
        if (move == MOVE_SCRATCH)
            ANIMATION(ANIM_TYPE_MOVE, move, opponent);
    } THEN {
        EXPECT_EQ(player->ability, ABILITY_PRANKSTER);
        for (u32 stat = STAT_ATK; stat <= STAT_SPDEF; stat++)
            EXPECT_EQ(player->statStages[stat], DEFAULT_STAT_STAGE + 2);
    }
}

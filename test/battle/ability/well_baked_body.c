#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Well-Baked Body absorbs Fire-type moves and raises Defense by two stages")
{
    enum Move move;
    PARAMETRIZE { move = MOVE_EMBER; }
    PARAMETRIZE { move = MOVE_WILL_O_WISP; }
    PARAMETRIZE { move = MOVE_WATER_GUN; }
    GIVEN {
        ASSUME(GetMoveType(MOVE_EMBER) == TYPE_FIRE);
        ASSUME(GetMoveType(MOVE_WILL_O_WISP) == TYPE_FIRE);
        ASSUME(GetMoveType(MOVE_WATER_GUN) == TYPE_WATER);
        PLAYER(SPECIES_DACHSBUN) { Ability(ABILITY_WELL_BAKED_BODY); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, move); }
    } SCENE {
        if (move == MOVE_WATER_GUN) {
            NOT ABILITY_POPUP(player, ABILITY_WELL_BAKED_BODY);
            HP_BAR(player);
        } else {
            NONE_OF {
                ANIMATION(ANIM_TYPE_MOVE, move, opponent);
                HP_BAR(player);
            }
            ABILITY_POPUP(player, ABILITY_WELL_BAKED_BODY);
            ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_STATS_CHANGE, player);
        }
    } THEN {
        EXPECT_EQ(player->statStages[STAT_DEF], DEFAULT_STAT_STAGE + (move == MOVE_WATER_GUN ? 0 : 2));
        EXPECT_EQ(player->status1, STATUS1_NONE);
    }
}

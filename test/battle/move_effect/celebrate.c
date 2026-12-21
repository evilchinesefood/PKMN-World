#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Celebrate congratulates the player and changes nothing else")
{
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_CELEBRATE) == EFFECT_CELEBRATE);
        PLAYER(SPECIES_WOBBUFFET) { Item(ITEM_NORMAL_GEM); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_CELEBRATE); MOVE(opponent, MOVE_SPLASH); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, player);
        MESSAGE("Congratulations, 1!"); // The test player's name
    } THEN {
        EXPECT_EQ(player->hp, player->maxHP);
        EXPECT_EQ(opponent->hp, opponent->maxHP);
        EXPECT_EQ(player->item, ITEM_NORMAL_GEM);
        for (enum Stat stat = STAT_ATK; stat < NUM_BATTLE_STATS; stat++) {
            EXPECT_EQ(player->statStages[stat], DEFAULT_STAT_STAGE);
            EXPECT_EQ(opponent->statStages[stat], DEFAULT_STAT_STAGE);
        }
    }
}

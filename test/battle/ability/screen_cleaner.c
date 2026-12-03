#include "global.h"
#include "test/battle.h"

TO_DO_BATTLE_TEST("TODO: Write Screen Cleaner (Ability) test titles")

SINGLE_BATTLE_TEST("Screen Cleaner leaves no screen timer behind to wear off a second time")
{
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_REFLECT) == EFFECT_REFLECT);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_MR_RIME) { Ability(ABILITY_SCREEN_CLEANER); }
    } WHEN {
        TURN { MOVE(player, MOVE_REFLECT); }
        TURN { SWITCH(opponent, 1); }
        TURN {}
        TURN {}
        TURN {}
        TURN {}
    } SCENE {
        ABILITY_POPUP(opponent, ABILITY_SCREEN_CLEANER);
        NONE_OF {
            MESSAGE("Your team's Reflect wore off!");
        }
    } THEN {
        EXPECT_EQ(gSideTimers[B_SIDE_PLAYER].reflectTimer, 0);
    }
}

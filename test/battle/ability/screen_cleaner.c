#include "global.h"
#include "test/battle.h"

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

SINGLE_BATTLE_TEST("Screen Cleaner removes Reflect, Light Screen and Aurora Veil from both sides, but not Safeguard")
{
    enum Move move;
    PARAMETRIZE { move = MOVE_REFLECT; }
    PARAMETRIZE { move = MOVE_LIGHT_SCREEN; }
    PARAMETRIZE { move = MOVE_AURORA_VEIL; }
    PARAMETRIZE { move = MOVE_SAFEGUARD; }
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_REFLECT) == EFFECT_REFLECT);
        ASSUME(GetMoveEffect(MOVE_LIGHT_SCREEN) == EFFECT_LIGHT_SCREEN);
        ASSUME(GetMoveEffect(MOVE_AURORA_VEIL) == EFFECT_AURORA_VEIL);
        ASSUME(GetMoveEffect(MOVE_SAFEGUARD) == EFFECT_SAFEGUARD);
        PLAYER(SPECIES_NINETALES_ALOLA) { Ability(ABILITY_SNOW_WARNING); }
        PLAYER(SPECIES_MR_RIME) { Ability(ABILITY_SCREEN_CLEANER); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, move); MOVE(opponent, move); }
        TURN { SWITCH(player, 1); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, player);
        ANIMATION(ANIM_TYPE_MOVE, move, opponent);
        if (move == MOVE_SAFEGUARD)
            NOT ABILITY_POPUP(player, ABILITY_SCREEN_CLEANER);
        else
            ABILITY_POPUP(player, ABILITY_SCREEN_CLEANER);
    } THEN {
        u32 expected = (move == MOVE_SAFEGUARD) ? SIDE_STATUS_SAFEGUARD : 0;
        EXPECT_EQ(gSideStatuses[B_SIDE_PLAYER] & (SIDE_STATUS_SCREEN_ANY | SIDE_STATUS_SAFEGUARD), expected);
        EXPECT_EQ(gSideStatuses[B_SIDE_OPPONENT] & (SIDE_STATUS_SCREEN_ANY | SIDE_STATUS_SAFEGUARD), expected);
    }
}

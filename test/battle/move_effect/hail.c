#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_HAIL) == EFFECT_WEATHER);
    ASSUME(GetMoveWeatherType(MOVE_HAIL) == BATTLE_WEATHER_HAIL);
}

SINGLE_BATTLE_TEST("Hail lasts five turns and fails without restarting the count while it is active")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(2); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(1); }
    } WHEN {
        TURN { MOVE(player, MOVE_HAIL); }
        TURN {}
        TURN { MOVE(player, MOVE_HAIL); }
        TURN {}
        TURN {}
        TURN { MOVE(player, MOVE_HAIL); }
    } SCENE {
        // Turn 1
        ANIMATION(ANIM_TYPE_MOVE, MOVE_HAIL, player);
        MESSAGE("It started to hail!");
        // Turn 2
        ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, player);
        // Turn 3
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_HAIL, player);
        MESSAGE("But it failed!");
        // Turns 4 and 5
        ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, player);
        NOT MESSAGE("The hail stopped.");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, player);
        MESSAGE("The hail stopped.");
        // Turn 6
        ANIMATION(ANIM_TYPE_MOVE, MOVE_HAIL, player);
        MESSAGE("It started to hail!");
    }
}

SINGLE_BATTLE_TEST("Hail replaces any other ordinary weather with a full five turns")
{
    enum Move previous;
    PARAMETRIZE { previous = MOVE_RAIN_DANCE; }
    PARAMETRIZE { previous = MOVE_SUNNY_DAY; }
    PARAMETRIZE { previous = MOVE_SANDSTORM; }
    PARAMETRIZE { previous = MOVE_SNOWSCAPE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(1); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(2); }
    } WHEN {
        TURN { MOVE(opponent, previous); }
        TURN {}
        TURN { MOVE(player, MOVE_HAIL); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, previous, opponent);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_HAIL, player);
        MESSAGE("It started to hail!");
    } THEN {
        EXPECT(gBattleWeather & B_WEATHER_HAIL);
        EXPECT_EQ(gBattleWeather & ~B_WEATHER_HAIL, 0);
        EXPECT_EQ(gBattleStruct->weatherDuration, 4);
    }
}

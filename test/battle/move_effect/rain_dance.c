#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_RAIN_DANCE) == EFFECT_WEATHER);
    ASSUME(GetMoveWeatherType(MOVE_RAIN_DANCE) == BATTLE_WEATHER_RAIN);
}

SINGLE_BATTLE_TEST("Rain Dance lasts five turns and fails without restarting the count while it is active")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(2); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(1); }
    } WHEN {
        TURN { MOVE(player, MOVE_RAIN_DANCE); }
        TURN {}
        TURN { MOVE(player, MOVE_RAIN_DANCE); }
        TURN {}
        TURN {}
        TURN { MOVE(player, MOVE_RAIN_DANCE); }
    } SCENE {
        // Turn 1
        ANIMATION(ANIM_TYPE_MOVE, MOVE_RAIN_DANCE, player);
        MESSAGE("It started to rain!");
        // Turn 2
        ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, player);
        // Turn 3
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_RAIN_DANCE, player);
        MESSAGE("But it failed!");
        // Turns 4 and 5
        ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, player);
        NOT MESSAGE("The rain stopped.");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, player);
        MESSAGE("The rain stopped.");
        // Turn 6
        ANIMATION(ANIM_TYPE_MOVE, MOVE_RAIN_DANCE, player);
        MESSAGE("It started to rain!");
    }
}

SINGLE_BATTLE_TEST("Rain Dance replaces any other ordinary weather with a full five turns")
{
    enum Move previous;
    PARAMETRIZE { previous = MOVE_SUNNY_DAY; }
    PARAMETRIZE { previous = MOVE_SANDSTORM; }
    PARAMETRIZE { previous = MOVE_HAIL; }
    PARAMETRIZE { previous = MOVE_SNOWSCAPE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(1); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(2); }
    } WHEN {
        TURN { MOVE(opponent, previous); }
        TURN {}
        TURN { MOVE(player, MOVE_RAIN_DANCE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, previous, opponent);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_RAIN_DANCE, player);
        MESSAGE("It started to rain!");
    } THEN {
        EXPECT(gBattleWeather & B_WEATHER_RAIN);
        EXPECT_EQ(gBattleWeather & ~B_WEATHER_RAIN, 0);
        EXPECT_EQ(gBattleStruct->weatherDuration, 4);
    }
}

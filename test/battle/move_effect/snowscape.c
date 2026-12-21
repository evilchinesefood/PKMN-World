#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_SNOWSCAPE) == EFFECT_WEATHER);
    ASSUME(GetMoveWeatherType(MOVE_SNOWSCAPE) == BATTLE_WEATHER_SNOW);
}

SINGLE_BATTLE_TEST("Snowscape lasts five turns and fails without restarting the count while it is active")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(2); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(1); }
    } WHEN {
        TURN { MOVE(player, MOVE_SNOWSCAPE); }
        TURN {}
        TURN { MOVE(player, MOVE_SNOWSCAPE); }
        TURN {}
        TURN {}
        TURN { MOVE(player, MOVE_SNOWSCAPE); }
    } SCENE {
        // Turn 1
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SNOWSCAPE, player);
        MESSAGE("It started to snow!");
        // Turn 2
        ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, player);
        // Turn 3
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_SNOWSCAPE, player);
        MESSAGE("But it failed!");
        // Turns 4 and 5
        ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, player);
        NOT MESSAGE("The snow stopped.");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, player);
        MESSAGE("The snow stopped.");
        // Turn 6
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SNOWSCAPE, player);
        MESSAGE("It started to snow!");
    }
}

SINGLE_BATTLE_TEST("Snowscape replaces any other ordinary weather with a full five turns")
{
    enum Move previous;
    PARAMETRIZE { previous = MOVE_RAIN_DANCE; }
    PARAMETRIZE { previous = MOVE_SUNNY_DAY; }
    PARAMETRIZE { previous = MOVE_SANDSTORM; }
    PARAMETRIZE { previous = MOVE_HAIL; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(1); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(2); }
    } WHEN {
        TURN { MOVE(opponent, previous); }
        TURN {}
        TURN { MOVE(player, MOVE_SNOWSCAPE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, previous, opponent);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SNOWSCAPE, player);
        MESSAGE("It started to snow!");
    } THEN {
        EXPECT(gBattleWeather & B_WEATHER_SNOW);
        EXPECT_EQ(gBattleWeather & ~B_WEATHER_SNOW, 0);
        EXPECT_EQ(gBattleStruct->weatherDuration, 4);
    }
}

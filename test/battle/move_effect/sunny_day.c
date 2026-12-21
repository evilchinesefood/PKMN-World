#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_SUNNY_DAY) == EFFECT_WEATHER);
    ASSUME(GetMoveWeatherType(MOVE_SUNNY_DAY) == BATTLE_WEATHER_SUN);
}

SINGLE_BATTLE_TEST("Sunny Day lasts five turns and fails without restarting the count while it is active")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(2); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(1); }
    } WHEN {
        TURN { MOVE(player, MOVE_SUNNY_DAY); }
        TURN {}
        TURN { MOVE(player, MOVE_SUNNY_DAY); }
        TURN {}
        TURN {}
        TURN { MOVE(player, MOVE_SUNNY_DAY); }
    } SCENE {
        // Turn 1
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SUNNY_DAY, player);
        MESSAGE("The sunlight turned harsh!");
        // Turn 2
        ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, player);
        // Turn 3
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_SUNNY_DAY, player);
        MESSAGE("But it failed!");
        // Turns 4 and 5
        ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, player);
        NOT MESSAGE("The sunlight faded.");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, player);
        MESSAGE("The sunlight faded.");
        // Turn 6
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SUNNY_DAY, player);
        MESSAGE("The sunlight turned harsh!");
    }
}

SINGLE_BATTLE_TEST("Sunny Day replaces any other ordinary weather with a full five turns")
{
    enum Move previous;
    PARAMETRIZE { previous = MOVE_RAIN_DANCE; }
    PARAMETRIZE { previous = MOVE_SANDSTORM; }
    PARAMETRIZE { previous = MOVE_HAIL; }
    PARAMETRIZE { previous = MOVE_SNOWSCAPE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(1); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(2); }
    } WHEN {
        TURN { MOVE(opponent, previous); }
        TURN {}
        TURN { MOVE(player, MOVE_SUNNY_DAY); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, previous, opponent);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SUNNY_DAY, player);
        MESSAGE("The sunlight turned harsh!");
    } THEN {
        EXPECT(gBattleWeather & B_WEATHER_SUN);
        EXPECT_EQ(gBattleWeather & ~B_WEATHER_SUN, 0);
        EXPECT_EQ(gBattleStruct->weatherDuration, 4);
    }
}

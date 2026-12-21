#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_SANDSTORM) == EFFECT_WEATHER);
    ASSUME(GetMoveWeatherType(MOVE_SANDSTORM) == BATTLE_WEATHER_SANDSTORM);
}

SINGLE_BATTLE_TEST("Sandstorm lasts five turns and fails without restarting the count while it is active")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(2); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(1); }
    } WHEN {
        TURN { MOVE(player, MOVE_SANDSTORM); }
        TURN {}
        TURN { MOVE(player, MOVE_SANDSTORM); }
        TURN {}
        TURN {}
        TURN { MOVE(player, MOVE_SANDSTORM); }
    } SCENE {
        // Turn 1
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SANDSTORM, player);
        MESSAGE("A sandstorm kicked up!");
        // Turn 2
        ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, player);
        // Turn 3
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_SANDSTORM, player);
        MESSAGE("But it failed!");
        // Turns 4 and 5
        ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, player);
        NOT MESSAGE("The sandstorm subsided.");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, player);
        MESSAGE("The sandstorm subsided.");
        // Turn 6
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SANDSTORM, player);
        MESSAGE("A sandstorm kicked up!");
    }
}

SINGLE_BATTLE_TEST("Sandstorm replaces any other ordinary weather with a full five turns")
{
    enum Move previous;
    PARAMETRIZE { previous = MOVE_RAIN_DANCE; }
    PARAMETRIZE { previous = MOVE_SUNNY_DAY; }
    PARAMETRIZE { previous = MOVE_HAIL; }
    PARAMETRIZE { previous = MOVE_SNOWSCAPE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(1); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(2); }
    } WHEN {
        TURN { MOVE(opponent, previous); }
        TURN {}
        TURN { MOVE(player, MOVE_SANDSTORM); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, previous, opponent);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SANDSTORM, player);
        MESSAGE("A sandstorm kicked up!");
    } THEN {
        EXPECT(gBattleWeather & B_WEATHER_SANDSTORM);
        EXPECT_EQ(gBattleWeather & ~B_WEATHER_SANDSTORM, 0);
        EXPECT_EQ(gBattleStruct->weatherDuration, 4);
    }
}

#include "global.h"
#include "test/battle.h"
#include "overworld.h"
#include "rtc.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_MOONLIGHT) == EFFECT_MOONLIGHT);
}

SINGLE_BATTLE_TEST("Moonlight recovers 1/2 of the user's max HP (Gen3+)")
{
    GIVEN {
        WITH_CONFIG(B_TIME_OF_DAY_HEALING_MOVES, GEN_3);
        PLAYER(SPECIES_WOBBUFFET) { HP(1); MaxHP(200); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_MOONLIGHT); }
    } SCENE {
        HP_BAR(player, damage: -(200 / 2));
    }
}

SINGLE_BATTLE_TEST("Moonlight recovers 2/3 of the user's max HP in Sunlight (Gen3+)")
{
    GIVEN {
        WITH_CONFIG(B_TIME_OF_DAY_HEALING_MOVES, GEN_3);
        PLAYER(SPECIES_WOBBUFFET) { HP(1); MaxHP(300); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, MOVE_SUNNY_DAY); MOVE(player, MOVE_MOONLIGHT); }
    } SCENE {
        HP_BAR(player, damage: -(300 / 1.5));
    }
}

SINGLE_BATTLE_TEST("Moonlight recovers 1/4 of the user's max HP in Rain, Sandstorm, Hail, and Snow (Gen3+)")
{
    enum Move move;
    PARAMETRIZE { move = MOVE_RAIN_DANCE; }
    PARAMETRIZE { move = MOVE_SANDSTORM; }
    PARAMETRIZE { move = MOVE_HAIL; }
    PARAMETRIZE { move = MOVE_SNOWSCAPE; }
    GIVEN {
        WITH_CONFIG(B_TIME_OF_DAY_HEALING_MOVES, GEN_3);
        PLAYER(SPECIES_WOBBUFFET) { HP(1); MaxHP(400); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, move); MOVE(player, MOVE_MOONLIGHT); }
    } SCENE {
        HP_BAR(player, damage: -(400 / 4));
    }
}

SINGLE_BATTLE_TEST("Moonlight restores 1/4, 1/2 in sun or 1/8 in other weather by day (Gen2)")
{
    u32 hour, heal;
    enum Move weather;
    PARAMETRIZE { hour = 14; weather = MOVE_CELEBRATE; heal = 200; }
    PARAMETRIZE { hour = 14; weather = MOVE_SUNNY_DAY; heal = 400; }
    PARAMETRIZE { hour = 14; weather = MOVE_RAIN_DANCE; heal = 100; }
    PARAMETRIZE { hour = 14; weather = MOVE_SANDSTORM; heal = 100; }
    PARAMETRIZE { hour = 14; weather = MOVE_HAIL; heal = 100; }
    PARAMETRIZE { hour = 14; weather = MOVE_SNOWSCAPE; heal = 100; }
    PARAMETRIZE { hour = 8; weather = MOVE_CELEBRATE; heal = 200; }
    PARAMETRIZE { hour = 8; weather = MOVE_SUNNY_DAY; heal = 400; }
    PARAMETRIZE { hour = 8; weather = MOVE_RAIN_DANCE; heal = 100; }
    PARAMETRIZE { hour = 8; weather = MOVE_SANDSTORM; heal = 100; }
    PARAMETRIZE { hour = 8; weather = MOVE_HAIL; heal = 100; }
    PARAMETRIZE { hour = 8; weather = MOVE_SNOWSCAPE; heal = 100; }

    GIVEN {
        SetTimeOfDay(hour); // THEN clears the override again
        WITH_CONFIG(B_TIME_OF_DAY_HEALING_MOVES, GEN_2);
        PLAYER(SPECIES_WOBBUFFET) { HP(100); MaxHP(800); Speed(1); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(2); }
    } WHEN {
        TURN { MOVE(opponent, weather); MOVE(player, MOVE_MOONLIGHT); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, weather, opponent);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_MOONLIGHT, player);
        HP_BAR(player, damage: -heal);
    } THEN {
        SetTimeOfDay(0);
    }
}

SINGLE_BATTLE_TEST("Moonlight restores twice as much in the evening and at night (Gen2)")
{
    u32 hour, heal;
    enum Move weather;
    PARAMETRIZE { hour = 23; weather = MOVE_CELEBRATE; heal = 400; }
    PARAMETRIZE { hour = 23; weather = MOVE_SUNNY_DAY; heal = 700; }
    PARAMETRIZE { hour = 23; weather = MOVE_RAIN_DANCE; heal = 200; }
    PARAMETRIZE { hour = 23; weather = MOVE_SANDSTORM; heal = 200; }
    PARAMETRIZE { hour = 23; weather = MOVE_HAIL; heal = 200; }
    PARAMETRIZE { hour = 23; weather = MOVE_SNOWSCAPE; heal = 200; }
    PARAMETRIZE { hour = 19; weather = MOVE_CELEBRATE; heal = 400; }
    PARAMETRIZE { hour = 19; weather = MOVE_SUNNY_DAY; heal = 700; }
    PARAMETRIZE { hour = 19; weather = MOVE_RAIN_DANCE; heal = 200; }
    PARAMETRIZE { hour = 19; weather = MOVE_SANDSTORM; heal = 200; }
    PARAMETRIZE { hour = 19; weather = MOVE_HAIL; heal = 200; }
    PARAMETRIZE { hour = 19; weather = MOVE_SNOWSCAPE; heal = 200; }

    GIVEN {
        SetTimeOfDay(hour); // THEN clears the override again
        WITH_CONFIG(B_TIME_OF_DAY_HEALING_MOVES, GEN_2);
        PLAYER(SPECIES_WOBBUFFET) { HP(100); MaxHP(800); Speed(1); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(2); }
    } WHEN {
        TURN { MOVE(opponent, weather); MOVE(player, MOVE_MOONLIGHT); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, weather, opponent);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_MOONLIGHT, player);
        HP_BAR(player, damage: -heal);
    } THEN {
        SetTimeOfDay(0);
    }
}

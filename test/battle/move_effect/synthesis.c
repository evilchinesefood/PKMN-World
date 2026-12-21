#include "global.h"
#include "test/battle.h"
#include "overworld.h"
#include "rtc.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_SYNTHESIS) == EFFECT_SYNTHESIS);
}

SINGLE_BATTLE_TEST("Synthesis recovers 1/2 of the user's max HP (Gen3+)")
{
    GIVEN {
        WITH_CONFIG(B_TIME_OF_DAY_HEALING_MOVES, GEN_3);
        PLAYER(SPECIES_WOBBUFFET) { HP(1); MaxHP(200); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_SYNTHESIS); }
    } SCENE {
        HP_BAR(player, damage: -(200 / 2));
    }
}

SINGLE_BATTLE_TEST("Synthesis recovers 2/3 of the user's max HP in Sunlight (Gen3+)")
{
    GIVEN {
        WITH_CONFIG(B_TIME_OF_DAY_HEALING_MOVES, GEN_3);
        PLAYER(SPECIES_WOBBUFFET) { HP(1); MaxHP(300); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, MOVE_SUNNY_DAY); MOVE(player, MOVE_SYNTHESIS); }
    } SCENE {
        HP_BAR(player, damage: -(300 / 1.5));
    }
}

SINGLE_BATTLE_TEST("Synthesis recovers 1/4 of the user's max HP in Rain, Sandstorm, Hail, and Snow (Gen3+)")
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
        TURN { MOVE(opponent, move); MOVE(player, MOVE_SYNTHESIS); }
    } SCENE {
        HP_BAR(player, damage: -(400 / 4));
    }
}

SINGLE_BATTLE_TEST("Synthesis recovers regular amount in sandstorm if holding utility umbrella")
{
    enum Item item;
    PARAMETRIZE { item = ITEM_LIFE_ORB; }
    PARAMETRIZE { item = ITEM_UTILITY_UMBRELLA; }
    GIVEN {
        ASSUME(gItemsInfo[ITEM_UTILITY_UMBRELLA].holdEffect == HOLD_EFFECT_UTILITY_UMBRELLA);
        PLAYER(SPECIES_WOBBUFFET) { HP(1); MaxHP(400); Item(item); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, MOVE_SANDSTORM); MOVE(player, MOVE_SYNTHESIS); }
    } SCENE {
        if (item != ITEM_UTILITY_UMBRELLA)
            HP_BAR(player, damage: -(400 / 4));
        else
            HP_BAR(player, damage: -(400 / 2));
    }
}

SINGLE_BATTLE_TEST("Synthesis restores 1/4, 1/2 in sun or 1/8 in other weather outside the day (Gen2)")
{
    u32 hour, heal;
    enum Move weather;
    PARAMETRIZE { hour = 8; weather = MOVE_CELEBRATE; heal = 200; }
    PARAMETRIZE { hour = 8; weather = MOVE_SUNNY_DAY; heal = 400; }
    PARAMETRIZE { hour = 8; weather = MOVE_RAIN_DANCE; heal = 100; }
    PARAMETRIZE { hour = 8; weather = MOVE_SANDSTORM; heal = 100; }
    PARAMETRIZE { hour = 8; weather = MOVE_HAIL; heal = 100; }
    PARAMETRIZE { hour = 8; weather = MOVE_SNOWSCAPE; heal = 100; }
    PARAMETRIZE { hour = 23; weather = MOVE_CELEBRATE; heal = 200; }
    PARAMETRIZE { hour = 23; weather = MOVE_SUNNY_DAY; heal = 400; }
    PARAMETRIZE { hour = 23; weather = MOVE_RAIN_DANCE; heal = 100; }
    PARAMETRIZE { hour = 23; weather = MOVE_SANDSTORM; heal = 100; }
    PARAMETRIZE { hour = 23; weather = MOVE_HAIL; heal = 100; }
    PARAMETRIZE { hour = 23; weather = MOVE_SNOWSCAPE; heal = 100; }

    GIVEN {
        SetTimeOfDay(hour); // THEN clears the override again
        WITH_CONFIG(B_TIME_OF_DAY_HEALING_MOVES, GEN_2);
        PLAYER(SPECIES_WOBBUFFET) { HP(100); MaxHP(800); Speed(1); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(2); }
    } WHEN {
        TURN { MOVE(opponent, weather); MOVE(player, MOVE_SYNTHESIS); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, weather, opponent);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SYNTHESIS, player);
        HP_BAR(player, damage: -heal);
    } THEN {
        SetTimeOfDay(0);
    }
}

SINGLE_BATTLE_TEST("Synthesis restores twice as much during the day (Gen2)")
{
    u32 hour, heal;
    enum Move weather;
    PARAMETRIZE { hour = 14; weather = MOVE_CELEBRATE; heal = 400; }
    PARAMETRIZE { hour = 14; weather = MOVE_SUNNY_DAY; heal = 700; }
    PARAMETRIZE { hour = 14; weather = MOVE_RAIN_DANCE; heal = 200; }
    PARAMETRIZE { hour = 14; weather = MOVE_SANDSTORM; heal = 200; }
    PARAMETRIZE { hour = 14; weather = MOVE_HAIL; heal = 200; }
    PARAMETRIZE { hour = 14; weather = MOVE_SNOWSCAPE; heal = 200; }

    GIVEN {
        SetTimeOfDay(hour); // THEN clears the override again
        WITH_CONFIG(B_TIME_OF_DAY_HEALING_MOVES, GEN_2);
        PLAYER(SPECIES_WOBBUFFET) { HP(100); MaxHP(800); Speed(1); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(2); }
    } WHEN {
        TURN { MOVE(opponent, weather); MOVE(player, MOVE_SYNTHESIS); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, weather, opponent);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SYNTHESIS, player);
        HP_BAR(player, damage: -heal);
    } THEN {
        SetTimeOfDay(0);
    }
}

#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_SHORE_UP) == EFFECT_SHORE_UP);
}

SINGLE_BATTLE_TEST("Shore Up restores 1/2 of max HP, or 2/3 in a sandstorm but in no other weather")
{
    enum Move weather;
    u32 heal;

    PARAMETRIZE { weather = MOVE_CELEBRATE;   heal = 150; }
    PARAMETRIZE { weather = MOVE_SANDSTORM;   heal = 200; }
    PARAMETRIZE { weather = MOVE_SUNNY_DAY;   heal = 150; }
    PARAMETRIZE { weather = MOVE_RAIN_DANCE;  heal = 150; }
    PARAMETRIZE { weather = MOVE_HAIL;        heal = 150; }
    PARAMETRIZE { weather = MOVE_SNOWSCAPE;   heal = 150; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { HP(1); MaxHP(300); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, weather); MOVE(player, MOVE_SHORE_UP); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, weather, opponent);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SHORE_UP, player);
        HP_BAR(player, hp: 1 + heal);
    }
}

SINGLE_BATTLE_TEST("Shore Up fails at full HP")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_SHORE_UP); }
    } SCENE {
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_SHORE_UP, player);
        MESSAGE("Wobbuffet's HP is full!");
    }
}

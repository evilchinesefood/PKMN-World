#include "global.h"
#include "test/battle.h"
#include "battle_environment.h"

SINGLE_BATTLE_TEST("Camouflage uses the gameplay environment for cave, mountain and plain battles")
{
    u32 environment;
    PARAMETRIZE { environment = BATTLE_ENVIRONMENT_CAVE; }
    PARAMETRIZE { environment = BATTLE_ENVIRONMENT_MOUNTAIN; }
    PARAMETRIZE { environment = BATTLE_ENVIRONMENT_PLAIN; }
    GIVEN {
        Environment(environment);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_CAMOUFLAGE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_CAMOUFLAGE, player);
    } THEN {
        EXPECT_EQ(player->types[0], gBattleEnvironmentInfo[environment].camouflageType);
        EXPECT_EQ(player->types[1], gBattleEnvironmentInfo[environment].camouflageType);
        EXPECT_EQ(gBattleEnvironment, environment);
    }
}

SINGLE_BATTLE_TEST("Camouflage uses the active terrain instead of the environment, then fails on the same type")
{
    enum Move terrain;
    enum Type type;

    PARAMETRIZE { terrain = MOVE_ELECTRIC_TERRAIN; type = TYPE_ELECTRIC; }
    PARAMETRIZE { terrain = MOVE_GRASSY_TERRAIN; type = TYPE_GRASS; }
    PARAMETRIZE { terrain = MOVE_PSYCHIC_TERRAIN; type = TYPE_PSYCHIC; }
    PARAMETRIZE { terrain = MOVE_MISTY_TERRAIN; type = TYPE_FAIRY; }
    GIVEN {
        Environment(BATTLE_ENVIRONMENT_PLAIN);
        PLAYER(SPECIES_EEVEE);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, terrain); }
        TURN { MOVE(player, MOVE_CAMOUFLAGE); }
        TURN { MOVE(player, MOVE_CAMOUFLAGE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, terrain, opponent);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_CAMOUFLAGE, player);
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_CAMOUFLAGE, player);
        MESSAGE("But it failed!");
    } THEN {
        EXPECT_EQ(player->types[0], type);
        EXPECT_EQ(player->types[1], type);
    }
}

SINGLE_BATTLE_TEST("(TERA) Camouflage fails on a Terastallized user even if terrain would change its type")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { TeraType(TYPE_PSYCHIC); }
        OPPONENT(SPECIES_EEVEE);
    } WHEN {
        TURN { MOVE(opponent, MOVE_ELECTRIC_TERRAIN); }
        TURN { MOVE(player, MOVE_CAMOUFLAGE, gimmick: GIMMICK_TERA); }
    } SCENE {
        MESSAGE("Wobbuffet used Camouflage!");
        MESSAGE("But it failed!");
    } THEN {
        EXPECT_EQ(player->types[0], TYPE_PSYCHIC);
    }
}

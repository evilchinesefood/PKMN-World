#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Surge Surfer doubles Speed on Electric Terrain only")
{
    enum Move terrain;
    u32 foeSpeed;
    PARAMETRIZE { terrain = MOVE_ELECTRIC_TERRAIN; foeSpeed = 199; }
    PARAMETRIZE { terrain = MOVE_ELECTRIC_TERRAIN; foeSpeed = 201; }
    PARAMETRIZE { terrain = MOVE_GRASSY_TERRAIN;   foeSpeed = 199; }
    PARAMETRIZE { terrain = MOVE_MISTY_TERRAIN;    foeSpeed = 199; }
    PARAMETRIZE { terrain = MOVE_PSYCHIC_TERRAIN;  foeSpeed = 199; }
    GIVEN {
        PLAYER(SPECIES_RAICHU_ALOLA) { Ability(ABILITY_SURGE_SURFER); Speed(100); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(foeSpeed); }
    } WHEN {
        TURN { MOVE(opponent, MOVE_CELEBRATE); MOVE(player, terrain); }
        TURN { MOVE(opponent, MOVE_CELEBRATE); MOVE(player, MOVE_CELEBRATE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, opponent);
        ANIMATION(ANIM_TYPE_MOVE, terrain, player);
        if (terrain == MOVE_ELECTRIC_TERRAIN && foeSpeed == 199) {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, player);
            ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, opponent);
        } else {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, opponent);
            ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, player);
        }
    }
}

#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Grass Pelt raises Defense, not Sp. Def, by 50% on Grassy Terrain", s16 before, s16 after)
{
    enum Move move;
    enum Move terrain;
    PARAMETRIZE { move = MOVE_SCRATCH; terrain = MOVE_GRASSY_TERRAIN; }
    PARAMETRIZE { move = MOVE_SCRATCH; terrain = MOVE_MISTY_TERRAIN; }
    PARAMETRIZE { move = MOVE_SWIFT;   terrain = MOVE_GRASSY_TERRAIN; }
    GIVEN {
        ASSUME(GetMoveCategory(MOVE_SCRATCH) == DAMAGE_CATEGORY_PHYSICAL);
        ASSUME(GetMoveCategory(MOVE_SWIFT) == DAMAGE_CATEGORY_SPECIAL);
        PLAYER(SPECIES_GOGOAT) { Ability(ABILITY_GRASS_PELT); MaxHP(900); HP(900); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, move); MOVE(player, terrain); }
        TURN { MOVE(opponent, move); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, opponent);
        HP_BAR(player, captureDamage: &results[i].before);
        ANIMATION(ANIM_TYPE_MOVE, terrain, player);
        ANIMATION(ANIM_TYPE_MOVE, move, opponent);
        HP_BAR(player, captureDamage: &results[i].after);
    } THEN {
        if (i == 0)
            EXPECT_MUL_EQ(results[i].after, UQ_4_12(1.5), results[i].before);
        else
            EXPECT_EQ(results[i].before, results[i].after);
    }
}

#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Heat Crash and Heavy Slam hit harder the more the user outweighs the target")
{
    s16 damage[2];
    enum Move move, reference;
    enum Species species;
    u32 minRatio, power;

    PARAMETRIZE { move = MOVE_HEAT_CRASH; reference = MOVE_FIRE_PUNCH; species = SPECIES_GIGALITH; minRatio = 1; power = 40; }
    PARAMETRIZE { move = MOVE_HEAT_CRASH; reference = MOVE_FIRE_PUNCH; species = SPECIES_SUICUNE; minRatio = 2; power = 60; }
    PARAMETRIZE { move = MOVE_HEAT_CRASH; reference = MOVE_FIRE_PUNCH; species = SPECIES_DONPHAN; minRatio = 3; power = 80; }
    PARAMETRIZE { move = MOVE_HEAT_CRASH; reference = MOVE_FIRE_PUNCH; species = SPECIES_MEGANIUM; minRatio = 4; power = 100; }
    PARAMETRIZE { move = MOVE_HEAT_CRASH; reference = MOVE_FIRE_PUNCH; species = SPECIES_MAGIKARP; minRatio = 46; power = 120; }
    PARAMETRIZE { move = MOVE_HEAVY_SLAM; reference = MOVE_IRON_HEAD; species = SPECIES_GIGALITH; minRatio = 1; power = 40; }
    PARAMETRIZE { move = MOVE_HEAVY_SLAM; reference = MOVE_IRON_HEAD; species = SPECIES_SUICUNE; minRatio = 2; power = 60; }
    PARAMETRIZE { move = MOVE_HEAVY_SLAM; reference = MOVE_IRON_HEAD; species = SPECIES_DONPHAN; minRatio = 3; power = 80; }
    PARAMETRIZE { move = MOVE_HEAVY_SLAM; reference = MOVE_IRON_HEAD; species = SPECIES_MEGANIUM; minRatio = 4; power = 100; }
    PARAMETRIZE { move = MOVE_HEAVY_SLAM; reference = MOVE_IRON_HEAD; species = SPECIES_MAGIKARP; minRatio = 46; power = 120; }

    GIVEN {
        ASSUME(GetMoveEffect(move) == EFFECT_HEAT_CRASH);
        ASSUME(GetMoveType(move) == GetMoveType(reference));
        ASSUME(GetMoveCategory(move) == GetMoveCategory(reference));
        ASSUME(GetSpeciesWeight(SPECIES_SNORLAX) / GetSpeciesWeight(species) == minRatio);
        PLAYER(SPECIES_SNORLAX) { Ability(ABILITY_IMMUNITY); }
        OPPONENT(species) { HP(999); MaxHP(999); }
    } WHEN {
        TURN { MOVE(player, move); }
        TURN { MOVE(player, reference); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, player);
        HP_BAR(opponent, captureDamage: &damage[0]);
        ANIMATION(ANIM_TYPE_MOVE, reference, player);
        HP_BAR(opponent, captureDamage: &damage[1]);
    } THEN {
        // The reference move has a fixed power, so the ratio gives the tested move's power
        EXPECT_MUL_EQ(damage[1], UQ_4_12(1.0) * power / GetMovePower(reference), damage[0]);
    }
}

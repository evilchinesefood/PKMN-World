#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Terrain Pulse takes the terrain's type and doubles its power for a grounded user only")
{
    s16 damage[2];
    enum Move terrain, reference;
    enum Species user, target;
    u32 power;

    PARAMETRIZE { terrain = MOVE_CELEBRATE; user = SPECIES_WOBBUFFET; target = SPECIES_WOBBUFFET; reference = MOVE_HYPER_VOICE; power = 50; }
    PARAMETRIZE { terrain = MOVE_ELECTRIC_TERRAIN; user = SPECIES_WOBBUFFET; target = SPECIES_MAGIKARP; reference = MOVE_THUNDERBOLT; power = 100; }
    PARAMETRIZE { terrain = MOVE_GRASSY_TERRAIN; user = SPECIES_WOBBUFFET; target = SPECIES_MAGIKARP; reference = MOVE_ENERGY_BALL; power = 100; }
    PARAMETRIZE { terrain = MOVE_PSYCHIC_TERRAIN; user = SPECIES_WOBBUFFET; target = SPECIES_MACHOP; reference = MOVE_PSYCHIC; power = 100; }
    PARAMETRIZE { terrain = MOVE_MISTY_TERRAIN; user = SPECIES_WOBBUFFET; target = SPECIES_MACHOP; reference = MOVE_MOONBLAST; power = 100; }
    PARAMETRIZE { terrain = MOVE_ELECTRIC_TERRAIN; user = SPECIES_PIDGEY; target = SPECIES_MAGIKARP; reference = MOVE_HYPER_VOICE; power = 50; }

    GIVEN {
        ASSUME(GetMoveEffect(MOVE_TERRAIN_PULSE) == EFFECT_TERRAIN_PULSE);
        ASSUME(GetMoveCategory(reference) == GetMoveCategory(MOVE_TERRAIN_PULSE));
        ASSUME(GetSpeciesType(SPECIES_PIDGEY, 1) == TYPE_FLYING);
        PLAYER(user);
        OPPONENT(target) { HP(999); MaxHP(999); }
    } WHEN {
        TURN { MOVE(opponent, terrain); }
        TURN { MOVE(player, MOVE_TERRAIN_PULSE); }
        TURN { MOVE(player, reference); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_TERRAIN_PULSE, player);
        HP_BAR(opponent, captureDamage: &damage[0]);
        ANIMATION(ANIM_TYPE_MOVE, reference, player);
        HP_BAR(opponent, captureDamage: &damage[1]);
    } THEN {
        // The reference move has a fixed power, so the ratio gives the tested move's power (with room for rounding)
        s32 expected = damage[1] * power / GetMovePower(reference);
        EXPECT_GE(damage[0], expected - 1 - expected * 3 / 100);
        EXPECT_LE(damage[0], expected + 1 + expected * 3 / 100);
    }
}

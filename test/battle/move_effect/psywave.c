#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_PSYWAVE) == EFFECT_PSYWAVE);
}

SINGLE_BATTLE_TEST("Psywave deals 50% to 150% of the user's level whatever the stats and matchup")
{
    u32 level, min, max;
    s16 damage[6];

    PARAMETRIZE { level = 100; min = 50; max = 150; }
    PARAMETRIZE { level = 20;  min = 10; max = 30; }
    PARAMETRIZE { level = 1;   min = 1;  max = 1; }

    GIVEN {
        ASSUME(GetSpeciesType(SPECIES_MACHOP, 0) == TYPE_FIGHTING);
        PLAYER(SPECIES_WOBBUFFET) { Level(level); SpAttack(999); }
        OPPONENT(SPECIES_MACHOP) { SpDefense(1); HP(999); MaxHP(999); }
    } WHEN {
        for (u32 j = 0; j < 6; j++)
            TURN { MOVE(player, MOVE_PSYWAVE); }
    } SCENE {
        for (u32 j = 0; j < 6; j++) {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_PSYWAVE, player);
            HP_BAR(opponent, captureDamage: &damage[j]);
        }
    } THEN {
        bool32 varies = FALSE;
        for (u32 j = 0; j < 6; j++) {
            EXPECT_GE(damage[j], min);
            EXPECT_LE(damage[j], max);
            if (damage[j] != damage[0])
                varies = TRUE;
        }
        EXPECT_EQ(varies, min != max);
    }
}

SINGLE_BATTLE_TEST("Psywave does not affect Dark-types")
{
    GIVEN {
        ASSUME(GetSpeciesType(SPECIES_POOCHYENA, 0) == TYPE_DARK);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_POOCHYENA);
    } WHEN {
        TURN { MOVE(player, MOVE_PSYWAVE); }
    } SCENE {
        NONE_OF {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_PSYWAVE, player);
            HP_BAR(opponent);
        }
        MESSAGE("It doesn't affect the opposing Poochyena…");
    }
}

#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Punishment gains 20 power per boost on the target, up to 200, and ignores drops")
{
    s16 damage[2];
    enum Move move = MOVE_PUNISHMENT, reference = MOVE_BITE, setup;
    u32 uses, power;

    PARAMETRIZE { setup = MOVE_CELEBRATE; uses = 1; power = 60; }
    PARAMETRIZE { setup = MOVE_SWORDS_DANCE; uses = 1; power = 100; }
    PARAMETRIZE { setup = MOVE_SHELL_SMASH; uses = 1; power = 180; }
    PARAMETRIZE { setup = MOVE_SHELL_SMASH; uses = 2; power = 200; }

    GIVEN {
        ASSUME(GetMoveEffect(MOVE_PUNISHMENT) == EFFECT_PUNISHMENT);
        ASSUME(GetMoveType(move) == GetMoveType(reference));
        ASSUME(GetMoveCategory(move) == GetMoveCategory(reference));
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET) { HP(999); MaxHP(999); }
    } WHEN {
        for (u32 j = 0; j < uses; j++)
            TURN { MOVE(opponent, setup); }
        TURN { MOVE(player, move); }
        TURN { MOVE(player, reference); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, player);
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

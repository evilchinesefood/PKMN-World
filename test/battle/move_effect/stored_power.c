#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Stored Power and Power Trip gain 20 power per boost on the user and ignore drops")
{
    s16 damage[2];
    enum Move move, reference, setup;
    u32 power;

    PARAMETRIZE { move = MOVE_STORED_POWER; reference = MOVE_CONFUSION; setup = MOVE_CELEBRATE; power = 20; }
    PARAMETRIZE { move = MOVE_STORED_POWER; reference = MOVE_CONFUSION; setup = MOVE_DOUBLE_TEAM; power = 40; }
    PARAMETRIZE { move = MOVE_STORED_POWER; reference = MOVE_CONFUSION; setup = MOVE_SWORDS_DANCE; power = 60; }
    PARAMETRIZE { move = MOVE_STORED_POWER; reference = MOVE_CONFUSION; setup = MOVE_SHELL_SMASH; power = 140; }
    PARAMETRIZE { move = MOVE_POWER_TRIP; reference = MOVE_BITE; setup = MOVE_CELEBRATE; power = 20; }
    PARAMETRIZE { move = MOVE_POWER_TRIP; reference = MOVE_BITE; setup = MOVE_DOUBLE_TEAM; power = 40; }
    PARAMETRIZE { move = MOVE_POWER_TRIP; reference = MOVE_BITE; setup = MOVE_SWORDS_DANCE; power = 60; }
    PARAMETRIZE { move = MOVE_POWER_TRIP; reference = MOVE_BITE; setup = MOVE_SHELL_SMASH; power = 140; }

    GIVEN {
        ASSUME(GetMoveEffect(move) == EFFECT_STORED_POWER);
        ASSUME(GetMoveType(move) == GetMoveType(reference));
        ASSUME(GetMoveCategory(move) == GetMoveCategory(reference));
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET) { HP(999); MaxHP(999); }
    } WHEN {
        TURN { MOVE(player, setup); }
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

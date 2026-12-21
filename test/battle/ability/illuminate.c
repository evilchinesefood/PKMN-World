#include "global.h"
#include "test/battle.h"

// Illuminate's other Gen9+ effects are tested with Keen Eye's in keen_eye.c
SINGLE_BATTLE_TEST("Illuminate ignores the target's evasion stages from Gen9 onwards only")
{
    u32 config, accuracy;
    PARAMETRIZE { config = GEN_8; accuracy = 75; }
    PARAMETRIZE { config = GEN_9; accuracy = 100; }
    PASSES_RANDOMLY(accuracy, 100, RNG_ACCURACY);
    GIVEN {
        WITH_CONFIG(B_ILLUMINATE_EFFECT, config);
        ASSUME(GetMoveAccuracy(MOVE_SCRATCH) == 100);
        ASSUME_STAT_CHANGE(MOVE_DOUBLE_TEAM, evasion: +1);
        PLAYER(SPECIES_STARMIE) { Ability(ABILITY_ILLUMINATE); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, MOVE_DOUBLE_TEAM); MOVE(player, MOVE_SCRATCH); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
    }
}

#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Wonder Skin caps the accuracy of status moves at 50%, except from Mold Breaker")
{
    enum Move move;
    enum Ability ability;
    u32 accuracy;
    PARAMETRIZE { move = MOVE_THUNDER_WAVE; ability = ABILITY_HYPER_CUTTER; accuracy = 50; }
    PARAMETRIZE { move = MOVE_CONFUSE_RAY;  ability = ABILITY_HYPER_CUTTER; accuracy = 50; }
    PARAMETRIZE { move = MOVE_THUNDER_WAVE; ability = ABILITY_MOLD_BREAKER; accuracy = 90; }
    PARAMETRIZE { move = MOVE_IRON_TAIL;    ability = ABILITY_HYPER_CUTTER; accuracy = 75; } // Not a status move
    PASSES_RANDOMLY(accuracy, 100, RNG_ACCURACY);
    GIVEN {
        ASSUME(GetMoveAccuracy(MOVE_THUNDER_WAVE) == 90);
        ASSUME(GetMoveAccuracy(MOVE_CONFUSE_RAY) == 100);
        ASSUME(GetMoveAccuracy(MOVE_IRON_TAIL) == 75);
        ASSUME(IsBattleMoveStatus(MOVE_THUNDER_WAVE));
        ASSUME(IsBattleMoveStatus(MOVE_CONFUSE_RAY));
        PLAYER(SPECIES_PINSIR) { Ability(ability); }
        OPPONENT(SPECIES_VENOMOTH) { Ability(ABILITY_WONDER_SKIN); }
    } WHEN {
        TURN { MOVE(player, move); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, player);
    }
}

SINGLE_BATTLE_TEST("Wonder Skin does not affect status moves that never miss")
{
    PASSES_RANDOMLY(100, 100, RNG_ACCURACY);
    GIVEN {
        ASSUME(GetMoveAccuracy(MOVE_YAWN) == 0);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_VENOMOTH) { Ability(ABILITY_WONDER_SKIN); }
    } WHEN {
        TURN { MOVE(player, MOVE_YAWN); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_YAWN, player);
    }
}

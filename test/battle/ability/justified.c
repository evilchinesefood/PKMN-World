#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Justified raises Attack by one stage when hit by a Dark-type move")
{
    enum Move move;
    PARAMETRIZE { move = MOVE_BITE; }
    PARAMETRIZE { move = MOVE_DARK_PULSE; }
    PARAMETRIZE { move = MOVE_SCRATCH; }
    GIVEN {
        ASSUME(GetMoveType(MOVE_BITE) == TYPE_DARK);
        ASSUME(GetMoveType(MOVE_DARK_PULSE) == TYPE_DARK);
        ASSUME(GetMoveType(MOVE_SCRATCH) != TYPE_DARK);
        PLAYER(SPECIES_GROWLITHE) { Ability(ABILITY_JUSTIFIED); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, move); }
    } SCENE {
        HP_BAR(player);
        if (move == MOVE_SCRATCH) {
            NOT ABILITY_POPUP(player, ABILITY_JUSTIFIED);
        } else {
            ABILITY_POPUP(player, ABILITY_JUSTIFIED);
            ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_STATS_CHANGE, player);
            MESSAGE("Growlithe's Attack rose!");
        }
    } THEN {
        EXPECT_EQ(player->statStages[STAT_ATK], DEFAULT_STAT_STAGE + (move == MOVE_SCRATCH ? 0 : 1));
    }
}

SINGLE_BATTLE_TEST("Justified activates on each strike of a Dark-type multi-hit move")
{
    GIVEN {
        ASSUME(GetMoveType(MOVE_BEAT_UP) == TYPE_DARK);
        ASSUME(GetMoveEffect(MOVE_BEAT_UP) == EFFECT_BEAT_UP);
        PLAYER(SPECIES_GROWLITHE) { Ability(ABILITY_JUSTIFIED); }
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(opponent, MOVE_BEAT_UP); }
    } SCENE {
        ABILITY_POPUP(player, ABILITY_JUSTIFIED);
        ABILITY_POPUP(player, ABILITY_JUSTIFIED);
    } THEN {
        EXPECT_EQ(player->statStages[STAT_ATK], DEFAULT_STAT_STAGE + 2);
    }
}

SINGLE_BATTLE_TEST("Justified does not activate when a Substitute takes the hit")
{
    GIVEN {
        ASSUME(GetMoveType(MOVE_BITE) == TYPE_DARK);
        PLAYER(SPECIES_GROWLITHE) { Ability(ABILITY_JUSTIFIED); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_SUBSTITUTE); MOVE(opponent, MOVE_BITE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_BITE, opponent);
        NOT ABILITY_POPUP(player, ABILITY_JUSTIFIED);
    } THEN {
        EXPECT_EQ(player->statStages[STAT_ATK], DEFAULT_STAT_STAGE);
    }
}

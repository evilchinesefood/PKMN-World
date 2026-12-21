#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("No Guard makes opposing status moves hit")
{
    PASSES_RANDOMLY(100, 100, RNG_ACCURACY);
    GIVEN {
        ASSUME(GetMoveAccuracy(MOVE_SCREECH) < 100);
        ASSUME_STAT_CHANGE(MOVE_SCREECH, defense: -2);
        PLAYER(SPECIES_MACHAMP) { Ability(ABILITY_NO_GUARD); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, MOVE_SCREECH); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCREECH, opponent);
        ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_STATS_CHANGE, player);
    } THEN {
        EXPECT_EQ(player->statStages[STAT_DEF], DEFAULT_STAT_STAGE - 2);
    }
}

SINGLE_BATTLE_TEST("No Guard makes the user's inaccurate moves always hit")
{
    enum Ability ability;
    PARAMETRIZE { ability = ABILITY_NO_GUARD; }
    PARAMETRIZE { ability = ABILITY_GUTS; }
    PASSES_RANDOMLY(ability == ABILITY_NO_GUARD ? 100 : 50, 100, RNG_ACCURACY);
    GIVEN {
        ASSUME(GetMoveAccuracy(MOVE_DYNAMIC_PUNCH) == 50);
        PLAYER(SPECIES_MACHAMP) { Ability(ability); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_DYNAMIC_PUNCH); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_DYNAMIC_PUNCH, player);
        HP_BAR(opponent);
    }
}

SINGLE_BATTLE_TEST("No Guard lets moves from either side hit semi-invulnerable targets")
{
    enum Ability playerAbility, opponentAbility;
    PARAMETRIZE { playerAbility = ABILITY_GUTS;     opponentAbility = ABILITY_KEEN_EYE; }
    PARAMETRIZE { playerAbility = ABILITY_NO_GUARD; opponentAbility = ABILITY_KEEN_EYE; }
    PARAMETRIZE { playerAbility = ABILITY_GUTS;     opponentAbility = ABILITY_NO_GUARD; }
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_FLY) == EFFECT_SEMI_INVULNERABLE);
        PLAYER(SPECIES_MACHAMP) { Ability(playerAbility); }
        OPPONENT(SPECIES_PIDGEOT) { Ability(opponentAbility); }
    } WHEN {
        TURN { MOVE(opponent, MOVE_FLY); MOVE(player, MOVE_SCRATCH); }
        TURN { SKIP_TURN(opponent); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FLY, opponent);
        if (playerAbility == ABILITY_NO_GUARD || opponentAbility == ABILITY_NO_GUARD) {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
            HP_BAR(opponent);
        } else {
            NONE_OF {
                ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
                HP_BAR(opponent);
            }
        }
    }
}

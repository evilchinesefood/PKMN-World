#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Serene Grace doubles the chance of additional effects on the target and on the user")
{
    enum Move move;
    enum Ability ability;
    u32 chance;
    PARAMETRIZE { move = MOVE_BODY_SLAM;  ability = ABILITY_NATURAL_CURE; chance = 30; }
    PARAMETRIZE { move = MOVE_BODY_SLAM;  ability = ABILITY_SERENE_GRACE; chance = 60; }
    PARAMETRIZE { move = MOVE_METAL_CLAW; ability = ABILITY_NATURAL_CURE; chance = 10; }
    PARAMETRIZE { move = MOVE_METAL_CLAW; ability = ABILITY_SERENE_GRACE; chance = 20; }
    PASSES_RANDOMLY(chance, 100, RNG_SECONDARY_EFFECT);
    GIVEN {
        ASSUME(MoveHasAdditionalEffectWithChance(MOVE_BODY_SLAM, MOVE_EFFECT_PARALYSIS, 30));
        ASSUME(MoveHasAdditionalEffectWithChance(MOVE_METAL_CLAW, MOVE_EFFECT_STAT_PLUS, 10));
        PLAYER(SPECIES_CHANSEY) { Ability(ability); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, move); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, player);
        if (move == MOVE_BODY_SLAM)
            STATUS_ICON(opponent, paralysis: TRUE);
        else
            ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_STATS_CHANGE, player);
    }
}

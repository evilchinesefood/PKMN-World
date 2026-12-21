#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Tough Claws boosts contact moves when user has Protective Pads, but not with Punching Glove", s16 damage)
{
    u32 item;

    PARAMETRIZE { item = ITEM_PROTECTIVE_PADS; }
    PARAMETRIZE { item = ITEM_PUNCHING_GLOVE; }

    GIVEN {
        ASSUME(MoveMakesContact(MOVE_MACH_PUNCH));
        ASSUME(IsPunchingMove(MOVE_MACH_PUNCH));
        ASSUME(GetItemHoldEffect(ITEM_PROTECTIVE_PADS) == HOLD_EFFECT_PROTECTIVE_PADS);
        ASSUME(GetItemHoldEffect(ITEM_PUNCHING_GLOVE) == HOLD_EFFECT_PUNCHING_GLOVE);
        PLAYER(SPECIES_BARBARACLE) { Ability(ABILITY_TOUGH_CLAWS); Item(item); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_MACH_PUNCH); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_MACH_PUNCH, player);
        HP_BAR(opponent, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_MUL_EQ(results[1].damage, UQ_4_12(1.18), results[0].damage); // 1.3 / 1.1 ~= 1.18
    }
}

SINGLE_BATTLE_TEST("Tough Claws boosts contact moves by 30%", s16 damage)
{
    enum Move move;
    enum Ability ability;
    PARAMETRIZE { move = MOVE_SCRATCH;   ability = ABILITY_PICKUP; }
    PARAMETRIZE { move = MOVE_SCRATCH;   ability = ABILITY_TOUGH_CLAWS; }
    PARAMETRIZE { move = MOVE_DRAINING_KISS; ability = ABILITY_PICKUP; }
    PARAMETRIZE { move = MOVE_DRAINING_KISS; ability = ABILITY_TOUGH_CLAWS; }
    PARAMETRIZE { move = MOVE_ROCK_SLIDE; ability = ABILITY_PICKUP; }
    PARAMETRIZE { move = MOVE_ROCK_SLIDE; ability = ABILITY_TOUGH_CLAWS; }
    GIVEN {
        ASSUME(MoveMakesContact(MOVE_SCRATCH));
        ASSUME(MoveMakesContact(MOVE_DRAINING_KISS));
        ASSUME(GetMoveCategory(MOVE_DRAINING_KISS) == DAMAGE_CATEGORY_SPECIAL);
        ASSUME(!MoveMakesContact(MOVE_ROCK_SLIDE));
        ASSUME(GetMoveCategory(MOVE_ROCK_SLIDE) == DAMAGE_CATEGORY_PHYSICAL);
        PLAYER(SPECIES_MEOWTH_GALAR) { Ability(ability); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, move); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, player);
        HP_BAR(opponent, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_MUL_EQ(results[0].damage, UQ_4_12(1.3), results[1].damage);
        EXPECT_MUL_EQ(results[2].damage, UQ_4_12(1.3), results[3].damage);
        EXPECT_EQ(results[4].damage, results[5].damage);
    }
}

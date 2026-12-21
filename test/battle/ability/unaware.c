#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveCategory(MOVE_SCRATCH) == DAMAGE_CATEGORY_PHYSICAL);
    ASSUME_STAT_CHANGE(MOVE_SWORDS_DANCE, attack: +2);
    ASSUME_STAT_CHANGE(MOVE_IRON_DEFENSE, defense: +2);
}

SINGLE_BATTLE_TEST("Unaware ignores the attacker's Attack stages, except from Mold Breaker", s16 before, s16 after)
{
    enum Ability atkAbility, defAbility;
    PARAMETRIZE { atkAbility = ABILITY_HYPER_CUTTER; defAbility = ABILITY_UNAWARE; }
    PARAMETRIZE { atkAbility = ABILITY_HYPER_CUTTER; defAbility = ABILITY_CUTE_CHARM; }
    PARAMETRIZE { atkAbility = ABILITY_MOLD_BREAKER; defAbility = ABILITY_UNAWARE; }
    GIVEN {
        PLAYER(SPECIES_PINSIR) { Ability(atkAbility); }
        OPPONENT(SPECIES_CLEFABLE) { Ability(defAbility); }
    } WHEN {
        TURN { MOVE(player, MOVE_SCRATCH); }
        TURN { MOVE(player, MOVE_SWORDS_DANCE); }
        TURN { MOVE(player, MOVE_SCRATCH); }
    } SCENE {
        HP_BAR(opponent, captureDamage: &results[i].before);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SWORDS_DANCE, player);
        HP_BAR(opponent, captureDamage: &results[i].after);
    } THEN {
        if (atkAbility != ABILITY_MOLD_BREAKER && defAbility == ABILITY_UNAWARE)
            EXPECT_EQ(results[i].before, results[i].after);
        else
            EXPECT_MUL_EQ(results[i].before, UQ_4_12(2.0), results[i].after);
    }
}

SINGLE_BATTLE_TEST("Unaware ignores the target's Defense stages but not the user's own Attack stages", s16 plain, s16 defended, s16 boosted)
{
    enum Ability ability;
    PARAMETRIZE { ability = ABILITY_UNAWARE; }
    PARAMETRIZE { ability = ABILITY_CUTE_CHARM; }
    GIVEN {
        PLAYER(SPECIES_CLEFABLE) { Ability(ability); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_SCRATCH); MOVE(opponent, MOVE_IRON_DEFENSE); }
        TURN { MOVE(player, MOVE_SCRATCH); }
        TURN { MOVE(player, MOVE_SWORDS_DANCE); }
        TURN { MOVE(player, MOVE_SCRATCH); }
    } SCENE {
        HP_BAR(opponent, captureDamage: &results[i].plain);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_IRON_DEFENSE, opponent);
        HP_BAR(opponent, captureDamage: &results[i].defended);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SWORDS_DANCE, player);
        HP_BAR(opponent, captureDamage: &results[i].boosted);
    } THEN {
        if (ability == ABILITY_UNAWARE)
            EXPECT_EQ(results[i].plain, results[i].defended);
        else
            EXPECT_MUL_EQ(results[i].plain, UQ_4_12(0.5), results[i].defended);
        EXPECT_MUL_EQ(results[i].defended, UQ_4_12(2.0), results[i].boosted);
    }
}

SINGLE_BATTLE_TEST("Unaware ignores the target's evasion stages when attacking")
{
    enum Ability ability;
    PARAMETRIZE { ability = ABILITY_UNAWARE; }
    PARAMETRIZE { ability = ABILITY_CUTE_CHARM; }
    PASSES_RANDOMLY(ability == ABILITY_UNAWARE ? 100 : 75, 100, RNG_ACCURACY);
    GIVEN {
        ASSUME(GetMoveAccuracy(MOVE_SCRATCH) == 100);
        ASSUME_STAT_CHANGE(MOVE_DOUBLE_TEAM, evasion: +1);
        PLAYER(SPECIES_CLEFABLE) { Ability(ability); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, MOVE_DOUBLE_TEAM); MOVE(player, MOVE_SCRATCH); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
    }
}

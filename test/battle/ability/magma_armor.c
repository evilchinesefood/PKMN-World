#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Magma Armor prevents freezing, except from Mold Breaker")
{
    enum Ability playerAbility, opponentAbility;
    PARAMETRIZE { playerAbility = ABILITY_MAGMA_ARMOR; opponentAbility = ABILITY_HYPER_CUTTER; }
    PARAMETRIZE { playerAbility = ABILITY_WEAK_ARMOR;  opponentAbility = ABILITY_HYPER_CUTTER; }
    PARAMETRIZE { playerAbility = ABILITY_MAGMA_ARMOR; opponentAbility = ABILITY_MOLD_BREAKER; }
    GIVEN {
        ASSUME(MoveHasAdditionalEffect(MOVE_ICE_BEAM, MOVE_EFFECT_FREEZE_OR_FROSTBITE));
        PLAYER(SPECIES_SLUGMA) { Ability(playerAbility); MaxHP(900); HP(900); }
        OPPONENT(SPECIES_PINSIR) { Ability(opponentAbility); }
    } WHEN {
        TURN { MOVE(opponent, MOVE_ICE_BEAM); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ICE_BEAM, opponent);
        if (playerAbility == ABILITY_MAGMA_ARMOR && opponentAbility == ABILITY_HYPER_CUTTER)
            NOT FREEZE_OR_FROSTBURN_STATUS(player, TRUE);
        else
            FREEZE_OR_FROSTBURN_STATUS(player, TRUE);
    }
}

SINGLE_BATTLE_TEST("Magma Armor cures an existing freeze when obtained with Skill Swap")
{
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_SKILL_SWAP) == EFFECT_SKILL_SWAP);
        PLAYER(SPECIES_WOBBUFFET) { Ability(ABILITY_TELEPATHY); Status1(STATUS1_FREEZE); Speed(1); }
        OPPONENT(SPECIES_SLUGMA) { Ability(ABILITY_MAGMA_ARMOR); Speed(2); }
    } WHEN {
        TURN { MOVE(opponent, MOVE_SKILL_SWAP); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SKILL_SWAP, opponent);
        MESSAGE("The opposing Slugma swapped Abilities with its target!");
        ABILITY_POPUP(player, ABILITY_MAGMA_ARMOR);
        MESSAGE("Wobbuffet thawed out!");
    } THEN {
        EXPECT_EQ(player->status1, STATUS1_NONE);
    }
}

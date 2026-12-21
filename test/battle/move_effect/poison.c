#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveNonVolatileStatus(MOVE_POISON_POWDER) == MOVE_EFFECT_POISON);
    ASSUME(GetMoveNonVolatileStatus(MOVE_POISON_GAS) == MOVE_EFFECT_POISON);
    ASSUME(GetSpeciesType(SPECIES_EKANS, 0) == TYPE_POISON);
    ASSUME(GetSpeciesType(SPECIES_KLINK, 0) == TYPE_STEEL);
    ASSUME(GetSpeciesType(SPECIES_TANGELA, 0) == TYPE_GRASS);
}

SINGLE_BATTLE_TEST("Poisoning moves respect the target's type")
{
    enum Move move;
    enum Species species;
    enum Ability ability;
    bool32 works;

    PARAMETRIZE { move = MOVE_POISON_POWDER; species = SPECIES_WOBBUFFET; ability = ABILITY_SHADOW_TAG; works = TRUE; }
    PARAMETRIZE { move = MOVE_POISON_GAS; species = SPECIES_WOBBUFFET; ability = ABILITY_SHADOW_TAG; works = TRUE; }
    PARAMETRIZE { move = MOVE_POISON_GAS; species = SPECIES_EKANS; ability = ABILITY_SHED_SKIN; works = FALSE; }
    PARAMETRIZE { move = MOVE_POISON_GAS; species = SPECIES_KLINK; ability = ABILITY_MINUS; works = FALSE; }
    PARAMETRIZE { move = MOVE_POISON_POWDER; species = SPECIES_TANGELA; ability = ABILITY_CHLOROPHYLL; works = FALSE; }
    PARAMETRIZE { move = MOVE_POISON_GAS; species = SPECIES_TANGELA; ability = ABILITY_CHLOROPHYLL; works = TRUE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(species) { Ability(ability); }
    } WHEN {
        TURN { MOVE(player, move); }
    } SCENE {
        if (works) {
            ANIMATION(ANIM_TYPE_MOVE, move, player);
            STATUS_ICON(opponent, poison: TRUE);
        } else {
            NONE_OF {
                ANIMATION(ANIM_TYPE_MOVE, move, player);
                STATUS_ICON(opponent, poison: TRUE);
            }
        }
    } THEN {
        if (works)
            EXPECT(opponent->status1 & STATUS1_POISON);
        else
            EXPECT_EQ(opponent->status1, STATUS1_NONE);
    }
}

SINGLE_BATTLE_TEST("Poisoning moves are blocked by a Substitute")
{
    enum Move move;

    PARAMETRIZE { move = MOVE_POISON_POWDER; }
    PARAMETRIZE { move = MOVE_POISON_GAS; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, MOVE_SUBSTITUTE); MOVE(player, move); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SUBSTITUTE, opponent);
        NONE_OF {
            ANIMATION(ANIM_TYPE_MOVE, move, player);
            STATUS_ICON(opponent, poison: TRUE);
        }
    } THEN {
        EXPECT_EQ(opponent->status1, STATUS1_NONE);
    }
}

SINGLE_BATTLE_TEST("Poisoning moves fail on a target that already has a status")
{
    enum Move move = MOVE_POISON_POWDER;
    u32 status;

    PARAMETRIZE { status = STATUS1_POISON; }
    PARAMETRIZE { status = STATUS1_BURN; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET) { Status1(status); }
    } WHEN {
        TURN { MOVE(player, move); }
    } SCENE {
        NOT ANIMATION(ANIM_TYPE_MOVE, move, player);
        if (status == STATUS1_BURN)
            MESSAGE("But it failed!");
        else
            MESSAGE("The opposing Wobbuffet is already poisoned!");
    } THEN {
        EXPECT_EQ(opponent->status1, status);
    }
}

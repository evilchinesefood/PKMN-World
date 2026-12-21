#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveNonVolatileStatus(MOVE_THUNDER_WAVE) == MOVE_EFFECT_PARALYSIS);
    ASSUME(GetMoveNonVolatileStatus(MOVE_STUN_SPORE) == MOVE_EFFECT_PARALYSIS);
    ASSUME(GetMoveNonVolatileStatus(MOVE_GLARE) == MOVE_EFFECT_PARALYSIS);
    ASSUME(GetSpeciesType(SPECIES_SANDSHREW, 0) == TYPE_GROUND);
    ASSUME(GetSpeciesType(SPECIES_PIKACHU, 0) == TYPE_ELECTRIC);
    ASSUME(GetSpeciesType(SPECIES_TANGELA, 0) == TYPE_GRASS);
    ASSUME(GetSpeciesType(SPECIES_DUSKULL, 0) == TYPE_GHOST);
}

SINGLE_BATTLE_TEST("Paralyzing moves respect the target's type")
{
    enum Move move;
    enum Species species;
    enum Ability ability;
    bool32 works;

    PARAMETRIZE { move = MOVE_THUNDER_WAVE; species = SPECIES_WOBBUFFET; ability = ABILITY_SHADOW_TAG; works = TRUE; }
    PARAMETRIZE { move = MOVE_STUN_SPORE; species = SPECIES_WOBBUFFET; ability = ABILITY_SHADOW_TAG; works = TRUE; }
    PARAMETRIZE { move = MOVE_GLARE; species = SPECIES_WOBBUFFET; ability = ABILITY_SHADOW_TAG; works = TRUE; }
    PARAMETRIZE { move = MOVE_THUNDER_WAVE; species = SPECIES_SANDSHREW; ability = ABILITY_SAND_VEIL; works = FALSE; }
    PARAMETRIZE { move = MOVE_STUN_SPORE; species = SPECIES_SANDSHREW; ability = ABILITY_SAND_VEIL; works = TRUE; }
    PARAMETRIZE { move = MOVE_GLARE; species = SPECIES_SANDSHREW; ability = ABILITY_SAND_VEIL; works = TRUE; }
    PARAMETRIZE { move = MOVE_THUNDER_WAVE; species = SPECIES_PIKACHU; ability = ABILITY_STATIC; works = FALSE; }
    PARAMETRIZE { move = MOVE_STUN_SPORE; species = SPECIES_PIKACHU; ability = ABILITY_STATIC; works = FALSE; }
    PARAMETRIZE { move = MOVE_GLARE; species = SPECIES_PIKACHU; ability = ABILITY_STATIC; works = FALSE; }
    PARAMETRIZE { move = MOVE_THUNDER_WAVE; species = SPECIES_TANGELA; ability = ABILITY_CHLOROPHYLL; works = TRUE; }
    PARAMETRIZE { move = MOVE_STUN_SPORE; species = SPECIES_TANGELA; ability = ABILITY_CHLOROPHYLL; works = FALSE; }
    PARAMETRIZE { move = MOVE_GLARE; species = SPECIES_DUSKULL; ability = ABILITY_FRISK; works = TRUE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(species) { Ability(ability); }
    } WHEN {
        TURN { MOVE(player, move); }
    } SCENE {
        if (works) {
            ANIMATION(ANIM_TYPE_MOVE, move, player);
            STATUS_ICON(opponent, paralysis: TRUE);
        } else {
            NONE_OF {
                ANIMATION(ANIM_TYPE_MOVE, move, player);
                STATUS_ICON(opponent, paralysis: TRUE);
            }
        }
    } THEN {
        if (works)
            EXPECT(opponent->status1 & STATUS1_PARALYSIS);
        else
            EXPECT_EQ(opponent->status1, STATUS1_NONE);
    }
}

SINGLE_BATTLE_TEST("Paralyzing moves are blocked by a Substitute")
{
    enum Move move;

    PARAMETRIZE { move = MOVE_THUNDER_WAVE; }
    PARAMETRIZE { move = MOVE_STUN_SPORE; }
    PARAMETRIZE { move = MOVE_GLARE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, MOVE_SUBSTITUTE); MOVE(player, move); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SUBSTITUTE, opponent);
        NONE_OF {
            ANIMATION(ANIM_TYPE_MOVE, move, player);
            STATUS_ICON(opponent, paralysis: TRUE);
        }
    } THEN {
        EXPECT_EQ(opponent->status1, STATUS1_NONE);
    }
}

SINGLE_BATTLE_TEST("Paralyzing moves fail on a target that already has a status")
{
    enum Move move = MOVE_THUNDER_WAVE;
    u32 status;

    PARAMETRIZE { status = STATUS1_PARALYSIS; }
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
            MESSAGE("The opposing Wobbuffet is already paralyzed!");
    } THEN {
        EXPECT_EQ(opponent->status1, status);
    }
}

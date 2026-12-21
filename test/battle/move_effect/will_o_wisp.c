#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveNonVolatileStatus(MOVE_WILL_O_WISP) == MOVE_EFFECT_BURN);
    ASSUME(GetSpeciesType(SPECIES_SWINUB, 0) == TYPE_ICE);
    ASSUME(GetSpeciesType(SPECIES_VULPIX, 0) == TYPE_FIRE);
}

SINGLE_BATTLE_TEST("Will-O-Wisp respects the target's type")
{
    enum Move move;
    enum Species species;
    enum Ability ability;
    bool32 works;

    PARAMETRIZE { move = MOVE_WILL_O_WISP; species = SPECIES_WOBBUFFET; ability = ABILITY_SHADOW_TAG; works = TRUE; }
    PARAMETRIZE { move = MOVE_WILL_O_WISP; species = SPECIES_SWINUB; ability = ABILITY_OBLIVIOUS; works = TRUE; }
    PARAMETRIZE { move = MOVE_WILL_O_WISP; species = SPECIES_VULPIX; ability = ABILITY_DROUGHT; works = FALSE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(species) { Ability(ability); }
    } WHEN {
        TURN { MOVE(player, move); }
    } SCENE {
        if (works) {
            ANIMATION(ANIM_TYPE_MOVE, move, player);
            STATUS_ICON(opponent, burn: TRUE);
        } else {
            NONE_OF {
                ANIMATION(ANIM_TYPE_MOVE, move, player);
                STATUS_ICON(opponent, burn: TRUE);
            }
        }
    } THEN {
        if (works)
            EXPECT(opponent->status1 & STATUS1_BURN);
        else
            EXPECT_EQ(opponent->status1, STATUS1_NONE);
    }
}

SINGLE_BATTLE_TEST("Will-O-Wisp is blocked by a Substitute")
{
    enum Move move;

    PARAMETRIZE { move = MOVE_WILL_O_WISP; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, MOVE_SUBSTITUTE); MOVE(player, move); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SUBSTITUTE, opponent);
        NONE_OF {
            ANIMATION(ANIM_TYPE_MOVE, move, player);
            STATUS_ICON(opponent, burn: TRUE);
        }
    } THEN {
        EXPECT_EQ(opponent->status1, STATUS1_NONE);
    }
}

SINGLE_BATTLE_TEST("Will-O-Wisp fails on a target that already has a status")
{
    enum Move move = MOVE_WILL_O_WISP;
    u32 status;

    PARAMETRIZE { status = STATUS1_BURN; }
    PARAMETRIZE { status = STATUS1_PARALYSIS; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET) { Status1(status); }
    } WHEN {
        TURN { MOVE(player, move); }
    } SCENE {
        NOT ANIMATION(ANIM_TYPE_MOVE, move, player);
        if (status == STATUS1_PARALYSIS)
            MESSAGE("But it failed!");
        else
            MESSAGE("The opposing Wobbuffet is already burned!");
    } THEN {
        EXPECT_EQ(opponent->status1, status);
    }
}

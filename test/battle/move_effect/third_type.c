#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_TRICK_OR_TREAT) == EFFECT_THIRD_TYPE);
    ASSUME(GetMoveArgType(MOVE_TRICK_OR_TREAT) == TYPE_GHOST);
    ASSUME(GetMoveEffect(MOVE_FORESTS_CURSE) == EFFECT_THIRD_TYPE);
    ASSUME(GetMoveArgType(MOVE_FORESTS_CURSE) == TYPE_GRASS);
}


SINGLE_BATTLE_TEST("Trick-or-Treat makes the target immune to Normal-type moves")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_SCRATCH); }
        TURN { MOVE(player, MOVE_TRICK_OR_TREAT); }
        TURN { MOVE(player, MOVE_SCRATCH); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        HP_BAR(opponent);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_TRICK_OR_TREAT, player);
        MESSAGE("Ghost type was added to the opposing Wobbuffet!");
        NONE_OF {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
            HP_BAR(opponent);
        }
    } THEN {
        EXPECT_EQ(opponent->types[0], TYPE_PSYCHIC);
        EXPECT_EQ(opponent->types[2], TYPE_GHOST);
    }
}

SINGLE_BATTLE_TEST("Forest's Curse gives the target the Grass type's resistances")
{
    s16 damage[2];

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_WATER_GUN); }
        TURN { MOVE(player, MOVE_FORESTS_CURSE); }
        TURN { MOVE(player, MOVE_WATER_GUN); }
    } SCENE {
        HP_BAR(opponent, captureDamage: &damage[0]);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FORESTS_CURSE, player);
        MESSAGE("Grass type was added to the opposing Wobbuffet!");
        HP_BAR(opponent, captureDamage: &damage[1]);
    } THEN {
        EXPECT_MUL_EQ(damage[0], Q_4_12(0.5), damage[1]);
        EXPECT_EQ(opponent->types[2], TYPE_GRASS);
    }
}

SINGLE_BATTLE_TEST("Trick-or-Treat and Forest's Curse fail on a target that already has the type")
{
    enum Move move;
    enum Species species;

    PARAMETRIZE { move = MOVE_TRICK_OR_TREAT; species = SPECIES_DUSKULL; }
    PARAMETRIZE { move = MOVE_FORESTS_CURSE;  species = SPECIES_TANGELA; }

    GIVEN {
        ASSUME(GetSpeciesType(SPECIES_DUSKULL, 0) == TYPE_GHOST);
        ASSUME(GetSpeciesType(SPECIES_TANGELA, 0) == TYPE_GRASS);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(species);
    } WHEN {
        TURN { MOVE(player, move); }
    } SCENE {
        NOT ANIMATION(ANIM_TYPE_MOVE, move, player);
        MESSAGE("But it failed!");
    }
}

SINGLE_BATTLE_TEST("Trick-or-Treat and Forest's Curse replace each other's added type")
{
    enum Move first, second;
    enum Type type;

    PARAMETRIZE { first = MOVE_TRICK_OR_TREAT; second = MOVE_FORESTS_CURSE;  type = TYPE_GRASS; }
    PARAMETRIZE { first = MOVE_FORESTS_CURSE;  second = MOVE_TRICK_OR_TREAT; type = TYPE_GHOST; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, first); }
        TURN { MOVE(player, second); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, first, player);
        ANIMATION(ANIM_TYPE_MOVE, second, player);
    } THEN {
        EXPECT_EQ(opponent->types[2], type);
    }
}

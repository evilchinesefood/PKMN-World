#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_SOAK) == EFFECT_SOAK);
    ASSUME(GetMoveEffect(MOVE_MAGIC_POWDER) == EFFECT_SOAK);
}

SINGLE_BATTLE_TEST("Soak/Magic Powder's type change is overwitten if the target changes form")
{
    enum Move move;
    PARAMETRIZE { move = MOVE_SOAK; }
    PARAMETRIZE { move = MOVE_MAGIC_POWDER; }
    GIVEN {
        ASSUME(GetMoveType(MOVE_SCRATCH) == TYPE_NORMAL);
        PLAYER(SPECIES_MIMIKYU_DISGUISED) { Ability(ABILITY_DISGUISE); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, move); }
        TURN { MOVE(opponent, MOVE_SCRATCH); }
        TURN { MOVE(opponent, MOVE_SCRATCH); }
    } SCENE {
        // Turn 1
        ANIMATION(ANIM_TYPE_MOVE, move, opponent);
        switch (move) {
            case MOVE_SOAK:         MESSAGE("Mimikyu transformed into the Water type!"); break;
            case MOVE_MAGIC_POWDER: MESSAGE("Mimikyu transformed into the Psychic type!"); break;
            default: break;
        }
        // Turn 2
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, opponent);
        NOT MESSAGE("It doesn't affect Mimikyu…");
        ABILITY_POPUP(player, ABILITY_DISGUISE);
        // Turn 3
        MESSAGE("It doesn't affect Mimikyu…");
    }
}

SINGLE_BATTLE_TEST("Soak and Magic Powder replace both of the target's types")
{
    enum Move move;
    enum Type type;
    PARAMETRIZE { move = MOVE_SOAK; type = TYPE_WATER; }
    PARAMETRIZE { move = MOVE_MAGIC_POWDER; type = TYPE_PSYCHIC; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_CHARIZARD);
    } WHEN {
        TURN { MOVE(player, move); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, player);
        NOT MESSAGE("But it failed!");
    } THEN {
        EXPECT_EQ(opponent->types[0], type);
        EXPECT_EQ(opponent->types[1], type);
        EXPECT_EQ(opponent->types[2], TYPE_MYSTERY);
    }
}

SINGLE_BATTLE_TEST("Soak and Magic Powder remove an added Ghost type from a matching base type")
{
    enum Move move;
    enum Type type;
    PARAMETRIZE { move = MOVE_SOAK; type = TYPE_WATER; }
    PARAMETRIZE { move = MOVE_MAGIC_POWDER; type = TYPE_PSYCHIC; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(move == MOVE_SOAK ? SPECIES_PSYDUCK : SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(player, MOVE_TRICK_OR_TREAT); }
        TURN { MOVE(player, MOVE_SCRATCH); }
        TURN { MOVE(player, move); }
        TURN { MOVE(player, MOVE_SCRATCH); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_TRICK_OR_TREAT, player);
        MESSAGE("Wobbuffet used Scratch!");
        NOT HP_BAR(opponent);
        ANIMATION(ANIM_TYPE_MOVE, move, player);
        NOT MESSAGE("But it failed!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        HP_BAR(opponent);
    } THEN {
        EXPECT_EQ(opponent->types[0], type);
        EXPECT_EQ(opponent->types[1], type);
        EXPECT_EQ(opponent->types[2], TYPE_MYSTERY);
    }
}

SINGLE_BATTLE_TEST("Soak and Magic Powder fail on an already pure target under modern rules")
{
    enum Move move;
    u32 gen;
    PARAMETRIZE { move = MOVE_SOAK; gen = GEN_5; }
    PARAMETRIZE { move = MOVE_SOAK; gen = GEN_6; }
    PARAMETRIZE { move = MOVE_MAGIC_POWDER; gen = GEN_8; }

    GIVEN {
        WITH_CONFIG(B_UPDATED_MOVE_DATA, gen);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(move == MOVE_SOAK ? SPECIES_PSYDUCK : SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(player, move); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, player);
        if (gen == GEN_5)
            MESSAGE("The opposing Psyduck transformed into the Water type!");
        else
            MESSAGE("But it failed!");
    }
}

SINGLE_BATTLE_TEST("A Substitute, Multitype or RKS System blocks Soak and Magic Powder")
{
    enum Species species;
    enum Move move;
    PARAMETRIZE { species = SPECIES_CHANSEY; move = MOVE_SOAK; }
    PARAMETRIZE { species = SPECIES_CHANSEY; move = MOVE_MAGIC_POWDER; }
    PARAMETRIZE { species = SPECIES_ARCEUS; move = MOVE_SOAK; }
    PARAMETRIZE { species = SPECIES_ARCEUS; move = MOVE_MAGIC_POWDER; }
    PARAMETRIZE { species = SPECIES_SILVALLY; move = MOVE_SOAK; }
    PARAMETRIZE { species = SPECIES_SILVALLY; move = MOVE_MAGIC_POWDER; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(species);
    } WHEN {
        TURN {
            if (species == SPECIES_CHANSEY)
                MOVE(opponent, MOVE_SUBSTITUTE);
            MOVE(player, move);
        }
    } SCENE {
        if (species == SPECIES_CHANSEY)
            ANIMATION(ANIM_TYPE_MOVE, MOVE_SUBSTITUTE, opponent);
        if (move == MOVE_SOAK)
            MESSAGE("Wobbuffet used Soak!");
        else
            MESSAGE("Wobbuffet used Magic Powder!");
        MESSAGE("But it failed!");
        NOT ANIMATION(ANIM_TYPE_MOVE, move, player);
    } THEN {
        EXPECT_EQ(opponent->types[0], GetSpeciesType(species, 0));
        EXPECT_EQ(opponent->types[1], GetSpeciesType(species, 1));
    }
}

SINGLE_BATTLE_TEST("Transform overwrites the type set by Soak or Magic Powder")
{
    enum Move move;
    PARAMETRIZE { move = MOVE_SOAK; }
    PARAMETRIZE { move = MOVE_MAGIC_POWDER; }

    GIVEN {
        PLAYER(SPECIES_CHARIZARD);
        OPPONENT(SPECIES_DITTO) { Ability(ABILITY_LIMBER); }
    } WHEN {
        TURN { MOVE(player, move); MOVE(opponent, MOVE_TRANSFORM); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, player);
        NOT MESSAGE("But it failed!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_TRANSFORM, opponent);
    } THEN {
        EXPECT_EQ(opponent->types[0], TYPE_FIRE);
        EXPECT_EQ(opponent->types[1], TYPE_FLYING);
    }
}

SINGLE_BATTLE_TEST("(TERA) Terastallization overrides Soak and Magic Powder and prevents a second application")
{
    enum Move move;
    PARAMETRIZE { move = MOVE_SOAK; }
    PARAMETRIZE { move = MOVE_MAGIC_POWDER; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_CHARIZARD) { TeraType(TYPE_GHOST); }
    } WHEN {
        TURN { MOVE(player, move); }
        TURN { MOVE(opponent, MOVE_CELEBRATE, gimmick: GIMMICK_TERA); MOVE(player, move); }
        TURN { MOVE(player, MOVE_SCRATCH); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, player);
        NOT MESSAGE("But it failed!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, opponent);
        MESSAGE("But it failed!");
        MESSAGE("Wobbuffet used Scratch!");
        MESSAGE("It doesn't affect the opposing Charizard…");
        NOT HP_BAR(opponent);
    }
}

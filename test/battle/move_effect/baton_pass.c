#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_BATON_PASS) == EFFECT_BATON_PASS);
}

// This softlocked the game before.
SINGLE_BATTLE_TEST("Baton Pass used after Memento works correctly")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
        OPPONENT(SPECIES_CATERPIE);
    } WHEN {
        TURN { MOVE(player, MOVE_MEMENTO); SEND_OUT(player, 1); MOVE(opponent, MOVE_BATON_PASS); SEND_OUT(opponent, 1); }
    } SCENE {
        MESSAGE("Wobbuffet used Memento!");
        MESSAGE("Wobbuffet fainted!");
        MESSAGE("The opposing Wynaut used Baton Pass!");
        MESSAGE("2 sent out Caterpie!");
        MESSAGE("Go! Wobbuffet!");
    }
}

SINGLE_BATTLE_TEST("Baton Pass switches the user out and carries both raised and lowered stats")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Status1(STATUS1_BURN); }
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_SWORDS_DANCE); MOVE(opponent, MOVE_LEER); }
        TURN { MOVE(player, MOVE_BATON_PASS); SEND_OUT(player, 1); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_BATON_PASS, player);
        SEND_IN_MESSAGE("Wynaut");
    } THEN {
        EXPECT_EQ(player->species, SPECIES_WYNAUT);
        EXPECT_EQ(player->statStages[STAT_ATK], DEFAULT_STAT_STAGE + 2);
        EXPECT_EQ(player->statStages[STAT_DEF], DEFAULT_STAT_STAGE - 1);
        EXPECT_EQ(player->status1, STATUS1_NONE);
        EXPECT(GetMonData(&gParties[B_TRAINER_PLAYER][0], MON_DATA_STATUS) & STATUS1_BURN);
    }
}

SINGLE_BATTLE_TEST("Baton Pass fails without a conscious replacement and leaves the user able to act")
{
    bool32 hasReserve;
    PARAMETRIZE { hasReserve = FALSE; }
    PARAMETRIZE { hasReserve = TRUE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        if (hasReserve)
            PLAYER(SPECIES_WYNAUT) { HP(0); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_BATON_PASS); }
        TURN { MOVE(player, MOVE_SCRATCH); }
    } SCENE {
        MESSAGE("Wobbuffet used Baton Pass!");
        MESSAGE("But it failed!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        HP_BAR(opponent);
    } THEN {
        EXPECT_EQ(player->species, SPECIES_WOBBUFFET);
    }
}

SINGLE_BATTLE_TEST("Baton Pass leaves type and ability changes with the outgoing Pokemon")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_PIKACHU) { Ability(ABILITY_STATIC); }
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(opponent, MOVE_SOAK); }
        TURN { MOVE(opponent, MOVE_WORRY_SEED); }
        TURN { MOVE(player, MOVE_BATON_PASS); SEND_OUT(player, 1); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SOAK, opponent);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_WORRY_SEED, opponent);
        SEND_IN_MESSAGE("Pikachu");
    } THEN {
        EXPECT_EQ(player->types[0], TYPE_ELECTRIC);
        EXPECT_EQ(player->types[1], TYPE_ELECTRIC);
        EXPECT_EQ(player->ability, ABILITY_STATIC);
    }
}

SINGLE_BATTLE_TEST("Baton Pass does not transfer infatuation")
{
    GIVEN {
        PLAYER(SPECIES_NIDOQUEEN);
        PLAYER(SPECIES_WYNAUT) { Gender(MON_FEMALE); }
        OPPONENT(SPECIES_NIDOKING);
    } WHEN {
        TURN { MOVE(player, MOVE_CELEBRATE); MOVE(opponent, MOVE_ATTRACT); }
        TURN { MOVE(player, MOVE_BATON_PASS, WITH_RNG(RNG_INFATUATION, FALSE)); SEND_OUT(player, 1); }
    } SCENE {
        MESSAGE("Nidoqueen fell in love!");
        SEND_IN_MESSAGE("Wynaut");
    } THEN {
        EXPECT(!player->volatiles.infatuation);
    }
}

AI_SINGLE_BATTLE_TEST("AI chooses a knockout over an unboosted Baton Pass into its last ace")
{
    GIVEN {
        AI_FLAGS(AI_FLAG_CHECK_BAD_MOVE | AI_FLAG_CHECK_VIABILITY | AI_FLAG_TRY_TO_FAINT | AI_FLAG_SMART_MON_CHOICES | AI_FLAG_ACE_POKEMON);
        PLAYER(SPECIES_WOBBUFFET) { HP(1); }
        OPPONENT(SPECIES_WYNAUT) { Moves(MOVE_BATON_PASS, MOVE_SCRATCH); }
        OPPONENT(SPECIES_PIKACHU);
    } WHEN {
        TURN { EXPECT_MOVE(opponent, MOVE_SCRATCH); }
    }
}

// Unconfirmed by Bulbapedia, should be tested in-game:
// - Nightmare
// - Encore
// - Spotlight
// - Taunt
// - Throat Chop
// - Torment
// - Splinters
// - Power Boost
// - Power Drop
// - Guard Boost

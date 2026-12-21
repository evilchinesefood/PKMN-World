#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Imposter transforms its user into the opposing Pokémon on entry")
{
    bool32 onSwitch;
    PARAMETRIZE { onSwitch = FALSE; }
    PARAMETRIZE { onSwitch = TRUE; }
    GIVEN {
        if (onSwitch)
            PLAYER(SPECIES_WYNAUT);
        PLAYER(SPECIES_DITTO) { Ability(ABILITY_IMPOSTER); }
        OPPONENT(SPECIES_PIDGEY) { Moves(MOVE_WING_ATTACK, MOVE_CELEBRATE); }
    } WHEN {
        if (onSwitch)
            TURN { SWITCH(player, 1); }
        else
            TURN {}
    } SCENE {
        ABILITY_POPUP(player, ABILITY_IMPOSTER);
        MESSAGE("Ditto transformed into the opposing Pidgey!");
    } THEN {
        EXPECT_EQ(player->species, SPECIES_PIDGEY);
        EXPECT_EQ(player->moves[0], MOVE_WING_ATTACK);
        EXPECT_EQ(player->pp[0], onSwitch ? 5 : 4); // 5 PP each, one spent when Ditto was in from the start
        EXPECT_EQ(player->attack, opponent->attack);
        EXPECT_NE(player->maxHP, 0);
    }
}

SINGLE_BATTLE_TEST("Imposter does not transform into a Pokémon behind a Substitute")
{
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_SUBSTITUTE) == EFFECT_SUBSTITUTE);
        PLAYER(SPECIES_WYNAUT);
        PLAYER(SPECIES_DITTO) { Ability(ABILITY_IMPOSTER); }
        OPPONENT(SPECIES_PIDGEY);
    } WHEN {
        TURN { MOVE(opponent, MOVE_SUBSTITUTE); }
        TURN { SWITCH(player, 1); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SUBSTITUTE, opponent);
        SEND_IN_MESSAGE("Ditto");
        NOT ABILITY_POPUP(player, ABILITY_IMPOSTER);
    } THEN {
        EXPECT_EQ(player->species, SPECIES_DITTO);
    }
}

DOUBLE_BATTLE_TEST("Imposter copies the opponent standing directly across in a double battle")
{
    GIVEN {
        PLAYER(SPECIES_DITTO) { Ability(ABILITY_IMPOSTER); }
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_PIDGEY);
        OPPONENT(SPECIES_RATTATA);
    } WHEN {
        TURN {}
    } SCENE {
        ABILITY_POPUP(playerLeft, ABILITY_IMPOSTER);
    } THEN {
        EXPECT_EQ(playerLeft->species, SPECIES_RATTATA);
    }
}

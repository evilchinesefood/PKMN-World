#include "global.h"
#include "test/battle.h"

DOUBLE_BATTLE_TEST("Perish Song can be absorbed and will not affect those that absorbed it")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_LANTURN) { HP(1); Ability(ABILITY_VOLT_ABSORB); }
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_VOLTORB) { Ability(ABILITY_SOUNDPROOF); }
    } WHEN {
        TURN {
            MOVE(opponentLeft, MOVE_ELECTRIFY, target: playerLeft);
            MOVE(playerLeft, MOVE_PERISH_SONG);
        }
        TURN {}
        TURN {}
        TURN {}
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ELECTRIFY, opponentLeft);
        ABILITY_POPUP(playerRight, ABILITY_VOLT_ABSORB);
        ABILITY_POPUP(opponentRight, ABILITY_SOUNDPROOF);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_PERISH_SONG, playerLeft);
        HP_BAR(opponentLeft);
        HP_BAR(playerLeft);
    } THEN {
        EXPECT_EQ(playerLeft->hp, 0);
        EXPECT_EQ(opponentLeft->hp, 0);
        EXPECT_GT(playerRight->hp, 0);
        EXPECT_GT(opponentRight->hp, 0);
    }
}

DOUBLE_BATTLE_TEST("Perish Song ignores protect")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { 
            MOVE(playerLeft, MOVE_PROTECT); 
            MOVE(opponentLeft, MOVE_PROTECT); 
            MOVE(playerRight, MOVE_PERISH_SONG); 
        }
        TURN {}
        TURN {}
        TURN {}
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_PERISH_SONG, playerRight);
        HP_BAR(playerLeft);
        HP_BAR(opponentLeft);
        HP_BAR(opponentRight);
        HP_BAR(playerRight);
    }
}

DOUBLE_BATTLE_TEST("Perish Song will be blocked by users Soundproof in gen3")
{
    u32 config = GEN_3;

    PARAMETRIZE { config = GEN_3; }
    PARAMETRIZE { config = GEN_5; }

    GIVEN {
        WITH_CONFIG(B_CHECK_USER_FAILURE, config);
        PLAYER(SPECIES_VOLTORB) { Ability(ABILITY_SOUNDPROOF); }
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(playerLeft, MOVE_PERISH_SONG); }
        TURN {}
        TURN {}
        TURN {}
    } SCENE {
        if (config == GEN_3) {
            ABILITY_POPUP(playerLeft, ABILITY_SOUNDPROOF);
            ANIMATION(ANIM_TYPE_MOVE, MOVE_PERISH_SONG, playerLeft);
        } else {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_PERISH_SONG, playerLeft);
            HP_BAR(playerLeft);
        }
    } THEN {
        if (config == GEN_3) {
            EXPECT_GT(playerLeft->hp, 0);
        } else {
            EXPECT_EQ(playerLeft->hp, 0);
        }
        EXPECT_EQ(opponentLeft->hp, 0);
        EXPECT_EQ(playerRight->hp, 0);
        EXPECT_EQ(opponentRight->hp, 0);
    }
}

SINGLE_BATTLE_TEST("Baton Pass preserves the Perish Song countdown but an ordinary switch clears it")
{
    bool32 pass;
    PARAMETRIZE { pass = FALSE; }
    PARAMETRIZE { pass = TRUE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_PIKACHU);
    } WHEN {
        TURN { MOVE(opponent, MOVE_PERISH_SONG); }
        if (pass)
            TURN { SWITCH(opponent, 1); MOVE(player, MOVE_BATON_PASS); SEND_OUT(player, 1); }
        else
            TURN { SWITCH(player, 1); SWITCH(opponent, 1); }
        TURN {}
        if (pass)
            TURN { SEND_OUT(player, 0); }
        else
            TURN {}
    } SCENE {
        MESSAGE("Wobbuffet's perish count fell to 3!");
        SEND_IN_MESSAGE("Wynaut");
        if (pass) {
            MESSAGE("Wynaut's perish count fell to 2!");
            MESSAGE("Wynaut's perish count fell to 1!");
            MESSAGE("Wynaut's perish count fell to 0!");
            HP_BAR(player, hp: 0);
            MESSAGE("Wynaut fainted!");
        } else {
            NOT HP_BAR(player);
        }
    } THEN {
        EXPECT_EQ(player->species, pass ? SPECIES_WOBBUFFET : SPECIES_WYNAUT);
    }
}

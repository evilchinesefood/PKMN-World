#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Recovery moves restore half of an odd max HP, rounded up from Gen 5")
{
    enum Move move;
    PARAMETRIZE { move = MOVE_RECOVER; }
    PARAMETRIZE { move = MOVE_SLACK_OFF; }
    PARAMETRIZE { move = MOVE_HEAL_ORDER; }
    PARAMETRIZE { move = MOVE_SOFT_BOILED; }
    PARAMETRIZE { move = MOVE_MILK_DRINK; }
    PARAMETRIZE { move = MOVE_ROOST; }
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { HP(1); MaxHP(99); Moves(move); }
        OPPONENT(SPECIES_WOBBUFFET) { Moves(MOVE_CELEBRATE); }
    } WHEN {
        TURN { MOVE(player, move); MOVE(opponent, MOVE_CELEBRATE); }
    } THEN {
        EXPECT_EQ(player->hp, B_UPDATED_MOVE_DATA >= GEN_5 ? 51 : 50);
    }
}

SINGLE_BATTLE_TEST("Recover's rounded-up heal stops at max HP")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { HP(98); MaxHP(99); Moves(MOVE_RECOVER); }
        OPPONENT(SPECIES_WOBBUFFET) { Moves(MOVE_CELEBRATE); }
    } WHEN {
        TURN { MOVE(player, MOVE_RECOVER); MOVE(opponent, MOVE_CELEBRATE); }
    } THEN {
        EXPECT_EQ(player->hp, 99);
    }
}

SINGLE_BATTLE_TEST("Purify restores half of the user's odd max HP, rounded up from Gen 5")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { HP(1); MaxHP(99); Moves(MOVE_PURIFY); }
        OPPONENT(SPECIES_WOBBUFFET) { Status1(STATUS1_PARALYSIS); Moves(MOVE_CELEBRATE); }
    } WHEN {
        TURN { MOVE(player, MOVE_PURIFY); MOVE(opponent, MOVE_CELEBRATE); }
    } THEN {
        EXPECT_EQ(player->hp, B_UPDATED_MOVE_DATA >= GEN_5 ? 51 : 50);
        EXPECT_EQ(opponent->status1, 0);
    }
}

SINGLE_BATTLE_TEST("Recovery moves fail at full HP and heal when any HP is missing")
{
    enum Move move;
    u32 hp;

    PARAMETRIZE { move = MOVE_RECOVER;    hp = 100; }
    PARAMETRIZE { move = MOVE_SLACK_OFF;  hp = 100; }
    PARAMETRIZE { move = MOVE_HEAL_ORDER; hp = 100; }
    PARAMETRIZE { move = MOVE_RECOVER;    hp = 99; }
    PARAMETRIZE { move = MOVE_SLACK_OFF;  hp = 99; }
    PARAMETRIZE { move = MOVE_HEAL_ORDER; hp = 99; }

    GIVEN {
        ASSUME(GetMoveEffect(move) == EFFECT_RESTORE_HP);
        PLAYER(SPECIES_WOBBUFFET) { HP(hp); MaxHP(100); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, move); }
    } SCENE {
        if (hp == 100) {
            NONE_OF {
                ANIMATION(ANIM_TYPE_MOVE, move, player);
                HP_BAR(player);
            }
            MESSAGE("Wobbuffet's HP is full!");
        } else {
            ANIMATION(ANIM_TYPE_MOVE, move, player);
            HP_BAR(player, damage: -1);
            MESSAGE("Wobbuffet's HP was restored.");
        }
    } THEN {
        EXPECT_EQ(player->hp, 100);
    }
}

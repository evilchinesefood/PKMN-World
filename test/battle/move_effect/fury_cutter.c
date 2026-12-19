#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_FURY_CUTTER) == EFFECT_FURY_CUTTER);
}

SINGLE_BATTLE_TEST("Fury Cutter's power doubles with each use, up to 160 power")
{
    s16 damage[6];
    int turn;
    int maxTurns;

    if (B_UPDATED_MOVE_DATA >= GEN_6)
        maxTurns = 4;
    else if (B_UPDATED_MOVE_DATA == GEN_5)
        maxTurns = 5;
    else
        maxTurns = 6;

    GIVEN {
        PLAYER(SPECIES_CROBAT);
        OPPONENT(SPECIES_LINOONE) { HP(900); }
    } WHEN {
        for (turn = 0; turn < maxTurns; turn++)
            TURN { MOVE(player, MOVE_FURY_CUTTER); }
    } SCENE {
        for (turn = 0; turn < maxTurns; turn++) {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_FURY_CUTTER, player);
            HP_BAR(opponent, captureDamage: &damage[turn]);
        }
    } THEN {
        for (turn = 1; turn < maxTurns - 1; turn++)
            EXPECT_MUL_EQ(damage[turn - 1], UQ_4_12(2.0), damage[turn]);
        EXPECT_EQ(damage[maxTurns - 2], damage[maxTurns - 1]);
    }
}

SINGLE_BATTLE_TEST("Fury Cutter's base power resets if the chain has been broken")
{
    s16 damage[2];
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_FURY_CUTTER); }
        TURN { MOVE(opponent, MOVE_PROTECT); }
        TURN { MOVE(player, MOVE_FURY_CUTTER); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FURY_CUTTER, player);
        HP_BAR(opponent, captureDamage: &damage[0]);

        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_FURY_CUTTER, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_PROTECT, opponent);

        ANIMATION(ANIM_TYPE_MOVE, MOVE_FURY_CUTTER, player);
        HP_BAR(opponent, captureDamage: &damage[1]);
    } THEN {
        EXPECT_EQ(damage[0], damage[1]);
    }
}

SINGLE_BATTLE_TEST("Fury Cutter's base power resets if the it is used again but a different user switched in")
{
    s16 damage[2];
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_FURY_CUTTER); }
        TURN { SWITCH(player, 1); }
        TURN { MOVE(player, MOVE_FURY_CUTTER); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FURY_CUTTER, player);
        HP_BAR(opponent, captureDamage: &damage[0]);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FURY_CUTTER, player);
        HP_BAR(opponent, captureDamage: &damage[1]);
    } THEN {
        EXPECT_EQ(damage[0], damage[1]);
    }
}

SINGLE_BATTLE_TEST("Fury Cutter counter is the same for both hits of Parental Bond")
{
    s16 damage[4];

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Ability(ABILITY_PARENTAL_BOND); }
        OPPONENT(SPECIES_REGIROCK);
    } WHEN {
        TURN { MOVE(player, MOVE_FURY_CUTTER); }
        TURN { MOVE(player, MOVE_FURY_CUTTER); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FURY_CUTTER, player);
        HP_BAR(opponent, captureDamage: &damage[0]);
        HP_BAR(opponent, captureDamage: &damage[1]);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FURY_CUTTER, player);
        HP_BAR(opponent, captureDamage: &damage[2]);
        HP_BAR(opponent, captureDamage: &damage[3]);
    } THEN {
        EXPECT_MUL_EQ(damage[0], B_PARENTAL_BOND_DMG >= GEN_7 ? UQ_4_12(0.25) : UQ_4_12(0.5), damage[1]);
        EXPECT_MUL_EQ(damage[2], B_PARENTAL_BOND_DMG >= GEN_7 ? UQ_4_12(0.25) : UQ_4_12(0.5), damage[3]);
        EXPECT_NE(damage[0], damage[2]);
    }
}

SINGLE_BATTLE_TEST("Fury Cutter's base power resets if original user is forced to switch out")
{
    s16 damage[2];
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Moves(MOVE_FURY_CUTTER); }
        PLAYER(SPECIES_WOBBUFFET) { Moves(MOVE_FURY_CUTTER); }
        OPPONENT(SPECIES_WOBBUFFET) { Item(ITEM_RED_CARD); }
    } WHEN {
        TURN { MOVE(player, MOVE_FURY_CUTTER); }
        TURN { MOVE(player, MOVE_FURY_CUTTER); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FURY_CUTTER, player);
        HP_BAR(opponent, captureDamage: &damage[0]);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FURY_CUTTER, player);
        HP_BAR(opponent, captureDamage: &damage[1]);
    } THEN {
        EXPECT_EQ(damage[0], damage[1]);
    }
}

SINGLE_BATTLE_TEST("Fury Cutter loses its boost after a miss, switching out and back, or using a Bag item")
{
    enum { MISS, SWITCH_OUT, BAG_ITEM } interruption;
    s16 first, second, last;
    PARAMETRIZE { interruption = MISS; }
    PARAMETRIZE { interruption = SWITCH_OUT; }
    PARAMETRIZE { interruption = BAG_ITEM; }

    GIVEN {
        PLAYER(SPECIES_CROBAT) { HP(120); MaxHP(180); }
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_LINOONE) { HP(900); MaxHP(900); }
    } WHEN {
        TURN { MOVE(player, MOVE_FURY_CUTTER); }
        TURN { MOVE(player, MOVE_FURY_CUTTER); }
        if (interruption == MISS) {
            TURN { MOVE(player, MOVE_FURY_CUTTER, WITH_RNG(RNG_ACCURACY, FALSE)); }
        } else if (interruption == SWITCH_OUT) {
            TURN { SWITCH(player, 1); }
            TURN { SWITCH(player, 0); }
        } else {
            TURN { USE_ITEM(player, ITEM_POTION, partyIndex: 0); }
        }
        TURN { MOVE(player, MOVE_FURY_CUTTER); }
    } SCENE {
        HP_BAR(opponent, captureDamage: &first);
        HP_BAR(opponent, captureDamage: &second);
        if (interruption == MISS)
            MESSAGE("The opposing Linoone avoided the attack!");
        else if (interruption == BAG_ITEM)
            HP_BAR(player, damage: -20);
        HP_BAR(opponent, captureDamage: &last);
    } THEN {
        EXPECT_MUL_EQ(first, Q_4_12(2.0), second);
        EXPECT_EQ(last, first);
    }
}

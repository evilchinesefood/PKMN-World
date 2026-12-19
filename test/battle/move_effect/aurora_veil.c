#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_AURORA_VEIL) == EFFECT_AURORA_VEIL);
}

SINGLE_BATTLE_TEST("Aurora Veil can only be used in Hail and Snow")
{
    enum Move move;
    PARAMETRIZE { move = MOVE_CELEBRATE; }
    PARAMETRIZE { move = MOVE_HAIL; }
    PARAMETRIZE { move = MOVE_SNOWSCAPE; }
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, move); MOVE(player, MOVE_AURORA_VEIL); }
    } SCENE {
        if (move == MOVE_CELEBRATE)
            MESSAGE("But it failed!");
        else
            NOT MESSAGE("But it failed!");
    }
}

SINGLE_BATTLE_TEST("Aurora Veil will prevent Protean activation if it fails due to no Snow/Hail")
{
    GIVEN {
        PLAYER(SPECIES_KECLEON) { Ability(ABILITY_PROTEAN); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_AURORA_VEIL); }
    } SCENE {
        MESSAGE("But it failed!");
        NOT ABILITY_POPUP(player, ABILITY_PROTEAN);
    }
}

SINGLE_BATTLE_TEST("Aurora Veil wont prevent Protean activation when it fails due to being set up already")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_KECLEON) { Ability(ABILITY_PROTEAN); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, MOVE_SNOWSCAPE); MOVE(player, MOVE_AURORA_VEIL); }
        TURN { SWITCH(player, 1); }
        TURN { MOVE(player, MOVE_AURORA_VEIL); }
    } SCENE {
        ABILITY_POPUP(player, ABILITY_PROTEAN);
        MESSAGE("But it failed!");
    }
}

SINGLE_BATTLE_TEST("Aurora Veil halves damage once in singles and never reduces critical hits")
{
    enum Move attack, screen;
    bool32 crit;
    s16 control, veiled, both;
    PARAMETRIZE { attack = MOVE_SCRATCH; screen = MOVE_REFLECT; crit = FALSE; }
    PARAMETRIZE { attack = MOVE_WATER_GUN; screen = MOVE_LIGHT_SCREEN; crit = FALSE; }
    PARAMETRIZE { attack = MOVE_SCRATCH; screen = MOVE_REFLECT; crit = TRUE; }
    PARAMETRIZE { attack = MOVE_WATER_GUN; screen = MOVE_LIGHT_SCREEN; crit = TRUE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(2); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(1); }
    } WHEN {
        TURN { MOVE(player, MOVE_SNOWSCAPE); MOVE(opponent, attack, criticalHit: crit); }
        TURN { MOVE(player, MOVE_AURORA_VEIL); MOVE(opponent, attack, criticalHit: crit); }
        TURN { MOVE(player, screen); MOVE(opponent, attack, criticalHit: crit); }
    } SCENE {
        HP_BAR(player, captureDamage: &control);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_AURORA_VEIL, player);
        HP_BAR(player, captureDamage: &veiled);
        ANIMATION(ANIM_TYPE_MOVE, screen, player);
        HP_BAR(player, captureDamage: &both);
    } THEN {
        if (crit)
            EXPECT_EQ(veiled, control);
        else
            EXPECT_MUL_EQ(control, Q_4_12(0.5), veiled);
        EXPECT_EQ(veiled, both);
    }
}

DOUBLE_BATTLE_TEST("Aurora Veil reduces both kinds of damage by one third for both allies in doubles")
{
    s16 left, right, leftVeiled, rightVeiled;
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(4); }
        PLAYER(SPECIES_WYNAUT) { Speed(3); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(2); }
        OPPONENT(SPECIES_WYNAUT) { Speed(1); }
    } WHEN {
        TURN {
            MOVE(playerLeft, MOVE_SNOWSCAPE);
            MOVE(opponentLeft, MOVE_SCRATCH, target: playerLeft);
            MOVE(opponentRight, MOVE_WATER_GUN, target: playerRight);
        }
        TURN {
            MOVE(playerLeft, MOVE_AURORA_VEIL);
            MOVE(opponentLeft, MOVE_SCRATCH, target: playerLeft);
            MOVE(opponentRight, MOVE_WATER_GUN, target: playerRight);
        }
    } SCENE {
        HP_BAR(playerLeft, captureDamage: &left);
        HP_BAR(playerRight, captureDamage: &right);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_AURORA_VEIL, playerLeft);
        HP_BAR(playerLeft, captureDamage: &leftVeiled);
        HP_BAR(playerRight, captureDamage: &rightVeiled);
    } THEN {
        EXPECT_MUL_EQ(left, Q_4_12(0.667), leftVeiled);
        EXPECT_MUL_EQ(right, Q_4_12(0.667), rightVeiled);
    }
}

SINGLE_BATTLE_TEST("Aurora Veil leaves confusion and fixed damage unchanged", s16 selfDamage)
{
    bool32 veil;
    PARAMETRIZE { veil = FALSE; }
    PARAMETRIZE { veil = TRUE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET) { Level(60); }
    } WHEN {
        TURN { MOVE(player, MOVE_SNOWSCAPE); }
        TURN { MOVE(player, veil ? MOVE_AURORA_VEIL : MOVE_CELEBRATE); }
        TURN { MOVE(opponent, MOVE_SEISMIC_TOSS); }
        TURN { MOVE(opponent, MOVE_CONFUSE_RAY); MOVE(player, MOVE_POUND, WITH_RNG(RNG_CONFUSION, TRUE)); }
    } SCENE {
        if (veil)
            ANIMATION(ANIM_TYPE_MOVE, MOVE_AURORA_VEIL, player);
        HP_BAR(player, damage: 60);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_CONFUSE_RAY, opponent);
        HP_BAR(player, captureDamage: &results[i].selfDamage);
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_POUND, player);
    } FINALLY {
        EXPECT_EQ(results[0].selfDamage, results[1].selfDamage);
    }
}

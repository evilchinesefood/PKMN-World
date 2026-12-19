#include "global.h"
#include "test/battle.h"

DOUBLE_BATTLE_TEST("Fusion Bolt and Fusion Flare chain only across successful opposite moves in the same turn")
{
    enum Move first, second, between;
    s16 control, damage;
    PARAMETRIZE { first = MOVE_FUSION_BOLT; second = MOVE_FUSION_FLARE; between = MOVE_NONE; }
    PARAMETRIZE { first = MOVE_FUSION_FLARE; second = MOVE_FUSION_BOLT; between = MOVE_NONE; }
    PARAMETRIZE { first = MOVE_FUSION_FLARE; second = MOVE_FUSION_FLARE; between = MOVE_NONE; }
    PARAMETRIZE { first = MOVE_FUSION_BOLT; second = MOVE_FUSION_FLARE; between = MOVE_SCRATCH; }
    PARAMETRIZE { first = MOVE_FUSION_BOLT; second = MOVE_FUSION_FLARE; between = MOVE_SING; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(4); }
        PLAYER(SPECIES_WYNAUT) { Speed(2); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(between == MOVE_NONE ? 1 : 3); }
        OPPONENT(SPECIES_WYNAUT) { Speed(5); }
    } WHEN {
        TURN { MOVE(playerRight, second, target: opponentLeft); }
        TURN {
            MOVE(playerLeft, first, target: opponentLeft);
            if (between == MOVE_SCRATCH)
                MOVE(opponentLeft, MOVE_SCRATCH, target: playerLeft);
            else if (between == MOVE_SING)
                MOVE(opponentLeft, MOVE_SING, target: playerLeft, hit: FALSE);
            MOVE(playerRight, second, target: opponentLeft);
        }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, second, playerRight);
        HP_BAR(opponentLeft, captureDamage: &control);
        ANIMATION(ANIM_TYPE_MOVE, first, playerLeft);
        HP_BAR(opponentLeft);
        if (between == MOVE_SCRATCH)
            ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, opponentLeft);
        else if (between == MOVE_SING)
            MESSAGE("Wobbuffet avoided the attack!");
        ANIMATION(ANIM_TYPE_MOVE, second, playerRight);
        HP_BAR(opponentLeft, captureDamage: &damage);
    } THEN {
        if (first == second || between == MOVE_SCRATCH)
            EXPECT_EQ(control, damage);
        else
            EXPECT_MUL_EQ(control, Q_4_12(2.0), damage);
    }
}

SINGLE_BATTLE_TEST("A miss cannot carry a Fusion combo over from the previous turn")
{
    s16 control, damage;
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(2); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(1); }
    } WHEN {
        TURN { MOVE(opponent, MOVE_FUSION_BOLT); }
        TURN { MOVE(opponent, MOVE_FUSION_FLARE); }
        TURN { MOVE(player, MOVE_SING, hit: FALSE); MOVE(opponent, MOVE_FUSION_BOLT); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FUSION_BOLT, opponent);
        HP_BAR(player, captureDamage: &control);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FUSION_FLARE, opponent);
        MESSAGE("The opposing Wobbuffet avoided the attack!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FUSION_BOLT, opponent);
        HP_BAR(player, captureDamage: &damage);
    } THEN {
        EXPECT_EQ(control, damage);
    }
}

DOUBLE_BATTLE_TEST("Instruct allows the same Pokémon to chain both Fusion moves in one turn")
{
    s16 control, damage;
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(3); }
        PLAYER(SPECIES_WYNAUT) { Speed(4); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(2); HP(999); MaxHP(999); }
        OPPONENT(SPECIES_WYNAUT) { Speed(1); }
    } WHEN {
        TURN { MOVE(playerLeft, MOVE_FUSION_BOLT, target: opponentLeft); }
        TURN { MOVE(playerLeft, MOVE_FUSION_FLARE, target: opponentLeft); }
        TURN {
            MOVE(playerRight, MOVE_INSTRUCT, target: playerLeft);
            MOVE(playerLeft, MOVE_FUSION_BOLT, target: opponentLeft);
        }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FUSION_BOLT, playerLeft);
        HP_BAR(opponentLeft, captureDamage: &control);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FUSION_FLARE, playerLeft);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_INSTRUCT, playerRight);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FUSION_FLARE, playerLeft);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FUSION_BOLT, playerLeft);
        HP_BAR(opponentLeft, captureDamage: &damage);
    } THEN {
        EXPECT_MUL_EQ(control, Q_4_12(2.0), damage);
    }
}

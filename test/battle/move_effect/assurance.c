#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_ASSURANCE) == EFFECT_ASSURANCE);
}

DOUBLE_BATTLE_TEST("Assurance doubles in power if False Swipe connected but didn't do any damage")
{
    s16 hits[2];

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { HP(1); }
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponentLeft, MOVE_ASSURANCE, target: playerRight); }
        TURN {
            MOVE(opponentLeft, MOVE_FALSE_SWIPE, target: playerLeft);
            MOVE(playerLeft, MOVE_RECOVER);
            MOVE(opponentRight, MOVE_ASSURANCE, target: playerLeft);
        }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ASSURANCE, opponentLeft);
        HP_BAR(playerRight, captureDamage: &hits[0]);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FALSE_SWIPE, opponentLeft);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ASSURANCE, opponentRight);
        HP_BAR(playerLeft, captureDamage: &hits[1]);
    } THEN {
        EXPECT_MUL_EQ(hits[0], Q_4_12(2.0), hits[1]);
    }
}

SINGLE_BATTLE_TEST("Assurance doubles in power if the target has been damaged in the same turn - Life Orb")
{
    s16 hits[2];

    GIVEN {
        ASSUME(gItemsInfo[ITEM_LIFE_ORB].holdEffect == HOLD_EFFECT_LIFE_ORB);
        PLAYER(SPECIES_WOBBUFFET) { Item(ITEM_LIFE_ORB); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_CELEBRATE); MOVE(opponent, MOVE_ASSURANCE); }
        TURN { MOVE(player, MOVE_POUND); MOVE(opponent, MOVE_ASSURANCE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ASSURANCE, opponent);
        HP_BAR(player, captureDamage: &hits[0]);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_POUND, player);
        MESSAGE("Wobbuffet was hurt by the Life Orb!");
        HP_BAR(player, captureDamage: &hits[1]);
    } THEN {
        EXPECT_MUL_EQ(hits[0], Q_4_12(2.0), hits[1]);
    }
}

SINGLE_BATTLE_TEST("Assurance doubles after recoil, crash damage, a confusion self-hit or Rocky Helmet, for one turn")
{
    enum Move move;
    s16 before, boosted, after;
    PARAMETRIZE { move = MOVE_DOUBLE_EDGE; }
    PARAMETRIZE { move = MOVE_HIGH_JUMP_KICK; }
    PARAMETRIZE { move = MOVE_CELEBRATE; } // Confusion
    PARAMETRIZE { move = MOVE_SCRATCH; } // Rocky Helmet

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(2); HP(1000); MaxHP(1000); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(1); if (move == MOVE_SCRATCH) Item(ITEM_ROCKY_HELMET); }
    } WHEN {
        TURN { MOVE(player, MOVE_CELEBRATE); MOVE(opponent, MOVE_ASSURANCE); }
        if (move == MOVE_CELEBRATE)
            TURN { MOVE(player, MOVE_CELEBRATE); MOVE(opponent, MOVE_CONFUSE_RAY); }
        TURN {
            if (move == MOVE_HIGH_JUMP_KICK)
                MOVE(player, move, WITH_RNG(RNG_ACCURACY, FALSE));
            else if (move == MOVE_CELEBRATE)
                MOVE(player, move, WITH_RNG(RNG_CONFUSION, TRUE));
            else
                MOVE(player, move);
            MOVE(opponent, MOVE_ASSURANCE);
        }
        TURN { MOVE(player, MOVE_CELEBRATE, WITH_RNG(RNG_CONFUSION, FALSE)); MOVE(opponent, MOVE_ASSURANCE); }
    } SCENE {
        HP_BAR(player, captureDamage: &before);
        if (move == MOVE_CELEBRATE)
            MESSAGE("It hurt itself in its confusion!");
        HP_BAR(player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ASSURANCE, opponent);
        HP_BAR(player, captureDamage: &boosted);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ASSURANCE, opponent);
        HP_BAR(player, captureDamage: &after);
    } THEN {
        EXPECT_MUL_EQ(before, Q_4_12(2.0), boosted);
        EXPECT_EQ(before, after);
    }
}

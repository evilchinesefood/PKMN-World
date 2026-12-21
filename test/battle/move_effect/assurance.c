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

SINGLE_BATTLE_TEST("Assurance does not double after HP spent on Belly Drum or shared by Pain Split")
{
    enum Move move;
    s16 hits[2];
    PARAMETRIZE { move = MOVE_BELLY_DRUM; }
    PARAMETRIZE { move = MOVE_PAIN_SPLIT; }

    GIVEN {
        ASSUME(GetMoveEffect(MOVE_BELLY_DRUM) == EFFECT_BELLY_DRUM);
        ASSUME(GetMoveEffect(MOVE_PAIN_SPLIT) == EFFECT_PAIN_SPLIT);
        PLAYER(SPECIES_WOBBUFFET) { Speed(2); HP(900); MaxHP(1000); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(1); HP(500); MaxHP(1000); }
    } WHEN {
        TURN { MOVE(player, MOVE_CELEBRATE); MOVE(opponent, MOVE_ASSURANCE); }
        TURN { MOVE(player, move); MOVE(opponent, MOVE_ASSURANCE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ASSURANCE, opponent);
        HP_BAR(player, captureDamage: &hits[0]);
        ANIMATION(ANIM_TYPE_MOVE, move, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ASSURANCE, opponent);
        HP_BAR(player, captureDamage: &hits[1]);
    } THEN {
        EXPECT_EQ(hits[0], hits[1]);
    }
}

SINGLE_BATTLE_TEST("Assurance does not double after the target made a Substitute")
{
    s16 hits[2];

    GIVEN {
        ASSUME(GetMoveEffect(MOVE_SUBSTITUTE) == EFFECT_SUBSTITUTE);
        PLAYER(SPECIES_WOBBUFFET) { Speed(2); HP(1000); MaxHP(1000); }
        OPPONENT(SPECIES_HOPPIP) { Speed(1); Ability(ABILITY_INFILTRATOR); }
    } WHEN {
        TURN { MOVE(player, MOVE_CELEBRATE); MOVE(opponent, MOVE_ASSURANCE); }
        TURN { MOVE(player, MOVE_SUBSTITUTE); MOVE(opponent, MOVE_ASSURANCE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ASSURANCE, opponent);
        HP_BAR(player, captureDamage: &hits[0]);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SUBSTITUTE, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ASSURANCE, opponent);
        HP_BAR(player, captureDamage: &hits[1]);
    } THEN {
        EXPECT_EQ(hits[0], hits[1]);
    }
}

SINGLE_BATTLE_TEST("Assurance doubles after Liquid Ooze hurts the target, but not after a drain heals it")
{
    enum Ability ability;
    s16 hits[2];
    PARAMETRIZE { ability = ABILITY_CLEAR_BODY; }
    PARAMETRIZE { ability = ABILITY_LIQUID_OOZE; }

    GIVEN {
        ASSUME(GetMoveEffect(MOVE_ABSORB) == EFFECT_ABSORB);
        PLAYER(SPECIES_WOBBUFFET) { Speed(2); HP(500); MaxHP(1000); }
        OPPONENT(SPECIES_TENTACRUEL) { Speed(1); Ability(ability); }
    } WHEN {
        TURN { MOVE(player, MOVE_CELEBRATE); MOVE(opponent, MOVE_ASSURANCE); }
        TURN { MOVE(player, MOVE_ABSORB); MOVE(opponent, MOVE_ASSURANCE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ASSURANCE, opponent);
        HP_BAR(player, captureDamage: &hits[0]);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ABSORB, player);
        HP_BAR(player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ASSURANCE, opponent);
        HP_BAR(player, captureDamage: &hits[1]);
    } THEN {
        if (ability == ABILITY_LIQUID_OOZE)
            EXPECT_MUL_EQ(hits[0], Q_4_12(2.0), hits[1]);
        else
            EXPECT_EQ(hits[0], hits[1]);
    }
}

SINGLE_BATTLE_TEST("Assurance doubles against a target hurt by hazards, even if the last move was Substitute")
{
    s16 hits[2];

    GIVEN {
        ASSUME(GetMoveEffect(MOVE_SUBSTITUTE) == EFFECT_SUBSTITUTE);
        PLAYER(SPECIES_WOBBUFFET) { HP(1000); MaxHP(1000); }
        PLAYER(SPECIES_WOBBUFFET) { HP(1000); MaxHP(1000); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, MOVE_STEALTH_ROCK); }
        TURN { MOVE(opponent, MOVE_SUBSTITUTE); }
        TURN { SWITCH(player, 1); MOVE(opponent, MOVE_ASSURANCE); }
        TURN { MOVE(opponent, MOVE_ASSURANCE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SUBSTITUTE, opponent);
        HP_BAR(player); // Stealth Rock
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ASSURANCE, opponent);
        HP_BAR(player, captureDamage: &hits[0]);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ASSURANCE, opponent);
        HP_BAR(player, captureDamage: &hits[1]);
    } THEN {
        EXPECT_MUL_EQ(hits[1], Q_4_12(2.0), hits[0]);
    }
}

SINGLE_BATTLE_TEST("Assurance ignores the HP paid for Shed Tail but not hazards that hurt the Pokemon switched in")
{
    u16 hits[2];
    bool32 hazards;

    PARAMETRIZE { hazards = FALSE; }
    PARAMETRIZE { hazards = TRUE; }

    GIVEN {
        ASSUME(GetMoveEffect(MOVE_SHED_TAIL) == EFFECT_SHED_TAIL);
        PLAYER(SPECIES_WOBBUFFET) { HP(1000); MaxHP(1000); Speed(2); }
        PLAYER(SPECIES_WOBBUFFET) { HP(1000); MaxHP(1000); Speed(2); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(1); }
    } WHEN {
        TURN { MOVE(opponent, hazards ? MOVE_STEALTH_ROCK : MOVE_CELEBRATE); }
        TURN { MOVE(player, MOVE_SHED_TAIL); SEND_OUT(player, 1); MOVE(opponent, MOVE_ASSURANCE); }
        TURN { MOVE(opponent, MOVE_ASSURANCE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SHED_TAIL, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ASSURANCE, opponent);
        SUB_HIT(player, captureDamage: &hits[0]);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ASSURANCE, opponent);
        SUB_HIT(player, captureDamage: &hits[1]);
    } THEN {
        if (hazards)
            EXPECT_MUL_EQ(hits[1], Q_4_12(2.0), hits[0]);
        else
            EXPECT_EQ(hits[0], hits[1]);
    }
}

SINGLE_BATTLE_TEST("Assurance does not double after HP a Ghost-type spent on Curse or a Pokemon spent on Fillet Away")
{
    enum Move move;
    s16 hits[2];
    PARAMETRIZE { move = MOVE_CURSE; }
    PARAMETRIZE { move = MOVE_FILLET_AWAY; }

    GIVEN {
        ASSUME(GetMoveEffect(MOVE_CURSE) == EFFECT_CURSE);
        ASSUME(GetMoveEffect(MOVE_FILLET_AWAY) == EFFECT_STAT_CHANGE_HALF_HP);
        ASSUME(GetSpeciesType(SPECIES_DUSKNOIR, 0) == TYPE_GHOST);
        PLAYER(SPECIES_DUSKNOIR) { Speed(2); HP(1000); MaxHP(1000); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(1); HP(1000); MaxHP(1000); }
    } WHEN {
        TURN { MOVE(player, MOVE_CELEBRATE); MOVE(opponent, MOVE_ASSURANCE); }
        TURN { MOVE(player, move); MOVE(opponent, MOVE_ASSURANCE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ASSURANCE, opponent);
        HP_BAR(player, captureDamage: &hits[0]);
        ANIMATION(ANIM_TYPE_MOVE, move, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ASSURANCE, opponent);
        HP_BAR(player, captureDamage: &hits[1]);
    } THEN {
        EXPECT_EQ(hits[0], hits[1]);
    }
}

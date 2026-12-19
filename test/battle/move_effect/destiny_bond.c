#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_DESTINY_BOND) == EFFECT_DESTINY_BOND);
}

SINGLE_BATTLE_TEST("Destiny Bond faints the opposing mon if it fainted from the attack")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { HP(1); }
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN {
            MOVE(player, MOVE_DESTINY_BOND);
            MOVE(opponent, MOVE_SCRATCH);
            SEND_OUT(player, 1);
        }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_DESTINY_BOND, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, opponent);
        MESSAGE("Wobbuffet fainted!");
        MESSAGE("Wobbuffet took its attacker down with it!");
        MESSAGE("The opposing Wobbuffet fainted!");
    }
}

SINGLE_BATTLE_TEST("Destiny Bond doesn't fail if used sequentially (Gen2-6)")
{
    GIVEN {
        WITH_CONFIG(B_DESTINY_BOND_FAIL, GEN_6);
        PLAYER(SPECIES_ZIGZAGOON);
        OPPONENT(SPECIES_ZIGZAGOON);
        OPPONENT(SPECIES_ZIGZAGOON);
    } WHEN {
        TURN { MOVE(player, MOVE_DESTINY_BOND); }
        TURN { MOVE(player, MOVE_DESTINY_BOND); SWITCH(opponent, 1); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_DESTINY_BOND, player);
        MESSAGE("2 sent out Zigzagoon!");
        NOT { MESSAGE("But it failed!"); }
        ANIMATION(ANIM_TYPE_MOVE, MOVE_DESTINY_BOND, player);
    }
}

SINGLE_BATTLE_TEST("Destiny Bond fails if used sequentially (Gen7+)")
{
    GIVEN {
        WITH_CONFIG(B_DESTINY_BOND_FAIL, GEN_7);
        PLAYER(SPECIES_ZIGZAGOON);
        OPPONENT(SPECIES_ZIGZAGOON);
        OPPONENT(SPECIES_ZIGZAGOON);
    } WHEN {
        TURN { MOVE(player, MOVE_DESTINY_BOND); }
        TURN { MOVE(player, MOVE_DESTINY_BOND); SWITCH(opponent, 1); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_DESTINY_BOND, player);
        MESSAGE("2 sent out Zigzagoon!");
        NOT { ANIMATION(ANIM_TYPE_MOVE, MOVE_DESTINY_BOND, player); }
        MESSAGE("But it failed!");
    }
}

SINGLE_BATTLE_TEST("Destiny Bond does not fail if used repeatedly separated by other moves (Gen7+)")
{
    GIVEN {
        WITH_CONFIG(B_DESTINY_BOND_FAIL, GEN_7);
        PLAYER(SPECIES_ZIGZAGOON);
        OPPONENT(SPECIES_ZIGZAGOON);
        OPPONENT(SPECIES_ZIGZAGOON);
    } WHEN {
        TURN { MOVE(player, MOVE_DESTINY_BOND); }
        TURN { MOVE(player, MOVE_GROWL); SWITCH(opponent, 1); }
        TURN { MOVE(player, MOVE_DESTINY_BOND); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_DESTINY_BOND, player);
        MESSAGE("2 sent out Zigzagoon!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_DESTINY_BOND, player);
        NOT { MESSAGE("But it failed!"); }
    }
}

SINGLE_BATTLE_TEST("Destiny Bond does not fail if used after failing (Gen7+)")
{
    GIVEN {
        WITH_CONFIG(B_DESTINY_BOND_FAIL, GEN_7);
        PLAYER(SPECIES_ZIGZAGOON);
        OPPONENT(SPECIES_ZIGZAGOON);
        OPPONENT(SPECIES_ZIGZAGOON);
    } WHEN {
        TURN { MOVE(player, MOVE_DESTINY_BOND); }
        TURN { MOVE(player, MOVE_DESTINY_BOND); SWITCH(opponent, 1); }
        TURN { MOVE(player, MOVE_DESTINY_BOND); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_DESTINY_BOND, player);
        MESSAGE("2 sent out Zigzagoon!");
        NOT { ANIMATION(ANIM_TYPE_MOVE, MOVE_DESTINY_BOND, player); }
        MESSAGE("But it failed!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_DESTINY_BOND, player);
    }
}

// can't be used at all in Raid, see "Documenting Dynamax"
SINGLE_BATTLE_TEST("(DYNAMAX) Dynamaxed Pokemon are not affected by Destiny Bond")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(50); }
        OPPONENT(SPECIES_WOBBUFFET) { HP(1); Speed(100); }
    } WHEN {
        TURN { MOVE(opponent, MOVE_DESTINY_BOND); MOVE(player, MOVE_SCRATCH, gimmick: GIMMICK_DYNAMAX); }
    } SCENE {
        MESSAGE("The opposing Wobbuffet used Destiny Bond!");
        MESSAGE("Wobbuffet used Max Strike!");
        MESSAGE("The opposing Wobbuffet fainted!");
        NONE_OF { HP_BAR(player); }
    }
}

TO_DO_BATTLE_TEST("Destiny Bond cannot be used in Raids");

SINGLE_BATTLE_TEST("Destiny Bond expires on the next move attempt, even in sleep or full paralysis")
{
    enum Move statusMove;
    PARAMETRIZE { statusMove = MOVE_CELEBRATE; }
    PARAMETRIZE { statusMove = MOVE_SPORE; }
    PARAMETRIZE { statusMove = MOVE_STUN_SPORE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { HP(1); Speed(200); }
        PLAYER(SPECIES_WYNAUT) { Speed(20); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(10); }
    } WHEN {
        TURN { MOVE(player, MOVE_DESTINY_BOND); MOVE(opponent, statusMove); }
        TURN {
            MOVE(player, MOVE_CELEBRATE, WITH_RNG(RNG_PARALYSIS, FALSE));
            MOVE(opponent, MOVE_VITAL_THROW);
            SEND_OUT(player, 1);
        }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_DESTINY_BOND, player);
        ANIMATION(ANIM_TYPE_MOVE, statusMove, opponent);
        if (statusMove == MOVE_STUN_SPORE)
            MESSAGE("Wobbuffet couldn't move because it's paralyzed!");
        else if (statusMove == MOVE_SPORE)
            MESSAGE("Wobbuffet is fast asleep.");
        else
            ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_VITAL_THROW, opponent);
        MESSAGE("Wobbuffet fainted!");
        NOT MESSAGE("Wobbuffet took its attacker down with it!");
    } THEN {
        EXPECT_EQ(opponent->hp, opponent->maxHP);
    }
}

SINGLE_BATTLE_TEST("Destiny Bond expires if the user flinches on its next turn")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { HP(1); Speed(10); }
        PLAYER(SPECIES_WYNAUT) { Speed(20); }
        OPPONENT(SPECIES_WOBBUFFET) { Item(ITEM_KINGS_ROCK); Speed(100); }
    } WHEN {
        TURN { MOVE(player, MOVE_DESTINY_BOND); }
        TURN { MOVE(opponent, MOVE_FALSE_SWIPE, WITH_RNG(RNG_HOLD_EFFECT_FLINCH, TRUE)); MOVE(player, MOVE_CELEBRATE); }
        TURN { MOVE(opponent, MOVE_SCRATCH); MOVE(player, MOVE_CELEBRATE); SEND_OUT(player, 1); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_DESTINY_BOND, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FALSE_SWIPE, opponent);
        MESSAGE("Wobbuffet flinched and couldn't move!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, opponent);
        MESSAGE("Wobbuffet fainted!");
        NOT MESSAGE("Wobbuffet took its attacker down with it!");
    } THEN {
        EXPECT_EQ(opponent->hp, opponent->maxHP);
    }
}

SINGLE_BATTLE_TEST("Destiny Bond does not retaliate against sand, Leech Seed or delayed attacks")
{
    enum Move move;
    PARAMETRIZE { move = MOVE_SANDSTORM; }
    PARAMETRIZE { move = MOVE_LEECH_SEED; }
    PARAMETRIZE { move = MOVE_FUTURE_SIGHT; }
    PARAMETRIZE { move = MOVE_DOOM_DESIRE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { HP(1); }
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        if (move == MOVE_FUTURE_SIGHT || move == MOVE_DOOM_DESIRE) {
            TURN { MOVE(opponent, move); }
            TURN {}
            TURN { MOVE(player, MOVE_DESTINY_BOND); SEND_OUT(player, 1); }
        } else {
            TURN { MOVE(player, MOVE_DESTINY_BOND); MOVE(opponent, move); SEND_OUT(player, 1); }
        }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_DESTINY_BOND, player);
        if (move == MOVE_FUTURE_SIGHT)
            MESSAGE("Wobbuffet took the Future Sight attack!");
        else if (move == MOVE_DOOM_DESIRE)
            MESSAGE("Wobbuffet took the Doom Desire attack!");
        else
            ANIMATION(ANIM_TYPE_MOVE, move, opponent);
        HP_BAR(player, hp: 0);
        MESSAGE("Wobbuffet fainted!");
        NOT MESSAGE("Wobbuffet took its attacker down with it!");
    } THEN {
        EXPECT_GT(opponent->hp, 0);
        EXPECT_EQ(player->species, SPECIES_WYNAUT);
    }
}

SINGLE_BATTLE_TEST("Destiny Bond lasts until the user's next action and bypasses Focus Sash, Sturdy and Magic Guard")
{
    enum Species species;
    PARAMETRIZE { species = SPECIES_WOBBUFFET; }
    PARAMETRIZE { species = SPECIES_ARON; }
    PARAMETRIZE { species = SPECIES_CLEFABLE; }

    GIVEN {
        WITH_CONFIG(B_STURDY, GEN_5);
        PLAYER(SPECIES_WOBBUFFET) { HP(1); Speed(10); }
        PLAYER(SPECIES_WYNAUT) { Speed(20); }
        if (species == SPECIES_ARON)
            OPPONENT(SPECIES_ARON) { Ability(ABILITY_STURDY); Speed(100); }
        else if (species == SPECIES_CLEFABLE)
            OPPONENT(SPECIES_CLEFABLE) { Ability(ABILITY_MAGIC_GUARD); Speed(100); }
        else
            OPPONENT(SPECIES_WOBBUFFET) { Item(ITEM_FOCUS_SASH); Speed(100); }
    } WHEN {
        TURN { MOVE(player, MOVE_DESTINY_BOND); }
        TURN { MOVE(opponent, MOVE_SCRATCH); MOVE(player, MOVE_CELEBRATE); SEND_OUT(player, 1); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_DESTINY_BOND, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, opponent);
        MESSAGE("Wobbuffet fainted!");
        MESSAGE("Wobbuffet took its attacker down with it!");
        HP_BAR(opponent, hp: 0);
    } THEN {
        EXPECT_EQ(GetMonData(&gParties[B_TRAINER_OPPONENT_A][0], MON_DATA_HP), 0);
    }
}

SINGLE_BATTLE_TEST("Destiny Bond cannot take down a replacement when the delayed attacker has switched out")
{
    enum Move move;
    PARAMETRIZE { move = MOVE_FUTURE_SIGHT; }
    PARAMETRIZE { move = MOVE_DOOM_DESIRE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { HP(1); }
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_SQUIRTLE);
    } WHEN {
        TURN { MOVE(opponent, move); }
        TURN { SWITCH(opponent, 1); }
        TURN { MOVE(player, MOVE_DESTINY_BOND); SEND_OUT(player, 1); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_DESTINY_BOND, player);
        if (move == MOVE_FUTURE_SIGHT)
            MESSAGE("Wobbuffet took the Future Sight attack!");
        else
            MESSAGE("Wobbuffet took the Doom Desire attack!");
        MESSAGE("Wobbuffet fainted!");
        NOT MESSAGE("Wobbuffet took its attacker down with it!");
    } THEN {
        EXPECT_EQ(opponent->species, SPECIES_SQUIRTLE);
        EXPECT_EQ(opponent->hp, opponent->maxHP);
    }
}

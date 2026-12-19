#include "global.h"
#include "test/battle.h"
#include "battle_util.h"

TO_DO_BATTLE_TEST("Disable prevents the target from using a random move (Gen 1)");
TO_DO_BATTLE_TEST("Disable lasts 0-7 turns (Gen 1)");
TO_DO_BATTLE_TEST("Disable lasts 2-8 turns (Gen 2)");
TO_DO_BATTLE_TEST("Disable's timer only counts down when trying to use a move (Gen 1-2)");

DOUBLE_BATTLE_TEST("Disable works even if the target's last move failed")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN {
            MOVE(opponentLeft, MOVE_SUCKER_PUNCH, target: playerRight);
            MOVE(opponentRight, MOVE_SUCKER_PUNCH, target: playerLeft);
            MOVE(playerRight, MOVE_FOLLOW_ME);
            MOVE(playerLeft, MOVE_DISABLE, target: opponentLeft);
        }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FOLLOW_ME, playerRight);
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_SUCKER_PUNCH, opponentLeft);
        MESSAGE("But it failed!");
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_SUCKER_PUNCH, opponentRight);
        MESSAGE("But it failed!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_DISABLE, playerLeft);
        MESSAGE("The opposing Wobbuffet's Sucker Punch was disabled!");
    }
}

SINGLE_BATTLE_TEST("Disable prevents only the last move used and cannot be reapplied to a different move")
{
    bool32 repeat;
    PARAMETRIZE { repeat = FALSE; }
    PARAMETRIZE { repeat = TRUE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Moves(MOVE_POUND, MOVE_SCRATCH, MOVE_CELEBRATE, MOVE_GROWL); }
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(player, MOVE_POUND); }
        TURN { MOVE(player, MOVE_SCRATCH); MOVE(opponent, MOVE_DISABLE); }
        if (repeat)
            TURN { MOVE(player, MOVE_POUND); MOVE(opponent, MOVE_DISABLE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        MESSAGE("Wobbuffet's Scratch was disabled!");
        if (repeat) {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_POUND, player);
            MESSAGE("The opposing Wynaut used Disable!");
            MESSAGE("But it failed!");
        }
    } THEN {
        enum BattlerId battler = GetBattlerAtPosition(B_POSITION_PLAYER_LEFT);
        EXPECT(player->volatiles.disabledMove == MOVE_SCRATCH);
        EXPECT_EQ(CheckMoveLimitations(battler, 0, MOVE_LIMITATION_DISABLED), 1 << 1);
    }
}

SINGLE_BATTLE_TEST("Disable fails before the target has moved or after it uses the last PP of a move")
{
    bool32 moved;
    PARAMETRIZE { moved = FALSE; }
    PARAMETRIZE { moved = TRUE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { MovesWithPP({MOVE_SCRATCH, 1}, {MOVE_CELEBRATE, 10}, {MOVE_POUND, 10}, {MOVE_GROWL, 10}); }
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        if (moved)
            TURN { MOVE(player, MOVE_SCRATCH); MOVE(opponent, MOVE_DISABLE); }
        else
            TURN { MOVE(opponent, MOVE_DISABLE); MOVE(player, MOVE_SCRATCH); }
    } SCENE {
        if (moved)
            ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        MESSAGE("The opposing Wynaut used Disable!");
        MESSAGE("But it failed!");
        if (!moved)
            ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
    } THEN {
        EXPECT(!player->volatiles.disabledMove);
        EXPECT(!player->volatiles.disableTimer);
    }
}

SINGLE_BATTLE_TEST("Disable fails when the last move was Struggle")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Moves(MOVE_CELEBRATE); }
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(player, MOVE_CELEBRATE); MOVE(opponent, MOVE_TAUNT); }
        TURN { FORCED_MOVE(player); MOVE(opponent, MOVE_DISABLE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_STRUGGLE, player);
        MESSAGE("The opposing Wynaut used Disable!");
        MESSAGE("But it failed!");
    } THEN {
        EXPECT(!player->volatiles.disabledMove);
    }
}

SINGLE_BATTLE_TEST("Faster Disable stops an already chosen move for four turns including item use")
{
    GIVEN {
        WITH_CONFIG(B_DISABLE_TURNS, GEN_5);
        PLAYER(SPECIES_WOBBUFFET) { HP(10); }
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(player, MOVE_SCRATCH); }
        TURN { MOVE(opponent, MOVE_DISABLE); MOVE(player, MOVE_SCRATCH); }
        TURN { USE_ITEM(player, ITEM_POTION, partyIndex: 0); }
        TURN { MOVE(player, MOVE_POUND); }
        TURN { MOVE(player, MOVE_GROWL); }
        TURN { MOVE(player, MOVE_SCRATCH); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        MESSAGE("Wobbuffet's Scratch was disabled!");
        MESSAGE("Wobbuffet's Scratch is disabled!");
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        HP_BAR(player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_POUND, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_GROWL, player);
        MESSAGE("Wobbuffet's move is no longer disabled!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        HP_BAR(opponent);
    } THEN {
        EXPECT(!player->volatiles.disabledMove);
        EXPECT(!player->volatiles.disableTimer);
    }
}

SINGLE_BATTLE_TEST("Baton Pass clears Disable even if both Pokemon know the same move")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_SCRATCH); MOVE(opponent, MOVE_DISABLE); }
        TURN { MOVE(player, MOVE_BATON_PASS); SEND_OUT(player, 1); }
        TURN { MOVE(player, MOVE_SCRATCH); }
    } SCENE {
        MESSAGE("Wobbuffet's Scratch was disabled!");
        SEND_IN_MESSAGE("Wynaut");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        HP_BAR(opponent);
    } THEN {
        EXPECT(!player->volatiles.disabledMove);
        EXPECT(!player->volatiles.disableTimer);
    }
}

SINGLE_BATTLE_TEST("Disable still allows Sleep Talk to call the disabled move")
{
    bool32 comatose;
    PARAMETRIZE { comatose = FALSE; }
    PARAMETRIZE { comatose = TRUE; }

    GIVEN {
        if (comatose)
            PLAYER(SPECIES_KOMALA) { Ability(ABILITY_COMATOSE); Moves(MOVE_SLEEP_TALK, MOVE_SCRATCH, MOVE_FLY, MOVE_DIG); }
        else
            PLAYER(SPECIES_WOBBUFFET) { Moves(MOVE_SLEEP_TALK, MOVE_SCRATCH, MOVE_FLY, MOVE_DIG); }
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(player, MOVE_SCRATCH); }
        TURN { MOVE(opponent, MOVE_DISABLE); MOVE(player, MOVE_SCRATCH); }
        if (comatose)
            TURN { MOVE(player, MOVE_SLEEP_TALK); }
        else
            TURN { MOVE(opponent, MOVE_SPORE); MOVE(player, MOVE_SLEEP_TALK); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_DISABLE, opponent);
        if (!comatose)
            STATUS_ICON(player, sleep: TRUE);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SLEEP_TALK, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        HP_BAR(opponent);
    } THEN {
        EXPECT(player->volatiles.disabledMove == MOVE_SCRATCH);
        EXPECT_EQ(player->pp[1], GetMovePP(MOVE_SCRATCH) - 1);
    }
}

SINGLE_BATTLE_TEST("Disable still allows Metronome and Mirror Move to call the disabled move")
{
    enum Move caller;
    PARAMETRIZE { caller = MOVE_METRONOME; }
    PARAMETRIZE { caller = MOVE_MIRROR_MOVE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(player, MOVE_SCRATCH); }
        TURN { MOVE(opponent, MOVE_DISABLE); MOVE(player, MOVE_CELEBRATE); }
        if (caller == MOVE_METRONOME)
            TURN { MOVE(player, MOVE_METRONOME, WITH_RNG(RNG_METRONOME, MOVE_SCRATCH)); }
        else
            TURN { MOVE(opponent, MOVE_SCRATCH); MOVE(player, MOVE_MIRROR_MOVE); }
    } SCENE {
        MESSAGE("Wobbuffet's Scratch was disabled!");
        if (caller == MOVE_METRONOME)
            ANIMATION(ANIM_TYPE_MOVE, MOVE_METRONOME, player);
        else
            MESSAGE("Wobbuffet used Mirror Move!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        HP_BAR(opponent);
    } THEN {
        EXPECT(player->volatiles.disabledMove == MOVE_SCRATCH);
    }
}

SINGLE_BATTLE_TEST("Disable lasts 2 to 5 turns in Gen 3 and 4 to 7 turns in Gen 4")
{
    u32 gen = GEN_3, turns = 2;
    for (u32 j = 0; j < 4; j++) {
        PARAMETRIZE { gen = GEN_3; turns = 2 + j; }
        PARAMETRIZE { gen = GEN_4; turns = 4 + j; }
    }
    PASSES_RANDOMLY(1, 4, RNG_DISABLE_TURNS);

    GIVEN {
        WITH_CONFIG(B_DISABLE_TURNS, gen);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(player, MOVE_SCRATCH); MOVE(opponent, MOVE_DISABLE); }
        for (u32 j = 1; j < turns; j++)
            TURN { MOVE(player, MOVE_CELEBRATE); }
    } SCENE {
        MESSAGE("Wobbuffet's Scratch was disabled!");
        for (u32 j = 1; j < turns; j++)
            ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, player);
        MESSAGE("Wobbuffet's move is no longer disabled!");
    }
}

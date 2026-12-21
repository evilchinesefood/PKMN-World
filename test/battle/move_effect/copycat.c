#include "global.h"
#include "test/battle.h"

// Gen 4
TO_DO_BATTLE_TEST("Copycat can only copy charging moves after it has been executed (Gen 4)");
TO_DO_BATTLE_TEST("Copycat can only copy recharging moves after it has been executed (Gen 4)");
TO_DO_BATTLE_TEST("Copycat cannot copy Bide's final turn (Gen 4)");
TO_DO_BATTLE_TEST("Copycat copies other calling moves instead of the move they called (Gen 4)");

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_COPYCAT) == EFFECT_COPYCAT);
}

SINGLE_BATTLE_TEST("Copycat deducts power points from itself, not the copied move")
{
    ASSUME(GetMovePP(MOVE_COPYCAT) == 20);
    ASSUME(GetMovePP(MOVE_POUND) == 35);
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Moves(MOVE_COPYCAT); }
        OPPONENT(SPECIES_WOBBUFFET) { Moves(MOVE_POUND); }
    } WHEN {
        TURN { MOVE(opponent, MOVE_POUND); MOVE(player, MOVE_COPYCAT); }
    } SCENE {
    } THEN {
        EXPECT_EQ(opponent->pp[0], 34);
        EXPECT_EQ(player->pp[0], 19);
    }
}

DOUBLE_BATTLE_TEST("Copycat can copy a move that fainted its target")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(4); }
        PLAYER(SPECIES_WOBBUFFET) { Speed(3); }
        OPPONENT(SPECIES_WOBBUFFET) { HP(1); Speed(2); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(1); }
    } WHEN {
        TURN {
            MOVE(playerLeft, MOVE_SCRATCH, target: opponentLeft);
            MOVE(playerRight, MOVE_COPYCAT, target: opponentRight);
        }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, playerLeft);
        HP_BAR(opponentLeft);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, playerRight);
        HP_BAR(opponentRight);
    }
}

DOUBLE_BATTLE_TEST("(DYNAMAX) Dynamaxed Pokemon can have their base moves copied by Copycat")
{
    GIVEN {
        WITH_CONFIG(B_MEGA_EVO_TURN_ORDER, GEN_7); // TODO: Decouple this config from other gimmicks
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(playerLeft, MOVE_TRICK_ROOM, gimmick: GIMMICK_DYNAMAX, target: opponentLeft); MOVE(playerRight, MOVE_COPYCAT, target: opponentLeft); }
    } SCENE {
        MESSAGE("Wobbuffet used Max Guard!");
        MESSAGE("Wynaut used Trick Room!");
    }
}

SINGLE_BATTLE_TEST("Copycat fails before any move has been used")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(player, MOVE_COPYCAT); }
    } SCENE {
        MESSAGE("Wobbuffet used Copycat!");
        MESSAGE("But it failed!");
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_COPYCAT, player);
    }
}

SINGLE_BATTLE_TEST("Copycat uses the latest move even if it was the user's own move")
{
    bool32 own;
    PARAMETRIZE { own = FALSE; }
    PARAMETRIZE { own = TRUE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(1); }
        OPPONENT(SPECIES_WYNAUT) { Speed(2); }
    } WHEN {
        if (own) {
            TURN { MOVE(opponent, MOVE_POUND); MOVE(player, MOVE_SCRATCH); }
            TURN { MOVE(player, MOVE_COPYCAT); MOVE(opponent, MOVE_VITAL_THROW); }
        } else {
            TURN { MOVE(opponent, MOVE_POUND); MOVE(player, MOVE_COPYCAT); }
        }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_POUND, opponent);
        if (own)
            ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_COPYCAT, player);
        ANIMATION(ANIM_TYPE_MOVE, own ? MOVE_SCRATCH : MOVE_POUND, player);
        HP_BAR(opponent);
    }
}

SINGLE_BATTLE_TEST("Copycat can copy a move that was announced but failed")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { HP(100); MaxHP(300); }
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(opponent, MOVE_RECOVER); MOVE(player, MOVE_COPYCAT); }
    } SCENE {
        MESSAGE("The opposing Wynaut used Recover!");
        NOT HP_BAR(opponent);
        MESSAGE("Wobbuffet used Copycat!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_RECOVER, player);
        HP_BAR(player, hp: 250);
    }
}

SINGLE_BATTLE_TEST("Copycat copies a missed move instead of reusing an older successful move")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(player, MOVE_SCRATCH); }
        TURN { MOVE(opponent, MOVE_SING, hit: FALSE); MOVE(player, MOVE_COPYCAT); }
    } SCENE {
        MESSAGE("The opposing Wynaut used Sing!");
        MESSAGE("Wobbuffet avoided the attack!");
        MESSAGE("Wobbuffet used Copycat!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SING, player);
        STATUS_ICON(opponent, sleep: TRUE);
    }
}

SINGLE_BATTLE_TEST("Copycat can repeat a move that had no effect due to type immunity")
{
    GIVEN {
        PLAYER(SPECIES_GASTLY);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, MOVE_SCRATCH); MOVE(player, MOVE_COPYCAT); }
    } SCENE {
        MESSAGE("The opposing Wobbuffet used Scratch!");
        NOT HP_BAR(player);
        MESSAGE("Gastly used Copycat!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        HP_BAR(opponent);
    }
}

SINGLE_BATTLE_TEST("Copycat fails if the preceding move was a Z-Move")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT) { Item(ITEM_NORMALIUM_Z); }
    } WHEN {
        TURN { MOVE(opponent, MOVE_SCRATCH, gimmick: GIMMICK_Z_MOVE); MOVE(player, MOVE_COPYCAT); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_BREAKNECK_BLITZ, opponent);
        MESSAGE("Wobbuffet used Copycat!");
        MESSAGE("But it failed!");
        NOT HP_BAR(opponent);
    }
}

DOUBLE_BATTLE_TEST("Copycat randomly targets one of the two opponents")
{
    PASSES_RANDOMLY(1, 2, RNG_RANDOM_TARGET);
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(3); }
        PLAYER(SPECIES_WYNAUT) { Speed(2); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(4); }
        OPPONENT(SPECIES_WYNAUT) { Speed(1); }
    } WHEN {
        TURN {
            MOVE(opponentLeft, MOVE_SCRATCH, target: playerRight);
            MOVE(playerLeft, MOVE_COPYCAT);
        }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, opponentLeft);
        HP_BAR(playerRight);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, playerLeft);
        HP_BAR(opponentRight);
    }
}

SINGLE_BATTLE_TEST("Copycat can copy Solar Beam on both the charge and attack turns")
{
    bool32 charging;
    PARAMETRIZE { charging = TRUE; }
    PARAMETRIZE { charging = FALSE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(1); }
        OPPONENT(SPECIES_WYNAUT) { Speed(2); }
    } WHEN {
        if (charging) {
            TURN { MOVE(opponent, MOVE_SOLAR_BEAM); MOVE(player, MOVE_COPYCAT); }
        } else {
            TURN { MOVE(opponent, MOVE_SOLAR_BEAM); }
            TURN { SKIP_TURN(opponent); MOVE(player, MOVE_COPYCAT); }
            TURN { SKIP_TURN(player); }
        }
    } SCENE {
        MESSAGE("The opposing Wynaut used Solar Beam!");
        MESSAGE("Wobbuffet used Copycat!");
        MESSAGE("Wobbuffet used Solar Beam!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SOLAR_BEAM, player);
        HP_BAR(opponent);
    }
}

SINGLE_BATTLE_TEST("Copycat ignores a recharging turn and copies the last move that was used")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(1); }
        OPPONENT(SPECIES_WYNAUT) { Speed(2); }
    } WHEN {
        TURN { MOVE(player, MOVE_QUICK_ATTACK); MOVE(opponent, MOVE_HYPER_BEAM); }
        TURN { SKIP_TURN(opponent); MOVE(player, MOVE_COPYCAT); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_HYPER_BEAM, opponent);
        MESSAGE("The opposing Wynaut must recharge!");
        MESSAGE("Wobbuffet used Copycat!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_HYPER_BEAM, player);
        HP_BAR(opponent);
    }
}

SINGLE_BATTLE_TEST("Copycat copies the move called by Metronome, including a second-turn attack")
{
    enum Move move;
    PARAMETRIZE { move = MOVE_SCRATCH; }
    PARAMETRIZE { move = MOVE_DIG; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(1); }
        OPPONENT(SPECIES_WYNAUT) { Speed(2); }
    } WHEN {
        if (move == MOVE_DIG) {
            TURN { MOVE(opponent, MOVE_METRONOME, WITH_RNG(RNG_METRONOME, MOVE_DIG)); }
            TURN { SKIP_TURN(opponent); MOVE(player, MOVE_COPYCAT); }
            TURN { SKIP_TURN(player); }
        } else {
            TURN { MOVE(opponent, MOVE_METRONOME, WITH_RNG(RNG_METRONOME, MOVE_SCRATCH)); MOVE(player, MOVE_COPYCAT); }
        }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_METRONOME, opponent);
        ANIMATION(ANIM_TYPE_MOVE, move, opponent);
        HP_BAR(player);
        MESSAGE("Wobbuffet used Copycat!");
        ANIMATION(ANIM_TYPE_MOVE, move, player);
        HP_BAR(opponent);
    }
}

SINGLE_BATTLE_TEST("Copycat can copy Bide on its starting, storing and attacking turns")
{
    u32 turn;
    PARAMETRIZE { turn = 1; }
    PARAMETRIZE { turn = 2; }
    PARAMETRIZE { turn = 3; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(opponent, MOVE_BIDE); MOVE(player, turn == 1 ? MOVE_COPYCAT : MOVE_SCRATCH); }
        if (turn > 1)
            TURN { SKIP_TURN(opponent); MOVE(player, turn == 2 ? MOVE_COPYCAT : MOVE_SCRATCH); }
        if (turn > 2)
            TURN { SKIP_TURN(opponent); MOVE(player, MOVE_COPYCAT); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_BIDE, opponent);
        if (turn == 2)
            MESSAGE("The opposing Wynaut is storing energy!");
        if (turn == 3)
            MESSAGE("The opposing Wynaut unleashed its energy!");
        MESSAGE("Wobbuffet used Copycat!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_BIDE, player);
    }
}

SINGLE_BATTLE_TEST("Copycat skips an action lost to full paralysis")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(1); }
        OPPONENT(SPECIES_WYNAUT) { Speed(100); Status1(STATUS1_PARALYSIS); }
    } WHEN {
        TURN { MOVE(opponent, MOVE_POUND, WITH_RNG(RNG_PARALYSIS, TRUE)); MOVE(player, MOVE_SCRATCH); }
        TURN { MOVE(opponent, MOVE_SING, WITH_RNG(RNG_PARALYSIS, FALSE)); MOVE(player, MOVE_COPYCAT); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        MESSAGE("The opposing Wynaut couldn't move because it's paralyzed!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_COPYCAT, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        HP_BAR(opponent);
    }
}

DOUBLE_BATTLE_TEST("(DYNAMAX) Copycat checks the Max Move's base move against its exclusions")
{
    GIVEN {
        WITH_CONFIG(B_MEGA_EVO_TURN_ORDER, GEN_7);
        ASSUME(IsMoveCopycatBanned(MOVE_METRONOME));
        PLAYER(SPECIES_WOBBUFFET) { Speed(4); }
        PLAYER(SPECIES_WYNAUT) { Speed(3); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(2); }
        OPPONENT(SPECIES_WYNAUT) { Speed(1); }
    } WHEN {
        TURN {
            MOVE(playerLeft, MOVE_METRONOME, gimmick: GIMMICK_DYNAMAX, target: opponentLeft);
            MOVE(playerRight, MOVE_COPYCAT);
        }
    } SCENE {
        MESSAGE("Wobbuffet used Max Guard!");
        MESSAGE("Wynaut used Copycat!");
        MESSAGE("But it failed!");
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_METRONOME, playerRight);
    }
}

SINGLE_BATTLE_TEST("Copycat can follow Baton Pass after the original user switches out")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(4); }
        PLAYER(SPECIES_MEW) { Speed(3); }
        OPPONENT(SPECIES_WYNAUT) { Speed(2); }
        OPPONENT(SPECIES_CHANSEY) { Speed(1); }
    } WHEN {
        TURN {
            MOVE(player, MOVE_BATON_PASS); SEND_OUT(player, 1);
            MOVE(opponent, MOVE_COPYCAT); SEND_OUT(opponent, 1);
        }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_BATON_PASS, player);
        MESSAGE("The opposing Wynaut used Copycat!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_BATON_PASS, opponent);
    } THEN {
        EXPECT_EQ(player->species, SPECIES_MEW);
        EXPECT_EQ(opponent->species, SPECIES_CHANSEY);
    }
}

SINGLE_BATTLE_TEST("Copycat can repeat Healing Wish after the user faints")
{
    GIVEN {
        WITH_CONFIG(B_HEALING_WISH_SWITCH, GEN_7);
        PLAYER(SPECIES_WOBBUFFET) { Speed(4); }
        PLAYER(SPECIES_MEW) { Speed(3); HP(1); MaxHP(100); }
        OPPONENT(SPECIES_WYNAUT) { Speed(2); }
        OPPONENT(SPECIES_CHANSEY) { Speed(1); HP(1); MaxHP(100); }
    } WHEN {
        TURN {
            MOVE(player, MOVE_HEALING_WISH);
            MOVE(opponent, MOVE_COPYCAT);
            SEND_OUT(player, 1);
            SEND_OUT(opponent, 1);
        }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_HEALING_WISH, player);
        MESSAGE("Wobbuffet fainted!");
        MESSAGE("The opposing Wynaut used Copycat!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_HEALING_WISH, opponent);
        MESSAGE("The opposing Wynaut fainted!");
    } THEN {
        EXPECT_EQ(opponent->species, SPECIES_CHANSEY);
        EXPECT_EQ(opponent->hp, 100);
    }
}

SINGLE_BATTLE_TEST("Copycat repeats a move blocked by Protect")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(2); }
        OPPONENT(SPECIES_WYNAUT) { Speed(1); }
    } WHEN {
        TURN { MOVE(player, MOVE_PROTECT); MOVE(opponent, MOVE_SCRATCH); }
        TURN { MOVE(player, MOVE_COPYCAT); }
    } SCENE {
        MESSAGE("The opposing Wynaut used Scratch!");
        NOT HP_BAR(player);
        MESSAGE("Wobbuffet used Copycat!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        HP_BAR(opponent);
    }
}

SINGLE_BATTLE_TEST("Copycat copies the last used move after Future Sight lands")
{
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_FUTURE_SIGHT) == EFFECT_FUTURE_SIGHT);
        PLAYER(SPECIES_WOBBUFFET) { Speed(1); }
        OPPONENT(SPECIES_WYNAUT) { Speed(2); }
    } WHEN {
        TURN { MOVE(player, MOVE_FUTURE_SIGHT); }
        TURN { }
        TURN { MOVE(opponent, MOVE_CELEBRATE); MOVE(player, MOVE_POUND); }
        TURN { MOVE(opponent, MOVE_COPYCAT); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_POUND, player);
        MESSAGE("The opposing Wynaut took the Future Sight attack!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_COPYCAT, opponent);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_POUND, opponent);
    }
}

#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_FINAL_GAMBIT) == EFFECT_FINAL_GAMBIT);
}

SINGLE_BATTLE_TEST("Final Gambit faints the user, and the target receives damage equal to the user's HP")
{
    u32 hp;
    PARAMETRIZE { hp = 32; }
    PARAMETRIZE { hp = 40; }
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { HP(hp); }
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET) { MaxHP(400); HP(400); }
    } WHEN {
        TURN { MOVE(player, MOVE_FINAL_GAMBIT); SEND_OUT(player, 1); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FINAL_GAMBIT, player);
        HP_BAR(opponent);
        HP_BAR(player);
    } THEN {
        EXPECT_EQ(GetMonData(&gParties[B_TRAINER_PLAYER][0], MON_DATA_HP), 0);
        EXPECT_EQ(opponent->hp, 400 - hp);
    }
}

// The user's bar must drain from the HP it had, not jump: the bar and the HP numbers follow the drain.
SINGLE_BATTLE_TEST("Final Gambit drains the user's HP bar from its HP to 0")
{
    u32 hp;
    PARAMETRIZE { hp = 32; }
    PARAMETRIZE { hp = 40; }
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { HP(hp); }
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET) { MaxHP(400); HP(400); }
    } WHEN {
        TURN { MOVE(player, MOVE_FINAL_GAMBIT); SEND_OUT(player, 1); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FINAL_GAMBIT, player);
        HP_BAR(opponent, damage: hp);
        HP_BAR(player, damage: hp);
        MESSAGE("Wobbuffet fainted!");
    }
}

SINGLE_BATTLE_TEST("Final Gambit faints user and target")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(player, MOVE_FINAL_GAMBIT); SEND_OUT(player, 1); SEND_OUT(opponent, 1); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FINAL_GAMBIT, player);
        HP_BAR(opponent);
        HP_BAR(player);
    } THEN {
        EXPECT_EQ(GetMonData(&gParties[B_TRAINER_PLAYER][0], MON_DATA_HP), 0);
        EXPECT_EQ(GetMonData(&gParties[B_TRAINER_OPPONENT_A][0], MON_DATA_HP), 0);
    }
}

SINGLE_BATTLE_TEST("Final Gambit does not faint user if target protects")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, MOVE_PROTECT); MOVE(player, MOVE_FINAL_GAMBIT); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_PROTECT, opponent);
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_FINAL_GAMBIT, player);
    } THEN {
        EXPECT_NE(GetMonData(&gParties[B_TRAINER_PLAYER][0], MON_DATA_HP), 0);
        EXPECT_NE(GetMonData(&gParties[B_TRAINER_OPPONENT_A][0], MON_DATA_HP), 0);
    }
}

SINGLE_BATTLE_TEST("Final Gambit does not faint user if attacker fails to attack")
{
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_CONFUSE_RAY) == EFFECT_CONFUSE);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, MOVE_CONFUSE_RAY); MOVE(player, MOVE_FINAL_GAMBIT); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_CONFUSE_RAY, opponent);
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_FINAL_GAMBIT, player);
    } THEN {
        EXPECT_NE(GetMonData(&gParties[B_TRAINER_PLAYER][0], MON_DATA_HP), 0);
        EXPECT_NE(GetMonData(&gParties[B_TRAINER_OPPONENT_A][0], MON_DATA_HP), 0);
    }
}

SINGLE_BATTLE_TEST("Final Gambit does not faint user if target is immune")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_GASTLY);
    } WHEN {
        TURN { MOVE(player, MOVE_FINAL_GAMBIT); }
    } SCENE {
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_FINAL_GAMBIT, player);
    } THEN {
        EXPECT_NE(GetMonData(&gParties[B_TRAINER_PLAYER][0], MON_DATA_HP), 0);
        EXPECT_NE(GetMonData(&gParties[B_TRAINER_OPPONENT_A][0], MON_DATA_HP), 0);
    }
}

// Using CONFIG_UPDATED_MOVE_FLAGS doesn't work yet, commented out so they don't cause surprise failures

// SINGLE_BATTLE_TEST("Final Gambit faints the user before abilities can activate (Gen 5)")
// {
//     GIVEN {
//         WITH_CONFIG(B_UPDATED_MOVE_FLAGS, GEN_5);
//         PLAYER(SPECIES_WOBBUFFET);
//         OPPONENT(SPECIES_PYUKUMUKU) { Ability(ABILITY_INNARDS_OUT); HP(1); }
//     } WHEN {
//         TURN { MOVE(player, MOVE_FINAL_GAMBIT); }
//     } SCENE {
//         NOT ABILITY_POPUP(opponent, ABILITY_INNARDS_OUT);
//         MESSAGE("Wobbuffet fainted!");
//         NOT ABILITY_POPUP(opponent, ABILITY_INNARDS_OUT);
//     }
// }

// SINGLE_BATTLE_TEST("Final Gambit faints the user after abilities can activate (Gen 6+)")
// {
//     GIVEN {
//         WITH_CONFIG(B_UPDATED_MOVE_FLAGS, GEN_6);
//         PLAYER(SPECIES_WOBBUFFET);
//         OPPONENT(SPECIES_PYUKUMUKU) { Ability(ABILITY_INNARDS_OUT); HP(1); }
//     } WHEN {
//         TURN { MOVE(player, MOVE_FINAL_GAMBIT); }
//     } SCENE {
//         ABILITY_POPUP(opponent, ABILITY_INNARDS_OUT);
//         MESSAGE("Wobbuffet fainted!");
//     }
// }

TO_DO_BATTLE_TEST("Final Gambit fails in Max Raids")
TO_DO_BATTLE_TEST("Final Gambit fails in Tera Raids")

SINGLE_BATTLE_TEST("Final Gambit leaves the user unharmed on a miss")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { HP(75); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, MOVE_SAND_ATTACK); }
        TURN { MOVE(player, MOVE_FINAL_GAMBIT, hit: FALSE); }
    } SCENE {
        MESSAGE("The opposing Wobbuffet avoided the attack!");
        NONE_OF {
            HP_BAR(player);
            HP_BAR(opponent);
        }
    } THEN {
        EXPECT_EQ(player->hp, 75);
        EXPECT_EQ(opponent->hp, opponent->maxHP);
    }
}

SINGLE_BATTLE_TEST("Final Gambit bypasses the user's Focus Sash and Sturdy")
{
    bool32 sturdy;
    PARAMETRIZE { sturdy = FALSE; }
    PARAMETRIZE { sturdy = TRUE; }

    GIVEN {
        WITH_CONFIG(B_STURDY, GEN_5);
        if (sturdy)
            PLAYER(SPECIES_ARON) { MaxHP(100); HP(100); Ability(ABILITY_STURDY); }
        else
            PLAYER(SPECIES_WOBBUFFET) { MaxHP(100); HP(100); Item(ITEM_FOCUS_SASH); }
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET) { MaxHP(300); HP(300); }
    } WHEN {
        TURN { MOVE(player, MOVE_FINAL_GAMBIT); SEND_OUT(player, 1); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FINAL_GAMBIT, player);
        HP_BAR(opponent, damage: 100);
        HP_BAR(player, hp: 0);
        NONE_OF {
            ABILITY_POPUP(player, ABILITY_STURDY);
            ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_HELD_ITEM_EFFECT, player);
        }
    } THEN {
        EXPECT_EQ(GetMonData(&gParties[B_TRAINER_PLAYER][0], MON_DATA_HP), 0);
        EXPECT_EQ(player->species, SPECIES_WYNAUT);
    }
}

SINGLE_BATTLE_TEST("Final Gambit's target survives with Focus Sash, Sturdy or Endure")
{
    enum { SASH, STURDY, ENDURE } protection;
    PARAMETRIZE { protection = SASH; }
    PARAMETRIZE { protection = STURDY; }
    PARAMETRIZE { protection = ENDURE; }

    GIVEN {
        WITH_CONFIG(B_STURDY, GEN_5);
        PLAYER(SPECIES_WOBBUFFET) { HP(150); }
        PLAYER(SPECIES_WYNAUT);
        if (protection == STURDY)
            OPPONENT(SPECIES_ARON) { MaxHP(100); HP(100); Ability(ABILITY_STURDY); }
        else
            OPPONENT(SPECIES_WOBBUFFET) { MaxHP(100); HP(100); Item(protection == SASH ? ITEM_FOCUS_SASH : ITEM_NONE); }
    } WHEN {
        TURN {
            if (protection == ENDURE)
                MOVE(opponent, MOVE_ENDURE);
            MOVE(player, MOVE_FINAL_GAMBIT);
            SEND_OUT(player, 1);
        }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FINAL_GAMBIT, player);
        HP_BAR(opponent, hp: 1);
        if (protection == SASH)
            MESSAGE("The opposing Wobbuffet hung on using its Focus Sash!");
        if (protection == STURDY)
            ABILITY_POPUP(opponent, ABILITY_STURDY);
        if (protection == ENDURE)
            MESSAGE("The opposing Wobbuffet endured the hit!");
        MESSAGE("Wobbuffet fainted!");
    } THEN {
        EXPECT_EQ(opponent->hp, 1);
        EXPECT_EQ(GetMonData(&gParties[B_TRAINER_PLAYER][0], MON_DATA_HP), 0);
    }
}

SINGLE_BATTLE_TEST("Final Gambit can trigger the target's Focus Band but never the user's")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { HP(80); Item(ITEM_FOCUS_BAND); }
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET) { HP(20); Item(ITEM_FOCUS_BAND); }
    } WHEN {
        TURN { MOVE(player, MOVE_FINAL_GAMBIT, WITH_RNG(RNG_SURVIVAL, 0)); SEND_OUT(player, 1); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FINAL_GAMBIT, player);
        HP_BAR(opponent, hp: 1);
        MESSAGE("The opposing Wobbuffet hung on using its Focus Band!");
        NOT MESSAGE("Wobbuffet hung on using its Focus Band!");
        MESSAGE("Wobbuffet fainted!");
    } THEN {
        EXPECT_EQ(opponent->hp, 1);
        EXPECT_EQ(GetMonData(&gParties[B_TRAINER_PLAYER][0], MON_DATA_HP), 0);
    }
}

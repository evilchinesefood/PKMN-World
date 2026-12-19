#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_ENDURE) == EFFECT_ENDURE);
}

SINGLE_BATTLE_TEST("Endure does not prevent multiple hits and stat changes occur at the end of the turn")
{
    GIVEN {
        ASSUME(IsMultiHitMove(MOVE_SCALE_SHOT));
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET) { HP(1); }
    } WHEN {
        TURN { MOVE(opponent, MOVE_ENDURE); MOVE(player, MOVE_SCALE_SHOT); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ENDURE, opponent);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCALE_SHOT, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCALE_SHOT, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCALE_SHOT, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCALE_SHOT, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCALE_SHOT, player);
        MESSAGE("The Pokémon was hit 5 time(s)!");
        ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_STATS_CHANGE, player);
        MESSAGE("Wobbuffet's Defense fell!");
        ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_STATS_CHANGE, player);
        MESSAGE("Wobbuffet's Speed rose!");
    }
}

DOUBLE_BATTLE_TEST("Endure is not transferred to a mon that is switched in due to Eject Button")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT) { HP(1); Item(ITEM_EJECT_BUTTON); }
        OPPONENT(SPECIES_SQUIRTLE) { HP(1); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN {
            MOVE(opponentRight, MOVE_ENDURE);
            MOVE(playerLeft, MOVE_POUND, target: opponentRight);
            SEND_OUT(opponentRight, 2);
            MOVE(playerRight, MOVE_POUND, target: opponentRight);
            SEND_OUT(opponentRight, 3);
        }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ENDURE, opponentRight);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_POUND, playerLeft);
        MESSAGE("The opposing Wynaut endured the hit!");
        ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_HELD_ITEM_EFFECT, opponentRight);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_POUND, playerRight);
        NOT MESSAGE("The opposing Squirtle endured the hit!");
    }
}

SINGLE_BATTLE_TEST("Endure only lasts for one turn")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET) { HP(1); }
    } WHEN {
        TURN { MOVE(opponent, MOVE_ENDURE); MOVE(player, MOVE_POUND); }
        TURN { MOVE(player, MOVE_POUND); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ENDURE, opponent);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_POUND, player);
        MESSAGE("The opposing Wobbuffet endured the hit!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_POUND, player);
        NOT MESSAGE("The opposing Wobbuffet endured the hit!");
    }
}

SINGLE_BATTLE_TEST("Endure takes precedence over False Swipe (Gen 5+)")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET) { HP(1); }
    } WHEN {
        TURN { MOVE(opponent, MOVE_ENDURE); MOVE(player, MOVE_FALSE_SWIPE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ENDURE, opponent);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FALSE_SWIPE, player);
        MESSAGE("The opposing Wobbuffet endured the hit!");
        // No message for False Swipe, but Endure message should still happen
    }
}

SINGLE_BATTLE_TEST("Endure takes precedence over Sturdy (Gen 5+)")
{
    GIVEN {
        WITH_CONFIG(B_STURDY, GEN_5);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_ARON) { HP(1); MaxHP(1); Ability(ABILITY_STURDY); }
    } WHEN {
        TURN { MOVE(opponent, MOVE_ENDURE); MOVE(player, MOVE_POUND); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ENDURE, opponent);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_POUND, player);
        MESSAGE("The opposing Aron endured the hit!");
        NOT ABILITY_POPUP(opponent, ABILITY_STURDY);
    }
}

SINGLE_BATTLE_TEST("Endure takes precedence over Focus Sash/Focus Band")
{
    GIVEN {
        ASSUME(GetItemHoldEffect(ITEM_FOCUS_SASH) == HOLD_EFFECT_FOCUS_SASH);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET) { HP(1); MaxHP(1); Item(ITEM_FOCUS_SASH); }
    } WHEN {
        TURN { MOVE(opponent, MOVE_ENDURE); MOVE(player, MOVE_POUND); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ENDURE, opponent);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_POUND, player);
        MESSAGE("The opposing Wobbuffet endured the hit!");
        NOT ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_HELD_ITEM_EFFECT, opponent);
    }
}

TO_DO_BATTLE_TEST("Endure doesn't trigger effects that require damage to be done to the Pokémon (Gen 2-4)"); // Eg. Rough Skin

SINGLE_BATTLE_TEST("Endure leaves one HP after direct, fixed-damage and one-hit knockout moves")
{
    enum Move move;
    PARAMETRIZE { move = MOVE_TACKLE; }
    PARAMETRIZE { move = MOVE_SEISMIC_TOSS; }
    PARAMETRIZE { move = MOVE_GUILLOTINE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Level(50); HP(30); }
        OPPONENT(SPECIES_WOBBUFFET) { Level(100); Attack(300); }
    } WHEN {
        TURN { MOVE(player, MOVE_ENDURE); MOVE(opponent, move); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ENDURE, player);
        ANIMATION(ANIM_TYPE_MOVE, move, opponent);
        HP_BAR(player, hp: 1);
        MESSAGE("Wobbuffet endured the hit!");
    } THEN {
        EXPECT_EQ(player->hp, 1);
    }
}

SINGLE_BATTLE_TEST("Endure and Protect share the diminishing odds for consecutive uses")
{
    enum Move first, second;
    bool32 third;
    u32 denominator = B_PROTECT_FAILURE_RATE < GEN_5 ? 2 : 3;
    PARAMETRIZE { first = MOVE_ENDURE; second = MOVE_ENDURE; third = FALSE; }
    PARAMETRIZE { first = MOVE_ENDURE; second = MOVE_ENDURE; third = TRUE; }
    PARAMETRIZE { first = MOVE_PROTECT; second = MOVE_ENDURE; third = FALSE; }
    PARAMETRIZE { first = MOVE_ENDURE; second = MOVE_PROTECT; third = FALSE; }
    PASSES_RANDOMLY(1, third ? denominator * denominator : denominator, RNG_PROTECT_FAIL);

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, first); }
        if (third)
            TURN { MOVE(player, MOVE_ENDURE, WITH_RNG(RNG_PROTECT_FAIL, 1)); }
        TURN { MOVE(player, second); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, first, player);
        if (third)
            ANIMATION(ANIM_TYPE_MOVE, MOVE_ENDURE, player);
        ANIMATION(ANIM_TYPE_MOVE, second, player);
    }
}

SINGLE_BATTLE_TEST("Endure at one HP still triggers Rough Skin on contact")
{
    GIVEN {
        ASSUME(B_ROUGH_SKIN_DMG >= GEN_4);
        PLAYER(SPECIES_WOBBUFFET) { MaxHP(160); HP(160); }
        OPPONENT(SPECIES_GARCHOMP) { HP(1); Ability(ABILITY_ROUGH_SKIN); }
    } WHEN {
        TURN { MOVE(opponent, MOVE_ENDURE); MOVE(player, MOVE_SCRATCH); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        MESSAGE("The opposing Garchomp endured the hit!");
        ABILITY_POPUP(opponent, ABILITY_ROUGH_SKIN);
        HP_BAR(player, hp: 140);
    } THEN {
        EXPECT_EQ(opponent->hp, 1);
        EXPECT_EQ(player->hp, 140);
    }
}

SINGLE_BATTLE_TEST("Endure protects against Future Sight and Doom Desire from Gen 5 onward")
{
    enum Move move;
    u32 gen;
    PARAMETRIZE { move = MOVE_FUTURE_SIGHT; gen = GEN_4; }
    PARAMETRIZE { move = MOVE_DOOM_DESIRE; gen = GEN_4; }
    PARAMETRIZE { move = MOVE_FUTURE_SIGHT; gen = GEN_5; }
    PARAMETRIZE { move = MOVE_DOOM_DESIRE; gen = GEN_5; }

    GIVEN {
        WITH_CONFIG(B_UPDATED_MOVE_DATA, gen);
        PLAYER(SPECIES_WOBBUFFET) { HP(10); }
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, move); }
        TURN {}
        TURN {
            MOVE(player, MOVE_ENDURE);
            if (gen == GEN_4)
                SEND_OUT(player, 1);
        }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ENDURE, player);
        if (move == MOVE_FUTURE_SIGHT)
            MESSAGE("Wobbuffet took the Future Sight attack!");
        else
            MESSAGE("Wobbuffet took the Doom Desire attack!");
        if (gen == GEN_4) {
            HP_BAR(player, hp: 0);
            MESSAGE("Wobbuffet fainted!");
        } else {
            HP_BAR(player, hp: 1);
            MESSAGE("Wobbuffet endured the hit!");
        }
    } THEN {
        EXPECT_EQ(GetMonData(&gParties[B_TRAINER_PLAYER][0], MON_DATA_HP), gen == GEN_4 ? 0 : 1);
    }
}

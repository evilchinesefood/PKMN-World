#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_FOLLOW_ME) == EFFECT_FOLLOW_ME);
    ASSUME(GetMoveEffect(MOVE_SPOTLIGHT) == EFFECT_FOLLOW_ME);
}

DOUBLE_BATTLE_TEST("Follow Me redirects single target moves used by opponents to user")
{
    struct BattlePokemon *moveUser = NULL;
    struct BattlePokemon *partner = NULL;
    PARAMETRIZE { moveUser = opponentLeft; partner = opponentRight; }
    PARAMETRIZE { moveUser = opponentRight; partner = opponentLeft; }
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(playerLeft, MOVE_SCRATCH, target: moveUser);
               MOVE(playerRight, MOVE_SCRATCH, target: partner);
               MOVE(moveUser, MOVE_FOLLOW_ME);
               MOVE(partner, MOVE_SCRATCH, target: playerLeft); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FOLLOW_ME, moveUser);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, playerLeft);
        HP_BAR(moveUser);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, playerRight);
        HP_BAR(moveUser);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, partner);
        HP_BAR(playerLeft);
    }
}

//TO_DO_BATTLE_TEST("Triples: Follow Me can only draw non-adjacent moves if they use a long-range move")

DOUBLE_BATTLE_TEST("Spotlight redirects single target moves used by the opposing side to Spotlight's target")
{
    struct BattlePokemon *moveTarget = NULL;
    PARAMETRIZE { moveTarget = playerRight; }
    PARAMETRIZE { moveTarget = opponentLeft; }
    PARAMETRIZE { moveTarget = opponentRight; }
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(playerLeft, MOVE_SPOTLIGHT, target: moveTarget);
               MOVE(playerRight, MOVE_SCRATCH, target: opponentRight);
               MOVE(opponentLeft, MOVE_SCRATCH, target: playerLeft);
               MOVE(opponentRight, MOVE_SCRATCH, target: playerLeft); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SPOTLIGHT, playerLeft);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, playerRight);
        if (moveTarget != playerRight)
            HP_BAR(moveTarget);
        else
            HP_BAR(opponentRight);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, opponentLeft);
        if (moveTarget == playerRight)
            HP_BAR(moveTarget);
        else
            HP_BAR(playerLeft);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, opponentRight);
        if (moveTarget == playerRight)
            HP_BAR(moveTarget);
        else
            HP_BAR(playerLeft);
    }
}

SINGLE_BATTLE_TEST("Follow Me only fails in singles under modern move rules")
{
    u32 gen;
    PARAMETRIZE { gen = GEN_3; }
    PARAMETRIZE { gen = GEN_7; }
    PARAMETRIZE { gen = GEN_9; }

    GIVEN {
        WITH_CONFIG(B_UPDATED_MOVE_DATA, gen);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_FOLLOW_ME); }
    } SCENE {
        MESSAGE("Wobbuffet used Follow Me!");
        if (gen == GEN_9) {
            MESSAGE("But it failed!");
            NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_FOLLOW_ME, player);
        } else {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_FOLLOW_ME, player);
        }
    }
}

DOUBLE_BATTLE_TEST("Follow Me cannot redirect moves that can only help an ally")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN {
            MOVE(playerRight, MOVE_FOLLOW_ME);
            MOVE(opponentLeft, MOVE_ACUPRESSURE, target: opponentRight);
        }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FOLLOW_ME, playerRight);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ACUPRESSURE, opponentLeft);
        ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_STATS_CHANGE, opponentRight);
        NOT ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_STATS_CHANGE, playerRight);
    }
}

DOUBLE_BATTLE_TEST("A fainted Follow Me user stops drawing attacks")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(4); }
        PLAYER(SPECIES_WYNAUT) { Speed(3); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(2); }
        OPPONENT(SPECIES_WYNAUT) { Speed(1); HP(1); }
    } WHEN {
        TURN {
            MOVE(opponentRight, MOVE_FOLLOW_ME);
            MOVE(playerLeft, MOVE_SCRATCH, target: opponentLeft);
            MOVE(playerRight, MOVE_POUND, target: opponentLeft);
        }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FOLLOW_ME, opponentRight);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, playerLeft);
        HP_BAR(opponentRight, hp: 0);
        MESSAGE("The opposing Wynaut fainted!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_POUND, playerRight);
        HP_BAR(opponentLeft);
    }
}

DOUBLE_BATTLE_TEST("Follow Me redirects Solar Beam on the attack turn only")
{
    bool32 charging;
    PARAMETRIZE { charging = TRUE; }
    PARAMETRIZE { charging = FALSE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN {
            if (charging)
                MOVE(opponentRight, MOVE_FOLLOW_ME);
            MOVE(playerLeft, MOVE_SOLAR_BEAM, target: opponentLeft);
        }
        TURN {
            if (!charging)
                MOVE(opponentRight, MOVE_FOLLOW_ME);
            SKIP_TURN(playerLeft);
        }
    } SCENE {
        if (charging)
            ANIMATION(ANIM_TYPE_MOVE, MOVE_FOLLOW_ME, opponentRight);
        MESSAGE("Wobbuffet absorbed light!");
        if (!charging)
            ANIMATION(ANIM_TYPE_MOVE, MOVE_FOLLOW_ME, opponentRight);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SOLAR_BEAM, playerLeft);
        HP_BAR(charging ? opponentLeft : opponentRight);
    }
}

DOUBLE_BATTLE_TEST("Follow Me redirects delayed moves only at selection through Gen 5")
{
    enum Move move;
    u32 gen;
    bool32 atSelection;
    PARAMETRIZE { move = MOVE_FUTURE_SIGHT; gen = GEN_5; atSelection = TRUE; }
    PARAMETRIZE { move = MOVE_DOOM_DESIRE;  gen = GEN_5; atSelection = TRUE; }
    PARAMETRIZE { move = MOVE_FUTURE_SIGHT; gen = GEN_5; atSelection = FALSE; }
    PARAMETRIZE { move = MOVE_FUTURE_SIGHT; gen = GEN_6; atSelection = TRUE; }
    PARAMETRIZE { move = MOVE_DOOM_DESIRE;  gen = GEN_9; atSelection = TRUE; }
    PARAMETRIZE { move = MOVE_DOOM_DESIRE;  gen = GEN_9; atSelection = FALSE; }

    GIVEN {
        WITH_CONFIG(B_UPDATED_MOVE_DATA, gen);
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN {
            if (atSelection)
                MOVE(opponentRight, MOVE_FOLLOW_ME);
            MOVE(playerLeft, move, target: opponentLeft);
        }
        TURN {}
        TURN {
            if (!atSelection)
                MOVE(opponentRight, MOVE_FOLLOW_ME);
        }
    } SCENE {
        if (atSelection)
            ANIMATION(ANIM_TYPE_MOVE, MOVE_FOLLOW_ME, opponentRight);
        ANIMATION(ANIM_TYPE_MOVE, move, playerLeft);
        if (!atSelection)
            ANIMATION(ANIM_TYPE_MOVE, MOVE_FOLLOW_ME, opponentRight);
        HP_BAR(gen < GEN_6 && atSelection ? opponentRight : opponentLeft);
    }
}

DOUBLE_BATTLE_TEST("Follow Me takes priority over Lightning Rod and Storm Drain")
{
    enum Move move;
    enum Ability ability;
    PARAMETRIZE { move = MOVE_THUNDER_SHOCK; ability = ABILITY_LIGHTNING_ROD; }
    PARAMETRIZE { move = MOVE_WATER_GUN; ability = ABILITY_STORM_DRAIN; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(ability == ABILITY_LIGHTNING_ROD ? SPECIES_RAICHU : SPECIES_GASTRODON_EAST) { Ability(ability); }
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(opponentRight, MOVE_FOLLOW_ME); MOVE(playerLeft, move, target: opponentLeft); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FOLLOW_ME, opponentRight);
        NOT ABILITY_POPUP(opponentLeft, ability);
        ANIMATION(ANIM_TYPE_MOVE, move, playerLeft);
        HP_BAR(opponentRight);
    }
}

DOUBLE_BATTLE_TEST("The first eligible Follow Me user takes precedence over a later user")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(4); }
        PLAYER(SPECIES_WYNAUT) { Speed(3); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(2); }
        OPPONENT(SPECIES_WYNAUT) { Speed(1); }
    } WHEN {
        TURN {
            MOVE(opponentLeft, MOVE_FOLLOW_ME);
            MOVE(opponentRight, MOVE_FOLLOW_ME);
            MOVE(playerLeft, MOVE_SCRATCH, target: opponentRight);
        }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FOLLOW_ME, opponentLeft);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FOLLOW_ME, opponentRight);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, playerLeft);
        HP_BAR(opponentLeft);
        NOT HP_BAR(opponentRight);
    }
}

DOUBLE_BATTLE_TEST("Sky Drop bypasses Follow Me and disables redirection while the user is airborne")
{
    bool32 liftRedirector;
    PARAMETRIZE { liftRedirector = FALSE; }
    PARAMETRIZE { liftRedirector = TRUE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(4); }
        PLAYER(SPECIES_WYNAUT) { Speed(3); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(2); }
        OPPONENT(SPECIES_WYNAUT) { Speed(1); }
    } WHEN {
        TURN {
            MOVE(opponentRight, MOVE_FOLLOW_ME);
            MOVE(playerLeft, MOVE_SKY_DROP, target: liftRedirector ? opponentRight : opponentLeft);
            MOVE(playerRight, MOVE_SCRATCH, target: opponentLeft);
        }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FOLLOW_ME, opponentRight);
        if (liftRedirector)
            MESSAGE("Wobbuffet took the opposing Wynaut into the sky!");
        else
            MESSAGE("Wobbuffet took the opposing Wobbuffet into the sky!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, playerRight);
        HP_BAR(liftRedirector ? opponentLeft : opponentRight);
    }
}

DOUBLE_BATTLE_TEST("A replacement coming in after Eject Button does not inherit Follow Me")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(4); }
        PLAYER(SPECIES_WYNAUT) { Speed(3); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(2); }
        OPPONENT(SPECIES_WYNAUT) { Speed(1); Item(ITEM_EJECT_BUTTON); }
        OPPONENT(SPECIES_CHANSEY) { Speed(5); }
    } WHEN {
        TURN {
            MOVE(opponentRight, MOVE_FOLLOW_ME);
            MOVE(playerLeft, MOVE_SCRATCH, target: opponentLeft);
            SEND_OUT(opponentRight, 2);
            MOVE(playerRight, MOVE_POUND, target: opponentLeft);
        }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, playerLeft);
        HP_BAR(opponentRight);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_POUND, playerRight);
        HP_BAR(opponentLeft);
    } THEN {
        EXPECT_EQ(opponentRight->species, SPECIES_CHANSEY);
        EXPECT_EQ(opponentRight->hp, opponentRight->maxHP);
    }
}

DOUBLE_BATTLE_TEST("A second Follow Me user draws attacks after the first is lifted by Sky Drop")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(4); }
        PLAYER(SPECIES_WYNAUT) { Speed(3); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(2); }
        OPPONENT(SPECIES_WYNAUT) { Speed(1); }
    } WHEN {
        TURN {
            MOVE(opponentLeft, MOVE_FOLLOW_ME);
            MOVE(opponentRight, MOVE_FOLLOW_ME);
            MOVE(playerLeft, MOVE_SKY_DROP, target: opponentLeft);
            MOVE(playerRight, MOVE_SCRATCH, target: opponentLeft);
        }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FOLLOW_ME, opponentLeft);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FOLLOW_ME, opponentRight);
        MESSAGE("Wobbuffet took the opposing Wobbuffet into the sky!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, playerRight);
        HP_BAR(opponentRight);
    }
}

DOUBLE_BATTLE_TEST("Rage Powder and Follow Me choose the first eligible user for each attacker")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(4); }
        PLAYER(SPECIES_ODDISH) { Speed(3); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(2); }
        OPPONENT(SPECIES_WYNAUT) { Speed(1); }
    } WHEN {
        TURN {
            MOVE(opponentLeft, MOVE_RAGE_POWDER);
            MOVE(opponentRight, MOVE_FOLLOW_ME);
            MOVE(playerLeft, MOVE_SCRATCH, target: opponentRight);
            MOVE(playerRight, MOVE_POUND, target: opponentLeft);
        }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_RAGE_POWDER, opponentLeft);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FOLLOW_ME, opponentRight);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, playerLeft);
        HP_BAR(opponentLeft);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_POUND, playerRight);
        HP_BAR(opponentRight);
    }
}

DOUBLE_BATTLE_TEST("A Power Herb skips the charge and allows Follow Me to redirect immediately")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Item(ITEM_POWER_HERB); }
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(opponentRight, MOVE_FOLLOW_ME); MOVE(playerLeft, MOVE_SOLAR_BEAM, target: opponentLeft); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FOLLOW_ME, opponentRight);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SOLAR_BEAM, playerLeft);
        HP_BAR(opponentRight);
    } THEN {
        EXPECT_EQ(playerLeft->item, ITEM_NONE);
    }
}

DOUBLE_BATTLE_TEST("Storm Drain can draw an attack from a Pokémon immune to Rage Powder")
{
    GIVEN {
        PLAYER(SPECIES_ODDISH);
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_GASTRODON_EAST) { Ability(ABILITY_STORM_DRAIN); }
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(opponentRight, MOVE_RAGE_POWDER); MOVE(playerLeft, MOVE_WATER_GUN, target: opponentRight); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_RAGE_POWDER, opponentRight);
        ABILITY_POPUP(opponentLeft, ABILITY_STORM_DRAIN);
        NOT HP_BAR(opponentRight);
    } THEN {
        EXPECT_EQ(opponentLeft->statStages[STAT_SPATK], DEFAULT_STAT_STAGE + 1);
    }
}

DOUBLE_BATTLE_TEST("Follow Me draws attacks that normally choose a random opponent")
{
    enum Move move;
    PARAMETRIZE { move = MOVE_THRASH; }
    PARAMETRIZE { move = MOVE_OUTRAGE; }
    PARAMETRIZE { move = MOVE_PETAL_DANCE; }
    PARAMETRIZE { move = MOVE_UPROAR; }
    PARAMETRIZE { move = MOVE_RAGING_FURY; }

    GIVEN {
        ASSUME(GetMoveTarget(move) == TARGET_RANDOM);
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN {
            MOVE(opponentRight, MOVE_FOLLOW_ME);
            MOVE(playerLeft, move, target: opponentLeft, WITH_RNG(RNG_RANDOM_TARGET, 0));
        }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FOLLOW_ME, opponentRight);
        ANIMATION(ANIM_TYPE_MOVE, move, playerLeft);
        HP_BAR(opponentRight);
    }
}

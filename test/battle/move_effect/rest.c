#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_REST) == EFFECT_REST);
}

SINGLE_BATTLE_TEST("Rest causes the user to fall asleep and restores HP to full")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { HP(1); MaxHP(300); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_REST); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_REST, player);
    } THEN {
        EXPECT(player->status1 & STATUS1_SLEEP);
        EXPECT_EQ(player->hp, player->maxHP);
    }
}

SINGLE_BATTLE_TEST("Rest fails if the user is at full HP")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { HP(300); MaxHP(300); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_REST); }
    } SCENE {
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_REST, player);
    } THEN {
        EXPECT(!(player->status1 & STATUS1_SLEEP));
    }
}

SINGLE_BATTLE_TEST("Rest fails if the user is protected by Leaf Guard")
{
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_SUNNY_DAY) == EFFECT_WEATHER);
        ASSUME(GetMoveWeatherType(MOVE_SUNNY_DAY) == BATTLE_WEATHER_SUN);
        ASSUME(B_LEAF_GUARD_PREVENTS_REST >= GEN_5);
        PLAYER(SPECIES_CHIKORITA) { Ability(ABILITY_LEAF_GUARD); HP(1); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, MOVE_SUNNY_DAY); MOVE(player, MOVE_REST); }
    } SCENE {
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_REST, player);
    } THEN {
        EXPECT(!(player->status1 & STATUS1_SLEEP));
    }
}

SINGLE_BATTLE_TEST("Rest fails if the user is protected by Shields Down")
{
    GIVEN {
        PLAYER(SPECIES_MINIOR_METEOR) { Ability(ABILITY_SHIELDS_DOWN); HP(299); MaxHP(300); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_REST); }
    } SCENE {
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_REST, player);
    } THEN {
        EXPECT(!(player->status1 & STATUS1_SLEEP));
    }
}

SINGLE_BATTLE_TEST("Rest fails if the user is protected by Electric/Misty Terrain")
{
    enum Move move;
    PARAMETRIZE { move = MOVE_ELECTRIC_TERRAIN; }
    PARAMETRIZE { move = MOVE_MISTY_TERRAIN; }
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_ELECTRIC_TERRAIN) == EFFECT_ELECTRIC_TERRAIN);
        ASSUME(GetMoveEffect(MOVE_MISTY_TERRAIN) == EFFECT_MISTY_TERRAIN);
        ASSUME(GetSpeciesType(SPECIES_WYNAUT, 0) != TYPE_FLYING && GetSpeciesType(SPECIES_WYNAUT, 1) != TYPE_FLYING);
        PLAYER(SPECIES_WYNAUT) { HP(1); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, move); MOVE(player, MOVE_REST); }
    } SCENE {
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_REST, player);
    } THEN {
        EXPECT(!(player->status1 & STATUS1_SLEEP));
    }
}

SINGLE_BATTLE_TEST("Rest fails if the user is protected by Sweet Veil")
{
    GIVEN {
        PLAYER(SPECIES_BOUNSWEET) { Ability(ABILITY_SWEET_VEIL); HP(1); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_REST); }
    } SCENE {
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_REST, player);
    } THEN {
        EXPECT(!(player->status1 & STATUS1_SLEEP));
    }
}

DOUBLE_BATTLE_TEST("Rest fails if the user is protected by ally's Sweet Veil")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { HP(1); }
        PLAYER(SPECIES_BOUNSWEET) { Ability(ABILITY_SWEET_VEIL); }
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(playerLeft, MOVE_REST); }
    } SCENE {
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_REST, playerLeft);
    } THEN {
        EXPECT(!(playerLeft->status1 & STATUS1_SLEEP));
    }
}

SINGLE_BATTLE_TEST("Rest doesn't fail if the user is protected by Safeguard")
{
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_SAFEGUARD) == EFFECT_SAFEGUARD);
        PLAYER(SPECIES_WOBBUFFET) { HP(1); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_SAFEGUARD); }
        TURN { MOVE(player, MOVE_REST); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_REST, player);
    } THEN {
        EXPECT(player->status1 & STATUS1_SLEEP);
    }
}

DOUBLE_BATTLE_TEST("Rest doesn't fail if the user is protected by Flower Veil")
{
    GIVEN {
        ASSUME(GetSpeciesType(SPECIES_CHIKORITA, 0) == TYPE_GRASS || GetSpeciesType(SPECIES_CHIKORITA, 1) == TYPE_GRASS);
        PLAYER(SPECIES_CHIKORITA) { HP(1); }
        PLAYER(SPECIES_FLORGES) { Ability(ABILITY_FLOWER_VEIL); }
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(playerLeft, MOVE_REST); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_REST, playerLeft);
    } THEN {
        EXPECT(playerLeft->status1 & STATUS1_SLEEP);
    }
}

SINGLE_BATTLE_TEST("Rest fails and shows its user's own ability when that ability prevents sleep")
{
    enum Species species;
    enum Ability ability;
    PARAMETRIZE { species = SPECIES_HYPNO;    ability = ABILITY_INSOMNIA; }
    PARAMETRIZE { species = SPECIES_PRIMEAPE; ability = ABILITY_VITAL_SPIRIT; }
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(species) { Ability(ability); HP(1); }
    } WHEN {
        TURN { MOVE(opponent, MOVE_REST); }
    } SCENE {
        ABILITY_POPUP(opponent, ability);
    } THEN {
        EXPECT_EQ(opponent->hp, 1);
        EXPECT_EQ(opponent->status1, STATUS1_NONE);
    }
}

SINGLE_BATTLE_TEST("Rest replaces an existing status and the user wakes up after missing two turns")
{
    u32 status;

    PARAMETRIZE { status = STATUS1_NONE; }
    PARAMETRIZE { status = STATUS1_POISON; }
    PARAMETRIZE { status = STATUS1_TOXIC_POISON; }
    PARAMETRIZE { status = STATUS1_BURN; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { HP(1); MaxHP(100); Status1(status); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_REST); }
        TURN { MOVE(player, MOVE_CELEBRATE); }
        TURN { MOVE(player, MOVE_CELEBRATE); }
        TURN { MOVE(player, MOVE_CELEBRATE); }
    } SCENE {
        // Turn 1
        MESSAGE("Wobbuffet slept and restored its HP!");
        STATUS_ICON(player, sleep: TRUE);
        HP_BAR(player, hp: 100);
        // Turns 2 and 3
        NONE_OF {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, player);
            HP_BAR(player);
        }
        MESSAGE("Wobbuffet is fast asleep.");
        MESSAGE("Wobbuffet is fast asleep.");
        // Turn 4
        MESSAGE("Wobbuffet woke up!");
        STATUS_ICON(player, none: TRUE);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, player);
    } THEN {
        EXPECT_EQ(player->status1, STATUS1_NONE);
        EXPECT_EQ(player->hp, 100);
    }
}

SINGLE_BATTLE_TEST("Rest fails if Insomnia or Vital Spirit keeps the user awake")
{
    enum Species species;
    enum Ability ability;
    bool32 works;

    PARAMETRIZE { species = SPECIES_HOOTHOOT; ability = ABILITY_INSOMNIA;     works = FALSE; }
    PARAMETRIZE { species = SPECIES_HOOTHOOT; ability = ABILITY_KEEN_EYE;     works = TRUE; }
    PARAMETRIZE { species = SPECIES_MANKEY;   ability = ABILITY_VITAL_SPIRIT; works = FALSE; }
    PARAMETRIZE { species = SPECIES_MANKEY;   ability = ABILITY_ANGER_POINT;  works = TRUE; }

    GIVEN {
        PLAYER(species) { Ability(ability); HP(1); MaxHP(100); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_REST); }
    } SCENE {
        if (works) {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_REST, player);
        } else {
            NONE_OF {
                ANIMATION(ANIM_TYPE_MOVE, MOVE_REST, player);
                STATUS_ICON(player, sleep: TRUE);
            }
        }
    } THEN {
        EXPECT_EQ(player->hp, works ? 100 : 1);
        EXPECT_EQ((player->status1 & STATUS1_SLEEP) != 0, works);
    }
}

SINGLE_BATTLE_TEST("Rest fails while an Uproar is in progress")
{
    enum Move move;

    PARAMETRIZE { move = MOVE_UPROAR; }
    PARAMETRIZE { move = MOVE_HYPER_VOICE; }

    GIVEN {
        ASSUME(MoveHasAdditionalEffectSelf(MOVE_UPROAR, MOVE_EFFECT_UPROAR));
        PLAYER(SPECIES_WOBBUFFET) { HP(300); MaxHP(400); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, move); MOVE(player, MOVE_REST); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, opponent);
        if (move == MOVE_UPROAR)
            NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_REST, player);
        else
            ANIMATION(ANIM_TYPE_MOVE, MOVE_REST, player);
    } THEN {
        if (move == MOVE_UPROAR)
            EXPECT_EQ(player->status1, STATUS1_NONE);
        else
            EXPECT(player->status1 & STATUS1_SLEEP);
    }
}

SINGLE_BATTLE_TEST("Rest fails if called by Sleep Talk because the user is already asleep")
{
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_SLEEP_TALK) == EFFECT_SLEEP_TALK);
        PLAYER(SPECIES_WOBBUFFET) { HP(1); MaxHP(100); Status1(STATUS1_SLEEP_TURN(3)); Moves(MOVE_SLEEP_TALK, MOVE_REST); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_SLEEP_TALK); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SLEEP_TALK, player);
        MESSAGE("Wobbuffet is already asleep!");
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_REST, player);
    } THEN {
        EXPECT_EQ(player->hp, 1);
    }
}

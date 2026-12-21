#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_FISSURE) == EFFECT_OHKO);
}

SINGLE_BATTLE_TEST("OHKO moves can hit semi-invulnerable mons when the user has No-Guard")
{
    GIVEN {
        ASSUME(GetItemHoldEffect(ITEM_FOCUS_SASH) == HOLD_EFFECT_FOCUS_SASH);
        PLAYER(SPECIES_MACHAMP) { Ability(ABILITY_NO_GUARD); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, MOVE_FLY); }
        TURN { MOVE(player, MOVE_FISSURE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FISSURE, player);
        HP_BAR(opponent, hp: 0);
    }
}

SINGLE_BATTLE_TEST("OHKO moves can not hit semi-invulnerable")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, MOVE_FLY); MOVE(player, MOVE_FISSURE); }
    } SCENE {
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_FISSURE, player);
    }
}

SINGLE_BATTLE_TEST("OHKO moves can can be endured by Focus Sash")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET) { Item(ITEM_FOCUS_SASH); }
    } WHEN {
        TURN { MOVE(player, MOVE_FISSURE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FISSURE, player);
        HP_BAR(opponent, hp: 1);
        MESSAGE("The opposing Wobbuffet hung on using its Focus Sash!");
    }
}

SINGLE_BATTLE_TEST("OHKO moves can can be endured by Sturdy")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_GEODUDE) { Ability(ABILITY_STURDY); }
    } WHEN {
        TURN { MOVE(player, MOVE_FISSURE); }
    } SCENE {
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_FISSURE, player);
        ABILITY_POPUP(opponent, ABILITY_STURDY);
    }
}

SINGLE_BATTLE_TEST("OHKO moves always fails if the target has a higher level than the user")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Level(1); }
        OPPONENT(SPECIES_WOBBUFFET) { Level(2); }
    } WHEN {
        TURN { MOVE(player, MOVE_FISSURE); }
    } SCENE {
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_FISSURE, player);
    }
}

SINGLE_BATTLE_TEST("OHKO moves fail by level before checking Sturdy")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Level(1); }
        OPPONENT(SPECIES_GEODUDE) { Level(2); Ability(ABILITY_STURDY); }
    } WHEN {
        TURN { MOVE(player, MOVE_FISSURE); }
    } SCENE {
        NONE_OF {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_FISSURE, player);
            ABILITY_POPUP(opponent, ABILITY_STURDY);
        }
    }
}

SINGLE_BATTLE_TEST("OHKO moves fail if target protects")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, MOVE_PROTECT); MOVE(player, MOVE_FISSURE); }
    } SCENE {
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_FISSURE, player);
    }
}

SINGLE_BATTLE_TEST("Sheer Cold can hit semi-invulnerable mons when the user has No-Guard")
{
    GIVEN {
        ASSUME(GetItemHoldEffect(ITEM_FOCUS_SASH) == HOLD_EFFECT_FOCUS_SASH);
        PLAYER(SPECIES_WOBBUFFET) { Ability(ABILITY_NO_GUARD); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, MOVE_FLY); }
        TURN { MOVE(player, MOVE_SHEER_COLD); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SHEER_COLD, player);
        HP_BAR(opponent, hp: 0);
    }
}

SINGLE_BATTLE_TEST("Sheer Cold can be endured by Focus Sash")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET) { Item(ITEM_FOCUS_SASH); }
    } WHEN {
        TURN { MOVE(player, MOVE_SHEER_COLD); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SHEER_COLD, player);
        HP_BAR(opponent, hp: 1);
        MESSAGE("The opposing Wobbuffet hung on using its Focus Sash!");
    }
}

SINGLE_BATTLE_TEST("Sheer Cold can be endured by Sturdy")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_GEODUDE) { Ability(ABILITY_STURDY); }
    } WHEN {
        TURN { MOVE(player, MOVE_SHEER_COLD); }
    } SCENE {
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_SHEER_COLD, player);
        ABILITY_POPUP(opponent, ABILITY_STURDY);
    }
}

SINGLE_BATTLE_TEST("Sheer Cold doesn't affect Ice-type Pokémon (Gen3-6)")
{
    GIVEN {
        WITH_CONFIG(B_SHEER_COLD_IMMUNITY, GEN_6);
        ASSUME(GetSpeciesType(SPECIES_GLALIE, 0) == TYPE_ICE);
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_GLALIE);
    } WHEN {
        TURN { MOVE(player, MOVE_SHEER_COLD); }
    } SCENE {
        NOT MESSAGE("It doesn't affect the opposing Glalie…");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SHEER_COLD, player);
        HP_BAR(opponent, hp: 0);
    }
}

SINGLE_BATTLE_TEST("Sheer Cold doesn't affect Ice-type Pokémon (Gen7+)")
{
    GIVEN {
        WITH_CONFIG(B_SHEER_COLD_IMMUNITY, GEN_7);
        ASSUME(GetSpeciesType(SPECIES_GLALIE, 0) == TYPE_ICE);
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_GLALIE);
    } WHEN {
        TURN { MOVE(player, MOVE_SHEER_COLD); }
    } SCENE {
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_SHEER_COLD, player);
        MESSAGE("It doesn't affect the opposing Glalie…");
    }
}

SINGLE_BATTLE_TEST("One-hit KO moves remove all remaining HP regardless of Attack and Defense")
{
    enum Move move;
    PARAMETRIZE { move = MOVE_HORN_DRILL; }
    PARAMETRIZE { move = MOVE_GUILLOTINE; }
    PARAMETRIZE { move = MOVE_SHEER_COLD; }
    PARAMETRIZE { move = MOVE_FISSURE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Attack(1); SpAttack(1); }
        OPPONENT(SPECIES_WOBBUFFET) { HP(800); MaxHP(999); Defense(500); SpDefense(500); }
    } WHEN {
        TURN { MOVE(player, move, WITH_RNG(RNG_ACCURACY, TRUE)); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, player);
        HP_BAR(opponent, damage: 800);
        MESSAGE("It's a one-hit KO!");
    }
}

SINGLE_BATTLE_TEST("One-hit KO accuracy gains one point per level, ignoring Gravity, Wide Lens and Compound Eyes")
{
    u32 level;
    bool32 boosts;
    PARAMETRIZE { level = 50; boosts = FALSE; }
    PARAMETRIZE { level = 51; boosts = FALSE; }
    PARAMETRIZE { level = 65; boosts = FALSE; }
    PARAMETRIZE { level = 50; boosts = TRUE; }
    PARAMETRIZE { level = 65; boosts = TRUE; }

    PASSES_RANDOMLY(30 + level - 50, 100, RNG_ACCURACY);
    GIVEN {
        ASSUME(GetMoveAccuracy(MOVE_FISSURE) == 30);
        PLAYER(SPECIES_BUTTERFREE) {
            Level(level);
            Ability(boosts ? ABILITY_COMPOUND_EYES : ABILITY_TINTED_LENS);
            if (boosts) Item(ITEM_WIDE_LENS);
        }
        OPPONENT(SPECIES_WOBBUFFET) { Level(50); }
    } WHEN {
        if (boosts)
            TURN { MOVE(player, MOVE_GRAVITY); }
        TURN { MOVE(player, MOVE_FISSURE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FISSURE, player);
        HP_BAR(opponent, hp: 0);
    }
}

SINGLE_BATTLE_TEST("Sheer Cold loses ten accuracy points for non-Ice users from Gen 7")
{
    enum Species species;
    PARAMETRIZE { species = SPECIES_GLALIE; }
    PARAMETRIZE { species = SPECIES_WOBBUFFET; }

    PASSES_RANDOMLY(species == SPECIES_GLALIE ? 30 : 20, 100, RNG_ACCURACY);
    GIVEN {
        ASSUME(B_SHEER_COLD_ACC >= GEN_7);
        PLAYER(species) { Level(50); }
        OPPONENT(SPECIES_WOBBUFFET) { Level(50); }
    } WHEN {
        TURN { MOVE(player, MOVE_SHEER_COLD); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SHEER_COLD, player);
        HP_BAR(opponent, hp: 0);
    }
}

SINGLE_BATTLE_TEST("From Gen 4, a one-hit KO move breaks a Substitute with more HP than its owner")
{
    u32 gen;
    PARAMETRIZE { gen = GEN_3; }
    PARAMETRIZE { gen = GEN_4; }

    GIVEN {
        WITH_CONFIG(B_UPDATED_MOVE_DATA, gen);
        PLAYER(SPECIES_WOBBUFFET) { Speed(1); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(2); HP(26); MaxHP(100); }
    } WHEN {
        TURN { MOVE(opponent, MOVE_SUBSTITUTE); MOVE(player, MOVE_FISSURE); }
    } SCENE {
        HP_BAR(opponent, damage: 25);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FISSURE, player);
        SUB_HIT(opponent);
        if (gen >= GEN_4)
            MESSAGE("The opposing Wobbuffet's substitute faded!");
        NOT MESSAGE("It's a one-hit KO!");
    } THEN {
        EXPECT_EQ(opponent->hp, 1);
        EXPECT(opponent->volatiles.substituteHP == (gen == GEN_3 ? 24 : 0));
    }
}

SINGLE_BATTLE_TEST("Fissure plays the type effectiveness sound without showing effectiveness text")
{
    enum Species species;
    PARAMETRIZE { species = SPECIES_PIKACHU; }
    PARAMETRIZE { species = SPECIES_CHIKORITA; }
    PARAMETRIZE { species = SPECIES_WOBBUFFET; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Item(ITEM_GROUND_GEM); }
        OPPONENT(species) { HP(100); MaxHP(150); }
    } WHEN {
        TURN { MOVE(player, MOVE_FISSURE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FISSURE, player);
        if (species == SPECIES_PIKACHU)
            EFFECTIVENESS_SE(opponent, SE_SUPER_EFFECTIVE);
        else if (species == SPECIES_CHIKORITA)
            EFFECTIVENESS_SE(opponent, SE_NOT_EFFECTIVE);
        else
            EFFECTIVENESS_SE(opponent, SE_EFFECTIVE);
        HP_BAR(opponent, damage: 100);
        NONE_OF {
            MESSAGE("It's super effective!");
            MESSAGE("It's not very effective...");
        }
        MESSAGE("It's a one-hit KO!");
    } THEN {
        EXPECT_EQ(player->item, ITEM_GROUND_GEM);
    }
}

SINGLE_BATTLE_TEST("Fissure does not announce a knockout for Endure or a Focus Sash")
{
    bool32 endure;
    PARAMETRIZE { endure = TRUE; }
    PARAMETRIZE { endure = FALSE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_PIKACHU) { HP(120); MaxHP(120); Item(endure ? ITEM_NONE : ITEM_FOCUS_SASH); }
    } WHEN {
        TURN {
            if (endure)
                MOVE(opponent, MOVE_ENDURE);
            MOVE(player, MOVE_FISSURE);
        }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FISSURE, player);
        HP_BAR(opponent, damage: 119);
        NONE_OF {
            MESSAGE("It's super effective!");
            MESSAGE("It's a one-hit KO!");
        }
    } THEN {
        EXPECT_EQ(opponent->hp, 1);
    }
}

DOUBLE_BATTLE_TEST("A one-hit KO redirected by Follow Me is announced once and not again for the next attack")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(3); }
        PLAYER(SPECIES_WOBBUFFET) { Speed(2); }
        OPPONENT(SPECIES_WYNAUT) { Speed(5); }
        OPPONENT(SPECIES_WYNAUT) { Speed(1); }
        OPPONENT(SPECIES_WYNAUT) { Speed(4); }
    } WHEN {
        TURN { MOVE(opponentLeft, MOVE_FOLLOW_ME); MOVE(playerLeft, MOVE_FISSURE, target: opponentRight, hit: TRUE);
               MOVE(playerRight, MOVE_POUND, target: opponentRight); SEND_OUT(opponentLeft, 2); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FISSURE, playerLeft);
        HP_BAR(opponentLeft, hp: 0);
        MESSAGE("It's a one-hit KO!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_POUND, playerRight);
        HP_BAR(opponentRight);
        NOT MESSAGE("It's a one-hit KO!");
    }
}

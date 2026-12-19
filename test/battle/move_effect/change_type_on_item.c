#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_TECHNO_BLAST) == EFFECT_CHANGE_TYPE_ON_ITEM);
    ASSUME(GetMoveEffectArg_HoldEffect(MOVE_TECHNO_BLAST) == HOLD_EFFECT_DRIVE);
}

SINGLE_BATTLE_TEST("Techno Blast changes type depending on the drive the user holds")
{
    u16 species;
    enum Item item;

    PARAMETRIZE { species = SPECIES_CHARIZARD; item = ITEM_DOUSE_DRIVE; }
    PARAMETRIZE { species = SPECIES_BLASTOISE; item = ITEM_SHOCK_DRIVE; }
    PARAMETRIZE { species = SPECIES_VENUSAUR; item = ITEM_BURN_DRIVE; }
    PARAMETRIZE { species = SPECIES_DRATINI; item = ITEM_CHILL_DRIVE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Item(item); }
        OPPONENT(species);
    } WHEN {
        TURN { MOVE(player, MOVE_TECHNO_BLAST); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_TECHNO_BLAST, player);
        HP_BAR(opponent);
        MESSAGE("It's super effective!");
    }
}

SINGLE_BATTLE_TEST("Judgment and Multi-Attack use the type of each matching Plate and Memory")
{
    static const struct {
        enum Type type;
        enum Item plate;
        enum Item memory;
    } items[] = {
        { TYPE_FIRE,     ITEM_FLAME_PLATE,   ITEM_FIRE_MEMORY },
        { TYPE_WATER,    ITEM_SPLASH_PLATE,  ITEM_WATER_MEMORY },
        { TYPE_ELECTRIC, ITEM_ZAP_PLATE,     ITEM_ELECTRIC_MEMORY },
        { TYPE_GRASS,    ITEM_MEADOW_PLATE,  ITEM_GRASS_MEMORY },
        { TYPE_ICE,      ITEM_ICICLE_PLATE,  ITEM_ICE_MEMORY },
        { TYPE_FIGHTING, ITEM_FIST_PLATE,    ITEM_FIGHTING_MEMORY },
        { TYPE_POISON,   ITEM_TOXIC_PLATE,   ITEM_POISON_MEMORY },
        { TYPE_GROUND,   ITEM_EARTH_PLATE,   ITEM_GROUND_MEMORY },
        { TYPE_FLYING,   ITEM_SKY_PLATE,     ITEM_FLYING_MEMORY },
        { TYPE_PSYCHIC,  ITEM_MIND_PLATE,    ITEM_PSYCHIC_MEMORY },
        { TYPE_BUG,      ITEM_INSECT_PLATE,  ITEM_BUG_MEMORY },
        { TYPE_ROCK,     ITEM_STONE_PLATE,   ITEM_ROCK_MEMORY },
        { TYPE_GHOST,    ITEM_SPOOKY_PLATE,  ITEM_GHOST_MEMORY },
        { TYPE_DRAGON,   ITEM_DRACO_PLATE,   ITEM_DRAGON_MEMORY },
        { TYPE_DARK,     ITEM_DREAD_PLATE,   ITEM_DARK_MEMORY },
        { TYPE_STEEL,    ITEM_IRON_PLATE,    ITEM_STEEL_MEMORY },
        { TYPE_FAIRY,    ITEM_PIXIE_PLATE,   ITEM_FAIRY_MEMORY },
    };
    enum Move move = MOVE_NONE;
    enum Item item = ITEM_NONE;
    enum Type type = TYPE_MYSTERY;
    for (u32 j = 0; j < ARRAY_COUNT(items); j++) {
        PARAMETRIZE { move = MOVE_JUDGMENT; item = items[j].plate; type = items[j].type; }
        PARAMETRIZE { move = MOVE_MULTI_ATTACK; item = items[j].memory; type = items[j].type; }
    }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Item(item); }
        OPPONENT(SPECIES_MEW);
    } WHEN {
        TURN { MOVE(player, move); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, player);
        HP_BAR(opponent);
    } THEN {
        EXPECT_EQ(gLastUsedMoveType[B_BATTLER_0], type);
        EXPECT_EQ(player->item, item);
    }
}

SINGLE_BATTLE_TEST("An item of the wrong kind leaves Judgment, Multi-Attack and Techno Blast Normal")
{
    enum Move move;
    enum Item item;
    PARAMETRIZE { move = MOVE_JUDGMENT; item = ITEM_FIRE_MEMORY; }
    PARAMETRIZE { move = MOVE_JUDGMENT; item = ITEM_BURN_DRIVE; }
    PARAMETRIZE { move = MOVE_MULTI_ATTACK; item = ITEM_FLAME_PLATE; }
    PARAMETRIZE { move = MOVE_MULTI_ATTACK; item = ITEM_BURN_DRIVE; }
    PARAMETRIZE { move = MOVE_TECHNO_BLAST; item = ITEM_FIRE_MEMORY; }
    PARAMETRIZE { move = MOVE_TECHNO_BLAST; item = ITEM_FLAME_PLATE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Item(item); }
        OPPONENT(SPECIES_GASTLY);
    } WHEN {
        TURN { MOVE(player, move); }
    } SCENE {
        MESSAGE("It doesn't affect the opposing Gastly…");
        NOT HP_BAR(opponent);
    } THEN {
        EXPECT_EQ(gLastUsedMoveType[B_BATTLER_0], TYPE_NORMAL);
    }
}

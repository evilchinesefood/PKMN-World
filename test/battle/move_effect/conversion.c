#include "global.h"
#include "test/battle.h"

TO_DO_BATTLE_TEST("Conversion changes the user's types to the target's current types (Gen 1)");

SINGLE_BATTLE_TEST("(TERA) Conversion fails if used by a Terastallized Pokemon")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { TeraType(TYPE_PSYCHIC); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_CONVERSION, gimmick: GIMMICK_TERA); }
    } SCENE {
        MESSAGE("Wobbuffet used Conversion!");
        MESSAGE("But it failed!");
    }
}

SINGLE_BATTLE_TEST("Conversion reads the first move's type even with no PP or when disabled")
{
    enum Move first;
    bool32 disabled;
    PARAMETRIZE { first = MOVE_WATER_GUN; disabled = FALSE; }
    PARAMETRIZE { first = MOVE_WATER_GUN; disabled = TRUE; }
    PARAMETRIZE { first = MOVE_CONVERSION; disabled = FALSE; }

    GIVEN {
        WITH_CONFIG(B_UPDATED_CONVERSION, GEN_6);
        PLAYER(SPECIES_WOBBUFFET) {
            if (first == MOVE_CONVERSION)
                Moves(MOVE_CONVERSION, MOVE_WATER_GUN);
            else
                MovesWithPP({MOVE_WATER_GUN, disabled ? 10 : 0}, {MOVE_CONVERSION, 10});
        }
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        if (disabled)
            TURN { MOVE(player, MOVE_WATER_GUN); MOVE(opponent, MOVE_DISABLE); }
        TURN { MOVE(player, MOVE_CONVERSION); }
    } SCENE {
        if (disabled)
            MESSAGE("Wobbuffet's Water Gun was disabled!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_CONVERSION, player);
    } THEN {
        EXPECT_EQ(player->types[0], GetMoveType(first));
        EXPECT_EQ(player->types[1], GetMoveType(first));
        EXPECT_EQ(player->types[2], TYPE_MYSTERY);
    }
}

SINGLE_BATTLE_TEST("Before Gen 6 Conversion skips moves sharing a current type and fails without alternatives")
{
    u32 gen;
    enum Move last;
    PARAMETRIZE { gen = GEN_3; last = MOVE_WATER_GUN; }
    PARAMETRIZE { gen = GEN_5; last = MOVE_POUND; }
    PARAMETRIZE { gen = GEN_5; last = MOVE_EMBER; }
    PARAMETRIZE { gen = GEN_6; last = MOVE_EMBER; }

    GIVEN {
        WITH_CONFIG(B_UPDATED_CONVERSION, gen);
        PLAYER(SPECIES_PORYGON) { Moves(MOVE_SCRATCH, MOVE_CONVERSION, MOVE_SPLASH, last); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_CONVERSION); }
    } SCENE {
        MESSAGE("Porygon used Conversion!");
        if (gen >= GEN_6 || last == MOVE_POUND)
            MESSAGE("But it failed!");
        else
            ANIMATION(ANIM_TYPE_MOVE, MOVE_CONVERSION, player);
    } THEN {
        EXPECT_EQ(player->types[0], gen >= GEN_6 ? TYPE_NORMAL : GetMoveType(last));
        EXPECT_EQ(player->types[1], player->types[0]);
    }
}

SINGLE_BATTLE_TEST("Conversion can select a type from any eligible move slot before Gen 6")
{
    u32 slot = 0;
    for (u32 i = 0; i < MAX_MON_MOVES; i++)
        PARAMETRIZE { slot = i; }
    GIVEN {
        WITH_CONFIG(B_UPDATED_CONVERSION, GEN_5);
        PLAYER(SPECIES_PORYGON) {
            Moves(slot == 0 ? MOVE_WATER_GUN : MOVE_SCRATCH,
                  slot == 1 ? MOVE_WATER_GUN : MOVE_GROWL,
                  slot == 2 ? MOVE_WATER_GUN : MOVE_CONVERSION,
                  slot == 3 ? MOVE_WATER_GUN : slot == 2 ? MOVE_CONVERSION : MOVE_SPLASH);
        }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_CONVERSION); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_CONVERSION, player);
    } THEN {
        EXPECT_EQ(player->types[0], TYPE_WATER);
    }
}

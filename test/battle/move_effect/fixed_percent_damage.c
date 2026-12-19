#include "global.h"
#include "test/battle.h"

TO_DO_BATTLE_TEST("Super Fang is unaffected by type immunities (Gen 1)")

SINGLE_BATTLE_TEST("Super Fang halves current HP, rounding damage down with a minimum of one")
{
    u32 hp, damage;
    PARAMETRIZE { hp = 101; damage = 50; }
    PARAMETRIZE { hp = 100; damage = 50; }
    PARAMETRIZE { hp = 3; damage = 1; }
    PARAMETRIZE { hp = 2; damage = 1; }
    PARAMETRIZE { hp = 1; damage = 1; }

    GIVEN {
        ASSUME(GetMoveEffect(MOVE_SUPER_FANG) == EFFECT_FIXED_PERCENT_DAMAGE);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET) { MaxHP(200); HP(hp); }
    } WHEN {
        TURN { MOVE(player, MOVE_SUPER_FANG); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SUPER_FANG, player);
        HP_BAR(opponent, damage: damage);
        if (hp == 1)
            MESSAGE("The opposing Wobbuffet fainted!");
    }
}

SINGLE_BATTLE_TEST("Super Fang cannot hit a Ghost without identification")
{
    bool32 identified;
    PARAMETRIZE { identified = FALSE; }
    PARAMETRIZE { identified = TRUE; }

    GIVEN {
        ASSUME(GetMoveType(MOVE_SUPER_FANG) == TYPE_NORMAL);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_GASTLY) { HP(80); }
    } WHEN {
        if (identified)
            TURN { MOVE(player, MOVE_FORESIGHT); }
        TURN { MOVE(player, MOVE_SUPER_FANG); }
    } SCENE {
        if (identified)
            HP_BAR(opponent, hp: 40);
        else
            NOT HP_BAR(opponent);
    } THEN {
        EXPECT_EQ(opponent->hp, identified ? 40 : 80);
    }
}

SINGLE_BATTLE_TEST("Guardian of Alola uses the target's remaining HP after chip damage")
{
    GIVEN {
        PLAYER(SPECIES_TAPU_FINI) { Item(ITEM_TAPUNIUM_Z); }
        OPPONENT(SPECIES_WOBBUFFET) { MaxHP(400); HP(101); }
    } WHEN {
        TURN { MOVE(player, MOVE_NATURES_MADNESS, gimmick: GIMMICK_Z_MOVE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_GUARDIAN_OF_ALOLA, player);
        HP_BAR(opponent, damage: 75);
    } THEN {
        EXPECT_EQ(opponent->hp, 26);
    }
}

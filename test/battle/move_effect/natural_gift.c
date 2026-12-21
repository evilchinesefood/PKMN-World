#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Natural Gift removes berry if move fails due to an immunity")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Item(ITEM_PECHA_BERRY); }
        OPPONENT(SPECIES_PHANPY);
    } WHEN {
        TURN { MOVE(player, MOVE_NATURAL_GIFT); }
    } SCENE {
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_NATURAL_GIFT, player);
    } THEN {
        EXPECT(player->item == ITEM_NONE);
    }
}

SINGLE_BATTLE_TEST("Natural Gift does not remove berry if user is ejected out")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Item(ITEM_PECHA_BERRY); }
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET) { Item(ITEM_RED_CARD); }
    } WHEN {
        TURN { MOVE(player, MOVE_NATURAL_GIFT); }
        TURN { SWITCH(player, 0); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_NATURAL_GIFT, player);
        ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_HELD_ITEM_EFFECT, opponent);
    } THEN {
        EXPECT(player->item == ITEM_PECHA_BERRY);
    }
}

SINGLE_BATTLE_TEST("Natural Gift does not remove berry if user is unable to use a move")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Item(ITEM_PECHA_BERRY); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, MOVE_THUNDER_WAVE); MOVE(player, MOVE_NATURAL_GIFT, WITH_RNG(RNG_PARALYSIS, FALSE)); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_THUNDER_WAVE, opponent);
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_NATURAL_GIFT, player);
    } THEN {
        EXPECT(player->item == ITEM_PECHA_BERRY);
    }
}

SINGLE_BATTLE_TEST("Natural Gift removes the berry if user missed")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Item(ITEM_PECHA_BERRY); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, MOVE_SAND_ATTACK); MOVE(player, MOVE_NATURAL_GIFT, hit: FALSE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SAND_ATTACK, opponent);
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_NATURAL_GIFT, player);
    } THEN {
        EXPECT(player->item == ITEM_NONE);
    }
}

SINGLE_BATTLE_TEST("Natural Gift's type and power come from the Berry, which is used up")
{
    s16 damage[2];
    enum Item item;
    enum Species species;
    enum Move reference;
    u32 power;

    PARAMETRIZE { item = ITEM_CHERI_BERRY; species = SPECIES_TANGELA; reference = MOVE_FIRE_PUNCH; power = 80; }
    PARAMETRIZE { item = ITEM_CHERI_BERRY; species = SPECIES_MAGIKARP; reference = MOVE_FIRE_PUNCH; power = 80; }
    PARAMETRIZE { item = ITEM_LIECHI_BERRY; species = SPECIES_MAGIKARP; reference = MOVE_SEED_BOMB; power = 100; }

    GIVEN {
        ASSUME(GetMoveEffect(MOVE_NATURAL_GIFT) == EFFECT_NATURAL_GIFT);
        ASSUME(GetMoveCategory(reference) == DAMAGE_CATEGORY_PHYSICAL);
        PLAYER(SPECIES_WOBBUFFET) { Item(item); }
        OPPONENT(species) { HP(999); MaxHP(999); }
    } WHEN {
        TURN { MOVE(player, MOVE_NATURAL_GIFT); }
        TURN { MOVE(player, reference); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_NATURAL_GIFT, player);
        HP_BAR(opponent, captureDamage: &damage[0]);
        ANIMATION(ANIM_TYPE_MOVE, reference, player);
        HP_BAR(opponent, captureDamage: &damage[1]);
    } THEN {
        // The reference move has a fixed power, so the ratio gives the tested move's power
        EXPECT_MUL_EQ(damage[1], UQ_4_12(1.0) * power / GetMovePower(reference), damage[0]);
        EXPECT_EQ(player->item, ITEM_NONE);
    }
}

SINGLE_BATTLE_TEST("Natural Gift fails if the user is not holding a Berry")
{
    enum Item item;

    PARAMETRIZE { item = ITEM_NONE; }
    PARAMETRIZE { item = ITEM_LEFTOVERS; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Item(item); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_NATURAL_GIFT); }
    } SCENE {
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_NATURAL_GIFT, player);
        MESSAGE("But it failed!");
    } THEN {
        EXPECT_EQ(player->item, item);
    }
}

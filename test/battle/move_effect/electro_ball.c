#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Electro Ball uses each Speed ratio threshold including ties and the 150-power cap")
{
    u32 speed, power;
    PARAMETRIZE { speed = 99; power = 40; }
    PARAMETRIZE { speed = 100; power = 60; }
    PARAMETRIZE { speed = 199; power = 60; }
    PARAMETRIZE { speed = 200; power = 80; }
    PARAMETRIZE { speed = 299; power = 80; }
    PARAMETRIZE { speed = 300; power = 120; }
    PARAMETRIZE { speed = 399; power = 120; }
    PARAMETRIZE { speed = 400; power = 150; }
    PARAMETRIZE { speed = 500; power = 150; }
    GIVEN {
        // At level 100 with these stats and the maximum roll, damage is power + 2.
        PLAYER(SPECIES_WOBBUFFET) { Level(100); Speed(speed); SpAttack(250); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(100); SpDefense(210); }
    } WHEN {
        TURN { MOVE(player, MOVE_ELECTRO_BALL, WITH_RNG(RNG_DAMAGE_MODIFIER, 0)); }
    } SCENE {
        HP_BAR(opponent, damage: power + 2);
    }
}

SINGLE_BATTLE_TEST("Electro Ball accounts for paralysis, Quick Feet, Iron Ball and stat stages")
{
    u32 status = STATUS1_NONE, power;
    enum Item item = ITEM_NONE;
    enum Ability ability = ABILITY_PICKUP;
    bool32 lower = FALSE;
    PARAMETRIZE { power = 60; }
    PARAMETRIZE { item = ITEM_IRON_BALL; power = 80; }
    PARAMETRIZE { status = STATUS1_PARALYSIS; power = 80; }
    PARAMETRIZE { status = STATUS1_PARALYSIS; ability = ABILITY_QUICK_FEET; power = 40; }
    PARAMETRIZE { lower = TRUE; power = 80; }
    PARAMETRIZE { item = ITEM_IRON_BALL; lower = TRUE; power = 150; }
    GIVEN {
        WITH_CONFIG(B_PARALYSIS_SPEED, GEN_7);
        ASSUME_STAT_CHANGE(MOVE_SCARY_FACE, speed: -2);
        PLAYER(SPECIES_WOBBUFFET) { Level(100); Speed(110); SpAttack(250); }
        OPPONENT(SPECIES_TEDDIURSA) { Speed(100); SpDefense(210); Status1(status); Item(item); Ability(ability); }
    } WHEN {
        if (lower)
            TURN { MOVE(player, MOVE_SCARY_FACE); }
        TURN { MOVE(player, MOVE_ELECTRO_BALL, WITH_RNG(RNG_DAMAGE_MODIFIER, 0)); }
    } SCENE {
        HP_BAR(opponent, damage: power + 2);
    }
}

SINGLE_BATTLE_TEST("Electro Ball has 40 power when the target's effective Speed rounds to zero")
{
    enum Item item;
    PARAMETRIZE { item = ITEM_NONE; } // 6 / 4 = 1
    PARAMETRIZE { item = ITEM_IRON_BALL; } // 6 / 4 / 2 = 0

    GIVEN {
        ASSUME_STAT_CHANGE(MOVE_SCARY_FACE, speed: -2);
        PLAYER(SPECIES_WOBBUFFET) { Speed(12); SpAttack(250); Level(100); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(6); Item(item); SpDefense(210); }
    } WHEN {
        for (u32 i = 0; i < 3; i++)
            TURN { MOVE(player, MOVE_SCARY_FACE); }
        TURN { MOVE(player, MOVE_ELECTRO_BALL, WITH_RNG(RNG_DAMAGE_MODIFIER, 0)); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ELECTRO_BALL, player);
        HP_BAR(opponent, damage: item == ITEM_NONE ? 152 : 42);
    } THEN {
        EXPECT_EQ(opponent->statStages[STAT_SPEED], MIN_STAT_STAGE);
    }
}

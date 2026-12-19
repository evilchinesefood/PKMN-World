#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("False Swipe leaves the target at 1 HP and still triggers contact at 1 HP")
{
    u32 hp;
    PARAMETRIZE { hp = 30; }
    PARAMETRIZE { hp = 1; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Attack(300); HP(240); MaxHP(240); }
        OPPONENT(SPECIES_WOBBUFFET) { Item(ITEM_ROCKY_HELMET); HP(hp); Defense(50); }
    } WHEN {
        TURN { MOVE(player, MOVE_FALSE_SWIPE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FALSE_SWIPE, player);
        if (hp > 1)
            HP_BAR(opponent, damage: hp - 1);
        HP_BAR(player, damage: 40);
    } THEN {
        EXPECT_EQ(opponent->hp, 1);
        EXPECT_EQ(player->hp, 200);
    }
}

SINGLE_BATTLE_TEST("False Swipe breaks a Substitute even if its owner is at 1 HP")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Attack(300); Speed(1); }
        OPPONENT(SPECIES_WOBBUFFET) { HP(26); MaxHP(100); Defense(50); Speed(2); }
    } WHEN {
        TURN { MOVE(opponent, MOVE_SUBSTITUTE); MOVE(player, MOVE_FALSE_SWIPE); }
    } SCENE {
        HP_BAR(opponent, damage: 25);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FALSE_SWIPE, player);
        MESSAGE("The opposing Wobbuffet's substitute faded!");
    } THEN {
        EXPECT_EQ(opponent->hp, 1);
        EXPECT(opponent->volatiles.substituteHP == 0);
    }
}

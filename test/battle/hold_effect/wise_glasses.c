#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Wise Glasses boosts only special damage by 10 percent", s16 damage)
{
    enum Item item;
    enum Move move;
    PARAMETRIZE { item = ITEM_NONE; move = MOVE_WATER_GUN; }
    PARAMETRIZE { item = ITEM_WISE_GLASSES; move = MOVE_WATER_GUN; }
    PARAMETRIZE { item = ITEM_NONE; move = MOVE_SCRATCH; }
    PARAMETRIZE { item = ITEM_WISE_GLASSES; move = MOVE_SCRATCH; }

    GIVEN {
        ASSUME(IsBattleMovePhysical(MOVE_SCRATCH));
        ASSUME(IsBattleMoveSpecial(MOVE_WATER_GUN));
        PLAYER(SPECIES_WOBBUFFET) { Item(item); Attack(300); SpAttack(300); }
        OPPONENT(SPECIES_WOBBUFFET) { Defense(100); SpDefense(100); }
    } WHEN {
        TURN { MOVE(player, move); }
    } SCENE {
        HP_BAR(opponent, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_MUL_EQ(results[0].damage, UQ_4_12(1.1), results[1].damage);
        EXPECT_EQ(results[2].damage, results[3].damage);
    }
}

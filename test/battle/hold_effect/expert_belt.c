#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Expert Belt boosts only super effective attacks by 20 percent", s16 damage)
{
    enum Item item;
    enum Species target;
    PARAMETRIZE { target = SPECIES_PONYTA; item = ITEM_NONE; }
    PARAMETRIZE { target = SPECIES_PONYTA; item = ITEM_EXPERT_BELT; }
    PARAMETRIZE { target = SPECIES_WYNAUT; item = ITEM_NONE; }
    PARAMETRIZE { target = SPECIES_WYNAUT; item = ITEM_EXPERT_BELT; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Item(item); }
        OPPONENT(target);
    } WHEN {
        TURN { MOVE(player, MOVE_WATER_GUN); }
    } SCENE {
        HP_BAR(opponent, captureDamage: &results[i].damage);
        if (target == SPECIES_PONYTA)
            MESSAGE("It's super effective!");
    } FINALLY {
        EXPECT_MUL_EQ(results[0].damage, UQ_4_12(1.2), results[1].damage);
        EXPECT_EQ(results[2].damage, results[3].damage);
    }
}

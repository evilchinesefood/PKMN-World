#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Klutz stops the user's held item from working", s16 damage)
{
    enum Ability ability;
    enum Item item;
    PARAMETRIZE { ability = ABILITY_LIMBER; item = ITEM_NONE; }
    PARAMETRIZE { ability = ABILITY_LIMBER; item = ITEM_LIFE_ORB; }
    PARAMETRIZE { ability = ABILITY_KLUTZ;  item = ITEM_LIFE_ORB; }
    GIVEN {
        ASSUME(GetItemHoldEffect(ITEM_LIFE_ORB) == HOLD_EFFECT_LIFE_ORB);
        PLAYER(SPECIES_LOPUNNY) { Ability(ability); Item(item); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_SCRATCH); }
    } SCENE {
        HP_BAR(opponent, captureDamage: &results[i].damage);
        if (ability == ABILITY_LIMBER && item == ITEM_LIFE_ORB)
            HP_BAR(player);
        else
            NOT HP_BAR(player);
    } FINALLY {
        EXPECT_MUL_EQ(results[0].damage, UQ_4_12(1.3), results[1].damage);
        EXPECT_EQ(results[0].damage, results[2].damage);
    }
}

#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Deep Sea Scale doubles Sp. Def only for Clamperl", s16 physical, s16 special)
{
    enum Species species;
    enum Item item;
    PARAMETRIZE { species = SPECIES_CLAMPERL; item = ITEM_NONE; }
    PARAMETRIZE { species = SPECIES_CLAMPERL; item = ITEM_DEEP_SEA_SCALE; }
    PARAMETRIZE { species = SPECIES_WOBBUFFET; item = ITEM_DEEP_SEA_SCALE; }

    GIVEN {
        PLAYER(species) { Item(item); Defense(100); SpDefense(100); HP(900); MaxHP(900); }
        OPPONENT(SPECIES_WOBBUFFET) { Attack(150); SpAttack(150); HP(900); MaxHP(900); }
    } WHEN {
        TURN { MOVE(opponent, MOVE_SCRATCH); }
        TURN { MOVE(opponent, MOVE_GUST); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, opponent);
        HP_BAR(player, captureDamage: &results[i].physical);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_GUST, opponent);
        HP_BAR(player, captureDamage: &results[i].special);
    } FINALLY {
        EXPECT_MUL_EQ(results[1].special, Q_4_12(2.0), results[0].special);
        EXPECT_EQ(results[0].physical, results[1].physical);
        EXPECT_EQ(results[0].special, results[2].special);
        EXPECT_EQ(results[0].physical, results[2].physical);
    }
}

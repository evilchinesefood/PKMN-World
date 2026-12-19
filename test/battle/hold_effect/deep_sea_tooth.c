#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Deep Sea Tooth doubles Sp. Atk only for Clamperl", s16 physical, s16 special)
{
    enum Species species;
    enum Item item;
    PARAMETRIZE { species = SPECIES_CLAMPERL; item = ITEM_NONE; }
    PARAMETRIZE { species = SPECIES_CLAMPERL; item = ITEM_DEEP_SEA_TOOTH; }
    PARAMETRIZE { species = SPECIES_WOBBUFFET; item = ITEM_DEEP_SEA_TOOTH; }

    GIVEN {
        PLAYER(species) { Item(item); Attack(150); SpAttack(150); HP(900); MaxHP(900); }
        OPPONENT(SPECIES_WOBBUFFET) { Defense(100); SpDefense(100); HP(900); MaxHP(900); }
    } WHEN {
        TURN { MOVE(player, MOVE_SCRATCH); }
        TURN { MOVE(player, MOVE_GUST); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        HP_BAR(opponent, captureDamage: &results[i].physical);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_GUST, player);
        HP_BAR(opponent, captureDamage: &results[i].special);
    } FINALLY {
        EXPECT_MUL_EQ(results[0].special, Q_4_12(2.0), results[1].special);
        EXPECT_EQ(results[0].physical, results[1].physical);
        EXPECT_EQ(results[0].special, results[2].special);
        EXPECT_EQ(results[0].physical, results[2].physical);
    }
}

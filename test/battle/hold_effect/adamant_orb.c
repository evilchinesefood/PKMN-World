#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Adamant Orb boosts Steel and Dragon attacks only for Dialga", s16 first, s16 dragon, s16 other)
{
    enum Species species;
    enum Item item;
    PARAMETRIZE { species = SPECIES_DIALGA; item = ITEM_NONE; }
    PARAMETRIZE { species = SPECIES_DIALGA; item = ITEM_ADAMANT_ORB; }
    PARAMETRIZE { species = SPECIES_WOBBUFFET; item = ITEM_NONE; }
    PARAMETRIZE { species = SPECIES_WOBBUFFET; item = ITEM_ADAMANT_ORB; }

    GIVEN {
        ASSUME(GetItemHoldEffectParam(ITEM_ADAMANT_ORB) == 20);
        ASSUME(GetMovePower(MOVE_IRON_HEAD) == 80);
        ASSUME(GetMovePower(MOVE_DRAGON_PULSE) == 85);
        // 42 * 250 / (50 * 210) = 1, so damage before STAB is modified power + 2.
        PLAYER(species) { Level(100); Item(item); Attack(250); SpAttack(250); }
        OPPONENT(SPECIES_CATERPIE) { HP(999); MaxHP(999); Defense(210); SpDefense(210); }
    } WHEN {
        TURN { MOVE(player, MOVE_IRON_HEAD, WITH_RNG(RNG_DAMAGE_MODIFIER, 0)); }
        TURN { MOVE(player, MOVE_DRAGON_PULSE, WITH_RNG(RNG_DAMAGE_MODIFIER, 0)); }
        TURN { MOVE(player, MOVE_SCRATCH, WITH_RNG(RNG_DAMAGE_MODIFIER, 0)); }
    } SCENE {
        HP_BAR(opponent, captureDamage: &results[i].first);
        HP_BAR(opponent, captureDamage: &results[i].dragon);
        HP_BAR(opponent, captureDamage: &results[i].other);
    } FINALLY {
        EXPECT_EQ(results[0].first, (80 + 2) * 3 / 2);
        EXPECT_EQ(results[1].first, (96 + 2) * 3 / 2);
        EXPECT_EQ(results[0].dragon, (85 + 2) * 3 / 2);
        EXPECT_EQ(results[1].dragon, (102 + 2) * 3 / 2);
        EXPECT_EQ(results[0].other, results[1].other);
        EXPECT_EQ(results[2].first, results[3].first);
        EXPECT_EQ(results[2].dragon, results[3].dragon);
        EXPECT_EQ(results[2].other, results[3].other);
    }
}

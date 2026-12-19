#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Griseous Orb boosts Ghost and Dragon attacks only for Giratina", s16 first, s16 dragon, s16 other)
{
    enum Species species;
    enum Item item;
    PARAMETRIZE { species = SPECIES_GIRATINA; item = ITEM_NONE; }
    PARAMETRIZE { species = SPECIES_GIRATINA; item = ITEM_GRISEOUS_ORB; }
    PARAMETRIZE { species = SPECIES_WOBBUFFET; item = ITEM_NONE; }
    PARAMETRIZE { species = SPECIES_WOBBUFFET; item = ITEM_GRISEOUS_ORB; }

    GIVEN {
        ASSUME(GetItemHoldEffectParam(ITEM_GRISEOUS_ORB) == 20);
        ASSUME(GetMovePower(MOVE_SHADOW_PUNCH) == 60);
        ASSUME(GetMovePower(MOVE_DRAGON_PULSE) == 85);
        // 42 * 250 / (50 * 210) = 1, so damage before STAB is modified power + 2.
        PLAYER(species) { Level(100); Item(item); Attack(250); SpAttack(250); }
        OPPONENT(SPECIES_CATERPIE) { HP(999); MaxHP(999); Defense(210); SpDefense(210); }
    } WHEN {
        TURN { MOVE(player, MOVE_SHADOW_PUNCH, WITH_RNG(RNG_DAMAGE_MODIFIER, 0)); }
        TURN { MOVE(player, MOVE_DRAGON_PULSE, WITH_RNG(RNG_DAMAGE_MODIFIER, 0)); }
        TURN { MOVE(player, MOVE_SCRATCH, WITH_RNG(RNG_DAMAGE_MODIFIER, 0)); }
    } SCENE {
        HP_BAR(opponent, captureDamage: &results[i].first);
        HP_BAR(opponent, captureDamage: &results[i].dragon);
        HP_BAR(opponent, captureDamage: &results[i].other);
    } FINALLY {
        EXPECT_EQ(results[0].first, (60 + 2) * 3 / 2);
        EXPECT_EQ(results[1].first, (72 + 2) * 3 / 2);
        EXPECT_EQ(results[0].dragon, (85 + 2) * 3 / 2);
        EXPECT_EQ(results[1].dragon, (102 + 2) * 3 / 2);
        EXPECT_EQ(results[0].other, results[1].other);
        EXPECT_EQ(results[2].first, results[3].first);
        EXPECT_EQ(results[2].dragon, results[3].dragon);
        EXPECT_EQ(results[2].other, results[3].other);
    }
}

#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Multiscale halves damage only while at full HP", s16 damage)
{
    enum Ability ability;
    u32 hp;
    PARAMETRIZE { ability = ABILITY_INNER_FOCUS; hp = 400; }
    PARAMETRIZE { ability = ABILITY_MULTISCALE;  hp = 400; }
    PARAMETRIZE { ability = ABILITY_INNER_FOCUS; hp = 399; }
    PARAMETRIZE { ability = ABILITY_MULTISCALE;  hp = 399; }
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_DRAGONITE) { Ability(ability); MaxHP(400); HP(hp); }
    } WHEN {
        TURN { MOVE(player, MOVE_SCRATCH); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        HP_BAR(opponent, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_MUL_EQ(results[0].damage, UQ_4_12(0.5), results[1].damage);
        EXPECT_EQ(results[2].damage, results[3].damage);
        EXPECT_EQ(results[0].damage, results[2].damage);
    }
}

SINGLE_BATTLE_TEST("Multiscale only reduces the first strike of a multi-hit move")
{
    s16 first, second;
    GIVEN {
        ASSUME(GetMoveStrikeCount(MOVE_DOUBLE_HIT) == 2);
        PLAYER(SPECIES_WOBBUFFET) { Attack(400); }
        OPPONENT(SPECIES_LUGIA) { Ability(ABILITY_MULTISCALE); MaxHP(900); HP(900); }
    } WHEN {
        TURN { MOVE(player, MOVE_DOUBLE_HIT); }
    } SCENE {
        HP_BAR(opponent, captureDamage: &first);
        HP_BAR(opponent, captureDamage: &second);
    } THEN {
        EXPECT_GT(second, 20); // Enough damage for the comparison to mean something
        EXPECT_MUL_EQ(second, UQ_4_12(0.5), first);
    }
}

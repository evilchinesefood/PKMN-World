#include "global.h"
#include "test/battle.h"

// Losing contact against abilities is covered beside each ability (poison_touch.c, pickpocket.c,
// tough_claws.c, unseen_fist.c, fluffy.c) and the exact rolls in test/battle/damage_formula.c.

ASSUMPTIONS
{
    ASSUME(GetItemHoldEffect(ITEM_PUNCHING_GLOVE) == HOLD_EFFECT_PUNCHING_GLOVE);
    ASSUME(IsPunchingMove(MOVE_MACH_PUNCH));
    ASSUME(MoveMakesContact(MOVE_MACH_PUNCH));
    ASSUME(!IsPunchingMove(MOVE_SCRATCH));
    ASSUME(MoveMakesContact(MOVE_SCRATCH));
}

SINGLE_BATTLE_TEST("Punching Glove boosts only punching moves by 10 percent", s16 damage)
{
    enum Item item;
    enum Move move;
    PARAMETRIZE { item = ITEM_NONE;           move = MOVE_MACH_PUNCH; }
    PARAMETRIZE { item = ITEM_PUNCHING_GLOVE; move = MOVE_MACH_PUNCH; }
    PARAMETRIZE { item = ITEM_NONE;           move = MOVE_SCRATCH; }
    PARAMETRIZE { item = ITEM_PUNCHING_GLOVE; move = MOVE_SCRATCH; }
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Attack(300); Item(item); }
        OPPONENT(SPECIES_WYNAUT) { Defense(100); }
    } WHEN {
        TURN { MOVE(player, move); }
    } SCENE {
        HP_BAR(opponent, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_MUL_EQ(results[0].damage, UQ_4_12(1.1), results[1].damage);
        EXPECT_EQ(results[2].damage, results[3].damage);
    }
}

SINGLE_BATTLE_TEST("Punching Glove keeps only punching moves from touching a Rocky Helmet")
{
    enum Move move;
    PARAMETRIZE { move = MOVE_MACH_PUNCH; }
    PARAMETRIZE { move = MOVE_SCRATCH; }
    GIVEN {
        ASSUME(GetItemHoldEffect(ITEM_ROCKY_HELMET) == HOLD_EFFECT_ROCKY_HELMET);
        PLAYER(SPECIES_WOBBUFFET) { Item(ITEM_PUNCHING_GLOVE); }
        OPPONENT(SPECIES_WOBBUFFET) { Item(ITEM_ROCKY_HELMET); }
    } WHEN {
        TURN { MOVE(player, move); }
    } SCENE {
        HP_BAR(opponent);
        if (move == MOVE_SCRATCH)
            HP_BAR(player);
        else
            NOT HP_BAR(player);
    }
}

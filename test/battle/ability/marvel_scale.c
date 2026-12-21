#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Marvel Scale raises Defense, not Sp. Def, by 50% while the user has any non-volatile status", s16 damage)
{
    enum Move move = MOVE_SCRATCH;
    u32 status1 = STATUS1_NONE;
    PARAMETRIZE { move = MOVE_SCRATCH; status1 = STATUS1_NONE; }
    PARAMETRIZE { move = MOVE_SCRATCH; status1 = STATUS1_POISON; }
    PARAMETRIZE { move = MOVE_SCRATCH; status1 = STATUS1_BURN; }
    PARAMETRIZE { move = MOVE_SCRATCH; status1 = STATUS1_PARALYSIS; }
    PARAMETRIZE { move = MOVE_SCRATCH; status1 = STATUS1_SLEEP_TURN(3); }
    PARAMETRIZE { move = MOVE_SCRATCH; status1 = STATUS1_FREEZE; }
    PARAMETRIZE { move = MOVE_SWIFT;   status1 = STATUS1_NONE; }
    PARAMETRIZE { move = MOVE_SWIFT;   status1 = STATUS1_POISON; }
    GIVEN {
        ASSUME(GetMoveCategory(MOVE_SCRATCH) == DAMAGE_CATEGORY_PHYSICAL);
        ASSUME(GetMoveCategory(MOVE_SWIFT) == DAMAGE_CATEGORY_SPECIAL);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_MILOTIC) { Ability(ABILITY_MARVEL_SCALE); Status1(status1); }
    } WHEN {
        TURN { MOVE(player, move); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, player);
        HP_BAR(opponent, captureDamage: &results[i].damage);
    } FINALLY {
        for (u32 j = 1; j < 6; j++)
            EXPECT_MUL_EQ(results[j].damage, UQ_4_12(1.5), results[0].damage);
        EXPECT_EQ(results[6].damage, results[7].damage);
    }
}

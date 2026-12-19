#include "global.h"
#include "test/battle.h"

TO_DO_BATTLE_TEST("Frustration does 0 damage at max Friendship (Gen2)")

SINGLE_BATTLE_TEST("Frustration grows stronger as friendship falls and matches Return at the opposite value", s16 damage)
{
    u32 friendship;
    s16 returnDamage;
    PARAMETRIZE { friendship = 255; }
    PARAMETRIZE { friendship = 205; }
    PARAMETRIZE { friendship = 105; }
    PARAMETRIZE { friendship = 0; }
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Friendship(friendship); }
        OPPONENT(SPECIES_WOBBUFFET) { Friendship(255 - friendship); }
    } WHEN {
        TURN { MOVE(player, MOVE_FRUSTRATION); MOVE(opponent, MOVE_RETURN); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FRUSTRATION, player);
        HP_BAR(opponent, captureDamage: &results[i].damage);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_RETURN, opponent);
        HP_BAR(player, captureDamage: &returnDamage);
    } THEN {
        EXPECT_EQ(results[i].damage, returnDamage);
        if (friendship == 255)
            EXPECT_EQ(results[i].damage, 1);
        else
            EXPECT_GT(results[i].damage, results[i - 1].damage);
    }
}

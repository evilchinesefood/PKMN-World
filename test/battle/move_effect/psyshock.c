#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Psyshock, Psystrike and Secret Sword target Defense instead of Sp. Def", s16 damage)
{
    enum Move move;
    u32 defense, spDefense;

    PARAMETRIZE { move = MOVE_PSYSHOCK; defense = 100; spDefense = 100; }
    PARAMETRIZE { move = MOVE_PSYSHOCK; defense = 200; spDefense = 100; }
    PARAMETRIZE { move = MOVE_PSYSHOCK; defense = 100; spDefense = 200; }
    PARAMETRIZE { move = MOVE_PSYSTRIKE; defense = 100; spDefense = 100; }
    PARAMETRIZE { move = MOVE_PSYSTRIKE; defense = 200; spDefense = 100; }
    PARAMETRIZE { move = MOVE_PSYSTRIKE; defense = 100; spDefense = 200; }
    PARAMETRIZE { move = MOVE_SECRET_SWORD; defense = 100; spDefense = 100; }
    PARAMETRIZE { move = MOVE_SECRET_SWORD; defense = 200; spDefense = 100; }
    PARAMETRIZE { move = MOVE_SECRET_SWORD; defense = 100; spDefense = 200; }

    GIVEN {
        ASSUME(GetMoveEffect(move) == EFFECT_PSYSHOCK);
        ASSUME(GetMoveCategory(move) == DAMAGE_CATEGORY_SPECIAL);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET) { HP(999); MaxHP(999); Defense(defense); SpDefense(spDefense); }
    } WHEN {
        TURN { MOVE(player, move); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, player);
        HP_BAR(opponent, captureDamage: &results[i].damage);
    } FINALLY {
        for (u32 j = 0; j < 9; j += 3) {
            EXPECT_MUL_EQ(results[j].damage, Q_4_12(0.5), results[j + 1].damage);
            EXPECT_EQ(results[j].damage, results[j + 2].damage);
        }
    }
}

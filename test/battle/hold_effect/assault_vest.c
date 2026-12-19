#include "global.h"
#include "test/battle.h"
#include "battle_util.h"

SINGLE_BATTLE_TEST("Assault Vest boosts Special Defense and restricts status moves except Me First", s16 damage)
{
    enum Item item;
    PARAMETRIZE { item = ITEM_NONE; }
    PARAMETRIZE { item = ITEM_ASSAULT_VEST; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Moves(MOVE_ME_FIRST, MOVE_PROTECT, MOVE_SCRATCH, MOVE_GROWL); Item(item); }
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(player, MOVE_SCRATCH); MOVE(opponent, MOVE_WATER_GUN); }
    } SCENE {
        HP_BAR(player, captureDamage: &results[i].damage);
    } THEN {
        enum BattlerId battler = GetBattlerAtPosition(B_POSITION_PLAYER_LEFT);
        EXPECT_EQ(CheckMoveLimitations(battler, 0, MOVE_LIMITATION_ASSAULT_VEST), item == ITEM_NONE ? 0 : (1 << 1) | (1 << 3));
    } FINALLY {
        EXPECT_MUL_EQ(results[1].damage, UQ_4_12(1.5), results[0].damage);
    }
}

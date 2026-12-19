#include "global.h"
#include "test/battle.h"
#include "battle_util.h"

SINGLE_BATTLE_TEST("Baton Pass keeps Heal Block on healing moves until the original five turns expire")
{
    bool32 expire;
    PARAMETRIZE { expire = FALSE; }
    PARAMETRIZE { expire = TRUE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WYNAUT) { Moves(MOVE_RECOVER, MOVE_SCRATCH, MOVE_ROOST, MOVE_CELEBRATE); HP(10); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, MOVE_HEAL_BLOCK); }
        TURN { MOVE(player, MOVE_BATON_PASS); SEND_OUT(player, 1); }
        if (expire) {
            TURN {}
            TURN {}
            TURN {}
            TURN { MOVE(player, MOVE_RECOVER); }
        }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_HEAL_BLOCK, opponent);
        SEND_IN_MESSAGE("Wynaut");
        if (expire) {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_RECOVER, player);
            HP_BAR(player);
        }
    } THEN {
        enum BattlerId battler = GetBattlerAtPosition(B_POSITION_PLAYER_LEFT);
        EXPECT(player->volatiles.healBlockTimer == (expire ? 0 : 3));
        EXPECT_EQ(CheckMoveLimitations(battler, 0, MOVE_LIMITATION_HEAL_BLOCK), expire ? 0 : (1 << 0) | (1 << 2));
    }
}

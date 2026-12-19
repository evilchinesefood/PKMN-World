#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("MinimizeDoubleDamage flag makes moves cause double damage to Minimized targets", s16 damage)
{
    bool32 useMinimize;
    PARAMETRIZE { useMinimize = FALSE; }
    PARAMETRIZE { useMinimize = TRUE; }
    GIVEN {
        #if B_MINIMIZE_EVASION >= GEN_5
        ASSUME_STAT_CHANGE(MOVE_MINIMIZE, evasion: +2);
        #else
        ASSUME_STAT_CHANGE(MOVE_MINIMIZE, evasion: +1);
        #endif
        ASSUME(MoveIncreasesPowerToMinimizedTargets(MOVE_STEAMROLLER));
        PLAYER(SPECIES_WOBBUFFET) { Speed(1); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(2); }
    } WHEN {
        if (useMinimize)
            TURN { MOVE(opponent, MOVE_MINIMIZE); MOVE(player, MOVE_STEAMROLLER); }
        else
            TURN { MOVE(player, MOVE_STEAMROLLER); }
    } SCENE {
        HP_BAR(opponent, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_MUL_EQ(results[0].damage, UQ_4_12(2.0), results[1].damage);
    }
}

SINGLE_BATTLE_TEST("Minimize lets Stomp and Steamroller bypass the accuracy check")
{
    enum Move move;
    bool32 minimize;
    PARAMETRIZE { move = MOVE_STOMP; minimize = FALSE; }
    PARAMETRIZE { move = MOVE_STOMP; minimize = TRUE; }
    PARAMETRIZE { move = MOVE_STEAMROLLER; minimize = FALSE; }
    PARAMETRIZE { move = MOVE_STEAMROLLER; minimize = TRUE; }

    GIVEN {
        ASSUME(B_MINIMIZE_DMG_ACC >= GEN_6);
        ASSUME(MoveIncreasesPowerToMinimizedTargets(move));
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(opponent, minimize ? MOVE_MINIMIZE : MOVE_DOUBLE_TEAM); }
        TURN { MOVE(player, move, hit: FALSE); }
    } SCENE {
        if (minimize) {
            ANIMATION(ANIM_TYPE_MOVE, move, player);
            HP_BAR(opponent);
        } else {
            MESSAGE("The opposing Wynaut avoided the attack!");
            NOT HP_BAR(opponent);
        }
    }
}

#include "global.h"
#include "test/battle.h"

DOUBLE_BATTLE_TEST("Power Spot boosts an ally's moves, but not the user's own, by 30%", s16 ally, s16 own)
{
    enum Ability ability;
    PARAMETRIZE { ability = ABILITY_STURDY; }
    PARAMETRIZE { ability = ABILITY_POWER_SPOT; }
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_STONJOURNER) { Ability(ability); }
        OPPONENT(SPECIES_WOBBUFFET) { MaxHP(900); HP(900); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(playerLeft, MOVE_ICE_BEAM, target: opponentLeft); MOVE(playerRight, MOVE_ICE_BEAM, target: opponentLeft); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ICE_BEAM, playerLeft);
        HP_BAR(opponentLeft, captureDamage: &results[i].ally);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ICE_BEAM, playerRight);
        HP_BAR(opponentLeft, captureDamage: &results[i].own);
    } FINALLY {
        EXPECT_MUL_EQ(results[0].ally, UQ_4_12(1.3), results[1].ally);
        EXPECT_EQ(results[0].own, results[1].own);
    }
}

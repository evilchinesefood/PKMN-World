#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Strong Jaw boosts biting moves by 50%", s16 damage)
{
    enum Move move;
    enum Ability ability;
    PARAMETRIZE { move = MOVE_CRUNCH;     ability = ABILITY_SPEED_BOOST; }
    PARAMETRIZE { move = MOVE_CRUNCH;     ability = ABILITY_STRONG_JAW; }
    PARAMETRIZE { move = MOVE_NIGHT_SLASH; ability = ABILITY_SPEED_BOOST; }
    PARAMETRIZE { move = MOVE_NIGHT_SLASH; ability = ABILITY_STRONG_JAW; }
    GIVEN {
        ASSUME(IsBitingMove(MOVE_CRUNCH));
        ASSUME(!IsBitingMove(MOVE_NIGHT_SLASH));
        PLAYER(SPECIES_SHARPEDO) { Ability(ability); }
        OPPONENT(SPECIES_WOBBUFFET) { MaxHP(900); HP(900); }
    } WHEN {
        TURN { MOVE(player, move); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, player);
        HP_BAR(opponent, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_MUL_EQ(results[0].damage, UQ_4_12(1.5), results[1].damage);
        EXPECT_EQ(results[2].damage, results[3].damage);
    }
}

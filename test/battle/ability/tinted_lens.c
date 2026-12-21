#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Tinted Lens doubles the damage of not very effective moves only", s16 damage)
{
    enum Species species;
    enum Ability ability;
    PARAMETRIZE { species = SPECIES_WOBBUFFET; ability = ABILITY_KEEN_EYE; }
    PARAMETRIZE { species = SPECIES_WOBBUFFET; ability = ABILITY_TINTED_LENS; }
    PARAMETRIZE { species = SPECIES_GEODUDE;   ability = ABILITY_KEEN_EYE; }
    PARAMETRIZE { species = SPECIES_GEODUDE;   ability = ABILITY_TINTED_LENS; }
    PARAMETRIZE { species = SPECIES_MACHOP;    ability = ABILITY_KEEN_EYE; }
    PARAMETRIZE { species = SPECIES_MACHOP;    ability = ABILITY_TINTED_LENS; }
    GIVEN {
        ASSUME(GetMoveType(MOVE_WING_ATTACK) == TYPE_FLYING);
        ASSUME(GetSpeciesType(SPECIES_GEODUDE, 0) == TYPE_ROCK);
        ASSUME(GetSpeciesType(SPECIES_MACHOP, 0) == TYPE_FIGHTING);
        PLAYER(SPECIES_NOCTOWL) { Ability(ability); }
        OPPONENT(species) { MaxHP(900); HP(900); }
    } WHEN {
        TURN { MOVE(player, MOVE_WING_ATTACK); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_WING_ATTACK, player);
        HP_BAR(opponent, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_EQ(results[0].damage, results[1].damage);
        EXPECT_MUL_EQ(results[2].damage, UQ_4_12(2.0), results[3].damage);
        EXPECT_EQ(results[4].damage, results[5].damage);
    }
}

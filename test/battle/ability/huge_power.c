#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Huge Power doubles physical Attack without boosting special moves")
{
    enum Ability ability;
    PARAMETRIZE { ability = ABILITY_THICK_FAT; }
    PARAMETRIZE { ability = ABILITY_HUGE_POWER; }

    GIVEN {
        ASSUME(GetMovePower(MOVE_SCRATCH) == 40 && GetMovePower(MOVE_GUST) == 40);
        PLAYER(SPECIES_MARILL) { Ability(ability); Level(100); Attack(250); SpAttack(250); }
        OPPONENT(SPECIES_WOBBUFFET) { Defense(210); SpDefense(210); }
    } WHEN {
        TURN { MOVE(player, MOVE_SCRATCH, WITH_RNG(RNG_DAMAGE_MODIFIER, 0)); }
        TURN { MOVE(player, MOVE_GUST, WITH_RNG(RNG_DAMAGE_MODIFIER, 0)); }
    } SCENE {
        HP_BAR(opponent, damage: ability == ABILITY_HUGE_POWER ? 82 : 42);
        HP_BAR(opponent, damage: 42);
    }
}

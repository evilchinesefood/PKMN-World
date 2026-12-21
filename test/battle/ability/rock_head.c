#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Rock Head prevents recoil damage from recoil moves")
{
    enum Ability ability;
    PARAMETRIZE { ability = ABILITY_ROCK_HEAD; }
    PARAMETRIZE { ability = ABILITY_STURDY; }
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_DOUBLE_EDGE) == EFFECT_RECOIL);
        PLAYER(SPECIES_GEODUDE) { Ability(ability); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_DOUBLE_EDGE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_DOUBLE_EDGE, player);
        HP_BAR(opponent);
        if (ability == ABILITY_ROCK_HEAD)
            NOT HP_BAR(player);
        else
            HP_BAR(player);
    } THEN {
        if (ability == ABILITY_ROCK_HEAD)
            EXPECT_EQ(player->hp, player->maxHP);
        else
            EXPECT_LT(player->hp, player->maxHP);
    }
}

SINGLE_BATTLE_TEST("Rock Head does not prevent crash damage")
{
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_HIGH_JUMP_KICK) == EFFECT_RECOIL_IF_MISS);
        PLAYER(SPECIES_GEODUDE) { Ability(ABILITY_ROCK_HEAD); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_HIGH_JUMP_KICK, hit: FALSE); }
    } SCENE {
        NOT HP_BAR(opponent);
        HP_BAR(player);
    }
}

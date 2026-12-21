#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Punk Rock boosts the user's sound moves by 30%", s16 damage)
{
    enum Move move;
    enum Ability ability;
    PARAMETRIZE { move = MOVE_HYPER_VOICE; ability = ABILITY_TECHNICIAN; }
    PARAMETRIZE { move = MOVE_HYPER_VOICE; ability = ABILITY_PUNK_ROCK; }
    PARAMETRIZE { move = MOVE_ICE_BEAM;    ability = ABILITY_TECHNICIAN; }
    PARAMETRIZE { move = MOVE_ICE_BEAM;    ability = ABILITY_PUNK_ROCK; }
    GIVEN {
        ASSUME(IsSoundMove(MOVE_HYPER_VOICE));
        ASSUME(!IsSoundMove(MOVE_ICE_BEAM));
        PLAYER(SPECIES_TOXTRICITY) { Ability(ability); }
        OPPONENT(SPECIES_WOBBUFFET) { MaxHP(900); HP(900); }
    } WHEN {
        TURN { MOVE(player, move); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, player);
        HP_BAR(opponent, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_MUL_EQ(results[0].damage, UQ_4_12(1.3), results[1].damage);
        EXPECT_EQ(results[2].damage, results[3].damage);
    }
}

SINGLE_BATTLE_TEST("Punk Rock halves the damage taken from sound moves", s16 damage)
{
    enum Move move;
    enum Ability ability;
    PARAMETRIZE { move = MOVE_HYPER_VOICE; ability = ABILITY_TECHNICIAN; }
    PARAMETRIZE { move = MOVE_HYPER_VOICE; ability = ABILITY_PUNK_ROCK; }
    PARAMETRIZE { move = MOVE_ICE_BEAM;    ability = ABILITY_TECHNICIAN; }
    PARAMETRIZE { move = MOVE_ICE_BEAM;    ability = ABILITY_PUNK_ROCK; }
    GIVEN {
        ASSUME(IsSoundMove(MOVE_HYPER_VOICE));
        ASSUME(!IsSoundMove(MOVE_ICE_BEAM));
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_TOXTRICITY) { Ability(ability); MaxHP(900); HP(900); }
    } WHEN {
        TURN { MOVE(player, move); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, player);
        HP_BAR(opponent, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_MUL_EQ(results[0].damage, UQ_4_12(0.5), results[1].damage);
        EXPECT_EQ(results[2].damage, results[3].damage);
    }
}

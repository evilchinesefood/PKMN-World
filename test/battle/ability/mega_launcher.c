#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Mega Launcher boosts pulse moves by 50%", s16 damage)
{
    enum Move move;
    enum Ability ability;
    PARAMETRIZE { move = MOVE_AURA_SPHERE; ability = ABILITY_TORRENT; }
    PARAMETRIZE { move = MOVE_AURA_SPHERE; ability = ABILITY_MEGA_LAUNCHER; }
    PARAMETRIZE { move = MOVE_ICE_BEAM;    ability = ABILITY_TORRENT; }
    PARAMETRIZE { move = MOVE_ICE_BEAM;    ability = ABILITY_MEGA_LAUNCHER; }
    GIVEN {
        ASSUME(IsPulseMove(MOVE_AURA_SPHERE));
        ASSUME(!IsPulseMove(MOVE_ICE_BEAM));
        PLAYER(SPECIES_BLASTOISE) { Ability(ability); }
        OPPONENT(SPECIES_WOBBUFFET);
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

SINGLE_BATTLE_TEST("Mega Launcher makes Heal Pulse restore 75% of max HP instead of 50%")
{
    enum Ability ability;
    s16 heal;
    PARAMETRIZE { ability = ABILITY_TORRENT;       heal = 200; }
    PARAMETRIZE { ability = ABILITY_MEGA_LAUNCHER; heal = 300; }
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_HEAL_PULSE) == EFFECT_HEAL_PULSE);
        PLAYER(SPECIES_BLASTOISE) { Ability(ability); }
        OPPONENT(SPECIES_WOBBUFFET) { MaxHP(400); HP(1); }
    } WHEN {
        TURN { MOVE(player, MOVE_HEAL_PULSE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_HEAL_PULSE, player);
        HP_BAR(opponent, damage: -heal);
    }
}

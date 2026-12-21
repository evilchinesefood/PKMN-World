#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Shadow Shield halves damage at full HP, even from Mold Breaker", s16 damage)
{
    enum Ability atkAbility, defAbility;
    u32 hp;
    PARAMETRIZE { atkAbility = ABILITY_HYPER_CUTTER; defAbility = ABILITY_TELEPATHY;     hp = 400; }
    PARAMETRIZE { atkAbility = ABILITY_HYPER_CUTTER; defAbility = ABILITY_SHADOW_SHIELD; hp = 400; }
    PARAMETRIZE { atkAbility = ABILITY_MOLD_BREAKER; defAbility = ABILITY_SHADOW_SHIELD; hp = 400; }
    PARAMETRIZE { atkAbility = ABILITY_HYPER_CUTTER; defAbility = ABILITY_SHADOW_SHIELD; hp = 399; }
    GIVEN {
        ASSUME(!gAbilitiesInfo[ABILITY_SHADOW_SHIELD].breakable);
        PLAYER(SPECIES_PINSIR) { Ability(atkAbility); }
        OPPONENT(SPECIES_LUNALA) { Ability(defAbility); MaxHP(400); HP(hp); }
    } WHEN {
        TURN { MOVE(player, MOVE_ICE_BEAM); }
    } SCENE {
        HP_BAR(opponent, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_MUL_EQ(results[0].damage, UQ_4_12(0.5), results[1].damage);
        EXPECT_EQ(results[1].damage, results[2].damage);
        EXPECT_EQ(results[0].damage, results[3].damage);
    }
}

#include "global.h"
#include "test/battle.h"

WILD_BATTLE_TEST("Run Away allows fleeing through trapping abilities and moves")
{
    enum Ability ability, foeAbility;
    enum Move move;
    u32 expected;
    PARAMETRIZE { ability = ABILITY_RUN_AWAY; foeAbility = ABILITY_SHADOW_TAG; move = MOVE_CELEBRATE; expected = BATTLE_RUN_SUCCESS; }
    PARAMETRIZE { ability = ABILITY_GUTS;     foeAbility = ABILITY_SHADOW_TAG; move = MOVE_CELEBRATE; expected = BATTLE_RUN_FAILURE; }
    PARAMETRIZE { ability = ABILITY_RUN_AWAY; foeAbility = ABILITY_TELEPATHY;  move = MOVE_MEAN_LOOK; expected = BATTLE_RUN_SUCCESS; }
    PARAMETRIZE { ability = ABILITY_GUTS;     foeAbility = ABILITY_TELEPATHY;  move = MOVE_MEAN_LOOK; expected = BATTLE_RUN_FORBIDDEN; }
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_MEAN_LOOK) == EFFECT_MEAN_LOOK);
        PLAYER(SPECIES_RATTATA) { Ability(ability); }
        OPPONENT(SPECIES_WOBBUFFET) { Ability(foeAbility); }
    } WHEN {
        TURN { MOVE(opponent, move); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, opponent);
    } THEN {
        EXPECT_EQ(IsRunningFromBattleImpossible(GetBattlerAtPosition(B_POSITION_PLAYER_LEFT)), expected);
    }
}

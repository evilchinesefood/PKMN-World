#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Magnet Pull traps Steel-types only")
{
    enum Species species;
    bool32 trapped;
    PARAMETRIZE { species = SPECIES_SKARMORY;  trapped = TRUE; }
    PARAMETRIZE { species = SPECIES_WOBBUFFET; trapped = FALSE; }
    GIVEN {
        ASSUME(GetSpeciesType(SPECIES_SKARMORY, 0) == TYPE_STEEL);
        ASSUME(GetSpeciesType(SPECIES_WOBBUFFET, 0) != TYPE_STEEL && GetSpeciesType(SPECIES_WOBBUFFET, 1) != TYPE_STEEL);
        PLAYER(species);
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_MAGNEMITE) { Ability(ABILITY_MAGNET_PULL); }
    } WHEN {
        TURN {}
    } THEN {
        enum BattlerId battler = GetBattlerAtPosition(B_POSITION_PLAYER_LEFT);
        enum BattlerId trapper = GetBattlerAtPosition(B_POSITION_OPPONENT_LEFT);
        EXPECT_EQ(IsAbilityPreventingEscape(battler), trapped ? trapper + 1 : 0);
    }
}

WILD_BATTLE_TEST("Magnet Pull stops a Steel-type from running from a wild battle")
{
    enum Species species;
    PARAMETRIZE { species = SPECIES_SKARMORY; }
    PARAMETRIZE { species = SPECIES_WOBBUFFET; }
    GIVEN {
        PLAYER(species);
        OPPONENT(SPECIES_MAGNEMITE) { Ability(ABILITY_MAGNET_PULL); }
    } WHEN {
        TURN {}
    } THEN {
        enum BattlerId battler = GetBattlerAtPosition(B_POSITION_PLAYER_LEFT);
        EXPECT_EQ(IsRunningFromBattleImpossible(battler), species == SPECIES_SKARMORY ? BATTLE_RUN_FAILURE : BATTLE_RUN_SUCCESS);
    }
}

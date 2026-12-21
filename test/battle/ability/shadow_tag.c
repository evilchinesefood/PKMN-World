#include "global.h"
#include "test/battle.h"

WILD_BATTLE_TEST("Shadow Tag prevents wild Pokemon from fleeing with Teleport")
{
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_TELEPORT) == EFFECT_TELEPORT);
        PLAYER(SPECIES_WOBBUFFET) { Ability(ABILITY_SHADOW_TAG); }
        OPPONENT(SPECIES_ABRA);
    } WHEN {
        TURN { MOVE(opponent, MOVE_TELEPORT); }
    } SCENE {
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_TELEPORT, opponent);
        ABILITY_POPUP(player, ABILITY_SHADOW_TAG);
        MESSAGE("Wobbuffet made it ineffective!");
    }
}

SINGLE_BATTLE_TEST("Shadow Tag traps opponents, except other Shadow Tag users (Gen4+)")
{
    enum Ability ability;
    PARAMETRIZE { ability = ABILITY_RUN_AWAY; }
    PARAMETRIZE { ability = ABILITY_SHADOW_TAG; }
    GIVEN {
        ASSUME(B_SHADOW_TAG_ESCAPE >= GEN_4);
        PLAYER(SPECIES_RATTATA) { Ability(ability); }
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET) { Ability(ABILITY_SHADOW_TAG); }
    } WHEN {
        TURN {}
    } THEN {
        enum BattlerId battler = GetBattlerAtPosition(B_POSITION_PLAYER_LEFT);
        enum BattlerId trapper = GetBattlerAtPosition(B_POSITION_OPPONENT_LEFT);
        EXPECT_EQ(IsAbilityPreventingEscape(battler), ability == ABILITY_SHADOW_TAG ? 0 : trapper + 1);
    }
}

SINGLE_BATTLE_TEST("Shadow Tag does not trap Ghost-types (Gen6+)")
{
    u32 config;
    PARAMETRIZE { config = GEN_5; }
    PARAMETRIZE { config = GEN_6; }
    GIVEN {
        ASSUME(GetSpeciesType(SPECIES_SHUPPET, 0) == TYPE_GHOST);
        WITH_CONFIG(B_GHOSTS_ESCAPE, config);
        PLAYER(SPECIES_SHUPPET);
        OPPONENT(SPECIES_WOBBUFFET) { Ability(ABILITY_SHADOW_TAG); }
    } WHEN {
        TURN {}
    } THEN {
        enum BattlerId battler = GetBattlerAtPosition(B_POSITION_PLAYER_LEFT);
        enum BattlerId trapper = GetBattlerAtPosition(B_POSITION_OPPONENT_LEFT);
        EXPECT_EQ(IsAbilityPreventingEscape(battler), config == GEN_6 ? 0 : trapper + 1);
    }
}

SINGLE_BATTLE_TEST("Shadow Tag does not stop moves that switch the user out")
{
    enum Move move;
    PARAMETRIZE { move = MOVE_U_TURN; }
    PARAMETRIZE { move = MOVE_BATON_PASS; }
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_U_TURN) == EFFECT_HIT_ESCAPE);
        ASSUME(GetMoveEffect(MOVE_BATON_PASS) == EFFECT_BATON_PASS);
        PLAYER(SPECIES_RATTATA);
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET) { Ability(ABILITY_SHADOW_TAG); }
    } WHEN {
        TURN { MOVE(player, move); SEND_OUT(player, 1); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, player);
        SEND_IN_MESSAGE("Wynaut");
    } THEN {
        EXPECT_EQ(player->species, SPECIES_WYNAUT);
    }
}

DOUBLE_BATTLE_TEST("Shadow Tag traps both opponents but not the user's ally")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Ability(ABILITY_SHADOW_TAG); }
        PLAYER(SPECIES_RATTATA);
        OPPONENT(SPECIES_RATTATA);
        OPPONENT(SPECIES_PIDGEY);
    } WHEN {
        TURN {}
    } THEN {
        enum BattlerId trapper = GetBattlerAtPosition(B_POSITION_PLAYER_LEFT);
        EXPECT_EQ(IsAbilityPreventingEscape(GetBattlerAtPosition(B_POSITION_PLAYER_RIGHT)), 0);
        EXPECT_EQ(IsAbilityPreventingEscape(GetBattlerAtPosition(B_POSITION_OPPONENT_LEFT)), trapper + 1);
        EXPECT_EQ(IsAbilityPreventingEscape(GetBattlerAtPosition(B_POSITION_OPPONENT_RIGHT)), trapper + 1);
    }
}

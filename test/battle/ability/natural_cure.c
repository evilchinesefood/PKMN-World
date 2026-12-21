#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Natural Cure cures the user and not another party member when switching out with a hit escape move")
{
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_U_TURN) == EFFECT_HIT_ESCAPE);
        PLAYER(SPECIES_WOBBUFFET) { Status1(STATUS1_POISON); }
        PLAYER(SPECIES_CHANSEY) { Ability(ABILITY_NATURAL_CURE); Status1(STATUS1_POISON); }
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { SWITCH(player, 1); MOVE(opponent, MOVE_CELEBRATE); }
        TURN { MOVE(player, MOVE_U_TURN); MOVE(opponent, MOVE_CELEBRATE); SEND_OUT(player, 2); }
    } THEN {
        EXPECT_EQ(GetMonData(&gParties[B_TRAINER_PLAYER][0], MON_DATA_STATUS), STATUS1_POISON);
        EXPECT_EQ(GetMonData(&gParties[B_TRAINER_PLAYER][1], MON_DATA_STATUS), STATUS1_NONE);
    }
}

SINGLE_BATTLE_TEST("Natural Cure cures every non-volatile status when its user switches out")
{
    enum Ability ability = ABILITY_NATURAL_CURE;
    u32 status1;
    PARAMETRIZE { status1 = STATUS1_POISON; }
    PARAMETRIZE { status1 = STATUS1_TOXIC_POISON; }
    PARAMETRIZE { status1 = STATUS1_BURN; }
    PARAMETRIZE { status1 = STATUS1_PARALYSIS; }
    PARAMETRIZE { status1 = STATUS1_SLEEP_TURN(3); }
    PARAMETRIZE { status1 = STATUS1_FREEZE; }
    PARAMETRIZE { status1 = STATUS1_PARALYSIS; ability = ABILITY_SERENE_GRACE; }
    GIVEN {
        PLAYER(SPECIES_CHANSEY) { Ability(ability); Status1(status1); }
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_PIDGEY);
    } WHEN {
        TURN { SWITCH(player, 1); }
    } SCENE {
        SEND_IN_MESSAGE("Wynaut");
    } THEN {
        EXPECT_EQ(GetMonData(&gParties[B_TRAINER_PLAYER][0], MON_DATA_STATUS), ability == ABILITY_NATURAL_CURE ? STATUS1_NONE : status1);
    }
}

SINGLE_BATTLE_TEST("Natural Cure does not cure while its user stays in, and not when suppressed by Gastro Acid")
{
    bool32 suppressed;
    PARAMETRIZE { suppressed = FALSE; }
    PARAMETRIZE { suppressed = TRUE; }
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_GASTRO_ACID) == EFFECT_GASTRO_ACID);
        PLAYER(SPECIES_CHANSEY) { Ability(ABILITY_NATURAL_CURE); Status1(STATUS1_BURN); }
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_PIDGEY);
    } WHEN {
        TURN { MOVE(opponent, suppressed ? MOVE_GASTRO_ACID : MOVE_CELEBRATE); }
        if (suppressed)
            TURN { SWITCH(player, 1); }
    } THEN {
        EXPECT_EQ(GetMonData(&gParties[B_TRAINER_PLAYER][0], MON_DATA_STATUS), STATUS1_BURN);
    }
}

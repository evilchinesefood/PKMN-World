#include "global.h"
#include "test/battle.h"
#include "battle_util.h"
#include "event_data.h"
#include "item_use.h"
#include "pokemon_storage_system.h"

// USE_ITEM submits an action after item selection. Exercise both the shortcut's
// eligibility check and the Bag's refusal path before a Ball is spent.
static void CheckBallSelection(bool32 allowed)
{
    EXPECT_EQ(CanThrowBall(), allowed);
    EXPECT_EQ(CannotUseItemsInBattle(ITEM_POKE_BALL, &gParties[B_TRAINER_PLAYER][0]), !allowed);
}

DOUBLE_BATTLE_TEST("Poke Balls require exactly one remaining wild opponent on either side")
{
    bool32 faintLeft;
    PARAMETRIZE { faintLeft = FALSE; }
    PARAMETRIZE { faintLeft = TRUE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_ABRA);
        OPPONENT(SPECIES_KADABRA);
    } WHEN {
        TURN { MOVE(playerLeft, MOVE_CELEBRATE); }
    } THEN {
        // The doubles fixture sets up a trainer battle. Use the same positions
        // with wild battle rules for the selection checks.
        gBattleTypeFlags &= ~BATTLE_TYPE_TRAINER;
        CheckBallSelection(FALSE);
        if (faintLeft)
            opponentLeft->hp = 0;
        else
            opponentRight->hp = 0;
        CheckBallSelection(TRUE);
    }
}

WILD_BATTLE_TEST("Poke Balls require space in the party or PC, including the last box slot")
{
    GIVEN {
        for (u32 slot = 0; slot < PARTY_SIZE; slot++)
            PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_ABRA);
    } WHEN {
        TURN { MOVE(player, MOVE_CELEBRATE); }
    } THEN {
        for (u32 box = 0; box < TOTAL_BOXES_COUNT; box++)
            for (u32 slot = 0; slot < IN_BOX_COUNT; slot++)
                SetBoxMonAt(box, slot, &gParties[B_TRAINER_PLAYER][0].box);

        CheckBallSelection(FALSE);
        ZeroBoxMonAt(TOTAL_BOXES_COUNT - 1, IN_BOX_COUNT - 1);
        CheckBallSelection(TRUE);
        SetBoxMonAt(TOTAL_BOXES_COUNT - 1, IN_BOX_COUNT - 1, &gParties[B_TRAINER_PLAYER][0].box);
        ZeroMonData(&gParties[B_TRAINER_PLAYER][PARTY_SIZE - 1]);
        CheckBallSelection(TRUE);
    }
}

WILD_BATTLE_TEST("Poke Balls cannot target a semi-invulnerable opponent from Gen 4 onwards")
{
    enum Move move;
    u32 gen;
    PARAMETRIZE { move = MOVE_DIG; gen = GEN_3; }
    PARAMETRIZE { move = MOVE_DIG; gen = GEN_4; }
    PARAMETRIZE { move = MOVE_FLY; gen = GEN_4; }
    PARAMETRIZE { move = MOVE_DIVE; gen = GEN_4; }
    PARAMETRIZE { move = MOVE_PHANTOM_FORCE; gen = GEN_9; }

    GIVEN {
        WITH_CONFIG(B_SEMI_INVULNERABLE_CATCH, gen);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_ABRA);
    } WHEN {
        TURN { MOVE(opponent, move); }
    } THEN {
        EXPECT(IsSemiInvulnerable(GetBattlerAtPosition(B_POSITION_OPPONENT_LEFT), CHECK_ALL));
        CheckBallSelection(gen < GEN_4);
    }
}

WILD_BATTLE_TEST("Poke Balls cannot be thrown while WE_FLAG_NO_CATCHING is set")
{
    GIVEN {
        FLAG_SET(WE_FLAG_NO_CATCHING);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_ABRA);
    } WHEN {
        TURN { MOVE(player, MOVE_CELEBRATE); }
    } THEN {
        CheckBallSelection(FALSE);
        FlagClear(WE_FLAG_NO_CATCHING);
        CheckBallSelection(TRUE);
    }
}

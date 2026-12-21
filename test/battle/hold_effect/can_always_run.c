#include "global.h"
#include "battle_main.h"
#include "battle_util.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetItemHoldEffect(ITEM_SMOKE_BALL) == HOLD_EFFECT_CAN_ALWAYS_RUN);
}

// The runner has no RUN action, so these call the function that action calls. At Speed 1 against
// Speed 999 the first attempt fails whatever the RNG rolls, so only the item can let the holder go.
WILD_BATTLE_TEST("Smoke Ball lets a holder that cannot outspeed the wild Pokemon run away")
{
    enum Item item;
    PARAMETRIZE { item = ITEM_NONE; }
    PARAMETRIZE { item = ITEM_SMOKE_BALL; }
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(1); Item(item); }
        OPPONENT(SPECIES_WYNAUT) { Speed(999); }
    } WHEN {
        TURN { MOVE(player, MOVE_CELEBRATE); }
    } THEN {
        enum BattlerId battler = GetBattlerAtPosition(B_POSITION_PLAYER_LEFT);
        gBattleStruct->runTries = 0;
        EXPECT_EQ(TryRunFromBattle(battler), item == ITEM_SMOKE_BALL);
        EXPECT_EQ(gProtectStructs[battler].fleeType == FLEE_ITEM, item == ITEM_SMOKE_BALL);
    }
}

WILD_BATTLE_TEST("Smoke Ball lets its holder run from a trapping move but not switch out")
{
    enum Item item;
    enum Move move;
    PARAMETRIZE { item = ITEM_NONE;       move = MOVE_MEAN_LOOK; }
    PARAMETRIZE { item = ITEM_SMOKE_BALL; move = MOVE_MEAN_LOOK; }
    PARAMETRIZE { item = ITEM_NONE;       move = MOVE_WRAP; }
    PARAMETRIZE { item = ITEM_SMOKE_BALL; move = MOVE_WRAP; }
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_MEAN_LOOK) == EFFECT_MEAN_LOOK);
        ASSUME(MoveHasAdditionalEffect(MOVE_WRAP, MOVE_EFFECT_WRAP));
        PLAYER(SPECIES_WOBBUFFET) { Item(item); }
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(opponent, move); }
    } THEN {
        enum BattlerId battler = GetBattlerAtPosition(B_POSITION_PLAYER_LEFT);
        EXPECT_EQ(CanBattlerEscape(battler), FALSE); // What the switch menu checks
        EXPECT_EQ(IsRunningFromBattleImpossible(battler), item == ITEM_SMOKE_BALL ? BATTLE_RUN_SUCCESS : BATTLE_RUN_FORBIDDEN);
    }
}

WILD_BATTLE_TEST("Smoke Ball no longer helps once its holder has flung it")
{
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_FLING) == EFFECT_FLING);
        PLAYER(SPECIES_WOBBUFFET) { Speed(1); Item(ITEM_SMOKE_BALL); }
        OPPONENT(SPECIES_WYNAUT) { Speed(999); }
    } WHEN {
        TURN { MOVE(player, MOVE_FLING); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FLING, player);
    } THEN {
        enum BattlerId battler = GetBattlerAtPosition(B_POSITION_PLAYER_LEFT);
        gBattleStruct->runTries = 0;
        EXPECT_EQ(player->item, ITEM_NONE);
        EXPECT_EQ(TryRunFromBattle(battler), FALSE);
    }
}

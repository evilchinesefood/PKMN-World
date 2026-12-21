#include "global.h"
#include "test/battle.h"
#include "item_use.h"
#include "party_menu.h"

SINGLE_BATTLE_TEST("Ether restores the PP of one of a battler's moves by 10 ")
{
    GIVEN {
        ASSUME(gItemsInfo[ITEM_ETHER].battleUsage == EFFECT_ITEM_RESTORE_PP);
        ASSUME(gItemsInfo[ITEM_ETHER].type == ITEM_USE_PARTY_MENU_MOVES);
        PLAYER(SPECIES_WOBBUFFET) { MovesWithPP({MOVE_SCRATCH, 0}, {MOVE_CONFUSION, 20}); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { USE_ITEM(player, ITEM_ETHER, partyIndex: 0, move: MOVE_SCRATCH); }
    } THEN {
        EXPECT_EQ(player->pp[0], 10);
        EXPECT_EQ(player->pp[1], 20);
    }
}

SINGLE_BATTLE_TEST("Max Ether restores the PP of one of a battler's moves fully")
{
    GIVEN {
        ASSUME(gItemsInfo[ITEM_MAX_ETHER].battleUsage == EFFECT_ITEM_RESTORE_PP);
        ASSUME(gItemsInfo[ITEM_MAX_ETHER].type == ITEM_USE_PARTY_MENU_MOVES);
        PLAYER(SPECIES_WOBBUFFET) { MovesWithPP({MOVE_SCRATCH, 0}, {MOVE_CONFUSION, 20}); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { USE_ITEM(player, ITEM_MAX_ETHER, partyIndex: 0, move: MOVE_SCRATCH); }
    } THEN {
        EXPECT_EQ(player->pp[0], 35);
        EXPECT_EQ(player->pp[1], 20);
    }
}

SINGLE_BATTLE_TEST("Elixir restores the PP of all of a battler's moves by 10")
{
    GIVEN {
        ASSUME(gItemsInfo[ITEM_ELIXIR].battleUsage == EFFECT_ITEM_RESTORE_PP);
        ASSUME(gItemsInfo[ITEM_ELIXIR].type == ITEM_USE_PARTY_MENU);
        PLAYER(SPECIES_WOBBUFFET) { MovesWithPP({MOVE_SCRATCH, 0}, {MOVE_CONFUSION, 0}, {MOVE_SCRATCH, 0}, {MOVE_GROWL, 0}); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { USE_ITEM(player, ITEM_ELIXIR, partyIndex: 0); }
    } THEN {
        EXPECT_EQ(player->pp[0], 10);
        EXPECT_EQ(player->pp[1], 10);
        EXPECT_EQ(player->pp[2], 10);
        EXPECT_EQ(player->pp[3], 10);
    }
}

SINGLE_BATTLE_TEST("Max Elixir restores the PP of all of a battler's moves fully")
{
    GIVEN {
        ASSUME(gItemsInfo[ITEM_MAX_ELIXIR].battleUsage == EFFECT_ITEM_RESTORE_PP);
        ASSUME(gItemsInfo[ITEM_MAX_ELIXIR].type == ITEM_USE_PARTY_MENU);
        PLAYER(SPECIES_WOBBUFFET) { MovesWithPP({MOVE_SCRATCH, 0}, {MOVE_CONFUSION, 0}, {MOVE_SCRATCH, 0}, {MOVE_GROWL, 0}); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { USE_ITEM(player, ITEM_MAX_ELIXIR, partyIndex: 0); }
    } THEN {
        EXPECT_EQ(player->pp[0], 35);
        EXPECT_EQ(player->pp[1], 25);
        EXPECT_EQ(player->pp[2], 35);
        EXPECT_EQ(player->pp[3], 40);
    }
}

// USE_ITEM bypasses the party menu, so check its real gate on a reserve
// whose move PP has not been changed by taking a turn.
SINGLE_BATTLE_TEST("Ether requires missing PP on the selected move, Elixir accepts any depleted slot")
{
    u32 depleted = 0;
    // Also try a completely full moveset.
    for (u32 slot = 0; slot <= MAX_MON_MOVES; slot++)
        PARAMETRIZE { depleted = slot; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WYNAUT) { Moves(MOVE_SCRATCH, MOVE_CONFUSION, MOVE_GROWL, MOVE_TRICK); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_CELEBRATE); }
    } THEN {
        struct Pokemon *mon = &gParties[B_TRAINER_PLAYER][1];
        gPartyMenu.slotId = 1;
        if (depleted < MAX_MON_MOVES)
        {
            u8 pp = GetMonData(mon, MON_DATA_PP1 + depleted) - 1;
            SetMonData(mon, MON_DATA_PP1 + depleted, &pp);
        }

        for (u32 slot = 0; slot < MAX_MON_MOVES; slot++)
        {
            gPartyMenu.data1 = slot;
            EXPECT_EQ(CannotUseItemsInBattle(ITEM_ETHER, mon), slot != depleted);
            EXPECT_EQ(CannotUseItemsInBattle(ITEM_MAX_ETHER, mon), slot != depleted);
        }
        EXPECT_EQ(CannotUseItemsInBattle(ITEM_ELIXIR, mon), depleted == MAX_MON_MOVES);
        EXPECT_EQ(CannotUseItemsInBattle(ITEM_MAX_ELIXIR, mon), depleted == MAX_MON_MOVES);
    }
}

MULTI_BATTLE_TEST("Elixir used on a benched Pokemon does not restore the partner trainer's Pokemon in the same party slot")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WYNAUT) { MovesWithPP({MOVE_SCRATCH, 5}); }
        PARTNER(SPECIES_WOBBUFFET);
        PARTNER(SPECIES_CHARMANDER) { MovesWithPP({MOVE_SCRATCH, 1}); }
        OPPONENT_A(SPECIES_WOBBUFFET);
        OPPONENT_B(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { SWITCH(playerRight, 1); }
        TURN { USE_ITEM(playerLeft, ITEM_ELIXIR, partyIndex: 1); }
    } THEN {
        EXPECT_EQ(playerRight->species, SPECIES_CHARMANDER);
        EXPECT_EQ(playerRight->pp[0], 1);
        EXPECT_EQ(GetMonData(&gParties[B_TRAINER_PLAYER][1], MON_DATA_PP1), 15);
    }
}

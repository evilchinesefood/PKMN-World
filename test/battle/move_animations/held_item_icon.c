#include "global.h"
#include "test/battle.h"

// Knock Off and the theft moves draw the removed item's icon (#1029). all_anims.c plays every move, but against
// targets that hold nothing, so the icon animations themselves never ran in the test ROM. These play them to the
// end with animations on. An assertion or a task or sprite left behind would stop the battle and fail the test.

SINGLE_BATTLE_TEST("Move Animation Test: Knock Off plays its item icon three times in one battle")
{
    u16 j, nTurns = 3;
    FORCE_MOVE_ANIM(TRUE);

    GIVEN {
        ASSUME(GetMoveEffect(MOVE_KNOCK_OFF) == EFFECT_KNOCK_OFF);
        PLAYER(SPECIES_WOBBUFFET) { Item(ITEM_LEFTOVERS); }
        PLAYER(SPECIES_WYNAUT) { Item(ITEM_ORAN_BERRY); }
        PLAYER(SPECIES_WOBBUFFET) { Item(ITEM_SITRUS_BERRY); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        // A new holder each turn, so the icon is loaded and released three times in one battle.
        TURN { MOVE(opponent, MOVE_KNOCK_OFF); }
        TURN { SWITCH(player, 1); MOVE(opponent, MOVE_KNOCK_OFF); }
        TURN { SWITCH(player, 2); MOVE(opponent, MOVE_KNOCK_OFF); }
    } SCENE {
        for (j = 0; j < nTurns; j++)
        {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_KNOCK_OFF, opponent);
            ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_ITEM_KNOCKOFF, player);
        }
    } THEN {
        FORCE_MOVE_ANIM(FALSE);
        EXPECT_EQ(player->item, ITEM_NONE);
    }
}

SINGLE_BATTLE_TEST("Move Animation Test: Knock Off plays its item icon on the opposing side")
{
    FORCE_MOVE_ANIM(TRUE);

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET) { Item(ITEM_LEFTOVERS); }
    } WHEN {
        TURN { MOVE(player, MOVE_KNOCK_OFF); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_KNOCK_OFF, player);
        ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_ITEM_KNOCKOFF, opponent);
    } THEN {
        FORCE_MOVE_ANIM(FALSE);
        EXPECT_EQ(opponent->item, ITEM_NONE);
    }
}

SINGLE_BATTLE_TEST("Move Animation Test: Thief and Covet play the stolen item's icon")
{
    enum Move move;
    PARAMETRIZE { move = MOVE_THIEF; }
    PARAMETRIZE { move = MOVE_COVET; }
    FORCE_MOVE_ANIM(TRUE);

    GIVEN {
        ASSUME(GetMoveEffect(MOVE_THIEF) == EFFECT_STEAL_ITEM);
        ASSUME(GetMoveEffect(MOVE_COVET) == EFFECT_STEAL_ITEM);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET) { Item(ITEM_LEFTOVERS); }
    } WHEN {
        TURN { MOVE(player, move); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, player);
        ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_ITEM_STEAL, opponent);
    } THEN {
        FORCE_MOVE_ANIM(FALSE);
        EXPECT_EQ(player->item, ITEM_LEFTOVERS);
        EXPECT_EQ(opponent->item, ITEM_NONE);
    }
}

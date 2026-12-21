#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_RECYCLE) == EFFECT_RECYCLE);
}


SINGLE_BATTLE_TEST("Recycle brings back a consumed item, which can be used again")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Item(ITEM_LUM_BERRY); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, MOVE_THUNDER_WAVE); }
        TURN { MOVE(player, MOVE_RECYCLE); }
        TURN { MOVE(opponent, MOVE_THUNDER_WAVE); }
        TURN { MOVE(player, MOVE_RECYCLE); }
    } SCENE {
        STATUS_ICON(player, paralysis: TRUE);
        STATUS_ICON(player, none: TRUE);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_RECYCLE, player);
        MESSAGE("Wobbuffet found one Lum Berry!");
        STATUS_ICON(player, paralysis: TRUE);
        STATUS_ICON(player, none: TRUE);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_RECYCLE, player);
        MESSAGE("Wobbuffet found one Lum Berry!");
    } THEN {
        EXPECT_EQ(player->item, ITEM_LUM_BERRY);
        EXPECT_EQ(player->status1, STATUS1_NONE);
    }
}

SINGLE_BATTLE_TEST("Recycle fails if the user consumed nothing or lost its item to Knock Off")
{
    enum Item item;
    enum Move move;

    PARAMETRIZE { item = ITEM_NONE;      move = MOVE_CELEBRATE; }
    PARAMETRIZE { item = ITEM_LEFTOVERS; move = MOVE_CELEBRATE; }
    PARAMETRIZE { item = ITEM_LEFTOVERS; move = MOVE_KNOCK_OFF; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Item(item); Speed(1); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(2); }
    } WHEN {
        TURN { MOVE(opponent, move); MOVE(player, MOVE_RECYCLE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, opponent);
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_RECYCLE, player);
        MESSAGE("But it failed!");
    } THEN {
        EXPECT_EQ(player->item, move == MOVE_KNOCK_OFF ? ITEM_NONE : item);
    }
}

SINGLE_BATTLE_TEST("Recycle fails while the user holds another item")
{
    enum Move move;

    PARAMETRIZE { move = MOVE_TRICK; }
    PARAMETRIZE { move = MOVE_CELEBRATE; }

    GIVEN {
        ASSUME(GetMoveEffect(MOVE_TRICK) == EFFECT_TRICK);
        PLAYER(SPECIES_WOBBUFFET) { Item(ITEM_LUM_BERRY); }
        OPPONENT(SPECIES_WOBBUFFET) { Item(ITEM_LEFTOVERS); }
    } WHEN {
        TURN { MOVE(opponent, MOVE_THUNDER_WAVE); }
        TURN { MOVE(player, move); }
        TURN { MOVE(player, MOVE_RECYCLE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, player);
        if (move == MOVE_TRICK) {
            NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_RECYCLE, player);
            MESSAGE("But it failed!");
        } else {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_RECYCLE, player);
        }
    } THEN {
        EXPECT_EQ(player->item, move == MOVE_TRICK ? ITEM_LEFTOVERS : ITEM_LUM_BERRY);
    }
}

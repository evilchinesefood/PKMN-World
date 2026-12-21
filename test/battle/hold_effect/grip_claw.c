#include "global.h"
#include "test/battle.h"

// Grip Claw's turn counts are covered in test/battle/move_effect_secondary/wrap.c.

SINGLE_BATTLE_TEST("Grip Claw's duration is fixed when the move lands, even if the item is lost")
{
    GIVEN {
        ASSUME(GetItemHoldEffect(ITEM_GRIP_CLAW) == HOLD_EFFECT_GRIP_CLAW);
        ASSUME(GetMoveEffect(MOVE_KNOCK_OFF) == EFFECT_KNOCK_OFF);
        WITH_CONFIG(B_BINDING_TURNS, GEN_5);
        PLAYER(SPECIES_WOBBUFFET) { Item(ITEM_GRIP_CLAW); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_WRAP); MOVE(opponent, MOVE_KNOCK_OFF); }
        for (u32 j = 0; j < 7; j++)
            TURN {}
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_WRAP, player);
        HP_BAR(opponent);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_KNOCK_OFF, opponent);
        for (u32 j = 0; j < 7; j++)
        {
            ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_TURN_TRAP, opponent);
            HP_BAR(opponent);
        }
        NOT HP_BAR(opponent);
    } THEN {
        EXPECT_EQ(player->item, ITEM_NONE);
    }
}

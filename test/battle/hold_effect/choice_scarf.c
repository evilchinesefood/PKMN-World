#include "global.h"
#include "test/battle.h"
#include "battle_util.h"

SINGLE_BATTLE_TEST("Choice Scarf increases Speed by 50 percent")
{
    enum Item item;
    u32 speed;
    PARAMETRIZE { item = ITEM_NONE; speed = 149; }
    PARAMETRIZE { item = ITEM_CHOICE_SCARF; speed = 149; }
    PARAMETRIZE { item = ITEM_CHOICE_SCARF; speed = 151; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(100); Item(item); }
        OPPONENT(SPECIES_WYNAUT) { Speed(speed); }
    } WHEN {
        TURN { MOVE(player, MOVE_SCRATCH); }
    } SCENE {
        if (item == ITEM_CHOICE_SCARF && speed < 150) {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
            ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, opponent);
        } else {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, opponent);
            ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        }
    }
}

SINGLE_BATTLE_TEST("Choice items lock the selected move until the holder switches out")
{
    enum Item item = ITEM_NONE;
    bool32 switchOut = FALSE;
    static const enum Item items[] = { ITEM_CHOICE_BAND, ITEM_CHOICE_SPECS, ITEM_CHOICE_SCARF };

    for (u32 j = 0; j < ARRAY_COUNT(items); j++) {
        PARAMETRIZE { item = items[j]; switchOut = FALSE; }
        PARAMETRIZE { item = items[j]; switchOut = TRUE; }
    }
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Item(item); Moves(MOVE_CELEBRATE, MOVE_SCRATCH, MOVE_POUND, MOVE_GROWL); }
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_SCRATCH); }
        if (switchOut) {
            TURN { SWITCH(player, 1); }
            TURN { SWITCH(player, 0); }
        }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        if (switchOut) {
            SEND_IN_MESSAGE("Wynaut");
            SEND_IN_MESSAGE("Wobbuffet");
        }
    } THEN {
        enum BattlerId battler = GetBattlerAtPosition(B_POSITION_PLAYER_LEFT);
        EXPECT_EQ(CheckMoveLimitations(battler, 0, MOVE_LIMITATION_CHOICE_ITEM), switchOut ? 0 : ALL_MOVES_MASK ^ (1 << 1));
    }
}

SINGLE_BATTLE_TEST("Choice items force Struggle when Disable blocks the holder's chosen move")
{
    enum Item item;
    PARAMETRIZE { item = ITEM_CHOICE_BAND; }
    PARAMETRIZE { item = ITEM_CHOICE_SPECS; }
    PARAMETRIZE { item = ITEM_CHOICE_SCARF; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Item(item); Moves(MOVE_CELEBRATE, MOVE_SCRATCH); }
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(player, MOVE_SCRATCH); MOVE(opponent, MOVE_DISABLE); }
        TURN { FORCED_MOVE(player); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        MESSAGE("Wobbuffet's Scratch was disabled!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_STRUGGLE, player);
        HP_BAR(opponent);
        HP_BAR(player);
    } THEN {
        EXPECT(player->volatiles.disabledMove == MOVE_SCRATCH);
        EXPECT_EQ(CheckMoveLimitations(GetBattlerAtPosition(B_POSITION_PLAYER_LEFT), 0, MOVE_LIMITATIONS_ALL), ALL_MOVES_MASK);
    }
}

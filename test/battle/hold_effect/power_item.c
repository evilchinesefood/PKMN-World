#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("All six Power Items halve the holder's Speed")
{
    static const enum Item items[] = { ITEM_POWER_WEIGHT, ITEM_POWER_BRACER, ITEM_POWER_BELT, ITEM_POWER_LENS, ITEM_POWER_BAND, ITEM_POWER_ANKLET };
    enum Item item = ITEM_NONE;
    u32 speed = 0;
    for (u32 j = 0; j < ARRAY_COUNT(items); j++) {
        PARAMETRIZE { item = items[j]; speed = 49; }
        PARAMETRIZE { item = items[j]; speed = 51; }
    }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(100); Item(item); }
        OPPONENT(SPECIES_WYNAUT) { Speed(speed); }
    } WHEN {
        TURN { MOVE(player, MOVE_SCRATCH); }
    } SCENE {
        if (speed == 49) {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
            ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, opponent);
        } else {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, opponent);
            ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        }
    }
}

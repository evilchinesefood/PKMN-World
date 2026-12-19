#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Heavy-Duty Boots prevent entry damage, poison and Speed loss from stacked hazards")
{
    enum Item item;
    PARAMETRIZE { item = ITEM_NONE; }
    PARAMETRIZE { item = ITEM_HEAVY_DUTY_BOOTS; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WYNAUT) { Item(item); MaxHP(160); HP(160); }
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(opponent, MOVE_SPIKES); }
        TURN { MOVE(opponent, MOVE_STEALTH_ROCK); }
        TURN { MOVE(opponent, MOVE_TOXIC_SPIKES); }
        TURN { MOVE(opponent, MOVE_STICKY_WEB); }
        TURN { SWITCH(player, 1); SWITCH(opponent, 1); }
    } SCENE {
        SEND_IN_MESSAGE("Wynaut");
        if (item == ITEM_HEAVY_DUTY_BOOTS) {
            NONE_OF {
                HP_BAR(player);
                STATUS_ICON(player, poison: TRUE);
            }
        } else {
            HP_BAR(player);
            HP_BAR(player);
        }
    } THEN {
        EXPECT_EQ(player->statStages[STAT_SPEED], DEFAULT_STAT_STAGE - (item == ITEM_NONE));
        EXPECT_EQ(player->status1, item == ITEM_NONE ? STATUS1_POISON : STATUS1_NONE);
        EXPECT_EQ(player->hp, item == ITEM_NONE ? 100 : 160);
    }
}

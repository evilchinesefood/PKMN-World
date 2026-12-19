#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Terrain Extender gives each terrain eight turns even if the setter leaves")
{
    enum Move move = MOVE_NONE;
    enum Item item = ITEM_NONE;
    static const enum Move moves[] = { MOVE_GRASSY_TERRAIN, MOVE_ELECTRIC_TERRAIN, MOVE_PSYCHIC_TERRAIN, MOVE_MISTY_TERRAIN };
    for (u32 j = 0; j < ARRAY_COUNT(moves); j++) {
        PARAMETRIZE { move = moves[j]; item = ITEM_NONE; }
        PARAMETRIZE { move = moves[j]; item = ITEM_TERRAIN_EXTENDER; }
    }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Item(item); }
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, move); }
        TURN { SWITCH(player, 1); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, player);
        SEND_IN_MESSAGE("Wynaut");
    } THEN {
        EXPECT(gFieldStatuses & STATUS_FIELD_TERRAIN_ANY);
        EXPECT_EQ(gFieldTimers.terrainTimerTotal, item == ITEM_NONE ? 5 : 8);
        EXPECT_EQ(gFieldTimers.terrainTimer, item == ITEM_NONE ? 3 : 6);
    }
}

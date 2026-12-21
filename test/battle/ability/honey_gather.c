#include "global.h"
#include "test/battle.h"

WILD_BATTLE_TEST("Honey Gather finds Honey after half of battles at level 100")
{
    PASSES_RANDOMLY(50, 100);
    GIVEN {
        PLAYER(SPECIES_TEDDIURSA) { Ability(ABILITY_HONEY_GATHER); Level(100); }
        OPPONENT(SPECIES_WOBBUFFET) { HP(1); }
    } WHEN {
        TURN { MOVE(player, MOVE_SCRATCH); }
    } SCENE {
        MESSAGE("The wild Wobbuffet fainted!");
    } THEN {
        EXPECT_EQ(GetMonData(&gParties[B_TRAINER_PLAYER][0], MON_DATA_HELD_ITEM), ITEM_HONEY);
    }
}

WILD_BATTLE_TEST("Honey Gather never replaces a held item")
{
    PASSES_RANDOMLY(100, 100);
    GIVEN {
        PLAYER(SPECIES_TEDDIURSA) { Ability(ABILITY_HONEY_GATHER); Level(100); Item(ITEM_POTION); }
        OPPONENT(SPECIES_WOBBUFFET) { HP(1); }
    } WHEN {
        TURN { MOVE(player, MOVE_SCRATCH); }
    } SCENE {
        MESSAGE("The wild Wobbuffet fainted!");
    } THEN {
        EXPECT_EQ(GetMonData(&gParties[B_TRAINER_PLAYER][0], MON_DATA_HELD_ITEM), ITEM_POTION);
    }
}

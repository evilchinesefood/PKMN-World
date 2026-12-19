#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Wandering Spirit copied ability triggers on fainted mon")
{
    GIVEN {
        PLAYER(SPECIES_EKANS) { Ability(ABILITY_INTIMIDATE); }
        PLAYER(SPECIES_WOBBUFFET)
        OPPONENT(SPECIES_YAMASK_GALAR) { HP(1); Ability(ABILITY_WANDERING_SPIRIT); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_POISON_FANG); SEND_OUT(opponent, 1); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_POISON_FANG, player);
        ABILITY_POPUP(opponent, ABILITY_INTIMIDATE);
    }
}

SINGLE_BATTLE_TEST("Wandering Spirit swaps abilities on contact unless the defender holds Ability Shield")
{
    enum Item item;
    enum Move move;
    PARAMETRIZE { move = MOVE_AQUA_JET; item = ITEM_NONE; }
    PARAMETRIZE { move = MOVE_WATER_GUN; item = ITEM_NONE; }
    PARAMETRIZE { move = MOVE_AQUA_JET; item = ITEM_ABILITY_SHIELD; }

    GIVEN {
        ASSUME(MoveMakesContact(MOVE_AQUA_JET));
        ASSUME(!MoveMakesContact(MOVE_WATER_GUN));
        PLAYER(SPECIES_SQUIRTLE) { Ability(ABILITY_TORRENT); }
        OPPONENT(SPECIES_YAMASK_GALAR) { Item(item); Ability(ABILITY_WANDERING_SPIRIT); }
    } WHEN {
        TURN { MOVE(player, move); }
    } SCENE {
        HP_BAR(opponent);
    } THEN {
        if (move == MOVE_AQUA_JET && item == ITEM_NONE) {
            EXPECT_EQ(player->ability, ABILITY_WANDERING_SPIRIT);
            EXPECT_EQ(opponent->ability, ABILITY_TORRENT);
        } else {
            EXPECT_EQ(player->ability, ABILITY_TORRENT);
            EXPECT_EQ(opponent->ability, ABILITY_WANDERING_SPIRIT);
        }
    }
}

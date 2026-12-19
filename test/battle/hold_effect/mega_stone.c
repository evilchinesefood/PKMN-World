#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Charizard's Mega Stone determines its form, type and ability")
{
    enum Item item;
    PARAMETRIZE { item = ITEM_CHARIZARDITE_X; }
    PARAMETRIZE { item = ITEM_CHARIZARDITE_Y; }

    GIVEN {
        PLAYER(SPECIES_CHARIZARD) { Item(item); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_CELEBRATE, gimmick: GIMMICK_MEGA); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, player);
    } THEN {
        EXPECT_EQ(player->item, item);
        EXPECT_EQ(player->types[0], TYPE_FIRE);
        if (item == ITEM_CHARIZARDITE_X) {
            EXPECT_EQ(player->species, SPECIES_CHARIZARD_MEGA_X);
            EXPECT_EQ(player->types[1], TYPE_DRAGON);
            EXPECT_EQ(player->ability, ABILITY_TOUGH_CLAWS);
        } else {
            EXPECT_EQ(player->species, SPECIES_CHARIZARD_MEGA_Y);
            EXPECT_EQ(player->types[1], TYPE_FLYING);
            EXPECT_EQ(player->ability, ABILITY_DROUGHT);
        }
    }
}

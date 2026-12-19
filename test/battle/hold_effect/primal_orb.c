#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("A primal orb only triggers Reversion once across repeated switches")
{
    enum Species species;
    enum Item item;
    PARAMETRIZE { species = SPECIES_GROUDON; item = ITEM_RED_ORB; }
    PARAMETRIZE { species = SPECIES_KYOGRE; item = ITEM_BLUE_ORB; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(species) { Item(item); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { SWITCH(player, 1); }
        TURN { SWITCH(player, 0); }
        TURN { SWITCH(player, 1); }
    } SCENE {
        ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_PRIMAL_REVERSION, player);
        NOT ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_PRIMAL_REVERSION, player);
    } THEN {
        EXPECT_EQ(player->item, item);
        EXPECT_EQ(player->species, species == SPECIES_GROUDON ? SPECIES_GROUDON_PRIMAL : SPECIES_KYOGRE_PRIMAL);
        EXPECT(gBattleWeather & (species == SPECIES_GROUDON ? B_WEATHER_SUN_PRIMAL : B_WEATHER_RAIN_PRIMAL));
    }
}

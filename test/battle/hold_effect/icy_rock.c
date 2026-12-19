#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Icy Rock extends snow to eight turns from both moves and abilities")
{
    enum Item item;
    bool32 ability;
    PARAMETRIZE { item = ITEM_DAMP_ROCK; ability = FALSE; }
    PARAMETRIZE { item = ITEM_ICY_ROCK; ability = FALSE; }
    PARAMETRIZE { item = ITEM_NONE; ability = TRUE; }
    PARAMETRIZE { item = ITEM_ICY_ROCK; ability = TRUE; }

    GIVEN {
        WITH_CONFIG(B_ABILITY_WEATHER, GEN_6);
        WITH_CONFIG(B_SNOW_WARNING, GEN_9);
        if (ability)
            PLAYER(SPECIES_ABOMASNOW) { Ability(ABILITY_SNOW_WARNING); Item(item); }
        else
            PLAYER(SPECIES_WOBBUFFET) { Item(item); }
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        if (ability)
            TURN {}
        else
            TURN { MOVE(player, MOVE_SNOWSCAPE); }
    } THEN {
        EXPECT(gBattleWeather & B_WEATHER_SNOW);
        EXPECT_EQ(gBattleStruct->weatherDurationTotal, item == ITEM_ICY_ROCK ? 8 : 5);
        EXPECT_EQ(gBattleStruct->weatherDuration, item == ITEM_ICY_ROCK ? 7 : 4);
    }
}

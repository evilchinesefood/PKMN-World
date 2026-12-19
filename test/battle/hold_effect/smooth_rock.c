#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Smooth Rock extends sandstorm to eight turns from both moves and abilities")
{
    enum Item item;
    bool32 ability;
    PARAMETRIZE { item = ITEM_DAMP_ROCK; ability = FALSE; }
    PARAMETRIZE { item = ITEM_SMOOTH_ROCK; ability = FALSE; }
    PARAMETRIZE { item = ITEM_NONE; ability = TRUE; }
    PARAMETRIZE { item = ITEM_SMOOTH_ROCK; ability = TRUE; }

    GIVEN {
        WITH_CONFIG(B_ABILITY_WEATHER, GEN_6);
        if (ability)
            PLAYER(SPECIES_TYRANITAR) { Ability(ABILITY_SAND_STREAM); Item(item); }
        else
            PLAYER(SPECIES_WOBBUFFET) { Item(item); }
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        if (ability)
            TURN {}
        else
            TURN { MOVE(player, MOVE_SANDSTORM); }
    } THEN {
        EXPECT(gBattleWeather & B_WEATHER_SANDSTORM);
        EXPECT_EQ(gBattleStruct->weatherDurationTotal, item == ITEM_SMOOTH_ROCK ? 8 : 5);
        EXPECT_EQ(gBattleStruct->weatherDuration, item == ITEM_SMOOTH_ROCK ? 7 : 4);
    }
}

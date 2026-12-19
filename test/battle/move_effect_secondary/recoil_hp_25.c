#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Struggle recoil rounds a quarter of maximum HP to the nearest point with a minimum of one")
{
    u32 hp, recoil;
    PARAMETRIZE { hp = 2; recoil = 1; }
    PARAMETRIZE { hp = 101; recoil = 25; }
    PARAMETRIZE { hp = 102; recoil = 26; }
    PARAMETRIZE { hp = 103; recoil = 26; }

    GIVEN {
        ASSUME(B_UPDATED_MOVE_DATA >= GEN_5);
        PLAYER(SPECIES_GEODUDE) { Ability(ABILITY_ROCK_HEAD); MaxHP(hp); HP(hp); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_STRUGGLE); }
    } SCENE {
        HP_BAR(opponent);
        HP_BAR(player, hp: hp - recoil);
    } THEN {
        EXPECT_EQ(player->hp, hp - recoil);
    }
}

#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Soft-Boiled and Milk Drink restore half of the user's max HP and fail at full HP")
{
    enum Move move;
    u32 hp, expected;

    PARAMETRIZE { move = MOVE_SOFT_BOILED; hp = 1;   expected = 101; }
    PARAMETRIZE { move = MOVE_SOFT_BOILED; hp = 150; expected = 200; }
    PARAMETRIZE { move = MOVE_SOFT_BOILED; hp = 200; expected = 200; }
    PARAMETRIZE { move = MOVE_MILK_DRINK;  hp = 1;   expected = 101; }
    PARAMETRIZE { move = MOVE_MILK_DRINK;  hp = 150; expected = 200; }
    PARAMETRIZE { move = MOVE_MILK_DRINK;  hp = 200; expected = 200; }

    GIVEN {
        ASSUME(GetMoveEffect(move) == EFFECT_SOFTBOILED);
        PLAYER(SPECIES_WOBBUFFET) { HP(hp); MaxHP(200); }
        OPPONENT(SPECIES_WOBBUFFET) { HP(1); MaxHP(200); }
    } WHEN {
        TURN { MOVE(player, move); }
    } SCENE {
        if (hp == 200) {
            NOT ANIMATION(ANIM_TYPE_MOVE, move, player);
            MESSAGE("Wobbuffet's HP is full!");
        } else {
            ANIMATION(ANIM_TYPE_MOVE, move, player);
            HP_BAR(player, hp: expected);
            MESSAGE("Wobbuffet's HP was restored.");
        }
    } THEN {
        EXPECT_EQ(player->hp, expected);
        EXPECT_EQ(opponent->hp, 1);
    }
}

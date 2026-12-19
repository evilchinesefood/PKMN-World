#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Black Sludge heals Poison types by 1/16 and damages other types by 1/8")
{
    bool32 poison;
    PARAMETRIZE { poison = FALSE; }
    PARAMETRIZE { poison = TRUE; }

    GIVEN {
        PLAYER(poison ? SPECIES_EKANS : SPECIES_WOBBUFFET) { MaxHP(160); HP(100); Item(ITEM_BLACK_SLUDGE); }
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN {}
        TURN {}
    } SCENE {
        HP_BAR(player, hp: poison ? 110 : 80);
        HP_BAR(player, hp: poison ? 120 : 60);
    } THEN {
        EXPECT_EQ(player->item, ITEM_BLACK_SLUDGE);
        EXPECT_EQ(player->hp, poison ? 120 : 60);
    }
}

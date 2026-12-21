#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Wimp Out switches its user out when damage takes it below half HP")
{
    u32 hp;
    PARAMETRIZE { hp = 201; } // Crosses half
    PARAMETRIZE { hp = 400; } // Stays above half
    PARAMETRIZE { hp = 200; } // Already at half
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WIMPOD) { Ability(ABILITY_WIMP_OUT); MaxHP(400); HP(hp); }
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        if (hp == 201)
            TURN { MOVE(player, MOVE_SCRATCH); SEND_OUT(opponent, 1); }
        else
            TURN { MOVE(player, MOVE_SCRATCH); }
    } SCENE {
        HP_BAR(opponent);
        if (hp == 201)
            ABILITY_POPUP(opponent, ABILITY_WIMP_OUT);
        else
            NOT ABILITY_POPUP(opponent, ABILITY_WIMP_OUT);
    } THEN {
        EXPECT_EQ(opponent->species, hp == 201 ? SPECIES_WYNAUT : SPECIES_WIMPOD);
    }
}

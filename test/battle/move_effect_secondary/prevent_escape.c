#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Baton Pass keeps a trapping attack's effect only when the trapped Pokemon passes")
{
    enum Move move;
    bool32 trappedPasses;
    static const enum Move moves[] = { MOVE_THOUSAND_WAVES, MOVE_SPIRIT_SHACKLE, MOVE_ANCHOR_SHOT };

    for (u32 j = 0; j < ARRAY_COUNT(moves); j++) {
        PARAMETRIZE { move = moves[j]; trappedPasses = TRUE; }
        PARAMETRIZE { move = moves[j]; trappedPasses = FALSE; }
    }

    GIVEN {
        WITH_CONFIG(B_BATON_PASS_TRAPPING, GEN_5);
        ASSUME(MoveHasAdditionalEffect(move, MOVE_EFFECT_PREVENT_ESCAPE));
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(opponent, move); }
        if (trappedPasses)
            TURN { MOVE(player, MOVE_BATON_PASS); SEND_OUT(player, 1); }
        else
            TURN { MOVE(opponent, MOVE_BATON_PASS); SEND_OUT(opponent, 1); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, opponent);
        HP_BAR(player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_BATON_PASS, trappedPasses ? player : opponent);
    } THEN {
        EXPECT(player->volatiles.escapePrevention == trappedPasses);
        EXPECT(!opponent->volatiles.escapePrevention);
    }
}

#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_SAFEGUARD) == EFFECT_SAFEGUARD);
}


DOUBLE_BATTLE_TEST("Safeguard protects the user's whole side, and only that side, from status moves")
{
    enum Move move;

    PARAMETRIZE { move = MOVE_THUNDER_WAVE; }
    PARAMETRIZE { move = MOVE_TOXIC; }
    PARAMETRIZE { move = MOVE_WILL_O_WISP; }
    PARAMETRIZE { move = MOVE_SPORE; }
    PARAMETRIZE { move = MOVE_CONFUSE_RAY; }
    PARAMETRIZE { move = MOVE_YAWN; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(4); }
        PLAYER(SPECIES_WYNAUT) { Speed(1); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(3); }
        OPPONENT(SPECIES_WYNAUT) { Speed(2); }
    } WHEN {
        TURN {
            MOVE(playerLeft, MOVE_SAFEGUARD);
            MOVE(opponentLeft, move, target: playerLeft);
            MOVE(opponentRight, move, target: playerRight);
            MOVE(playerRight, move, target: opponentLeft);
        }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SAFEGUARD, playerLeft);
        MESSAGE("Your team cloaked itself in a mystical veil!");
        NOT ANIMATION(ANIM_TYPE_MOVE, move, opponentLeft);
        MESSAGE("Wobbuffet is protected by Safeguard!");
        NOT ANIMATION(ANIM_TYPE_MOVE, move, opponentRight);
        MESSAGE("Wynaut is protected by Safeguard!");
        ANIMATION(ANIM_TYPE_MOVE, move, playerRight);
    } THEN {
        EXPECT_EQ(playerLeft->status1, STATUS1_NONE);
        EXPECT_EQ(playerRight->status1, STATUS1_NONE);
        EXPECT_EQ((u32)playerLeft->volatiles.confusionTurns, 0);
        EXPECT_EQ((u32)playerRight->volatiles.confusionTurns, 0);
        EXPECT_EQ((u32)playerLeft->volatiles.yawn, 0);
        EXPECT_EQ((u32)playerRight->volatiles.yawn, 0);
        EXPECT(opponentLeft->status1 != STATUS1_NONE || opponentLeft->volatiles.confusionTurns != 0 || opponentLeft->volatiles.yawn != 0);
    }
}

SINGLE_BATTLE_TEST("Safeguard stops an attack's added status but not its damage")
{
    enum Move move;

    PARAMETRIZE { move = MOVE_SAFEGUARD; }
    PARAMETRIZE { move = MOVE_CELEBRATE; }

    GIVEN {
        ASSUME(MoveHasAdditionalEffect(MOVE_NUZZLE, MOVE_EFFECT_PARALYSIS));
        PLAYER(SPECIES_WOBBUFFET) { Speed(2); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(1); }
    } WHEN {
        TURN { MOVE(player, move); MOVE(opponent, MOVE_NUZZLE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_NUZZLE, opponent);
        HP_BAR(player);
        if (move == MOVE_SAFEGUARD)
            NOT STATUS_ICON(player, paralysis: TRUE);
        else
            STATUS_ICON(player, paralysis: TRUE);
    }
}

SINGLE_BATTLE_TEST("Safeguard lasts five turns and fails without restarting the count while it is active")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(2); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(1); }
    } WHEN {
        TURN { MOVE(player, MOVE_SAFEGUARD); }
        TURN {}
        TURN { MOVE(player, MOVE_SAFEGUARD); }
        TURN {}
        TURN { MOVE(opponent, MOVE_THUNDER_WAVE); }
        TURN { MOVE(opponent, MOVE_THUNDER_WAVE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SAFEGUARD, player);
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_SAFEGUARD, player);
        MESSAGE("But it failed!");
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_THUNDER_WAVE, opponent);
        MESSAGE("Wobbuffet is protected by Safeguard!");
        MESSAGE("Your team is no longer protected by Safeguard!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_THUNDER_WAVE, opponent);
        STATUS_ICON(player, paralysis: TRUE);
    }
}

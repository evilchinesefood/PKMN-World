#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_ASSIST) == EFFECT_ASSIST);
}

TO_DO_BATTLE_TEST("Assist can only call the original moves of a Transformed partner (Gen4 only)");
TO_DO_BATTLE_TEST("Assist cannot call a Mimicked move (Gen4 only)");
TO_DO_BATTLE_TEST("Assist can call moves in unhatched Eggs (Gen5 only)");
TO_DO_BATTLE_TEST("Assist can be used by wild Pokémon in Wild Double Battles, even if the partner faints");
TO_DO_BATTLE_TEST("Assist called move does not get boosted by Normalize");

SINGLE_BATTLE_TEST("Assist fails if there are no valid moves to choose from")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Moves(MOVE_ASSIST, MOVE_CELEBRATE, MOVE_METRONOME, MOVE_ME_FIRST); }
        PLAYER(SPECIES_WOBBUFFET) { Moves(MOVE_ASSIST, MOVE_ENDURE, MOVE_DRAGON_TAIL, MOVE_SPOTLIGHT); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_ASSIST); }
    } SCENE {
        MESSAGE("Wobbuffet used Assist!");
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_ASSIST, player);
        MESSAGE("But it failed!");
    }
}

SINGLE_BATTLE_TEST("Assisted move triggers correct weakness berry")
{
    enum Item item;
    PARAMETRIZE { item = ITEM_CHILAN_BERRY; }
    PARAMETRIZE { item = ITEM_PASSHO_BERRY; }
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Moves(MOVE_ASSIST, MOVE_NONE, MOVE_NONE, MOVE_NONE); }
        PLAYER(SPECIES_WOBBUFFET) { Moves(MOVE_SURF, MOVE_NONE, MOVE_NONE, MOVE_NONE); }
        OPPONENT(SPECIES_ARON) { Item(item); }
    } WHEN {
        TURN { MOVE(player, MOVE_ASSIST); }
    } SCENE {
        MESSAGE("Wobbuffet used Assist!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ASSIST, player);
        MESSAGE("Wobbuffet used Surf!");
        if (item == ITEM_PASSHO_BERRY) {
            ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_HELD_ITEM_BERRY, opponent);
        } else {
            NOT ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_HELD_ITEM_BERRY, opponent);
        }
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SURF, player);
    }
}

DOUBLE_BATTLE_TEST("Assist can only call the current moves of a Transformed partner (Gen5+)")
{
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_TRANSFORM) == EFFECT_TRANSFORM);
        PLAYER(SPECIES_WOBBUFFET) { Speed(3); Moves(MOVE_ASSIST); }
        PLAYER(SPECIES_DITTO) { Speed(4); Moves(MOVE_TRANSFORM); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(2); Moves(MOVE_SCRATCH); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(1); }
    } WHEN {
        TURN {
            MOVE(playerRight, MOVE_TRANSFORM, target: opponentLeft);
            MOVE(playerLeft, MOVE_ASSIST);
            MOVE(opponentLeft, MOVE_SCRATCH, target: playerRight);
        }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_TRANSFORM, playerRight);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ASSIST, playerLeft);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, playerLeft);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, opponentLeft);
    }
}

SINGLE_BATTLE_TEST("Assist can call a move with no PP or from a fainted party member")
{
    bool32 fainted;
    PARAMETRIZE { fainted = FALSE; }
    PARAMETRIZE { fainted = TRUE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Moves(MOVE_ASSIST); }
        PLAYER(SPECIES_WYNAUT) { HP(fainted ? 0 : 100); MovesWithPP({MOVE_SCRATCH, fainted ? 5 : 0}); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_ASSIST); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ASSIST, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        HP_BAR(opponent);
    } THEN {
        EXPECT_EQ(GetMonData(&gParties[B_TRAINER_PLAYER][1], MON_DATA_PP1), fainted ? 5 : 0);
    }
}

DOUBLE_BATTLE_TEST("Assist can use an active ally's disabled move")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Moves(MOVE_ASSIST, MOVE_CELEBRATE); }
        PLAYER(SPECIES_WYNAUT) { Moves(MOVE_SCRATCH, MOVE_PROTECT); }
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(playerRight, MOVE_SCRATCH, target: opponentLeft); MOVE(opponentLeft, MOVE_DISABLE, target: playerRight); }
        TURN { MOVE(playerRight, MOVE_PROTECT); MOVE(playerLeft, MOVE_ASSIST); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, playerRight);
        MESSAGE("Wynaut's Scratch was disabled!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ASSIST, playerLeft);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, playerLeft);
    }
}

DOUBLE_BATTLE_TEST("Assist uses an ally's current Mimic slot rather than the original Mimic")
{
    GIVEN {
        ASSUME(IsMoveAssistBanned(MOVE_MIMIC));
        PLAYER(SPECIES_WOBBUFFET) { Moves(MOVE_ASSIST); }
        PLAYER(SPECIES_WYNAUT) { Moves(MOVE_MIMIC); }
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN {
            MOVE(opponentLeft, MOVE_SCRATCH, target: playerRight);
            MOVE(playerRight, MOVE_MIMIC, target: opponentLeft);
            MOVE(playerLeft, MOVE_ASSIST);
        }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, opponentLeft);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_MIMIC, playerRight);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ASSIST, playerLeft);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, playerLeft);
    } THEN {
        EXPECT_EQ(playerRight->moves[0], MOVE_SCRATCH);
    }
}

SINGLE_BATTLE_TEST("Assist gives repeated moves separate slots across all party members")
{
    u32 roll;
    // Both Scratch slots must be present, and the final party member must be reachable.
    PARAMETRIZE { roll = 0; }
    PARAMETRIZE { roll = 1; }
    PARAMETRIZE { roll = 2; }
    PARAMETRIZE { roll = 3; }
    PARAMETRIZE { roll = 4; }
    PARAMETRIZE { roll = 5; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Moves(MOVE_ASSIST, MOVE_SURF); }
        PLAYER(SPECIES_WYNAUT) { Moves(MOVE_SCRATCH); }
        PLAYER(SPECIES_WYNAUT) { Moves(MOVE_PROTECT); }
        PLAYER(SPECIES_WYNAUT) { Moves(MOVE_SCRATCH); }
        PLAYER(SPECIES_WYNAUT) { Moves(MOVE_ENDURE); }
        PLAYER(SPECIES_WYNAUT) { Moves(MOVE_POUND); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_ASSIST, WITH_RNG(RNG_ASSIST, roll)); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ASSIST, player);
        ANIMATION(ANIM_TYPE_MOVE, roll % 3 == 2 ? MOVE_POUND : MOVE_SCRATCH, player);
        HP_BAR(opponent);
    }
}

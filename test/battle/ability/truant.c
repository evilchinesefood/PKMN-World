#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Truant makes the user loaf around every second turn")
{
    GIVEN {
        PLAYER(SPECIES_SLAKING) { Ability(ABILITY_TRUANT); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_SCRATCH); }
        TURN { MOVE(player, MOVE_SCRATCH); }
        TURN { MOVE(player, MOVE_SCRATCH); }
        TURN { MOVE(player, MOVE_SCRATCH); }
    } SCENE {
        NOT MESSAGE("Slaking is loafing around!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        ABILITY_POPUP(player, ABILITY_TRUANT);
        MESSAGE("Slaking is loafing around!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        ABILITY_POPUP(player, ABILITY_TRUANT);
        MESSAGE("Slaking is loafing around!");
    }
}

DOUBLE_BATTLE_TEST("Truant alternates independently for each holder in a double battle")
{
    GIVEN {
        PLAYER(SPECIES_SLAKING) { Ability(ABILITY_TRUANT); Speed(4); }
        PLAYER(SPECIES_SLAKOTH) { Ability(ABILITY_TRUANT); Speed(1); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(3); }
        OPPONENT(SPECIES_WYNAUT) { Speed(2); }
    } WHEN {
        TURN { MOVE(playerLeft, MOVE_CELEBRATE); MOVE(playerRight, MOVE_CELEBRATE); }
        TURN { MOVE(playerLeft, MOVE_CELEBRATE); MOVE(playerRight, MOVE_CELEBRATE); }
        TURN { MOVE(playerLeft, MOVE_CELEBRATE); MOVE(playerRight, MOVE_CELEBRATE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, playerLeft);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, playerRight);
        MESSAGE("Slaking is loafing around!");
        MESSAGE("Slakoth is loafing around!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, playerLeft);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, playerRight);
    }
}

SINGLE_BATTLE_TEST("Truant lets the user act on its first turn however it entered the battle, then loaf")
{
    enum { ENTER_SWITCH, ENTER_U_TURN, ENTER_BATON_PASS, ENTER_FAINT_TO_MOVE, ENTER_FAINT_TO_POISON, ENTER_ROAR } how;
    PARAMETRIZE { how = ENTER_SWITCH; }
    PARAMETRIZE { how = ENTER_U_TURN; }
    PARAMETRIZE { how = ENTER_BATON_PASS; }
    PARAMETRIZE { how = ENTER_FAINT_TO_MOVE; }
    PARAMETRIZE { how = ENTER_FAINT_TO_POISON; }
    PARAMETRIZE { how = ENTER_ROAR; }
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_U_TURN) == EFFECT_HIT_ESCAPE);
        ASSUME(GetMoveEffect(MOVE_BATON_PASS) == EFFECT_BATON_PASS);
        ASSUME(GetMoveEffect(MOVE_ROAR) == EFFECT_ROAR);
        // The same slots on both, because the test runner does not follow a forced switch
        PLAYER(SPECIES_WYNAUT) {
            Moves(MOVE_SCRATCH, MOVE_CELEBRATE, MOVE_U_TURN, MOVE_BATON_PASS);
            if (how == ENTER_FAINT_TO_MOVE || how == ENTER_FAINT_TO_POISON) HP(1);
            if (how == ENTER_FAINT_TO_POISON) Status1(STATUS1_POISON);
        }
        PLAYER(SPECIES_SLAKING) { Ability(ABILITY_TRUANT); Moves(MOVE_SCRATCH, MOVE_CELEBRATE); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        switch (how)
        {
        case ENTER_SWITCH:          TURN { SWITCH(player, 1); } break;
        case ENTER_U_TURN:          TURN { MOVE(player, MOVE_U_TURN); SEND_OUT(player, 1); } break;
        case ENTER_BATON_PASS:      TURN { MOVE(player, MOVE_BATON_PASS); SEND_OUT(player, 1); } break;
        case ENTER_FAINT_TO_MOVE:   TURN { MOVE(opponent, MOVE_SCRATCH); SEND_OUT(player, 1); } break;
        case ENTER_FAINT_TO_POISON: TURN { SEND_OUT(player, 1); } break;
        case ENTER_ROAR:            TURN { MOVE(opponent, MOVE_ROAR); } break;
        }
        TURN { MOVE(player, MOVE_SCRATCH); }
        TURN { MOVE(player, MOVE_SCRATCH); }
        TURN { MOVE(player, MOVE_SCRATCH); }
    } SCENE {
        NOT MESSAGE("Slaking is loafing around!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        MESSAGE("Slaking is loafing around!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
    }
}

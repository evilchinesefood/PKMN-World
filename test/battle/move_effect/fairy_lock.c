#include "global.h"
#include "test/battle.h"
#include "battle_util.h"

SINGLE_BATTLE_TEST("Fairy Lock stops both sides from switching for just the next turn")
{
    bool32 expire;
    PARAMETRIZE { expire = FALSE; }
    PARAMETRIZE { expire = TRUE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(player, MOVE_FAIRY_LOCK); }
        if (expire)
            TURN {}
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FAIRY_LOCK, player);
    } THEN {
        EXPECT_EQ(CanBattlerEscape(GetBattlerAtPosition(B_POSITION_PLAYER_LEFT)), expire);
        EXPECT_EQ(CanBattlerEscape(GetBattlerAtPosition(B_POSITION_OPPONENT_LEFT)), expire);
    }
}

SINGLE_BATTLE_TEST("Fairy Lock also covers the replacement after a knockout or Baton Pass")
{
    bool32 pass;
    PARAMETRIZE { pass = FALSE; }
    PARAMETRIZE { pass = TRUE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { HP(1); }
        PLAYER(SPECIES_WYNAUT);
        PLAYER(SPECIES_PIKACHU);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        if (pass)
            TURN { MOVE(opponent, MOVE_FAIRY_LOCK); MOVE(player, MOVE_BATON_PASS); SEND_OUT(player, 1); }
        else
            TURN { MOVE(player, MOVE_FAIRY_LOCK); MOVE(opponent, MOVE_SCRATCH); SEND_OUT(player, 1); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FAIRY_LOCK, pass ? opponent : player);
        SEND_IN_MESSAGE("Wynaut");
    } THEN {
        EXPECT_EQ(player->species, SPECIES_WYNAUT);
        EXPECT(!CanBattlerEscape(GetBattlerAtPosition(B_POSITION_PLAYER_LEFT)));
        EXPECT(!player->volatiles.escapePrevention); // The field, not the departing battler, holds the effect.
    }
}

SINGLE_BATTLE_TEST("Fairy Lock allows forced switches by Dragon Tail and Whirlwind")
{
    enum Move move;
    PARAMETRIZE { move = MOVE_DRAGON_TAIL; }
    PARAMETRIZE { move = MOVE_WHIRLWIND; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(opponent, MOVE_FAIRY_LOCK); }
        TURN { MOVE(player, move); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FAIRY_LOCK, opponent);
        ANIMATION(ANIM_TYPE_MOVE, move, player);
        MESSAGE("The opposing Wynaut was dragged out!");
    } THEN {
        EXPECT_EQ(opponent->species, SPECIES_WYNAUT);
    }
}

SINGLE_BATTLE_TEST("Fairy Lock permits Eject Button and Red Card to switch the correct Pokemon")
{
    enum Item item;
    PARAMETRIZE { item = ITEM_EJECT_BUTTON; }
    PARAMETRIZE { item = ITEM_RED_CARD; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_PIKACHU);
        OPPONENT(SPECIES_WOBBUFFET) { Item(item); }
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(opponent, MOVE_FAIRY_LOCK); }
        if (item == ITEM_EJECT_BUTTON)
            TURN { MOVE(player, MOVE_SCRATCH); SEND_OUT(opponent, 1); }
        else
            TURN { MOVE(player, MOVE_SCRATCH); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FAIRY_LOCK, opponent);
        HP_BAR(opponent);
        ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_HELD_ITEM_EFFECT, opponent);
    } THEN {
        EXPECT_EQ(opponent->species, item == ITEM_EJECT_BUTTON ? SPECIES_WYNAUT : SPECIES_WOBBUFFET);
        EXPECT_EQ(player->species, item == ITEM_RED_CARD ? SPECIES_PIKACHU : SPECIES_WOBBUFFET);
    }
}

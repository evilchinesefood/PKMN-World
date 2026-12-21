#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Perish Body gives both Pokémon a perish count when hit by a contact move")
{
    enum Move move;
    PARAMETRIZE { move = MOVE_BITE; }
    PARAMETRIZE { move = MOVE_WATER_GUN; }
    GIVEN {
        ASSUME(MoveMakesContact(MOVE_BITE));
        ASSUME(!MoveMakesContact(MOVE_WATER_GUN));
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_CURSOLA) { Ability(ABILITY_PERISH_BODY); MaxHP(900); HP(900); }
    } WHEN {
        TURN { MOVE(player, move); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, player);
        HP_BAR(opponent);
        if (move == MOVE_BITE)
            ABILITY_POPUP(opponent, ABILITY_PERISH_BODY);
        else
            NOT ABILITY_POPUP(opponent, ABILITY_PERISH_BODY);
    } THEN {
        EXPECT(player->volatiles.perishSong == (move == MOVE_BITE));
        EXPECT(opponent->volatiles.perishSong == (move == MOVE_BITE));
    }
}

SINGLE_BATTLE_TEST("Perish Body makes both Pokémon faint after three more turns")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_CURSOLA) { Ability(ABILITY_PERISH_BODY); MaxHP(900); HP(900); }
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(player, MOVE_BITE); }
        TURN {}
        TURN {}
        TURN { SEND_OUT(player, 1); SEND_OUT(opponent, 1); }
    } SCENE {
        ABILITY_POPUP(opponent, ABILITY_PERISH_BODY);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_CELEBRATE, player);
        MESSAGE("Wobbuffet fainted!");
    }
}

SINGLE_BATTLE_TEST("Perish Body does not activate against an attacker that already has a perish count")
{
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_PERISH_SONG) == EFFECT_PERISH_SONG);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_CURSOLA) { Ability(ABILITY_PERISH_BODY); MaxHP(900); HP(900); }
    } WHEN {
        TURN { MOVE(player, MOVE_PERISH_SONG); }
        TURN { MOVE(player, MOVE_BITE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_BITE, player);
        NOT ABILITY_POPUP(opponent, ABILITY_PERISH_BODY);
    }
}

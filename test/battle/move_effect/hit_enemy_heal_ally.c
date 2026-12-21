#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_POLLEN_PUFF) == EFFECT_HIT_ENEMY_HEAL_ALLY);
}


DOUBLE_BATTLE_TEST("Pollen Puff damages a foe but restores half of an ally's max HP")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WYNAUT) { HP(1); MaxHP(100); }
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(playerLeft, MOVE_POLLEN_PUFF, target: playerRight); }
        TURN { MOVE(playerLeft, MOVE_POLLEN_PUFF, target: opponentLeft); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_POLLEN_PUFF, playerLeft);
        HP_BAR(playerRight, hp: 51);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_POLLEN_PUFF, playerLeft);
        HP_BAR(opponentLeft);
    } THEN {
        EXPECT_LT(opponentLeft->hp, opponentLeft->maxHP);
        EXPECT_EQ(playerRight->hp, 51);
    }
}

DOUBLE_BATTLE_TEST("Pollen Puff cannot heal an ally at full HP, under Heal Block or behind a Substitute")
{
    u32 hp;
    enum Move setup;

    PARAMETRIZE { hp = 100; setup = MOVE_CELEBRATE; }
    PARAMETRIZE { hp = 30;  setup = MOVE_HEAL_BLOCK; }
    PARAMETRIZE { hp = 30;  setup = MOVE_SUBSTITUTE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WYNAUT) { HP(hp); MaxHP(100); }
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        if (setup == MOVE_SUBSTITUTE)
            TURN { MOVE(playerRight, setup); }
        else
            TURN { MOVE(opponentLeft, setup); }
        TURN { MOVE(playerLeft, MOVE_POLLEN_PUFF, target: playerRight); }
    } SCENE {
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_POLLEN_PUFF, playerLeft);
    } THEN {
        EXPECT_EQ(playerRight->hp, setup == MOVE_SUBSTITUTE ? hp - 25 : hp);
    }
}

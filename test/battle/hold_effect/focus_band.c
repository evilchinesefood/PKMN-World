#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Focus Band can repeatedly prevent a knockout below full HP without being consumed")
{
    GIVEN {
        ASSUME(GetItemHoldEffect(ITEM_FOCUS_BAND) == HOLD_EFFECT_FOCUS_BAND);
        ASSUME(GetItemHoldEffectParam(ITEM_FOCUS_BAND) == 10);
        PLAYER(SPECIES_WOBBUFFET) { HP(10); MaxHP(100); Item(ITEM_FOCUS_BAND); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, MOVE_SEISMIC_TOSS, WITH_RNG(RNG_SURVIVAL, 9)); }
        TURN { MOVE(opponent, MOVE_SEISMIC_TOSS, WITH_RNG(RNG_SURVIVAL, 0)); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SEISMIC_TOSS, opponent);
        HP_BAR(player, hp: 1);
        MESSAGE("Wobbuffet hung on using its Focus Band!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SEISMIC_TOSS, opponent);
        MESSAGE("Wobbuffet hung on using its Focus Band!");
    } THEN {
        EXPECT_EQ(player->hp, 1);
        EXPECT_EQ(player->item, ITEM_FOCUS_BAND);
    }
}

SINGLE_BATTLE_TEST("Focus Band fails at the first roll outside its activation range")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { HP(10); Item(ITEM_FOCUS_BAND); }
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, MOVE_SEISMIC_TOSS, WITH_RNG(RNG_SURVIVAL, 10)); SEND_OUT(player, 1); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SEISMIC_TOSS, opponent);
        NOT MESSAGE("Wobbuffet hung on using its Focus Band!");
        MESSAGE("Wobbuffet fainted!");
    } THEN {
        EXPECT_EQ(GetMonData(&gParties[B_TRAINER_PLAYER][0], MON_DATA_HP), 0);
    }
}

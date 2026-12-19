#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_FLATTER) == EFFECT_SWAGGER);
}

SINGLE_BATTLE_TEST("Flatter increases the target's Sp. Attack by 1 stage and confuses them")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_FLATTER); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FLATTER, player);
        ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_STATS_CHANGE, opponent);
    } THEN {
        EXPECT_EQ(opponent->statStages[STAT_SPATK], DEFAULT_STAT_STAGE + 1);
        EXPECT(opponent->volatiles.confusionTurns > 0);
    }
}

SINGLE_BATTLE_TEST("Flatter on a foe with Own Tempo prevents confusion, changes stats, and does not cause a crash if the opponent uses a stat changing move immediately after")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_SLOWPOKE) { Ability(ABILITY_OWN_TEMPO); }
    } WHEN {
        TURN { MOVE(player, MOVE_FLATTER); MOVE(opponent, MOVE_CURSE); }
    } SCENE {
        ABILITY_POPUP(opponent, ABILITY_OWN_TEMPO);
        MESSAGE("The opposing Slowpoke cannot be confused!");
        MESSAGE("The opposing Slowpoke's Defense rose!");
    } THEN {
        EXPECT_EQ(opponent->statStages[STAT_SPATK], DEFAULT_STAT_STAGE + 1);
        EXPECT(opponent->volatiles.confusionTurns == 0);
    }
}

SINGLE_BATTLE_TEST("Flatter raises its target's stat through Safeguard and existing confusion")
{
    bool32 safeguard;
    PARAMETRIZE { safeguard = TRUE; }
    PARAMETRIZE { safeguard = FALSE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(1); }
        OPPONENT(SPECIES_WYNAUT) { Speed(2); }
    } WHEN {
        if (safeguard)
            TURN { MOVE(opponent, MOVE_SAFEGUARD); }
        else
            TURN { MOVE(player, MOVE_CONFUSE_RAY, WITH_RNG(RNG_CONFUSION_TURNS, 4)); }
        TURN { MOVE(opponent, MOVE_CELEBRATE, WITH_RNG(RNG_CONFUSION, FALSE)); MOVE(player, MOVE_FLATTER); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FLATTER, player);
        ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_STATS_CHANGE, opponent);
        NOT MESSAGE("The opposing Wynaut became confused!");
    } THEN {
        EXPECT_EQ(opponent->statStages[STAT_SPATK], DEFAULT_STAT_STAGE + 1);
        EXPECT(opponent->volatiles.confusionTurns == (safeguard ? 0 : 3));
    }
}

SINGLE_BATTLE_TEST("Flatter still confuses at the upper stat limit or the lower limit with Contrary")
{
    enum Ability ability;
    PARAMETRIZE { ability = ABILITY_TANGLED_FEET; }
    PARAMETRIZE { ability = ABILITY_CONTRARY; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(1); }
        OPPONENT(SPECIES_SPINDA) { Speed(2); Ability(ability); }
    } WHEN {
        for (u32 turn = 0; turn < 3; turn++)
            TURN { MOVE(opponent, MOVE_NASTY_PLOT); }
        TURN { MOVE(opponent, MOVE_CELEBRATE); MOVE(player, MOVE_FLATTER); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FLATTER, player);
        MESSAGE("The opposing Spinda became confused!");
    } THEN {
        EXPECT_EQ(opponent->statStages[STAT_SPATK], ability == ABILITY_CONTRARY ? MIN_STAT_STAGE : MAX_STAT_STAGE);
        EXPECT(opponent->volatiles.confusionTurns > 0);
    }
}

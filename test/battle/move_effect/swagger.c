#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_SWAGGER) == EFFECT_SWAGGER);
}

SINGLE_BATTLE_TEST("Swagger increases the target's Attack by 2 stages and confuses them")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_SWAGGER); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SWAGGER, player);
        ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_STATS_CHANGE, opponent);
    } THEN {
        EXPECT_EQ(opponent->statStages[STAT_ATK], DEFAULT_STAT_STAGE + 2);
        EXPECT(opponent->volatiles.confusionTurns > 0);
    }
}

SINGLE_BATTLE_TEST("Swagger raises the target's Attack even when protected Own Tempo")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_SLOWBRO) { Ability(ABILITY_OWN_TEMPO); }
    } WHEN {
        TURN { MOVE(player, MOVE_SWAGGER); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SWAGGER, player);
        ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_STATS_CHANGE, opponent);
        ABILITY_POPUP(opponent, ABILITY_OWN_TEMPO);
    } THEN {
        EXPECT_EQ(opponent->statStages[STAT_ATK], DEFAULT_STAT_STAGE + 2);
        EXPECT(opponent->volatiles.confusionTurns == 0);
    }
}

TO_DO_BATTLE_TEST("Swagger doesn't confuse the target when they have their Attack maxed (Gen2)")

SINGLE_BATTLE_TEST("Swagger raises its target's stat through Safeguard and existing confusion")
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
        TURN { MOVE(opponent, MOVE_CELEBRATE, WITH_RNG(RNG_CONFUSION, FALSE)); MOVE(player, MOVE_SWAGGER); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SWAGGER, player);
        ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_STATS_CHANGE, opponent);
        NOT MESSAGE("The opposing Wynaut became confused!");
    } THEN {
        EXPECT_EQ(opponent->statStages[STAT_ATK], DEFAULT_STAT_STAGE + 2);
        EXPECT(opponent->volatiles.confusionTurns == (safeguard ? 0 : 3));
    }
}

SINGLE_BATTLE_TEST("Swagger still confuses at the upper stat limit or the lower limit with Contrary")
{
    enum Ability ability;
    PARAMETRIZE { ability = ABILITY_TANGLED_FEET; }
    PARAMETRIZE { ability = ABILITY_CONTRARY; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(1); }
        OPPONENT(SPECIES_SPINDA) { Speed(2); Ability(ability); }
    } WHEN {
        for (u32 turn = 0; turn < 3; turn++)
            TURN { MOVE(opponent, MOVE_SWORDS_DANCE); }
        TURN { MOVE(opponent, MOVE_CELEBRATE); MOVE(player, MOVE_SWAGGER); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SWAGGER, player);
        MESSAGE("The opposing Spinda became confused!");
    } THEN {
        EXPECT_EQ(opponent->statStages[STAT_ATK], ability == ABILITY_CONTRARY ? MIN_STAT_STAGE : MAX_STAT_STAGE);
        EXPECT(opponent->volatiles.confusionTurns > 0);
    }
}

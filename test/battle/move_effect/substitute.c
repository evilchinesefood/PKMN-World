#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_SUBSTITUTE) == EFFECT_SUBSTITUTE);
}

SINGLE_BATTLE_TEST("Substitute creates a Substitute at the cost of 1/4 users maximum HP")
{
    s16 maxHP = 0;
    s16 costHP = 0;

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_SUBSTITUTE); }
    } SCENE {
        maxHP = GetMonData(&gParties[B_TRAINER_PLAYER][0], MON_DATA_HP);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SUBSTITUTE, player);
        HP_BAR(player, captureDamage: &costHP);
        MESSAGE("Wobbuffet put in a substitute!");
    }THEN {
        EXPECT_EQ(maxHP / 4, costHP);
    }
}

SINGLE_BATTLE_TEST("Substitute fails if the user doesn't have enough HP")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { HP(1); }
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_SUBSTITUTE); }
    } SCENE {
        MESSAGE("But it does not have enough HP left to make a substitute!");
    }
}

SINGLE_BATTLE_TEST("Substitute's HP cost can trigger a berry")
{
    GIVEN {
        ASSUME(gItemsInfo[ITEM_SITRUS_BERRY].battleUsage == EFFECT_ITEM_RESTORE_HP);
        PLAYER(SPECIES_WOBBUFFET) { HP(300); Item(ITEM_SITRUS_BERRY); }
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_SUBSTITUTE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SUBSTITUTE, player);
        MESSAGE("Wobbuffet restored its health using its Sitrus Berry!");
    }
}

SINGLE_BATTLE_TEST("Substitute's HP cost doesn't trigger effects that trigger on damage taken")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Item(ITEM_AIR_BALLOON); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_SUBSTITUTE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SUBSTITUTE, player);
        MESSAGE("Wobbuffet put in a substitute!");
        NOT MESSAGE("Wobbuffet's Air Balloon popped!");
    }
}

SINGLE_BATTLE_TEST("Baton Pass keeps the remaining HP of a damaged Substitute")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { MaxHP(400); HP(400); }
        PLAYER(SPECIES_WYNAUT) { MaxHP(160); HP(160); }
        OPPONENT(SPECIES_WOBBUFFET) { Level(30); }
    } WHEN {
        TURN { MOVE(player, MOVE_SUBSTITUTE); MOVE(opponent, MOVE_SEISMIC_TOSS); }
        TURN { MOVE(player, MOVE_BATON_PASS); SEND_OUT(player, 1); MOVE(opponent, MOVE_SEISMIC_TOSS); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SUBSTITUTE, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SEISMIC_TOSS, opponent);
        SEND_IN_MESSAGE("Wynaut");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SEISMIC_TOSS, opponent);
        NOT HP_BAR(player);
    } THEN {
        EXPECT(player->volatiles.substitute);
        EXPECT(player->volatiles.substituteHP == 40);
        EXPECT_EQ(player->hp, 160);
    }
}

SINGLE_BATTLE_TEST("Substitute blocks status moves that change the target's type, ability, stats or volatiles")
{
    enum Move move = MOVE_NONE, setup = MOVE_NONE;
    static const enum Move sMoves[] =
    {
        MOVE_TRICK_OR_TREAT, MOVE_FORESTS_CURSE, MOVE_TOPSY_TURVY, MOVE_WORRY_SEED, MOVE_SIMPLE_BEAM,
        MOVE_ENTRAINMENT, MOVE_GASTRO_ACID, MOVE_EMBARGO, MOVE_HEAL_BLOCK, MOVE_TELEKINESIS,
        MOVE_GUARD_SPLIT, MOVE_POWER_SPLIT, MOVE_ELECTRIFY, MOVE_PURIFY,
    };

    for (u32 j = 0; j < ARRAY_COUNT(sMoves); j++)
    {
        PARAMETRIZE { move = sMoves[j]; setup = MOVE_CELEBRATE; }
        PARAMETRIZE { move = sMoves[j]; setup = MOVE_SUBSTITUTE; }
    }

    GIVEN {
        ASSUME(!MoveIgnoresSubstitute(move));
        PLAYER(SPECIES_WOBBUFFET) { Speed(2); HP(100); MaxHP(400); }
        OPPONENT(SPECIES_RATTATA) { Speed(1); Ability(ABILITY_RUN_AWAY); Status1(STATUS1_PARALYSIS); }
    } WHEN {
        TURN { MOVE(player, MOVE_GROWL); MOVE(opponent, setup); }
        TURN { MOVE(player, move); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_GROWL, player);
        ANIMATION(ANIM_TYPE_MOVE, setup, opponent);
        if (setup == MOVE_SUBSTITUTE) {
            NOT ANIMATION(ANIM_TYPE_MOVE, move, player);
            MESSAGE("But it failed!");
        } else {
            ANIMATION(ANIM_TYPE_MOVE, move, player);
        }
    } THEN {
        if (setup == MOVE_SUBSTITUTE) {
            EXPECT_EQ(opponent->ability, ABILITY_RUN_AWAY);
            EXPECT_EQ(opponent->statStages[STAT_ATK], DEFAULT_STAT_STAGE - 1);
            EXPECT_EQ(opponent->types[2], TYPE_MYSTERY);
            EXPECT_EQ(opponent->status1, STATUS1_PARALYSIS);
        }
    }
}

DOUBLE_BATTLE_TEST("Substitute blocks Quash")
{
    enum Move setup;

    PARAMETRIZE { setup = MOVE_CELEBRATE; }
    PARAMETRIZE { setup = MOVE_SUBSTITUTE; }

    GIVEN {
        ASSUME(GetMoveEffect(MOVE_QUASH) == EFFECT_QUASH);
        ASSUME(!MoveIgnoresSubstitute(MOVE_QUASH));
        PLAYER(SPECIES_WOBBUFFET) { Speed(4); }
        PLAYER(SPECIES_WYNAUT) { Speed(1); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(3); }
        OPPONENT(SPECIES_WYNAUT) { Speed(2); }
    } WHEN {
        TURN { MOVE(opponentLeft, setup); }
        TURN { MOVE(playerLeft, MOVE_QUASH, target: opponentLeft); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, setup, opponentLeft);
        if (setup == MOVE_SUBSTITUTE)
            NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_QUASH, playerLeft);
        else
            ANIMATION(ANIM_TYPE_MOVE, MOVE_QUASH, playerLeft);
    }
}

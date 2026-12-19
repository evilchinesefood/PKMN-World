#include "global.h"
#include "test/battle.h"
#include "battle_util.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_GRAVITY) == EFFECT_GRAVITY);
}

DOUBLE_BATTLE_TEST("Gravity cancels Fly and Sky Drop if they are in the air")
{
    u8 visibility;
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(100); }
        PLAYER(SPECIES_WYNAUT) { Speed(90); }
        OPPONENT(SPECIES_PIDGEY) { Speed(50); }
        OPPONENT(SPECIES_ROOKIDEE) { Speed(45); }
    } WHEN {
        TURN { MOVE(opponentLeft, MOVE_SKY_DROP, target: playerRight); MOVE(opponentRight, MOVE_FLY, target: playerLeft); }
        TURN { MOVE(playerLeft, MOVE_GRAVITY); SKIP_TURN(opponentRight); SKIP_TURN(opponentLeft); }
    } SCENE {
        // turn 1
        MESSAGE("The opposing Pidgey used Sky Drop!");
        MESSAGE("The opposing Pidgey took Wynaut into the sky!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SKY_DROP, opponentLeft);
        MESSAGE("The opposing Rookidee used Fly!");
        MESSAGE("The opposing Rookidee flew up high!");
        // turn 2
        MESSAGE("Wobbuffet used Gravity!");
        MESSAGE("Gravity intensified!");
        MESSAGE("The opposing Pidgey fell from the sky due to the gravity!");
        MESSAGE("The opposing Rookidee fell from the sky due to the gravity!");
        MESSAGE("The opposing Pidgey can't use Sky Drop because of gravity!");
        MESSAGE("The opposing Rookidee can't use Fly because of gravity!");
    } THEN {
        // all battlers should be visible. assign to var first because expect_eq not working with bitfield address
        visibility = gBattleSpritesDataPtr->battlerData[0].invisible;
        EXPECT_EQ(visibility, 0);
        visibility = gBattleSpritesDataPtr->battlerData[1].invisible;
        EXPECT_EQ(visibility, 0);
        visibility = gBattleSpritesDataPtr->battlerData[2].invisible;
        EXPECT_EQ(visibility, 0);
        visibility = gBattleSpritesDataPtr->battlerData[3].invisible;
        EXPECT_EQ(visibility, 0);
        // ensure moveend properly recorded
        EXPECT_EQ(gLastMoves[0], MOVE_GRAVITY);
    }
}

AI_DOUBLE_BATTLE_TEST("AI uses Gravity")
{
    enum Move move;
    u32 friendItem, foeItem;
    u64 aiFlags = AI_FLAG_CHECK_BAD_MOVE | AI_FLAG_CHECK_VIABILITY | AI_FLAG_TRY_TO_FAINT;

    PARAMETRIZE { move = MOVE_THUNDER; friendItem = ITEM_NONE; foeItem = ITEM_NONE; }
    PARAMETRIZE { move = MOVE_HEADBUTT; friendItem = ITEM_AIR_BALLOON; foeItem = ITEM_NONE; }
    PARAMETRIZE { move = MOVE_HEADBUTT; friendItem = ITEM_AIR_BALLOON; foeItem = ITEM_AIR_BALLOON; }
    PARAMETRIZE { move = MOVE_HEADBUTT; friendItem = ITEM_NONE; foeItem = ITEM_AIR_BALLOON; }
    PARAMETRIZE { aiFlags |= AI_FLAG_OMNISCIENT | AI_FLAG_SMART_SWITCHING | AI_FLAG_SMART_MON_CHOICES | AI_FLAG_PP_STALL_PREVENTION;
                  move = MOVE_THUNDER; friendItem = ITEM_NONE; foeItem = ITEM_NONE; }
    PARAMETRIZE { aiFlags |= AI_FLAG_OMNISCIENT | AI_FLAG_SMART_SWITCHING | AI_FLAG_SMART_MON_CHOICES | AI_FLAG_PP_STALL_PREVENTION;
                  move = MOVE_HEADBUTT; friendItem = ITEM_AIR_BALLOON; foeItem = ITEM_NONE; }
    PARAMETRIZE { aiFlags |= AI_FLAG_OMNISCIENT | AI_FLAG_SMART_SWITCHING | AI_FLAG_SMART_MON_CHOICES | AI_FLAG_PP_STALL_PREVENTION;
                  move = MOVE_HEADBUTT; friendItem = ITEM_AIR_BALLOON; foeItem = ITEM_AIR_BALLOON; }
    PARAMETRIZE { aiFlags |= AI_FLAG_OMNISCIENT | AI_FLAG_SMART_SWITCHING | AI_FLAG_SMART_MON_CHOICES | AI_FLAG_PP_STALL_PREVENTION;
                  move = MOVE_HEADBUTT; friendItem = ITEM_NONE; foeItem = ITEM_AIR_BALLOON; }

    GIVEN {
        AI_FLAGS(aiFlags);
        PLAYER(SPECIES_WOBBUFFET) { Item(foeItem); }
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET) { Moves(MOVE_GRAVITY, MOVE_HEADBUTT, MOVE_TAUNT); }
        OPPONENT(SPECIES_WOBBUFFET) { Moves(move, MOVE_EARTH_POWER); Item(friendItem); }
    } WHEN {
    if (move == MOVE_THUNDER || (foeItem == ITEM_AIR_BALLOON && friendItem != ITEM_AIR_BALLOON))
        TURN { EXPECT_MOVE(opponentLeft, MOVE_GRAVITY); }
    else
        TURN { NOT_EXPECT_MOVE(opponentLeft, MOVE_GRAVITY); }
    }
}

SINGLE_BATTLE_TEST("Gravity and Smack Down end both levitation effects and their timers")
{
    enum Move groundingMove;

    PARAMETRIZE { groundingMove = MOVE_GRAVITY; }
    PARAMETRIZE { groundingMove = MOVE_SMACK_DOWN; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(player, MOVE_MAGNET_RISE); MOVE(opponent, MOVE_TELEKINESIS); }
        TURN { MOVE(opponent, groundingMove); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_MAGNET_RISE, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_TELEKINESIS, opponent);
        ANIMATION(ANIM_TYPE_MOVE, groundingMove, opponent);
    } THEN {
        EXPECT(!player->volatiles.magnetRise);
        EXPECT(!player->volatiles.telekinesis);
        EXPECT(!player->volatiles.magnetRiseTimer);
        EXPECT(!player->volatiles.telekinesisTimer);
    }
}

SINGLE_BATTLE_TEST("Gravity prevents selecting all ten moves that require taking to the air")
{
    enum Move move = MOVE_NONE;
    static const enum Move moves[] = {
        MOVE_FLY, MOVE_JUMP_KICK, MOVE_HIGH_JUMP_KICK, MOVE_SPLASH, MOVE_BOUNCE,
        MOVE_MAGNET_RISE, MOVE_TELEKINESIS, MOVE_SKY_DROP, MOVE_FLYING_PRESS, MOVE_FLOATY_FALL,
    };
    for (u32 j = 0; j < ARRAY_COUNT(moves); j++)
        PARAMETRIZE { move = moves[j]; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Moves(MOVE_CELEBRATE, move, MOVE_SCRATCH, MOVE_PROTECT); }
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(opponent, MOVE_GRAVITY); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_GRAVITY, opponent);
    } THEN {
        enum BattlerId battler = GetBattlerAtPosition(B_POSITION_PLAYER_LEFT);
        EXPECT_EQ(CheckMoveLimitations(battler, 0, MOVE_LIMITATION_GRAVITY), 1 << 1);
    }
}

SINGLE_BATTLE_TEST("Gravity multiplies the accuracy of Sing by five thirds")
{
    bool32 gravity;
    PARAMETRIZE { gravity = FALSE; }
    PARAMETRIZE { gravity = TRUE; }
    PASSES_RANDOMLY(gravity ? 55 * 5 / 3 : 55, 100, RNG_ACCURACY);

    GIVEN {
        ASSUME(GetMoveAccuracy(MOVE_SING) == 55);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        if (gravity)
            TURN { MOVE(opponent, MOVE_GRAVITY); }
        TURN { MOVE(player, MOVE_SING); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SING, player);
        STATUS_ICON(opponent, sleep: TRUE);
    }
}

DOUBLE_BATTLE_TEST("Gravity lets Earthquake hit Flying types, Levitate and Air Balloon on both sides")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_PIDGEY);
        OPPONENT(SPECIES_WEEZING) { Ability(ABILITY_LEVITATE); }
        OPPONENT(SPECIES_WYNAUT) { Item(ITEM_AIR_BALLOON); }
    } WHEN {
        TURN { MOVE(playerLeft, MOVE_EARTHQUAKE); }
        TURN { MOVE(playerRight, MOVE_GRAVITY); MOVE(playerLeft, MOVE_EARTHQUAKE); }
    } SCENE {
        NONE_OF {
            HP_BAR(playerRight);
            HP_BAR(opponentLeft);
            HP_BAR(opponentRight);
        }
        ANIMATION(ANIM_TYPE_MOVE, MOVE_GRAVITY, playerRight);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_EARTHQUAKE, playerLeft);
    } THEN {
        EXPECT(playerRight->hp < playerRight->maxHP);
        EXPECT(opponentLeft->hp < opponentLeft->maxHP);
        EXPECT(opponentRight->hp < opponentRight->maxHP);
    }
}

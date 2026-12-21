#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Analytic increases the power of moves by 30% if it's the last one that uses its move", s16 damage)
{
    u32 speed;

    PARAMETRIZE { speed = 3; }
    PARAMETRIZE { speed = 1; }

    GIVEN {
        PLAYER(SPECIES_MAGNEMITE) { Ability(ABILITY_ANALYTIC); Speed(speed); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(2); }
    } WHEN {
        TURN { MOVE(player, MOVE_SCRATCH); }
    } SCENE {
        HP_BAR(opponent, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_MUL_EQ(results[0].damage, Q_4_12(1.3), results[1].damage);
    }
}

DOUBLE_BATTLE_TEST("Analytic activates correctly with empty slot after fainting", s16 damage)
{
    u32 speed;

    PARAMETRIZE { speed = 50; }
    PARAMETRIZE { speed = 5; }

    GIVEN {
        PLAYER(SPECIES_MAGNEMITE) { Ability(ABILITY_ANALYTIC); Speed(speed); }
        PLAYER(SPECIES_WYNAUT) { HP(1); Speed(1); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(20); }
        OPPONENT(SPECIES_WYNAUT) { Speed(10); }
    } WHEN {
        TURN { MOVE(opponentLeft, MOVE_SCRATCH, target: playerRight); }
        TURN {
            MOVE(opponentRight, MOVE_CELEBRATE);
            MOVE(playerLeft, MOVE_SCRATCH, target: opponentLeft);
        }
    } SCENE {
        HP_BAR(opponentLeft, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_MUL_EQ(results[0].damage, Q_4_12(1.3), results[1].damage);
    }
}

DOUBLE_BATTLE_TEST("Analytic does not activate when not moving last with empty slot", s16 damage)
{
    u32 speed;

    PARAMETRIZE { speed = 50; }
    PARAMETRIZE { speed = 15; }

    GIVEN {
        PLAYER(SPECIES_MAGNEMITE) { Ability(ABILITY_ANALYTIC); Speed(speed); }
        PLAYER(SPECIES_WYNAUT) { HP(1); Speed(1); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(20); }
        OPPONENT(SPECIES_WYNAUT) { Speed(10); }
    } WHEN {
        TURN { MOVE(opponentLeft, MOVE_SCRATCH, target: playerRight); }
        TURN {
            MOVE(opponentLeft, MOVE_CELEBRATE);
            MOVE(opponentRight, MOVE_CELEBRATE);
            MOVE(playerLeft, MOVE_SCRATCH, target: opponentLeft);
        }
    } SCENE {
        HP_BAR(opponentLeft, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_EQ(results[0].damage, results[1].damage);
    }
}

SINGLE_BATTLE_TEST("Analytic counts Speed and priority changes that make the user move last", s16 damage)
{
    enum { BASE, PARALYSIS, TRICK_ROOM, LAGGING_TAIL, FOE_PRIORITY, SPEED_DROP_NOT_LAST } how;
    u32 speed = 100;
    PARAMETRIZE { how = BASE; }
    PARAMETRIZE { how = PARALYSIS; }
    PARAMETRIZE { how = TRICK_ROOM; }
    PARAMETRIZE { how = LAGGING_TAIL; }
    PARAMETRIZE { how = FOE_PRIORITY; }
    PARAMETRIZE { how = SPEED_DROP_NOT_LAST; speed = 300; }
    GIVEN {
        ASSUME(GetItemHoldEffect(ITEM_LAGGING_TAIL) == HOLD_EFFECT_LAGGING_TAIL);
        ASSUME(GetMovePriority(MOVE_QUICK_ATTACK) > 0);
        PLAYER(SPECIES_MAGNEMITE) {
            Ability(ABILITY_ANALYTIC); Speed(speed);
            if (how == PARALYSIS || how == SPEED_DROP_NOT_LAST) Status1(STATUS1_PARALYSIS);
            if (how == LAGGING_TAIL) Item(ITEM_LAGGING_TAIL);
        }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(90); }
    } WHEN {
        if (how == TRICK_ROOM)
            TURN { MOVE(opponent, MOVE_TRICK_ROOM); }
        TURN { MOVE(player, MOVE_SCRATCH); MOVE(opponent, how == FOE_PRIORITY ? MOVE_QUICK_ATTACK : MOVE_CELEBRATE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        HP_BAR(opponent, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_MUL_EQ(results[0].damage, UQ_4_12(1.3), results[1].damage);
        EXPECT_MUL_EQ(results[0].damage, UQ_4_12(1.3), results[2].damage);
        EXPECT_MUL_EQ(results[0].damage, UQ_4_12(1.3), results[3].damage);
        EXPECT_MUL_EQ(results[0].damage, UQ_4_12(1.3), results[4].damage);
        EXPECT_EQ(results[0].damage, results[5].damage);
    }
}

TO_DO_BATTLE_TEST("Analytic does not take into account modifications to speeed an priority (Gen 8)"); //Eg. Paralysis, Power Weight, Stall

// Triple Battles needed to test
//TO_DO_BATTLE_TEST("If the Pokémon with Analytic is targeting a Pokémon in a flank position that chooses to switch with its ally in the middle, its move's power will always be normal when it attacks the Pokémon that is shifted into the flank position");
//TO_DO_BATTLE_TEST("If the Pokémon with Analytic targets a Pokémon in the middle whose ally on a flank chooses to shift into the middle position, its move's power still depends on whether the Pokémon that was in the middle (and is now on a flank) has acted when the Pokémon with Analytic uses its move");

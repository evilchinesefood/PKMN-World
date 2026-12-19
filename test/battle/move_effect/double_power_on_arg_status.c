#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Hex deals double damage to foes with a status", s16 damage)
{
    u32 status1;
    PARAMETRIZE { status1 = STATUS1_NONE; }
    PARAMETRIZE { status1 = STATUS1_SLEEP; }
    PARAMETRIZE { status1 = STATUS1_POISON; }
    PARAMETRIZE { status1 = STATUS1_BURN; }
    PARAMETRIZE { status1 = STATUS1_FREEZE; }
    PARAMETRIZE { status1 = STATUS1_PARALYSIS; }
    PARAMETRIZE { status1 = STATUS1_TOXIC_POISON; }
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_HEX) == EFFECT_DOUBLE_POWER_ON_ARG_STATUS);
        ASSUME(GetMoveEffectArg_Status(MOVE_HEX) == STATUS1_ANY);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET) { Status1(status1); }
    } WHEN {
        TURN { MOVE(player, MOVE_HEX); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_HEX, player);
        HP_BAR(opponent, captureDamage: &results[i].damage);
    } THEN {
        if (i > 0)
            EXPECT_MUL_EQ(results[0].damage, Q_4_12(2.0), results[i].damage);
        if (i > 1)
            EXPECT_EQ(results[i-1].damage, results[i].damage);
    }
}

SINGLE_BATTLE_TEST("Venoshock's power doubles if the target is poisoned/badly poisoned", s16 damage)
{
    u32 status1;
    PARAMETRIZE { status1 = 0; }
    PARAMETRIZE { status1 = STATUS1_POISON; }
    PARAMETRIZE { status1 = STATUS1_TOXIC_POISON; }
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_VENOSHOCK) == EFFECT_DOUBLE_POWER_ON_ARG_STATUS);
        ASSUME(GetMoveEffectArg_Status(MOVE_VENOSHOCK) == STATUS1_PSN_ANY);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET) { Status1(status1); }
    } WHEN {
        TURN { MOVE(player, MOVE_VENOSHOCK); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_VENOSHOCK, player);
        HP_BAR(opponent, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_MUL_EQ(results[0].damage, Q_4_12(2.0), results[1].damage);
        EXPECT_MUL_EQ(results[0].damage, Q_4_12(2.0), results[2].damage);
    }
}

SINGLE_BATTLE_TEST("Hex counts Comatose as sleep even without a sleep status")
{
    enum Species species;
    PARAMETRIZE { species = SPECIES_TEDDIURSA; }
    PARAMETRIZE { species = SPECIES_KOMALA; }
    GIVEN {
        ASSUME(GetMovePower(MOVE_HEX) == 65);
        PLAYER(SPECIES_WOBBUFFET) { Level(100); SpAttack(250); }
        OPPONENT(species) {
            Ability(species == SPECIES_KOMALA ? ABILITY_COMATOSE : ABILITY_PICKUP);
            Item(ITEM_RING_TARGET); SpDefense(210);
        }
    } WHEN {
        TURN { MOVE(player, MOVE_HEX, WITH_RNG(RNG_DAMAGE_MODIFIER, 0)); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_HEX, player);
        HP_BAR(opponent, damage: species == SPECIES_KOMALA ? 132 : 67);
    } THEN {
        EXPECT_EQ(opponent->status1, STATUS1_NONE);
    }
}

#include "global.h"
#include "test/battle.h"

DOUBLE_BATTLE_TEST("Plus raises Sp. Atk by 50% while an ally has Plus or Minus", s16 damage)
{
    enum Move move;
    enum Ability allyAbility;
    PARAMETRIZE { move = MOVE_SWIFT;   allyAbility = ABILITY_TELEPATHY; }
    PARAMETRIZE { move = MOVE_SWIFT;   allyAbility = ABILITY_PLUS; }
    PARAMETRIZE { move = MOVE_SWIFT;   allyAbility = ABILITY_MINUS; }
    PARAMETRIZE { move = MOVE_SCRATCH; allyAbility = ABILITY_TELEPATHY; }
    PARAMETRIZE { move = MOVE_SCRATCH; allyAbility = ABILITY_MINUS; }
    GIVEN {
        ASSUME(B_PLUS_MINUS_INTERACTION >= GEN_5);
        ASSUME(GetMoveCategory(MOVE_SWIFT) == DAMAGE_CATEGORY_SPECIAL);
        ASSUME(GetMoveCategory(MOVE_SCRATCH) == DAMAGE_CATEGORY_PHYSICAL);
        PLAYER(SPECIES_PLUSLE) { Ability(ABILITY_PLUS); }
        PLAYER(SPECIES_WOBBUFFET) { Ability(allyAbility); }
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(playerLeft, move, target: opponentLeft); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, playerLeft);
        HP_BAR(opponentLeft, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_MUL_EQ(results[0].damage, UQ_4_12(1.5), results[1].damage);
        EXPECT_MUL_EQ(results[0].damage, UQ_4_12(1.5), results[2].damage);
        EXPECT_EQ(results[3].damage, results[4].damage);
    }
}

DOUBLE_BATTLE_TEST("Plus is not activated by an opponent's Minus, or by an ally that has fainted", s16 damage)
{
    enum Ability foeAbility;
    u32 allyHp;
    PARAMETRIZE { foeAbility = ABILITY_TELEPATHY; allyHp = 1; }
    PARAMETRIZE { foeAbility = ABILITY_MINUS;    allyHp = 1; }
    PARAMETRIZE { foeAbility = ABILITY_TELEPATHY; allyHp = 400; }
    GIVEN {
        PLAYER(SPECIES_PLUSLE) { Ability(ABILITY_PLUS); }
        PLAYER(SPECIES_WOBBUFFET) { Ability(ABILITY_MINUS); MaxHP(400); HP(allyHp); }
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET) { Ability(foeAbility); }
    } WHEN {
        TURN { MOVE(opponentLeft, MOVE_SCRATCH, target: playerRight); MOVE(playerLeft, MOVE_SWIFT); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SWIFT, playerLeft);
        HP_BAR(opponentLeft, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_EQ(results[0].damage, results[1].damage);
        EXPECT_MUL_EQ(results[0].damage, UQ_4_12(1.5), results[2].damage);
    }
}

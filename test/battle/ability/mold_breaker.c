#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Mold Breaker cancels damage reduction from Ice Scales", s16 damage)
{
    enum Ability ability;
    PARAMETRIZE { ability = ABILITY_SHADOW_TAG; }
    PARAMETRIZE { ability = ABILITY_MOLD_BREAKER; }
    GIVEN {
        ASSUME(GetMoveCategory(MOVE_PSYCHIC) == DAMAGE_CATEGORY_SPECIAL);
        PLAYER(SPECIES_WOBBUFFET) { Ability(ability); }
        OPPONENT(SPECIES_FROSMOTH) { Ability(ABILITY_ICE_SCALES); }
    } WHEN {
        TURN { MOVE(player, MOVE_PSYCHIC); }
    } SCENE {
        HP_BAR(opponent, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_MUL_EQ(results[1].damage, UQ_4_12(0.5), results[0].damage);
    }
}

DOUBLE_BATTLE_TEST("Mold Breaker will deactivate if user faints")
{
    u32 move;

    PARAMETRIZE { move = MOVE_STEEL_BEAM; }
    PARAMETRIZE { move = MOVE_POUND; }

    GIVEN {
        ASSUME(GetMoveEffect(MOVE_STEEL_BEAM) == EFFECT_MAX_HP_50_RECOIL);
        PLAYER(SPECIES_PINSIR) { HP(1); Ability(ABILITY_MOLD_BREAKER); }
        PLAYER(SPECIES_ALTARIA) { Ability(ABILITY_COTTON_DOWN); }
        OPPONENT(SPECIES_BELDUM) { Ability(ABILITY_CLEAR_BODY); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(playerLeft, move, target: playerRight); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, playerLeft);
        ABILITY_POPUP(playerRight, ABILITY_COTTON_DOWN);
        if (move == MOVE_STEEL_BEAM)
            ABILITY_POPUP(opponentLeft, ABILITY_CLEAR_BODY);
        else
            NOT ABILITY_POPUP(opponentLeft, ABILITY_CLEAR_BODY);
    }
}

SINGLE_BATTLE_TEST("Mold Breaker is announced on entry and ignores breakable Abilities only")
{
    enum Ability ability;
    PARAMETRIZE { ability = ABILITY_HYPER_CUTTER; }
    PARAMETRIZE { ability = ABILITY_MOLD_BREAKER; }
    GIVEN {
        ASSUME(gAbilitiesInfo[ABILITY_LEVITATE].breakable);
        ASSUME(!gAbilitiesInfo[ABILITY_ROUGH_SKIN].breakable);
        ASSUME(GetMoveType(MOVE_EARTHQUAKE) == TYPE_GROUND);
        ASSUME(MoveMakesContact(MOVE_SCRATCH));
        PLAYER(SPECIES_PINSIR) { Ability(ability); }
        OPPONENT(SPECIES_WEEZING) { Ability(ABILITY_LEVITATE); MaxHP(900); HP(900); }
        OPPONENT(SPECIES_CARVANHA) { Ability(ABILITY_ROUGH_SKIN); MaxHP(900); HP(900); }
    } WHEN {
        TURN { MOVE(player, MOVE_EARTHQUAKE); }
        TURN { SWITCH(opponent, 1); }
        TURN { MOVE(player, MOVE_SCRATCH); }
    } SCENE {
        if (ability == ABILITY_MOLD_BREAKER) {
            ABILITY_POPUP(player, ABILITY_MOLD_BREAKER);
            MESSAGE("Pinsir breaks the mold!");
            NOT ABILITY_POPUP(opponent, ABILITY_LEVITATE);
            HP_BAR(opponent);
        } else {
            NOT HP_BAR(opponent);
            ABILITY_POPUP(opponent, ABILITY_LEVITATE);
        }
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCRATCH, player);
        ABILITY_POPUP(opponent, ABILITY_ROUGH_SKIN);
        HP_BAR(player);
    }
}

SINGLE_BATTLE_TEST("Mold Breaker stops working while suppressed by Gastro Acid")
{
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_GASTRO_ACID) == EFFECT_GASTRO_ACID);
        PLAYER(SPECIES_PINSIR) { Ability(ABILITY_MOLD_BREAKER); }
        OPPONENT(SPECIES_WEEZING) { Ability(ABILITY_LEVITATE); MaxHP(900); HP(900); }
    } WHEN {
        TURN { MOVE(player, MOVE_EARTHQUAKE); MOVE(opponent, MOVE_GASTRO_ACID); }
        TURN { MOVE(player, MOVE_EARTHQUAKE); }
    } SCENE {
        HP_BAR(opponent);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_GASTRO_ACID, opponent);
        NOT HP_BAR(opponent);
        ABILITY_POPUP(opponent, ABILITY_LEVITATE);
    }
}

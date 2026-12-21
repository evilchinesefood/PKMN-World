#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Hustle raises physical damage by 50% but not special damage", s16 damage)
{
    enum Move move;
    enum Ability ability;
    PARAMETRIZE { move = MOVE_SCRATCH; ability = ABILITY_RUN_AWAY; }
    PARAMETRIZE { move = MOVE_SCRATCH; ability = ABILITY_HUSTLE; }
    PARAMETRIZE { move = MOVE_SWIFT;   ability = ABILITY_RUN_AWAY; }
    PARAMETRIZE { move = MOVE_SWIFT;   ability = ABILITY_HUSTLE; }
    GIVEN {
        ASSUME(GetMoveCategory(MOVE_SCRATCH) == DAMAGE_CATEGORY_PHYSICAL);
        ASSUME(GetMoveCategory(MOVE_SWIFT) == DAMAGE_CATEGORY_SPECIAL);
        PLAYER(SPECIES_RATICATE) { Ability(ability); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, move); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, player);
        HP_BAR(opponent, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_MUL_EQ(results[0].damage, UQ_4_12(1.5), results[1].damage);
        EXPECT_EQ(results[2].damage, results[3].damage);
    }
}

SINGLE_BATTLE_TEST("Hustle lowers the accuracy of physical moves only, to 80%")
{
    enum Move move;
    u32 accuracy;
    PARAMETRIZE { move = MOVE_SCRATCH;      accuracy = 80; }
    PARAMETRIZE { move = MOVE_WATER_GUN;    accuracy = 100; }
    PARAMETRIZE { move = MOVE_THUNDER_WAVE; accuracy = 90; }
    PASSES_RANDOMLY(accuracy, 100, RNG_ACCURACY);
    GIVEN {
        ASSUME(GetMoveAccuracy(MOVE_SCRATCH) == 100);
        ASSUME(GetMoveCategory(MOVE_SCRATCH) == DAMAGE_CATEGORY_PHYSICAL);
        ASSUME(GetMoveAccuracy(MOVE_WATER_GUN) == 100);
        ASSUME(GetMoveCategory(MOVE_WATER_GUN) == DAMAGE_CATEGORY_SPECIAL);
        ASSUME(GetMoveAccuracy(MOVE_THUNDER_WAVE) == 90);
        PLAYER(SPECIES_RATICATE) { Ability(ABILITY_HUSTLE); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, move); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, player);
    }
}

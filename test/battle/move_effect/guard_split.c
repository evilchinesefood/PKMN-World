#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_GUARD_SPLIT) == EFFECT_GUARD_SPLIT);
}

SINGLE_BATTLE_TEST("Guard Split averages users and targets Def and Sp. Def stats")
{
    GIVEN {
        PLAYER(SPECIES_BULBASAUR);
        OPPONENT(SPECIES_IVYSAUR);
    } WHEN {
        TURN { MOVE(player, MOVE_GUARD_SPLIT); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_GUARD_SPLIT, player);
    } THEN {
        EXPECT_EQ(player->defense, opponent->defense);
        EXPECT_EQ(player->spDefense, opponent->spDefense);
    }
}

SINGLE_BATTLE_TEST("Guard Split averages raw defenses before stage, Eviolite and Assault Vest modifiers")
{
    enum Item item = ITEM_NONE;
    u32 physical, special;
    bool32 raise = FALSE;
    PARAMETRIZE { physical = 58; special = 58; }
    PARAMETRIZE { item = ITEM_EVIOLITE; physical = 39; special = 39; }
    PARAMETRIZE { item = ITEM_ASSAULT_VEST; physical = 58; special = 39; }
    PARAMETRIZE { raise = TRUE; physical = 30; special = 58; }

    GIVEN {
        ASSUME(GetMovePower(MOVE_SCRATCH) == 40 && GetMovePower(MOVE_WATER_GUN) == 40);
        PLAYER(SPECIES_WOBBUFFET) { Level(100); Speed(2); Defense(200); SpDefense(100); Attack(250); SpAttack(250); }
        OPPONENT(SPECIES_WYNAUT) { Speed(1); Defense(100); SpDefense(200); Item(item); }
    } WHEN {
        if (raise)
            TURN { MOVE(opponent, MOVE_IRON_DEFENSE); }
        TURN { MOVE(player, MOVE_GUARD_SPLIT); MOVE(opponent, MOVE_SCRATCH); }
        TURN { MOVE(player, MOVE_SCRATCH, WITH_RNG(RNG_DAMAGE_MODIFIER, 0)); MOVE(opponent, MOVE_SCRATCH); }
        TURN { MOVE(player, MOVE_WATER_GUN, WITH_RNG(RNG_DAMAGE_MODIFIER, 0)); MOVE(opponent, MOVE_SCRATCH); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_GUARD_SPLIT, player);
        HP_BAR(opponent, damage: physical);
        HP_BAR(opponent, damage: special);
    } THEN {
        EXPECT_EQ(opponent->defense, 150);
        EXPECT_EQ(opponent->spDefense, 150);
        EXPECT_EQ(opponent->statStages[STAT_DEF], DEFAULT_STAT_STAGE + (raise ? 2 : 0));
    }
}

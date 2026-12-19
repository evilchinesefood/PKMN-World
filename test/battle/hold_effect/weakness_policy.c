#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetItemHoldEffect(ITEM_WEAKNESS_POLICY) == HOLD_EFFECT_WEAKNESS_POLICY);
}

SINGLE_BATTLE_TEST("Weakness Policy does not activate if Disguise blocks the damage")
{
    u32 species;

    PARAMETRIZE { species = SPECIES_MIMIKYU_BUSTED; }
    PARAMETRIZE { species = SPECIES_MIMIKYU_DISGUISED; }

    GIVEN {
        ASSUME(GetMoveType(MOVE_METAL_CLAW) == TYPE_STEEL);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(species) { Item(ITEM_WEAKNESS_POLICY); Ability(ABILITY_DISGUISE); }
    } WHEN {
        TURN { MOVE(player, MOVE_METAL_CLAW); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_METAL_CLAW, player);
        if (species == SPECIES_MIMIKYU_BUSTED)
            ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_HELD_ITEM_EFFECT, opponent);
        else
            NOT ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_HELD_ITEM_EFFECT, opponent);
    }
}

SINGLE_BATTLE_TEST("Weakness Policy raises both attacking stats once after super effective damage")
{
    bool32 effective;
    PARAMETRIZE { effective = FALSE; }
    PARAMETRIZE { effective = TRUE; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET) { Item(ITEM_WEAKNESS_POLICY); }
    } WHEN {
        TURN { MOVE(player, MOVE_SCRATCH); }
        if (effective) {
            TURN { MOVE(player, MOVE_BITE); }
            TURN { MOVE(player, MOVE_BITE); }
        }
    } SCENE {
        HP_BAR(opponent);
        if (effective) {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_BITE, player);
            ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_HELD_ITEM_EFFECT, opponent);
            ANIMATION(ANIM_TYPE_MOVE, MOVE_BITE, player);
        }
        NOT ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_HELD_ITEM_EFFECT, opponent);
    } THEN {
        EXPECT_EQ(opponent->statStages[STAT_ATK], DEFAULT_STAT_STAGE + (effective ? 2 : 0));
        EXPECT_EQ(opponent->statStages[STAT_SPATK], DEFAULT_STAT_STAGE + (effective ? 2 : 0));
        EXPECT_EQ(opponent->item, effective ? ITEM_NONE : ITEM_WEAKNESS_POLICY);
    }
}

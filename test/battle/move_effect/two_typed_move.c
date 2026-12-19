#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Flying Press uses Fighting items but not Flying items", s16 damage)
{
    enum Item item;

    PARAMETRIZE { item = ITEM_NONE; }
    PARAMETRIZE { item = ITEM_SKY_PLATE; }
    PARAMETRIZE { item = ITEM_SHARP_BEAK; }
    PARAMETRIZE { item = ITEM_FLYING_GEM; }
    PARAMETRIZE { item = ITEM_BLACK_BELT; }
    PARAMETRIZE { item = ITEM_FIGHTING_GEM; }

    GIVEN {
        ASSUME(GetMoveEffect(MOVE_FLYING_PRESS) == EFFECT_TWO_TYPED_MOVE);
        ASSUME(GetMoveType(MOVE_FLYING_PRESS) == TYPE_FIGHTING);
        ASSUME(GetMoveArgType(MOVE_FLYING_PRESS) == TYPE_FLYING);
        ASSUME(gItemsInfo[ITEM_SKY_PLATE].holdEffect == HOLD_EFFECT_PLATE);
        ASSUME(gItemsInfo[ITEM_SKY_PLATE].secondaryId == TYPE_FLYING);
        PLAYER(SPECIES_WOBBUFFET) { Item(item); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_FLYING_PRESS); }
    } SCENE {
        HP_BAR(opponent, captureDamage: &results[i].damage);
    } THEN {
        if (item == ITEM_FIGHTING_GEM)
            EXPECT_EQ(player->item, ITEM_NONE);
        else
            EXPECT_EQ(player->item, item);
    } FINALLY {
        EXPECT_EQ(results[0].damage, results[1].damage);
        EXPECT_EQ(results[0].damage, results[2].damage);
        EXPECT_EQ(results[0].damage, results[3].damage);
        EXPECT_GT(results[4].damage, results[0].damage);
        EXPECT_GT(results[5].damage, results[0].damage);
    }
}

SINGLE_BATTLE_TEST("Flying Press gets a same-type bonus from Fighting but not Flying", s16 damage)
{
    enum Species species;
    PARAMETRIZE { species = SPECIES_WOBBUFFET; }
    PARAMETRIZE { species = SPECIES_PIDGEY; }
    PARAMETRIZE { species = SPECIES_MACHOP; }
    PARAMETRIZE { species = SPECIES_HAWLUCHA; }

    GIVEN {
        PLAYER(species) { Attack(120); }
        OPPONENT(SPECIES_PSYDUCK);
    } WHEN {
        TURN { MOVE(player, MOVE_FLYING_PRESS); }
    } SCENE {
        HP_BAR(opponent, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_EQ(results[0].damage, results[1].damage);
        EXPECT_MUL_EQ(results[0].damage, Q_4_12(1.5), results[2].damage);
        EXPECT_EQ(results[2].damage, results[3].damage);
    }
}

SINGLE_BATTLE_TEST("Flying Press triggers Chople but not Coba Berry on a pure Grass target", s16 damage)
{
    enum Item item;
    PARAMETRIZE { item = ITEM_NONE; }
    PARAMETRIZE { item = ITEM_COBA_BERRY; }
    PARAMETRIZE { item = ITEM_CHOPLE_BERRY; }

    GIVEN {
        ASSUME(GetSpeciesType(SPECIES_CHIKORITA, 0) == TYPE_GRASS && GetSpeciesType(SPECIES_CHIKORITA, 1) == TYPE_GRASS);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_CHIKORITA) { Item(item); }
    } WHEN {
        TURN { MOVE(player, MOVE_FLYING_PRESS); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FLYING_PRESS, player);
        EFFECTIVENESS_SE(opponent, SE_SUPER_EFFECTIVE);
        HP_BAR(opponent, captureDamage: &results[i].damage);
    } THEN {
        EXPECT_EQ(opponent->item, item == ITEM_CHOPLE_BERRY ? ITEM_NONE : item);
    } FINALLY {
        EXPECT_EQ(results[0].damage, results[1].damage);
        EXPECT_MUL_EQ(results[0].damage, Q_4_12(0.5), results[2].damage);
    }
}

SINGLE_BATTLE_TEST("Flying Press combines Fighting and Flying type effectiveness", s16 damage)
{
    enum Species species;
    PARAMETRIZE { species = SPECIES_PSYDUCK; }  // Neutral
    PARAMETRIZE { species = SPECIES_MACHOP; }   // Weak to Flying
    PARAMETRIZE { species = SPECIES_PORYGON; }  // Weak to Fighting
    PARAMETRIZE { species = SPECIES_NOSEPASS; } // Weak to Fighting, resists Flying

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(species) { Defense(100); }
    } WHEN {
        TURN { MOVE(player, MOVE_FLYING_PRESS); }
    } SCENE {
        HP_BAR(opponent, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_MUL_EQ(results[0].damage, Q_4_12(2.0), results[1].damage);
        EXPECT_EQ(results[1].damage, results[2].damage);
        EXPECT_EQ(results[0].damage, results[3].damage);
    }
}

SINGLE_BATTLE_TEST("Electrify and Normalize replace only the Fighting part of Flying Press", s16 damage)
{
    bool32 normalize;
    enum Species species;
    PARAMETRIZE { normalize = FALSE; species = SPECIES_PORYGON; }
    PARAMETRIZE { normalize = FALSE; species = SPECIES_PIKACHU; } // Resists Electric and Flying
    PARAMETRIZE { normalize = TRUE;  species = SPECIES_PORYGON; }
    PARAMETRIZE { normalize = TRUE;  species = SPECIES_NOSEPASS; } // Resists Normal and Flying

    GIVEN {
        PLAYER(SPECIES_DELCATTY) { Ability(normalize ? ABILITY_NORMALIZE : ABILITY_CUTE_CHARM); }
        OPPONENT(species) { Defense(100); }
    } WHEN {
        TURN {
            if (!normalize)
                MOVE(opponent, MOVE_ELECTRIFY);
            MOVE(player, MOVE_FLYING_PRESS);
        }
    } SCENE {
        if (!normalize)
            ANIMATION(ANIM_TYPE_MOVE, MOVE_ELECTRIFY, opponent);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FLYING_PRESS, player);
        HP_BAR(opponent, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_MUL_EQ(results[0].damage, Q_4_12(0.25), results[1].damage);
        EXPECT_MUL_EQ(results[2].damage, Q_4_12(0.25), results[3].damage);
    }
}

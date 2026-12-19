#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_TRIPLE_KICK) == EFFECT_TRIPLE_KICK);
}

SINGLE_BATTLE_TEST("Triple Kick damage is increased by its base damage for each hit")
{
    s16 firstHit;
    s16 secondHit;
    s16 thirdHit;

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_TRIPLE_KICK); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_TRIPLE_KICK, player);
        HP_BAR(opponent, captureDamage: &firstHit);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_TRIPLE_KICK, player);
        HP_BAR(opponent, captureDamage: &secondHit);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_TRIPLE_KICK, player);
        HP_BAR(opponent, captureDamage: &thirdHit);
    } THEN {
        EXPECT_MUL_EQ(firstHit, Q_4_12(2.0), secondHit);
        EXPECT_MUL_EQ(firstHit, Q_4_12(3.0), thirdHit);
    }
}

SINGLE_BATTLE_TEST("Triple Kick checks accuracy again when the first hit removes No Guard")
{
    GIVEN {
        PLAYER(SPECIES_MACHAMP) { Ability(ABILITY_NO_GUARD); }
        OPPONENT(SPECIES_OINKOLOGNE) { Ability(ABILITY_LINGERING_AROMA); }
    } WHEN {
        TURN { MOVE(player, MOVE_TRIPLE_KICK, WITH_RNG(RNG_ACCURACY, FALSE)); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_TRIPLE_KICK, player);
        HP_BAR(opponent);
        ABILITY_POPUP(opponent, ABILITY_LINGERING_AROMA);
        NOT HP_BAR(opponent);
        MESSAGE("The Pokémon was hit 1 time(s)!");
    }
}

SINGLE_BATTLE_TEST("Triple Kick checks accuracy just once with Skill Link or Loaded Dice")
{
    enum Ability ability;
    enum Item item;
    PARAMETRIZE { ability = ABILITY_SKILL_LINK; item = ITEM_NONE; }
    PARAMETRIZE { ability = ABILITY_KEEN_EYE; item = ITEM_LOADED_DICE; }
    PASSES_RANDOMLY(9, 10, RNG_ACCURACY);
    GIVEN {
        ASSUME(GetMoveAccuracy(MOVE_TRIPLE_KICK) == 90);
        PLAYER(SPECIES_PIKIPEK) { Ability(ability); Item(item); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_TRIPLE_KICK); }
    } SCENE {
        HP_BAR(opponent);
        HP_BAR(opponent);
        HP_BAR(opponent);
        MESSAGE("The Pokémon was hit 3 time(s)!");
    }
}

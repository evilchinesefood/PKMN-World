#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Gluttony raises the pinch berry threshold to exactly half of max HP")
{
    enum Ability ability;
    u32 hp;
    PARAMETRIZE { ability = ABILITY_THICK_FAT; hp = 100; }
    PARAMETRIZE { ability = ABILITY_GLUTTONY; hp = 101; }
    PARAMETRIZE { ability = ABILITY_GLUTTONY; hp = 100; }

    GIVEN {
        ASSUME(B_CONFUSE_BERRIES_HEAL >= GEN_8);
        PLAYER(SPECIES_SNORLAX) { Ability(ability); Nature(NATURE_HARDY); Item(ITEM_FIGY_BERRY); HP(hp); MaxHP(120); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, MOVE_DRAGON_RAGE); }
    } SCENE {
        HP_BAR(player, damage: 40);
        if (ability == ABILITY_GLUTTONY && hp == 100) {
            HP_BAR(player, damage: -40);
        } else {
            NOT HP_BAR(player);
        }
    } THEN {
        EXPECT_EQ(player->hp, (ability == ABILITY_GLUTTONY && hp == 100) ? 100 : hp - 40);
        EXPECT_EQ(player->item, (ability == ABILITY_GLUTTONY && hp == 100) ? ITEM_NONE : ITEM_FIGY_BERRY);
    }
}

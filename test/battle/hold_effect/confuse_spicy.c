#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Figy Berry heals at 25% HP and only confuses a holder that dislikes spicy food")
{
    u32 nature, hp;
    PARAMETRIZE { nature = NATURE_MODEST; hp = 71; }
    PARAMETRIZE { nature = NATURE_MODEST; hp = 70; }
    PARAMETRIZE { nature = NATURE_HARDY; hp = 70; }

    GIVEN {
        ASSUME(B_CONFUSE_BERRIES_HEAL >= GEN_8);
        PLAYER(SPECIES_WOBBUFFET) { Nature(nature); Item(ITEM_FIGY_BERRY); Speed(2); HP(hp); MaxHP(120); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(1); }
    } WHEN {
        TURN { MOVE(player, MOVE_CELEBRATE); MOVE(opponent, MOVE_DRAGON_RAGE); }
    } SCENE {
        HP_BAR(player, damage: 40);
        if (hp == 70)
            HP_BAR(player, damage: -40);
        else
            NOT HP_BAR(player);
    } THEN {
        EXPECT_EQ(player->hp, hp == 70 ? 70 : 31);
        EXPECT_EQ(player->item, hp == 70 ? ITEM_NONE : ITEM_FIGY_BERRY);
        EXPECT_EQ(player->volatiles.confusionTurns > 0, hp == 70 && nature == NATURE_MODEST);
    }
}

#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Grassy Glide gains priority only on Grassy Terrain and only for grounded users")
{
    enum Item item;
    bool32 grassy;
    PARAMETRIZE { grassy = FALSE; item = ITEM_NONE; }
    PARAMETRIZE { grassy = TRUE; item = ITEM_NONE; }
    PARAMETRIZE { grassy = TRUE; item = ITEM_AIR_BALLOON; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(1); Item(item); }
        OPPONENT(SPECIES_WYNAUT) { Speed(2); }
    } WHEN {
        if (grassy)
            TURN { MOVE(opponent, MOVE_GRASSY_TERRAIN); }
        TURN { MOVE(player, MOVE_GRASSY_GLIDE); MOVE(opponent, MOVE_SPLASH); }
    } SCENE {
        if (grassy && item == ITEM_NONE) {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_GRASSY_GLIDE, player);
            ANIMATION(ANIM_TYPE_MOVE, MOVE_SPLASH, opponent);
        } else {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_SPLASH, opponent);
            ANIMATION(ANIM_TYPE_MOVE, MOVE_GRASSY_GLIDE, player);
        }
    }
}

SINGLE_BATTLE_TEST("(DYNAMAX) Grassy Glide loses priority as Max Overgrowth, including on the next turn")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(1); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(2); HP(700); MaxHP(700); }
    } WHEN {
        TURN { MOVE(opponent, MOVE_GRASSY_TERRAIN); }
        TURN { MOVE(player, MOVE_GRASSY_GLIDE, gimmick: GIMMICK_DYNAMAX); MOVE(opponent, MOVE_SPLASH); }
        TURN { MOVE(player, MOVE_GRASSY_GLIDE); MOVE(opponent, MOVE_SPLASH); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SPLASH, opponent);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_MAX_OVERGROWTH, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SPLASH, opponent);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_MAX_OVERGROWTH, player);
    }
}

SINGLE_BATTLE_TEST("(DYNAMAX) An opposing Dynamax does not cancel Grassy Glide priority")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(1); }
        OPPONENT(SPECIES_WYNAUT) { Speed(2); }
    } WHEN {
        TURN { MOVE(player, MOVE_GRASSY_TERRAIN); MOVE(opponent, MOVE_SCRATCH, gimmick: GIMMICK_DYNAMAX); }
        TURN { MOVE(player, MOVE_GRASSY_GLIDE); MOVE(opponent, MOVE_SCRATCH); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_GRASSY_TERRAIN, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_GRASSY_GLIDE, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_MAX_STRIKE, opponent);
    }
}

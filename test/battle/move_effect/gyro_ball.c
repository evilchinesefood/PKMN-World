#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Gyro Ball scales with the target's Speed, includes Iron Ball and caps power at 150")
{
    u32 speed, power;
    enum Item item = ITEM_NONE;
    PARAMETRIZE { speed = 50; power = 13; }
    PARAMETRIZE { speed = 100; power = 26; }
    PARAMETRIZE { speed = 100; item = ITEM_IRON_BALL; power = 51; }
    PARAMETRIZE { speed = 595; power = 149; }
    PARAMETRIZE { speed = 596; power = 150; }
    PARAMETRIZE { speed = 700; power = 150; }
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(100); Attack(250); Level(100); Item(item); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(speed); Defense(210); }
    } WHEN {
        TURN { MOVE(player, MOVE_GYRO_BALL, WITH_RNG(RNG_DAMAGE_MODIFIER, 0)); }
    } SCENE {
        HP_BAR(opponent, damage: power + 2);
    }
}

SINGLE_BATTLE_TEST("Gyro Ball uses 1 Speed through Gen 5 and 1 power from Gen 6 when the user's Speed rounds to zero")
{
    u32 gen;
    PARAMETRIZE { gen = GEN_5; }
    PARAMETRIZE { gen = GEN_6; }

    GIVEN {
        WITH_CONFIG(B_UPDATED_MOVE_DATA, gen);
        ASSUME_STAT_CHANGE(MOVE_SCARY_FACE, speed: -2);
        PLAYER(SPECIES_WOBBUFFET) { Speed(6); Item(ITEM_IRON_BALL); Attack(250); Level(100); }
        OPPONENT(SPECIES_WOBBUFFET) { Speed(12); Defense(210); }
    } WHEN {
        for (u32 i = 0; i < 3; i++)
            TURN { MOVE(opponent, MOVE_SCARY_FACE); }
        TURN { MOVE(player, MOVE_GYRO_BALL, WITH_RNG(RNG_DAMAGE_MODIFIER, 0)); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_GYRO_BALL, player);
        HP_BAR(opponent, damage: gen == GEN_5 ? 152 : 3);
    } THEN {
        EXPECT_EQ(player->statStages[STAT_SPEED], MIN_STAT_STAGE);
    }
}

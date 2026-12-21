#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_MAGNITUDE) == EFFECT_MAGNITUDE);
}

SINGLE_BATTLE_TEST("Magnitude message is printed before failing because of Levitate")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_FLYGON) { Ability(ABILITY_LEVITATE); }
    } WHEN {
        TURN { MOVE(player, MOVE_MAGNITUDE); }
    } SCENE {
        MESSAGE("Magnitude 10!");
        NOT ANIMATION(ANIM_TYPE_MOVE, MOVE_MAGNITUDE, player);
        ABILITY_POPUP(opponent, ABILITY_LEVITATE);
    }
}

SINGLE_BATTLE_TEST("Magnitude's strength follows the 5/10/20/30/20/10/5 split and sets its power", s16 damage)
{
    u32 roll, magnitude, power;

    PARAMETRIZE { roll = 99; magnitude = 10; power = 150; }
    PARAMETRIZE { roll = 95; magnitude = 10; power = 150; }
    PARAMETRIZE { roll = 94; magnitude = 9; power = 110; }
    PARAMETRIZE { roll = 85; magnitude = 9; power = 110; }
    PARAMETRIZE { roll = 84; magnitude = 8; power = 90; }
    PARAMETRIZE { roll = 65; magnitude = 8; power = 90; }
    PARAMETRIZE { roll = 64; magnitude = 7; power = 70; }
    PARAMETRIZE { roll = 35; magnitude = 7; power = 70; }
    PARAMETRIZE { roll = 34; magnitude = 6; power = 50; }
    PARAMETRIZE { roll = 15; magnitude = 6; power = 50; }
    PARAMETRIZE { roll = 14; magnitude = 5; power = 30; }
    PARAMETRIZE { roll = 5; magnitude = 5; power = 30; }
    PARAMETRIZE { roll = 4; magnitude = 4; power = 10; }
    PARAMETRIZE { roll = 0; magnitude = 4; power = 10; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Attack(200); }
        OPPONENT(SPECIES_WOBBUFFET) { HP(999); MaxHP(999); }
    } WHEN {
        TURN { MOVE(player, MOVE_MAGNITUDE, WITH_RNG(RNG_MAGNITUDE, roll)); }
    } SCENE {
        switch (magnitude)
        {
        case 4: MESSAGE("Magnitude 4!"); break;
        case 5: MESSAGE("Magnitude 5!"); break;
        case 6: MESSAGE("Magnitude 6!"); break;
        case 7: MESSAGE("Magnitude 7!"); break;
        case 8: MESSAGE("Magnitude 8!"); break;
        case 9: MESSAGE("Magnitude 9!"); break;
        case 10: MESSAGE("Magnitude 10!"); break;
        }
        ANIMATION(ANIM_TYPE_MOVE, MOVE_MAGNITUDE, player);
        HP_BAR(opponent, captureDamage: &results[i].damage);
    } THEN {
        // Neutral damage without STAB is a constant 2 plus a share proportional to power
        s32 expected = (results[0].damage - 2) * power / 150 + 2;
        EXPECT_GE(results[i].damage, expected - 1);
        EXPECT_LE(results[i].damage, expected + 1);
    }
}

SINGLE_BATTLE_TEST("Magnitude hits a target underground for double damage", s16 damage)
{
    enum Move move;

    PARAMETRIZE { move = MOVE_CELEBRATE; }
    PARAMETRIZE { move = MOVE_DIG; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET) { HP(999); MaxHP(999); }
    } WHEN {
        TURN { MOVE(opponent, move); MOVE(player, MOVE_MAGNITUDE, WITH_RNG(RNG_MAGNITUDE, 50)); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_MAGNITUDE, player);
        HP_BAR(opponent, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_MUL_EQ(results[0].damage, Q_4_12(2.0), results[1].damage);
    }
}

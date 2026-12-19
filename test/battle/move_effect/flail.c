#include "global.h"
#include "test/battle.h"

TO_DO_BATTLE_TEST("Flail cannot get a Critical Hit (Gen2)")

TO_DO_BATTLE_TEST("Flail's damage doesn't vary by a random factor (Gen2)")

SINGLE_BATTLE_TEST("Flail and Reversal use the correct power on both sides of each HP threshold")
{
    // At 192 HP both the original 48-pixel and Gen 4's 64-pixel thresholds are exact.
    static const struct {
        u16 hp;
        u16 hpGen4;
        u16 power;
    } cases[] = {
        {   1,   1, 200 },
        {   7,   5, 200 },
        {   8,   6, 150 },
        {  19,  17, 150 },
        {  20,  18, 100 },
        {  39,  38, 100 },
        {  40,  39,  80 },
        {  67,  65,  80 },
        {  68,  66,  40 },
        { 131, 128,  40 },
        { 132, 129,  20 },
        { 192, 192,  20 },
    };
    static const u8 gens[] = { GEN_3, GEN_4, GEN_5, GEN_9 };
    enum Move move = MOVE_NONE;
    u32 gen = 0, hp = 0, power = 0;
    s16 damage;

    for (u32 g = 0; g < ARRAY_COUNT(gens); g++) {
        for (u32 j = 0; j < ARRAY_COUNT(cases); j++) {
            for (u32 k = 0; k < 2; k++) {
                PARAMETRIZE {
                    gen = gens[g];
                    move = k == 0 ? MOVE_FLAIL : MOVE_REVERSAL;
                    hp = gen == GEN_4 ? cases[j].hpGen4 : cases[j].hp;
                    power = cases[j].power;
                }
            }
        }
    }

    GIVEN {
        WITH_CONFIG(B_UPDATED_MOVE_DATA, gen);
        ASSUME(GetMoveEffect(move) == EFFECT_FLAIL);
        // 22 * 250 / (110 * 50) = 1, so a neutral maximum roll deals power + 2.
        PLAYER(SPECIES_WOBBUFFET) { Level(50); Attack(250); MaxHP(192); HP(hp); }
        OPPONENT(SPECIES_VAPOREON) { Defense(110); MaxHP(400); HP(400); }
    } WHEN {
        TURN { MOVE(player, move, WITH_RNG(RNG_DAMAGE_MODIFIER, 0)); }
    } SCENE {
        HP_BAR(opponent, captureDamage: &damage);
    } THEN {
        EXPECT_EQ(damage, power + 2);
    }
}

SINGLE_BATTLE_TEST("Flail and Reversal can hit critically and vary with the damage roll")
{
    enum Move move;
    bool32 critical;
    u32 roll, damage;
    for (u32 j = 0; j < 2; j++) {
        PARAMETRIZE { move = j == 0 ? MOVE_FLAIL : MOVE_REVERSAL; critical = FALSE; roll =  0; damage = 22; }
        PARAMETRIZE { move = j == 0 ? MOVE_FLAIL : MOVE_REVERSAL; critical = FALSE; roll = 15; damage = 18; }
        PARAMETRIZE { move = j == 0 ? MOVE_FLAIL : MOVE_REVERSAL; critical = TRUE;  roll =  0; damage = 33; }
    }

    GIVEN {
        WITH_CONFIG(B_CRIT_MULTIPLIER, GEN_6);
        PLAYER(SPECIES_WOBBUFFET) { Level(50); Attack(250); }
        OPPONENT(SPECIES_VAPOREON) { Defense(110); }
    } WHEN {
        TURN { MOVE(player, move, WITH_RNG(RNG_DAMAGE_MODIFIER, roll), criticalHit: critical); }
    } SCENE {
        HP_BAR(opponent, damage: damage);
    }
}

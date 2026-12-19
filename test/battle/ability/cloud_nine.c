#include "global.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Cloud Nine/Air Lock prevent basic weather effects, but without them disappearing - Sandstorm")
{
    u32 species = 0;
    enum Ability ability = ABILITY_NONE;
    PARAMETRIZE { species = SPECIES_PSYDUCK;  ability = ABILITY_CLOUD_NINE; }
    PARAMETRIZE { species = SPECIES_RAYQUAZA; ability = ABILITY_AIR_LOCK; }
    GIVEN {
        ASSUME(GetMoveEffect(MOVE_SANDSTORM) == EFFECT_WEATHER);
        ASSUME(GetMoveWeatherType(MOVE_SANDSTORM) == BATTLE_WEATHER_SANDSTORM);
        PLAYER(species) { Ability(ability); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, MOVE_SANDSTORM); }
        TURN {}
    } SCENE {
        ABILITY_POPUP(player, ability);
        MESSAGE("The effects of the weather disappeared.");
        MESSAGE("The opposing Wobbuffet used Sandstorm!");
        MESSAGE("The sandstorm is raging.");
        ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_SANDSTORM_CONTINUES);
        NONE_OF {
            HP_BAR(player);
            HP_BAR(opponent);
            MESSAGE("The opposing Wobbuffet is buffeted by the sandstorm!");
        }
        MESSAGE("The sandstorm is raging.");
        ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_SANDSTORM_CONTINUES);
    }
}

TO_DO_BATTLE_TEST("Cloud Nine/Air Lock prevent basic weather effects, but without them disappearing - Fog");

// Moves and abilities that are affected by weather should have new tests that check for Clould Nine/Air Lock, like Mold-Breaker Abilities

DOUBLE_BATTLE_TEST("Cloud Nine and Air Lock suppress sun, rain and snow damage modifiers until switching out")
{
    enum Ability ability;
    enum Move weather, attack;
    s16 clear, suppressed, active;
    PARAMETRIZE { weather = MOVE_SUNNY_DAY; attack = MOVE_EMBER; ability = ABILITY_CLOUD_NINE; }
    PARAMETRIZE { weather = MOVE_RAIN_DANCE; attack = MOVE_WATER_GUN; ability = ABILITY_CLOUD_NINE; }
    PARAMETRIZE { weather = MOVE_SNOWSCAPE; attack = MOVE_SCRATCH; ability = ABILITY_CLOUD_NINE; }
    PARAMETRIZE { weather = MOVE_SUNNY_DAY; attack = MOVE_EMBER; ability = ABILITY_AIR_LOCK; }
    PARAMETRIZE { weather = MOVE_RAIN_DANCE; attack = MOVE_WATER_GUN; ability = ABILITY_AIR_LOCK; }
    PARAMETRIZE { weather = MOVE_SNOWSCAPE; attack = MOVE_SCRATCH; ability = ABILITY_AIR_LOCK; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET) { Speed(3); }
        PLAYER(ability == ABILITY_AIR_LOCK ? SPECIES_RAYQUAZA : SPECIES_PSYDUCK) { Speed(4); Ability(ability); }
        PLAYER(SPECIES_WYNAUT) { Speed(5); }
        OPPONENT(weather == MOVE_SNOWSCAPE ? SPECIES_GLALIE : SPECIES_WOBBUFFET) { Speed(2); }
        OPPONENT(SPECIES_WYNAUT) { Speed(1); }
    } WHEN {
        TURN { MOVE(playerLeft, attack, target: opponentLeft, WITH_RNG(RNG_SECONDARY_EFFECT, FALSE)); }
        TURN {
            MOVE(playerRight, weather);
            MOVE(playerLeft, attack, target: opponentLeft, WITH_RNG(RNG_SECONDARY_EFFECT, FALSE));
        }
        TURN { SWITCH(playerRight, 2); MOVE(playerLeft, attack, target: opponentLeft, WITH_RNG(RNG_SECONDARY_EFFECT, FALSE)); }
    } SCENE {
        ABILITY_POPUP(playerRight, ability);
        HP_BAR(opponentLeft, captureDamage: &clear);
        ANIMATION(ANIM_TYPE_MOVE, weather, playerRight);
        HP_BAR(opponentLeft, captureDamage: &suppressed);
        HP_BAR(opponentLeft, captureDamage: &active);
    } THEN {
        EXPECT_EQ(clear, suppressed);
        if (weather == MOVE_SNOWSCAPE)
            EXPECT_MUL_EQ(active, Q_4_12(1.5), clear);
        else
            EXPECT_MUL_EQ(clear, Q_4_12(1.5), active);
    }
}

SINGLE_BATTLE_TEST("Cloud Nine and Air Lock suppress hail damage without clearing the hail")
{
    enum Ability ability;
    PARAMETRIZE { ability = ABILITY_CLOUD_NINE; }
    PARAMETRIZE { ability = ABILITY_AIR_LOCK; }

    GIVEN {
        PLAYER(ability == ABILITY_AIR_LOCK ? SPECIES_RAYQUAZA : SPECIES_PSYDUCK) { Ability(ability); }
        PLAYER(SPECIES_WOBBUFFET) { HP(256); MaxHP(256); }
        OPPONENT(SPECIES_WOBBUFFET) { HP(256); MaxHP(256); }
    } WHEN {
        TURN { MOVE(opponent, MOVE_HAIL); }
        TURN { SWITCH(player, 1); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_HAIL, opponent);
        NONE_OF {
            HP_BAR(player);
            HP_BAR(opponent);
        }
        MESSAGE("Go! Wobbuffet!");
    } THEN {
        EXPECT(gBattleWeather & B_WEATHER_HAIL);
        EXPECT_EQ(player->hp, 240);
        EXPECT_EQ(opponent->hp, 240);
    }
}

DOUBLE_BATTLE_TEST("Cloud Nine and Air Lock temporarily allow attacks blocked by primal weather")
{
    enum Ability ability;
    enum Move attack;
    PARAMETRIZE { attack = MOVE_EMBER; ability = ABILITY_CLOUD_NINE; }
    PARAMETRIZE { attack = MOVE_WATER_GUN; ability = ABILITY_CLOUD_NINE; }
    PARAMETRIZE { attack = MOVE_EMBER; ability = ABILITY_AIR_LOCK; }
    PARAMETRIZE { attack = MOVE_WATER_GUN; ability = ABILITY_AIR_LOCK; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(ability == ABILITY_AIR_LOCK ? SPECIES_RAYQUAZA : SPECIES_PSYDUCK) { Ability(ability); }
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(attack == MOVE_EMBER ? SPECIES_KYOGRE : SPECIES_GROUDON) { Item(attack == MOVE_EMBER ? ITEM_BLUE_ORB : ITEM_RED_ORB); }
    } WHEN {
        TURN { MOVE(playerLeft, attack, target: opponentLeft, WITH_RNG(RNG_SECONDARY_EFFECT, FALSE)); }
        TURN { SWITCH(playerRight, 2); MOVE(playerLeft, attack, target: opponentLeft); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, attack, playerLeft);
        HP_BAR(opponentLeft);
        if (attack == MOVE_EMBER)
            MESSAGE("The Fire-type attack fizzled out in the heavy rain!");
        else
            MESSAGE("The Water-type attack evaporated in the extremely harsh sunlight!");
        NOT HP_BAR(opponentLeft);
    } THEN {
        EXPECT(gBattleWeather & (attack == MOVE_EMBER ? B_WEATHER_RAIN_PRIMAL : B_WEATHER_SUN_PRIMAL));
    }
}

DOUBLE_BATTLE_TEST("Cloud Nine and Air Lock suppress strong winds without ending Delta Stream")
{
    enum Ability ability;
    PARAMETRIZE { ability = ABILITY_CLOUD_NINE; }
    PARAMETRIZE { ability = ABILITY_AIR_LOCK; }

    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(ability == ABILITY_AIR_LOCK ? SPECIES_RAYQUAZA : SPECIES_PSYDUCK) { Ability(ability); }
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_PIDGEY);
        OPPONENT(SPECIES_RAYQUAZA) { Moves(MOVE_DRAGON_ASCENT, MOVE_CELEBRATE); }
    } WHEN {
        TURN { MOVE(opponentRight, MOVE_CELEBRATE, gimmick: GIMMICK_MEGA); }
        TURN { MOVE(playerLeft, MOVE_ROCK_THROW, target: opponentLeft); }
        TURN { SWITCH(playerRight, 2); MOVE(playerLeft, MOVE_ROCK_THROW, target: opponentLeft); }
    } SCENE {
        ABILITY_POPUP(opponentRight, ABILITY_DELTA_STREAM);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ROCK_THROW, playerLeft);
        EFFECTIVENESS_SE(opponentLeft, SE_SUPER_EFFECTIVE);
        HP_BAR(opponentLeft);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_ROCK_THROW, playerLeft);
        EFFECTIVENESS_SE(opponentLeft, SE_EFFECTIVE);
        HP_BAR(opponentLeft);
    } THEN {
        EXPECT(gBattleWeather & B_WEATHER_STRONG_WINDS);
    }
}

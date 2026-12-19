#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_TELEKINESIS) == EFFECT_TELEKINESIS);
}

SINGLE_BATTLE_TEST("Telekinesis makes the target unable to avoid any attacks made against it")
{
    GIVEN {
        #if B_MINIMIZE_EVASION >= GEN_5
        ASSUME_STAT_CHANGE(MOVE_MINIMIZE, evasion: +2);
        #else
        ASSUME_STAT_CHANGE(MOVE_MINIMIZE, evasion: +1);
        #endif
        ASSUME(GetMoveAccuracy(MOVE_SCREECH) < 100);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(player, MOVE_TELEKINESIS); MOVE(opponent, MOVE_MINIMIZE); }
        TURN { MOVE(player, MOVE_SCREECH, hit:FALSE); }
    } SCENE {
        MESSAGE("Wobbuffet used Telekinesis!");
        MESSAGE("The opposing Wynaut was hurled into the air!");
        MESSAGE("The opposing Wynaut used Minimize!");
        MESSAGE("Wobbuffet used Screech!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_SCREECH, player);
        NOT MESSAGE("The opposing Wynaut avoided the attack!");
    }
}

SINGLE_BATTLE_TEST("Telekinesis ends after 3 turns")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(player, MOVE_TELEKINESIS); }
        TURN {}
        TURN {}
    } SCENE {
        MESSAGE("Wobbuffet used Telekinesis!");
        MESSAGE("The opposing Wynaut was hurled into the air!");
        MESSAGE("Wobbuffet used Celebrate!");
        MESSAGE("Wobbuffet used Celebrate!");
        MESSAGE("The opposing Wynaut was freed from the telekinesis!");
    }
}

SINGLE_BATTLE_TEST("Telekinesis makes the target immune to Ground-type attacks")
{
    GIVEN {
        ASSUME(GetMoveType(MOVE_BULLDOZE) == TYPE_GROUND);
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
    } WHEN {
        TURN { MOVE(player, MOVE_BULLDOZE); }
        TURN { MOVE(player, MOVE_TELEKINESIS); }
        TURN { MOVE(player, MOVE_BULLDOZE); }
    } SCENE {
        MESSAGE("Wobbuffet used Bulldoze!");
        ANIMATION(ANIM_TYPE_MOVE, MOVE_BULLDOZE, player);
        HP_BAR(opponent);
        MESSAGE("Wobbuffet used Telekinesis!");
        MESSAGE("The opposing Wynaut was hurled into the air!");
        MESSAGE("Wobbuffet used Bulldoze!");
        NONE_OF {
            ANIMATION(ANIM_TYPE_MOVE, MOVE_BULLDOZE, player);
            HP_BAR(opponent);
        }
        MESSAGE("It doesn't affect the opposing Wynaut…");
    }
}

SINGLE_BATTLE_TEST("Baton Pass preserves only the remaining turns of Telekinesis")
{
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, MOVE_TELEKINESIS); }
        TURN { MOVE(player, MOVE_BATON_PASS); SEND_OUT(player, 1); }
        TURN { MOVE(opponent, MOVE_EARTHQUAKE); }
        TURN { MOVE(opponent, MOVE_EARTHQUAKE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_TELEKINESIS, opponent);
        SEND_IN_MESSAGE("Wynaut");
        MESSAGE("The opposing Wobbuffet used Earthquake!");
        MESSAGE("It doesn't affect Wynaut…");
        MESSAGE("The opposing Wobbuffet used Earthquake!");
        HP_BAR(player);
    } THEN {
        EXPECT(!player->volatiles.telekinesis);
    }
}

// Baton Pass to Diglett, Dugtrio, Sandygast and Palossand still needs cartridge confirmation.
SINGLE_BATTLE_TEST("Baton Pass cannot lift Mega Gengar with Telekinesis")
{
    GIVEN {
        PLAYER(SPECIES_GENGAR) { Item(ITEM_GENGARITE); }
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(player, MOVE_CELEBRATE, gimmick: GIMMICK_MEGA); }
        TURN { SWITCH(player, 1); MOVE(opponent, MOVE_TELEKINESIS); }
        TURN { MOVE(player, MOVE_BATON_PASS); SEND_OUT(player, 0); MOVE(opponent, MOVE_EARTHQUAKE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_TELEKINESIS, opponent);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_BATON_PASS, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_EARTHQUAKE, opponent);
        HP_BAR(player);
    } THEN {
        EXPECT_EQ(player->species, SPECIES_GENGAR_MEGA);
        EXPECT(!player->volatiles.telekinesis);
        EXPECT(!player->volatiles.telekinesisTimer);
    }
}

SINGLE_BATTLE_TEST("Mega Evolving into Mega Gengar ends an existing Telekinesis")
{
    GIVEN {
        PLAYER(SPECIES_GENGAR) { Item(ITEM_GENGARITE); }
        OPPONENT(SPECIES_WOBBUFFET);
    } WHEN {
        TURN { MOVE(opponent, MOVE_TELEKINESIS); }
        TURN { MOVE(player, MOVE_CELEBRATE, gimmick: GIMMICK_MEGA); MOVE(opponent, MOVE_EARTHQUAKE); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_TELEKINESIS, opponent);
        ANIMATION(ANIM_TYPE_GENERAL, B_ANIM_MEGA_EVOLUTION, player);
        ANIMATION(ANIM_TYPE_MOVE, MOVE_EARTHQUAKE, opponent);
        HP_BAR(player);
    } THEN {
        EXPECT_EQ(player->species, SPECIES_GENGAR_MEGA);
        EXPECT(!player->volatiles.telekinesis);
        EXPECT(!player->volatiles.telekinesisTimer);
    }
}

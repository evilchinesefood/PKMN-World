#include "global.h"
#include "battle_message.h"
#include "string_util.h"
#include "constants/characters.h"
#include "test/battle.h"

SINGLE_BATTLE_TEST("Battle Message: Send-in message depends on foe HP")
{
    u32 hp;
    bool32 titled = FALSE;

    PARAMETRIZE { hp = 100; }
    PARAMETRIZE { hp = 69; }
    PARAMETRIZE { hp = 39; }
    PARAMETRIZE { hp = 9; }
    PARAMETRIZE { hp = 9; titled = TRUE; }
    GIVEN {
        PLAYER(SPECIES_WOBBUFFET);
        PLAYER(SPECIES_WYNAUT);
        OPPONENT(SPECIES_WOBBUFFET) { HP(hp); MaxHP(100); }
        if (titled) {
            SetMonData(&PLAYER_PARTY[1], MON_DATA_NICKNAME, COMPOUND_STRING("WILLOWBRANCH"));
            SetMonData(&PLAYER_PARTY[1], MON_DATA_ARTIST_RIBBON, &(u8){TRUE});
            SetMonData(&PLAYER_PARTY[1], MON_DATA_ASSIGNED_TITLE, &(u8){4});
        }
    } WHEN {
        TURN { SWITCH(player, 1); }
    } SCENE {
        if (hp > 69)
            MESSAGE("Go! Wynaut!");
        else if (hp > 39)
            MESSAGE("You're in charge, Wynaut!");
        else if (hp > 9)
            MESSAGE("Go for it, Wynaut!");
        else if (titled)
            MESSAGE("It's weak! Get 'em, WILLOWBRANCH the Model for Paintings!");
        else
            MESSAGE("Your opponent's weak! Get 'em, Wynaut!");
    }
}

SINGLE_BATTLE_TEST("Battle Message: STRINGID_INTROMSG, STRINGID_INTROSENDOUT, STRINGID_RETURNMON, and STRINGID_SWITCHINMON (Singles)")
{
    GIVEN {
        PLAYER(SPECIES_GASTLY);
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_GIRAFARIG);
    } WHEN {
        TURN { SWITCH(opponent, 1); }
    } SCENE {
        MESSAGE("You are challenged by 2!");
        MESSAGE("2 sent out Wobbuffet!");
        MESSAGE("Go! Gastly!");
        MESSAGE("2 withdrew Wobbuffet!");
        MESSAGE("2 sent out Girafarig!");
    }
}

AI_SINGLE_BATTLE_TEST("Battle Message: STRINGID_INTROMSG, STRINGID_INTROSENDOUT, STRINGID_RETURNMON, and STRINGID_SWITCHINMON (AI Singles)")
{
    GIVEN {
        AI_FLAGS(AI_FLAG_SMART_TRAINER);
        PLAYER(SPECIES_GASTLY);
        OPPONENT(SPECIES_WOBBUFFET) { Moves(MOVE_TACKLE);  }
        OPPONENT(SPECIES_GIRAFARIG) { Moves(MOVE_PSYCHIC); }
    } WHEN {
        TURN { EXPECT_SWITCH(opponent, 1); }
    } SCENE {
        MESSAGE("You are challenged by " AI_TRAINER_NAME "!");
        MESSAGE(AI_TRAINER_NAME " sent out Wobbuffet!");
        MESSAGE("Go! Gastly!");
        MESSAGE(AI_TRAINER_NAME " withdrew Wobbuffet!");
        MESSAGE(AI_TRAINER_NAME " sent out Girafarig!");
    }
}

DOUBLE_BATTLE_TEST("Battle Message: STRINGID_INTROMSG, STRINGID_INTROSENDOUT, STRINGID_RETURNMON, and STRINGID_SWITCHINMON (Doubles)")
{
    GIVEN {
        PLAYER(SPECIES_GASTLY);
        PLAYER(SPECIES_HAUNTER);
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
        OPPONENT(SPECIES_GIRAFARIG);
        OPPONENT(SPECIES_FARIGIRAF);
    } WHEN {
        TURN {
            SWITCH(opponentLeft, 3);
            SWITCH(opponentRight, 2);
        }
    } SCENE {
        MESSAGE("You are challenged by 2!");
        MESSAGE("2 sent out Wobbuffet and Wynaut!");
        MESSAGE("Go! Gastly and Haunter!");
        MESSAGE("2 withdrew Wobbuffet!");
        MESSAGE("2 sent out Farigiraf!");
        MESSAGE("2 withdrew Wynaut!");
        MESSAGE("2 sent out Girafarig!");
    }
}

AI_DOUBLE_BATTLE_TEST("Battle Message: STRINGID_INTROMSG, STRINGID_INTROSENDOUT, STRINGID_RETURNMON, and STRINGID_SWITCHINMON (AI Doubles)")
{
    GIVEN {
        AI_FLAGS(AI_FLAG_SMART_TRAINER);
        PLAYER(SPECIES_GASTLY);
        PLAYER(SPECIES_HAUNTER);
        OPPONENT(SPECIES_WOBBUFFET) { Moves(MOVE_TACKLE);  }
        OPPONENT(SPECIES_WYNAUT)    { Moves(MOVE_TACKLE);  }
        OPPONENT(SPECIES_GIRAFARIG) { Moves(MOVE_PSYCHIC); }
        OPPONENT(SPECIES_FARIGIRAF) { Moves(MOVE_PSYCHIC); }
    } WHEN {
        TURN {
            EXPECT_SWITCH(opponentLeft, 3);
            EXPECT_SWITCH(opponentRight, 2);
        }
    } SCENE {
        MESSAGE("You are challenged by " AI_TRAINER_NAME "!");
        MESSAGE(AI_TRAINER_NAME " sent out Wobbuffet and Wynaut!");
        MESSAGE("Go! Gastly and Haunter!");
        MESSAGE(AI_TRAINER_NAME " withdrew Wobbuffet!");
        MESSAGE(AI_TRAINER_NAME " sent out Farigiraf!");
        MESSAGE(AI_TRAINER_NAME " withdrew Wynaut!");
        MESSAGE(AI_TRAINER_NAME " sent out Girafarig!");
    }
}

MULTI_BATTLE_TEST("Battle Message: STRINGID_INTROMSG, STRINGID_INTROSENDOUT, STRINGID_RETURNMON, and STRINGID_SWITCHINMON (Multi)")
{
    GIVEN {
        PLAYER(SPECIES_GASTLY);
        PARTNER(SPECIES_HAUNTER);
        PARTNER(SPECIES_GENGAR);
        OPPONENT_A(SPECIES_WOBBUFFET);
        OPPONENT_A(SPECIES_FARIGIRAF);
        OPPONENT_B(SPECIES_WYNAUT);
        OPPONENT_B(SPECIES_GIRAFARIG);
    } WHEN {
        TURN {
            SWITCH(playerRight, 1);
            SWITCH(opponentLeft, 1);
            SWITCH(opponentRight, 1);
        }
    } SCENE {
        MESSAGE("You are challenged by 2 and 4!");
        MESSAGE("2 sent out Wobbuffet! 4 sent out Wynaut!");
        MESSAGE("3 sent out Haunter! Go, Gastly!");
        MESSAGE("2 withdrew Wobbuffet!");
        MESSAGE("2 sent out Farigiraf!");
        MESSAGE("3 withdrew Haunter!");
        MESSAGE("3 sent out Gengar!");
        MESSAGE("4 withdrew Wynaut!");
        MESSAGE("4 sent out Girafarig!");
    }
}

AI_MULTI_BATTLE_TEST("Battle Message: STRINGID_INTROMSG, STRINGID_INTROSENDOUT, STRINGID_RETURNMON, and STRINGID_SWITCHINMON (AI Multi)")
{
    GIVEN {
        AI_FLAGS(AI_FLAG_SMART_TRAINER);
        PLAYER(SPECIES_GASTLY);
        PARTNER(SPECIES_HAUNTER);
        PARTNER(SPECIES_GENGAR);
        OPPONENT_A(SPECIES_WOBBUFFET) { Moves(MOVE_TACKLE);  }
        OPPONENT_A(SPECIES_FARIGIRAF) { Moves(MOVE_PSYCHIC); }
        OPPONENT_B(SPECIES_WYNAUT)    { Moves(MOVE_TACKLE);  }
        OPPONENT_B(SPECIES_GIRAFARIG) { Moves(MOVE_PSYCHIC); }
    } WHEN {
        TURN {
            SWITCH(playerRight, 1);
            EXPECT_SWITCH(opponentLeft, 1);
            EXPECT_SWITCH(opponentRight, 1);
        }
    } SCENE {
        MESSAGE("You are challenged by " AI_TRAINER_NAME " and " AI_TRAINER_2_NAME "!");
        MESSAGE(AI_TRAINER_NAME " sent out Wobbuffet! " AI_TRAINER_2_NAME " sent out Wynaut!");
        MESSAGE(AI_PARTNER_NAME " sent out Haunter! Go, Gastly!");
        MESSAGE(AI_TRAINER_NAME " withdrew Wobbuffet!");
        MESSAGE(AI_TRAINER_NAME " sent out Farigiraf!");
        MESSAGE(AI_PARTNER_NAME " withdrew Haunter!");
        MESSAGE(AI_PARTNER_NAME " sent out Gengar!");
        MESSAGE(AI_TRAINER_2_NAME " withdrew Wynaut!");
        MESSAGE(AI_TRAINER_2_NAME " sent out Girafarig!");
    }
}

TWO_VS_ONE_BATTLE_TEST("Battle Message: STRINGID_INTROMSG, STRINGID_INTROSENDOUT, STRINGID_RETURNMON, and STRINGID_SWITCHINMON (2v1)")
{
    GIVEN {
        PLAYER(SPECIES_GASTLY);
        PARTNER(SPECIES_HAUNTER);
        PARTNER(SPECIES_GENGAR);
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
        OPPONENT(SPECIES_GIRAFARIG);
        OPPONENT(SPECIES_FARIGIRAF);
    } WHEN {
        TURN {
            SWITCH(opponentLeft, 3);
            SWITCH(playerRight, 1);
            SWITCH(opponentRight, 2);
        }
    } SCENE {
        MESSAGE("You are challenged by 2!");
        MESSAGE("2 sent out Wobbuffet and Wynaut!");
        MESSAGE("3 sent out Haunter! Go, Gastly!");
        MESSAGE("2 withdrew Wobbuffet!");
        MESSAGE("2 sent out Farigiraf!");
        MESSAGE("2 withdrew Wynaut!");
        MESSAGE("2 sent out Girafarig!");
        MESSAGE("3 withdrew Haunter!");
        MESSAGE("3 sent out Gengar!");
    }
}

AI_TWO_VS_ONE_BATTLE_TEST("Battle Message: STRINGID_INTROMSG, STRINGID_INTROSENDOUT, STRINGID_RETURNMON, and STRINGID_SWITCHINMON (AI 2v1)")
{
    GIVEN {
        AI_FLAGS(AI_FLAG_SMART_TRAINER);
        PLAYER(SPECIES_GASTLY);
        PARTNER(SPECIES_HAUNTER);
        PARTNER(SPECIES_GENGAR);
        OPPONENT(SPECIES_WOBBUFFET) { Moves(MOVE_TACKLE);  }
        OPPONENT(SPECIES_WYNAUT)    { Moves(MOVE_TACKLE);  }
        OPPONENT(SPECIES_GIRAFARIG) { Moves(MOVE_PSYCHIC); }
        OPPONENT(SPECIES_FARIGIRAF) { Moves(MOVE_PSYCHIC); }
    } WHEN {
        TURN {
            EXPECT_SWITCH(opponentLeft, 3);
            SWITCH(playerRight, 1);
            EXPECT_SWITCH(opponentRight, 2);
        }
    } SCENE {
        MESSAGE("You are challenged by " AI_TRAINER_NAME "!");
        MESSAGE(AI_TRAINER_NAME " sent out Wobbuffet and Wynaut!");
        MESSAGE(AI_PARTNER_NAME " sent out Haunter! Go, Gastly!");
        MESSAGE(AI_TRAINER_NAME " withdrew Wobbuffet!");
        MESSAGE(AI_TRAINER_NAME " sent out Farigiraf!");
        MESSAGE(AI_TRAINER_NAME " withdrew Wynaut!");
        MESSAGE(AI_TRAINER_NAME " sent out Girafarig!");
        MESSAGE(AI_PARTNER_NAME " withdrew Haunter!");
        MESSAGE(AI_PARTNER_NAME " sent out Gengar!");
    }
}

ONE_VS_TWO_BATTLE_TEST("Battle Message: STRINGID_INTROMSG, STRINGID_INTROSENDOUT, STRINGID_RETURNMON, and STRINGID_SWITCHINMON (1v2)")
{
    GIVEN {
        PLAYER(SPECIES_GASTLY);
        PLAYER(SPECIES_HAUNTER);
        OPPONENT_A(SPECIES_WOBBUFFET);
        OPPONENT_A(SPECIES_FARIGIRAF);
        OPPONENT_B(SPECIES_WYNAUT);
        OPPONENT_B(SPECIES_GIRAFARIG);
    } WHEN {
        TURN {
            SWITCH(opponentLeft, 1);
            SWITCH(opponentRight, 1);
        }
    } SCENE {
        MESSAGE("You are challenged by 2 and 4!");
        MESSAGE("2 sent out Wobbuffet! 4 sent out Wynaut!");
        MESSAGE("Go! Gastly and Haunter!");
        MESSAGE("2 withdrew Wobbuffet!");
        MESSAGE("2 sent out Farigiraf!");
        MESSAGE("4 withdrew Wynaut!");
        MESSAGE("4 sent out Girafarig!");
    }
}

AI_ONE_VS_TWO_BATTLE_TEST("Battle Message: STRINGID_INTROMSG, STRINGID_INTROSENDOUT, STRINGID_RETURNMON, and STRINGID_SWITCHINMON (AI 1v2)")
{
    GIVEN {
        AI_FLAGS(AI_FLAG_SMART_TRAINER);
        PLAYER(SPECIES_GASTLY);
        PLAYER(SPECIES_HAUNTER);
        OPPONENT_A(SPECIES_WOBBUFFET)   { Moves(MOVE_TACKLE);  }
        OPPONENT_A(SPECIES_FARIGIRAF)   { Moves(MOVE_PSYCHIC); }
        OPPONENT_B(SPECIES_WYNAUT)      { Moves(MOVE_TACKLE);  }
        OPPONENT_B(SPECIES_GIRAFARIG)   { Moves(MOVE_PSYCHIC); }
    } WHEN {
        TURN { 
            EXPECT_SWITCH(opponentLeft, 1);
            EXPECT_SWITCH(opponentRight, 1);
        }
    } SCENE {
        MESSAGE("You are challenged by " AI_TRAINER_NAME " and " AI_TRAINER_2_NAME "!");
        MESSAGE(AI_TRAINER_NAME " sent out Wobbuffet! " AI_TRAINER_2_NAME " sent out Wynaut!");
        MESSAGE("Go! Gastly and Haunter!");
        MESSAGE(AI_TRAINER_NAME " withdrew Wobbuffet!");
        MESSAGE(AI_TRAINER_NAME " sent out Farigiraf!");
        MESSAGE(AI_TRAINER_2_NAME " withdrew Wynaut!");
        MESSAGE(AI_TRAINER_2_NAME " sent out Girafarig!");
    }
}

SINGLE_BATTLE_TEST("Battle Message: Switch-out praise reflects how much HP the opponent lost")
{
    u32 damage;
    PARAMETRIZE { damage = 0; }
    PARAMETRIZE { damage = 1; }
    PARAMETRIZE { damage = 29; }
    PARAMETRIZE { damage = 30; }
    PARAMETRIZE { damage = 69; }
    PARAMETRIZE { damage = 70; }

    GIVEN {
        PLAYER(SPECIES_WYNAUT) { Level(damage ? damage : 1); }
        PLAYER(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WOBBUFFET) { MaxHP(200); HP(100); }
    } WHEN {
        if (damage)
            TURN { MOVE(player, MOVE_SEISMIC_TOSS); }
        TURN { SWITCH(player, 1); }
    } SCENE {
        if (damage)
            HP_BAR(opponent, hp: 100 - damage);
        if (damage == 0)
            MESSAGE("Wynaut, that's enough! Come back!");
        else if (damage < 30)
            MESSAGE("Wynaut, come back!");
        else if (damage < 70)
            MESSAGE("OK, Wynaut! Come back!");
        else
            MESSAGE("Good job, Wynaut! Come back!");
        SEND_IN_MESSAGE("Wobbuffet");
    }
}

SINGLE_BATTLE_TEST("Battle Message: Ribbon titles identify the player lead and its voluntary or forced replacement")
{
    bool32 faint = FALSE, lostRibbon = FALSE;
    PARAMETRIZE { }
    PARAMETRIZE { faint = TRUE; }
    PARAMETRIZE { lostRibbon = TRUE; }
    GIVEN {
        PLAYER(SPECIES_GASTLY) { HP(1); }
        PLAYER(SPECIES_HAUNTER);
        OPPONENT(SPECIES_WOBBUFFET);
        SetMonData(&PLAYER_PARTY[0], MON_DATA_CHAMPION_RIBBON, &(u8){TRUE});
        SetMonData(&PLAYER_PARTY[0], MON_DATA_ASSIGNED_TITLE, &(u8){1});
        SetMonData(&PLAYER_PARTY[1], MON_DATA_WINNING_RIBBON, &(u8){TRUE});
        SetMonData(&PLAYER_PARTY[1], MON_DATA_ASSIGNED_TITLE, &(u8){2});
        if (lostRibbon)
            SetMonData(&PLAYER_PARTY[1], MON_DATA_WINNING_RIBBON, &(u8){FALSE});
    } WHEN {
        if (faint) {
            TURN { MOVE(player, MOVE_CELEBRATE); MOVE(opponent, MOVE_PSYCHIC); SEND_OUT(player, 1); }
        } else {
            TURN { SWITCH(player, 1); }
        }
    } SCENE {
        MESSAGE("Go! Gastly the Champion!");
        if (faint)
            MESSAGE("Gastly fainted!");
        if (lostRibbon)
            MESSAGE("Go! Haunter!");
        else
            MESSAGE("Go! Haunter the Veteran!");
    }
}

DOUBLE_BATTLE_TEST("Battle Message: Ribbon titles use both player slots and wrap a long double send-out")
{
    GIVEN {
        PLAYER(SPECIES_GASTLY);
        PLAYER(SPECIES_HAUNTER);
        OPPONENT(SPECIES_WOBBUFFET);
        OPPONENT(SPECIES_WYNAUT);
        SetMonData(&PLAYER_PARTY[0], MON_DATA_NICKNAME, COMPOUND_STRING("MMMMMMMMMMMM"));
        SetMonData(&PLAYER_PARTY[0], MON_DATA_ARTIST_RIBBON, &(u8){TRUE});
        SetMonData(&PLAYER_PARTY[0], MON_DATA_ASSIGNED_TITLE, &(u8){4});
        SetMonData(&PLAYER_PARTY[1], MON_DATA_WORLD_RIBBON, &(u8){TRUE});
        SetMonData(&PLAYER_PARTY[1], MON_DATA_ASSIGNED_TITLE, &(u8){12});
        SetMonData(&OPPONENT_PARTY[0], MON_DATA_ARTIST_RIBBON, &(u8){TRUE});
        SetMonData(&OPPONENT_PARTY[0], MON_DATA_ASSIGNED_TITLE, &(u8){4});
    } WHEN {
        TURN {}
    } SCENE {
        MESSAGE("2 sent out Wobbuffet and Wynaut!");
        MESSAGE("Go! MMMMMMMMMMMM the Model for Paintings and Haunter the World Conqueror!");
    }
}

TEST("Battle Message: Placeholder expansion fits the supplied buffer including EOS")
{
    static const u8 expected[] = _("A Champion!");
    u8 buffer[sizeof(expected) + 1];
    for (u32 capacity = 0; capacity <= sizeof(expected); capacity++)
    {
        memset(buffer, 0x55, sizeof(buffer));
        StringCopy(gStringVar1, COMPOUND_STRING("Champion"));
        EXPECT_EQ(BattleStringExpandPlaceholders(COMPOUND_STRING("A {B_COPY_VAR_1}!"), buffer, capacity), capacity);
        EXPECT_EQ(buffer[capacity], 0x55);
        if (capacity != 0)
        {
            EXPECT_EQ(buffer[capacity - 1], EOS);
            EXPECT_EQ(memcmp(buffer, expected, capacity - 1), 0);
        }
    }
}

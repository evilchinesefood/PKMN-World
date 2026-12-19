#include "global.h"
#include "test/battle.h"

ASSUMPTIONS
{
    ASSUME(GetMoveEffect(MOVE_FOUL_PLAY) == EFFECT_FOUL_PLAY);
}

SINGLE_BATTLE_TEST("Foul Play uses the target's Attack stat and stat stages of target", s16 damage)
{
    enum Move move;

    PARAMETRIZE { move = MOVE_HIGH_HORSEPOWER; }
    PARAMETRIZE { move = MOVE_FOUL_PLAY; }

    GIVEN {
        ASSUME(GetMovePower(MOVE_HIGH_HORSEPOWER) == GetMovePower(MOVE_FOUL_PLAY));
        ASSUME_STAT_CHANGE(MOVE_SWORDS_DANCE, attack: +2);
        PLAYER(SPECIES_SHELLDER);
        OPPONENT(SPECIES_SHELLDER);
    } WHEN {
        TURN { MOVE(opponent, MOVE_SWORDS_DANCE); MOVE(player, move); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, move, player);
        HP_BAR(opponent, captureDamage: &results[i].damage);
    } FINALLY {
        EXPECT_MUL_EQ(results[0].damage, Q_4_12(2.0), results[1].damage);
    }
}

SINGLE_BATTLE_TEST("Foul Play applies the user's Choice Band, Huge Power and burn to the target's Attack")
{
    enum Item item = ITEM_NONE;
    enum Ability ability = ABILITY_PICKUP;
    u32 status = STATUS1_NONE, damage;
    bool32 onTarget = FALSE;

    PARAMETRIZE { damage = 97; }
    PARAMETRIZE { item = ITEM_CHOICE_BAND; damage = 144; }
    PARAMETRIZE { ability = ABILITY_HUGE_POWER; damage = 192; }
    PARAMETRIZE { status = STATUS1_BURN; damage = 48; }
    PARAMETRIZE { item = ITEM_CHOICE_BAND; onTarget = TRUE; damage = 97; }
    PARAMETRIZE { ability = ABILITY_HUGE_POWER; onTarget = TRUE; damage = 97; }
    PARAMETRIZE { status = STATUS1_BURN; onTarget = TRUE; damage = 97; }

    GIVEN {
        ASSUME(GetMovePower(MOVE_FOUL_PLAY) == 95);
        PLAYER(SPECIES_DIGGERSBY) {
            Level(100); Attack(10);
            Item(onTarget ? ITEM_NONE : item);
            Ability(onTarget ? ABILITY_PICKUP : ability);
            Status1(onTarget ? STATUS1_NONE : status);
        }
        OPPONENT(SPECIES_DIGGERSBY) {
            Attack(250); Defense(210);
            Item(onTarget ? item : ITEM_NONE);
            Ability(onTarget ? ability : ABILITY_PICKUP);
            Status1(onTarget ? status : STATUS1_NONE);
        }
    } WHEN {
        TURN { MOVE(player, MOVE_FOUL_PLAY, WITH_RNG(RNG_DAMAGE_MODIFIER, 0)); }
    } SCENE {
        ANIMATION(ANIM_TYPE_MOVE, MOVE_FOUL_PLAY, player);
        HP_BAR(opponent, damage: damage);
    }
}

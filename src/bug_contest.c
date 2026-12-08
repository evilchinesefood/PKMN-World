// bug_contest.c
#include "global.h"
#include "main.h"
#include "script.h"
#include "event_data.h"
#include "fieldmap.h"
#include "overworld.h"
#include "bug_contest.h"
#include "event_object_movement.h"
#include "constants/event_objects.h"
#include "constants/flags.h"
#include "constants/maps.h"
#include "constants/vars.h"
#include "pokemon_storage_system.h"
#include "random.h"
#include "pokemon.h"
#include "constants/species.h"
#include "item.h"
#include "battle.h"
#include "field_screen_effect.h"
#include "sprite.h"
#include "string_util.h"

static bool32 IsPlayerDefeated(u32 battleOutcome);
static u32 sBugContestStartTime;
static bool8 sBugContestTimerActive;
// Copied out of the contest party before CopyMonToPC so a full-box retry can
// open the PC without CompactPartySlots moving VAR_0x8004. Once set, the retry
// never reads the party again, so the full-box branch may restore the parked
// party for that PC.
static EWRAM_DATA struct Pokemon sBugContestKeep = {0};
static bool8 sHasBugContestKeep;


bool32 GetBugContestFlag(void)
{
    return FlagGet(FLAG_SYS_BUG_CONTEST_MODE);
}


void EnterBugContestMode(void)
{
    FlagSet(FLAG_SYS_BUG_CONTEST_MODE);
    sBugContestStartTime = gMain.vblankCounter1;
    sBugContestTimerActive = TRUE;
    sHasBugContestKeep = FALSE;
    ZeroMonData(&sBugContestKeep);
}

void ExitBugContestMode(void)
{
    FlagClear(FLAG_SYS_BUG_CONTEST_MODE);
    sBugContestTimerActive = FALSE;
}

bool8 BugContestCheckTimeLimit(void)
{
    if (!FlagGet(FLAG_SYS_BUG_CONTEST_MODE) || !sBugContestTimerActive)
        return FALSE;

    u32 elapsed = gMain.vblankCounter1 - sBugContestStartTime;
    if (elapsed >= BUG_CONTEST_TIME_LIMIT_FRAMES) // 8 minutes (see bug_contest.h); wall-clock, keeps counting in battles/menus
    {
        sBugContestTimerActive = FALSE;
        ScriptContext_SetupScript(BugContest_EventScript_TimesUp);
        return TRUE;
    }

    return FALSE;
}

void BugContestRetirePrompt(void)
{
    ScriptContext_SetupScript(BugContest_EventScript_RetirePrompt);
}

bool8 TransferBugContestMon(void)
{
    u8 monIndex;
    struct Pokemon *mon;

    if (!sHasBugContestKeep)
    {
        // VAR_0x8004 is shared script scratch that survives the warp into the contest map —
        // bound it here (like ScrCmd_removegenericmon_Compat) rather than trusting the script
        // convention: past PARTY_SIZE this would ZeroMonData 100 bytes into the enemy parties.
        monIndex = VarGet(VAR_0x8004);
        if (monIndex >= PARTY_SIZE)
        {
            gSpecialVar_Result = MON_GIVEN_TO_PC; // nothing to send; don't block contest end
            return FALSE;
        }
        mon = &gPlayerParty[monIndex];
        if (GetMonData(mon, MON_DATA_SPECIES, NULL) == SPECIES_NONE)
        {
            gSpecialVar_Result = MON_GIVEN_TO_PC;
            return FALSE;
        }
        CopyMon(&sBugContestKeep, mon, sizeof(sBugContestKeep));
        sHasBugContestKeep = TRUE;
        ZeroMonData(mon);
        CompactPartySlots();
        CalculatePlayerPartyCount(); // CompactPartySlots only shuffles/zeroes; it never touches the count
    }

    if (CopyMonToPC(&sBugContestKeep) == MON_GIVEN_TO_PC)
    {
        ZeroMonData(&sBugContestKeep);
        sHasBugContestKeep = FALSE;
        gSpecialVar_Result = MON_GIVEN_TO_PC;
    }
    else
    {
        gSpecialVar_Result = MON_CANT_GIVE;
    }

    return FALSE;
}



// The contest parks the whole team with SavePlayerParty and its end restores it with
// LoadPlayerParty, but the lead is the player's own Pokemon (as in HGSS): a Rare Candy, stone or
// vitamin used on it from the Bag during the contest must survive the restore. Party order is
// locked in the contest, so slot 0 is the lead.
void KeepBugContestLead(void)
{
    SavePlayerPartyMon(0, &gParties[B_TRAINER_PLAYER][0]);
}

// The contest's end throws the contest party away, so a Pokemon born in it (a Shedinja from a
// Nincada lead) joins the parked team, or the PC when that team is full, as GiveMonToPlayer would.
bool32 CanKeepBugContestNewMon(void)
{
    return *GetSavedPlayerPartyCount() < PARTY_SIZE || CheckFreePokemonStorageSpace();
}

void KeepBugContestNewMon(struct Pokemon *mon)
{
    u8 *parkedCount = GetSavedPlayerPartyCount();

    if (*parkedCount < PARTY_SIZE)
        SavePlayerPartyMon((*parkedCount)++, mon);
    else
        CopyMonToPC(mon);
    ZeroMonData(mon);
    CalculatePlayerPartyCount();
}

bool8 JudgeBugContestMon(void)
{
    //Scyther max hp: 53
        //low 48
    //Pinsir max hp: 51
        //low 46
    //Butterfree min hp:45
    //Beedrill min hp:44
    //Venonat min hp:40
    //metapod min hp:49
    //paras min hp:33

    u16 monIndex = VarGet(VAR_0x8004);
    u16 maxHP;

    if (monIndex >= PARTY_SIZE) // shared scratch var; see TransferBugContestMon
    {
        gSpecialVar_Result = 3;
        VarSet(VAR_0x8005, ITEM_NONE);
        return FALSE;
    }
    // u16, not u8: max HP above 255 wrapped and the judge scored the remainder against the
    // 41/46/47/48 thresholds below. Unreachable today because data/scripts/bug_contest.inc
    // forces a freshly caught contest mon, but the truncation is free to remove.
    maxHP = GetMonData(&gPlayerParty[monIndex], MON_DATA_MAX_HP, NULL); //change to MON_DATA_HP for a more authentic johto experience
    u16 rand = Random() % 100;
    u16 placement;

    if (maxHP < 41)
    {
        gSpecialVar_Result = 3;
        placement = gSpecialVar_Result;
    }
    else if (maxHP <= 46)
    {
        gSpecialVar_Result = (rand < 50) ? 2 : 3;
        placement = gSpecialVar_Result;
    }
    else if (maxHP <= 47)
    {
        gSpecialVar_Result = (rand < 75) ? 1 : 2;
        placement = gSpecialVar_Result;
    }
    else // baseHP >= 48
    {
        gSpecialVar_Result = 1;
        placement = gSpecialVar_Result;
    }

        // Reward tables
    static const u16 sFirstPlaceRewards[]  = { ITEM_MOON_STONE, ITEM_SUN_STONE, ITEM_LEAF_STONE};
    static const u16 sSecondPlaceRewards[] = { ITEM_FIRE_STONE, ITEM_THUNDER_STONE, ITEM_WATER_STONE };
    static const u16 sThirdPlaceRewards[]  = {
        ITEM_ORAN_BERRY, ITEM_CHERI_BERRY, ITEM_PERSIM_BERRY,
        ITEM_PECHA_BERRY, ITEM_RAWST_BERRY, ITEM_ASPEAR_BERRY, ITEM_CHESTO_BERRY
    };

    switch (placement)
    {
    case 1:
        VarSet(VAR_0x8005, sFirstPlaceRewards[Random() % ARRAY_COUNT(sFirstPlaceRewards)]);
        break;
    case 2:
        VarSet(VAR_0x8005, sSecondPlaceRewards[Random() % ARRAY_COUNT(sSecondPlaceRewards)]);
        break;
    case 3:
        VarSet(VAR_0x8005, sThirdPlaceRewards[Random() % ARRAY_COUNT(sThirdPlaceRewards)]);
        break;
    default:
        VarSet(VAR_0x8005, ITEM_NONE);
        break;
    }

    return FALSE;
}


static bool32 IsPlayerDefeated(u32 battleOutcome)
{
    switch (battleOutcome)
    {
    case B_OUTCOME_LOST:
    case B_OUTCOME_DREW:
        return TRUE;
    case B_OUTCOME_WON:
    case B_OUTCOME_RAN:
    case B_OUTCOME_PLAYER_TELEPORTED:
    case B_OUTCOME_MON_FLED:
    case B_OUTCOME_CAUGHT:
        return FALSE;
    default:
        return FALSE;
    }
}

void CB2_EndBugContestBattle(void)
{
    CpuFill16(0, (void *)(BG_PLTT), BG_PLTT_SIZE);
    ResetOamRange(0, 128);
    u8 partyCount = 0;
    for (u8 i = 0; i < PARTY_SIZE; i++)
    {
        if (GetMonData(&gPlayerParty[i], MON_DATA_SPECIES, NULL) != SPECIES_NONE)
            partyCount++;
    }

    if (IsPlayerDefeated(gBattleOutcome) == TRUE)
    {
        SetMainCallback2(CB2_BugContestWhiteOut);
    }
    else
    {
        if (gBattleOutcome == B_OUTCOME_CAUGHT && partyCount == PARTY_SIZE)
        {
            // A catch filled the party, so there is nowhere to put the next one: the contest ends
            // here, not at the time limit, and must not announce "Time's up!" with minutes left.
            sBugContestTimerActive = FALSE;
            ScriptContext_SetupScript(BugContest_EventScript_PartyFull);
        }
        else if (!CheckBagHasItem(ITEM_SAFARI_BALL, 1))
        {
            // The last contest ball was used: the contest ends here, not at the time limit.
            sBugContestTimerActive = FALSE;
            ScriptContext_SetupScript(BugContest_EventScript_ContestIsOver);
        }
        SetMainCallback2(CB2_ReturnToField);
        gFieldCallback = FieldCB_ReturnToFieldNoScriptCheckMusic;
    }
}

bool8 RemoveSafariBalls(void)
{
    u16 count = CountTotalItemQuantityInBag(ITEM_SAFARI_BALL);

    if (count > 0)
        RemoveBagItem(ITEM_SAFARI_BALL, count);

    return FALSE;
}

// Points the judging scene's podium object (VAR_OBJ_GFX_ID_0) at the chosen Pokemon's overworld
// sprite. VAR_RESULT is TRUE when there is one to show.
bool8 ShowBugContestChosenMon(void)
{
    u16 monIndex = VarGet(VAR_0x8004);
    struct Pokemon *mon;
    u16 graphicsId;

    gSpecialVar_Result = FALSE;
    if (monIndex >= PARTY_SIZE) // shared scratch var; see TransferBugContestMon
        return FALSE;
    mon = &gPlayerParty[monIndex];
    StringCopy(gStringVar1, GetSpeciesName(GetMonData(mon, MON_DATA_SPECIES, NULL)));

    graphicsId = GetOverworldGraphicsIdForMon(mon);
    if (graphicsId != OBJ_EVENT_GFX_SPECIES(NONE))
    {
        VarSet(VAR_OBJ_GFX_ID_0, graphicsId);
        gSpecialVar_Result = TRUE;
    }
    return FALSE;
}

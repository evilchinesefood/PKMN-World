static const struct MenuAction MultichoiceList_RegionalTeam[] =
{
    {COMPOUND_STRING("Use regional team")},
    {COMPOUND_STRING("Keep current party")},
    {gText_Cancel2},
};
static const struct MenuAction MultichoiceList_RegionalArrival[] =
{
    {COMPOUND_STRING("Resume at CENTER")},
    {COMPOUND_STRING("Standard arrival")},
    {gText_Cancel2},
};

// multichoice lists
static const struct MenuAction MultichoiceList_BrineyOnDewford[] =
{
    {COMPOUND_STRING("PETALBURG")},
    {COMPOUND_STRING("SLATEPORT")},
    {gText_Exit},
};

// Dragon's Den elder quiz (Johto, Stage-4): 3 options each. The correct-answer option
// indices are enforced by the DragonsDen_Shrine quiz script `case`s (Quiz5 correct = 2 "Both").
static const struct MenuAction MultichoiceList_ElderQuiz1[] =
{
    {COMPOUND_STRING("Pal")},
    {COMPOUND_STRING("Underling")},
    {COMPOUND_STRING("Friend")},
};
static const struct MenuAction MultichoiceList_ElderQuiz2[] =
{
    {COMPOUND_STRING("Strategy")},
    {COMPOUND_STRING("Training")},
    {COMPOUND_STRING("Cheating")},
};
static const struct MenuAction MultichoiceList_ElderQuiz3[] =
{
    {COMPOUND_STRING("Weak person")},
    {COMPOUND_STRING("Tough person")},
    {COMPOUND_STRING("Anybody")},
};
static const struct MenuAction MultichoiceList_ElderQuiz4[] =
{
    {COMPOUND_STRING("Love")},
    {COMPOUND_STRING("Violence")},
    {COMPOUND_STRING("Knowledge")},
};
static const struct MenuAction MultichoiceList_ElderQuiz5[] =
{
    {COMPOUND_STRING("Tough")},
    {COMPOUND_STRING("Weak")},
    {COMPOUND_STRING("Both")},
};

const u8 gText_Info2[] = _("Info");

static const struct MenuAction MultichoiceList_EnterInfo[] =
{
    {COMPOUND_STRING("Enter")},
    {gText_Info2},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_ContestInfo[] =
{
    {COMPOUND_STRING("What's a CONTEST?")},
    {COMPOUND_STRING("Types of CONTESTS")},
    {COMPOUND_STRING("Ranks")},
    {gText_Cancel2},
};

static const struct MenuAction MultichoiceList_ContestType[] =
{
    {gText_CoolnessContest},
    {gText_BeautyContest},
    {gText_CutenessContest},
    {gText_SmartnessContest},
    {gText_ToughnessContest},
    {gText_Exit},
};

const u8 gText_Decoration2[] = _("Decoration");
const u8 gText_PackUp[] = _("Pack Up");
const u8 gText_Registry[] = _("Registry");

static const struct MenuAction MultichoiceList_BasePCWithRegistry[] =
{
    {gText_Decoration2},
    {gText_PackUp},
    {gText_Registry},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_BasePCNoRegistry[] =
{
    {gText_Decoration2},
    {gText_PackUp},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_RegisterMenu[] =
{
    {gMenuText_Register},
    {gText_Registry},
    {gText_Information},
    {gText_Cancel2},
};

static const struct MenuAction MultichoiceList_Bike[] =
{
    {COMPOUND_STRING("MACH")},
    {COMPOUND_STRING("ACRO")},
};

static const struct MenuAction MultichoiceList_StatusInfo[] =
{
    {COMPOUND_STRING("PSN")},
    {COMPOUND_STRING("PAR")},
    {COMPOUND_STRING("SLP")},
    {COMPOUND_STRING("BRN")},
    {COMPOUND_STRING("FRZ")},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_TrainerSchoolWhiteboard[] =
{
    {COMPOUND_STRING("SLP")},
    {COMPOUND_STRING("PSN")},
    {COMPOUND_STRING("PAR")},
    {COMPOUND_STRING("BRN")},
    {COMPOUND_STRING("FRZ")},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_BrineyOffDewford[] =
{
    {COMPOUND_STRING("DEWFORD")},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_ViewedPaintings[] =
{
    {COMPOUND_STRING("Saw it")},
    {COMPOUND_STRING("Not yet")},
};

static const struct MenuAction MultichoiceList_YesNoInfo2[] =
{
    {gText_Yes},
    {gText_No},
    {gText_Info2},
};

static const struct MenuAction MultichoiceList_ChallengeInfo[] =
{
    {COMPOUND_STRING("Challenge")},
    {COMPOUND_STRING("Info")},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_LevelMode[] =
{
    {gText_Lv50},
    {gText_OpenLevel},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_Mechadoll1_Q1[] =
{
    {COMPOUND_STRING("ODDISH")},
    {COMPOUND_STRING("POOCHYENA")},
    {COMPOUND_STRING("TAILLOW")},
};

static const struct MenuAction MultichoiceList_Mechadoll1_Q2[] =
{
    {COMPOUND_STRING("AZURILL")},
    {COMPOUND_STRING("LOTAD")},
    {COMPOUND_STRING("WINGULL")},
};

static const struct MenuAction MultichoiceList_Mechadoll1_Q3[] =
{
    {COMPOUND_STRING("DUSTOX")},
    {COMPOUND_STRING("ZUBAT")},
    {COMPOUND_STRING("NINCADA")},
};

static const struct MenuAction MultichoiceList_Mechadoll2_Q1[] =
{
    {COMPOUND_STRING("RALTS")},
    {COMPOUND_STRING("ZIGZAGOON")},
    {COMPOUND_STRING("SLAKOTH")},
};

static const struct MenuAction MultichoiceList_Mechadoll2_Q2[] =
{
    {COMPOUND_STRING("POOCHYENA")},
    {COMPOUND_STRING("SHROOMISH")},
    {COMPOUND_STRING("ZIGZAGOON")},
};

static const struct MenuAction MultichoiceList_Mechadoll2_Q3[] =
{
    {COMPOUND_STRING("POOCHYENA")},
    {COMPOUND_STRING("ZUBAT")},
    {COMPOUND_STRING("CARVANHA")},
};

static const struct MenuAction MultichoiceList_Mechadoll3_Q1[] =
{
    {COMPOUND_STRING("BURN HEAL")},
    {COMPOUND_STRING("HARBOR MAIL")},
    {COMPOUND_STRING("Same price")},
};

static const struct MenuAction MultichoiceList_Mechadoll3_Q2[] =
{
    {COMPOUND_STRING("¥60")},
    {COMPOUND_STRING("¥55")},
    {COMPOUND_STRING("Nothing")},
};

static const struct MenuAction MultichoiceList_Mechadoll3_Q3[] =
{
    {COMPOUND_STRING("They will cost more.")},
    {COMPOUND_STRING("They will cost less.")},
    {COMPOUND_STRING("Same price")},
};

static const struct MenuAction MultichoiceList_Mechadoll4_Q1[] =
{
    {COMPOUND_STRING("Male")},
    {COMPOUND_STRING("Female")},
    {COMPOUND_STRING("Neither")},
};

static const struct MenuAction MultichoiceList_Mechadoll4_Q2[] =
{
    {COMPOUND_STRING("Elderly men")},
    {COMPOUND_STRING("Elderly ladies")},
    {COMPOUND_STRING("Same number")},
};

static const struct MenuAction MultichoiceList_Mechadoll4_Q3[] =
{
    {COMPOUND_STRING("None")},
    {COMPOUND_STRING("1")},
    {COMPOUND_STRING("2")},
};

static const struct MenuAction MultichoiceList_Mechadoll5_Q1[] =
{
    {COMPOUND_STRING("2")},
    {COMPOUND_STRING("3")},
    {COMPOUND_STRING("4")},
};

static const struct MenuAction MultichoiceList_Mechadoll5_Q2[] =
{
    {COMPOUND_STRING("6")},
    {COMPOUND_STRING("7")},
    {COMPOUND_STRING("8")},
};

static const struct MenuAction MultichoiceList_Mechadoll5_Q3[] =
{
    {COMPOUND_STRING("6")},
    {COMPOUND_STRING("7")},
    {COMPOUND_STRING("8")},
};

static const struct MenuAction MultichoiceList_VendingMachine[] =
{
    {COMPOUND_STRING("FRESH WATER{CLEAR_TO 72}¥200")},
    {COMPOUND_STRING("SODA POP{CLEAR_TO 72}¥300")},
    {COMPOUND_STRING("LEMONADE{CLEAR_TO 72}¥350")},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_MachBikeInfo[] =
{
    {COMPOUND_STRING("HOW TO RIDE")},
    {COMPOUND_STRING("HOW TO TURN")},
    {COMPOUND_STRING("SANDY SLOPES")},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_AcroBikeInfo[] =
{
    {COMPOUND_STRING("Wheelies")},
    {COMPOUND_STRING("Bunny-Hops")},
    {COMPOUND_STRING("Jump")},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_Satisfaction[] =
{
    {COMPOUND_STRING("Satisfied")},
    {COMPOUND_STRING("Dissatisfied")},
};

static const struct MenuAction MultichoiceList_SternDeepSea[] =
{
    {COMPOUND_STRING("DEEP SEA TOOTH")},
    {COMPOUND_STRING("DEEP SEA SCALE")},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_UnusedAshVendor[] =
{
    {COMPOUND_STRING("BLUE FLUTE")},
    {COMPOUND_STRING("YELLOW FLUTE")},
    {COMPOUND_STRING("RED FLUTE")},
    {COMPOUND_STRING("WHITE FLUTE")},
    {COMPOUND_STRING("BLACK FLUTE")},
    {COMPOUND_STRING("GLASS CHAIR")},
    {COMPOUND_STRING("GLASS DESK")},
    {gText_Cancel2},
};

static const struct MenuAction MultichoiceList_GameCornerDolls[] =
{
    {COMPOUND_STRING("TREECKO DOLL 1,000 COINS")},
    {COMPOUND_STRING("TORCHIC DOLL 1,000 COINS")},
    {COMPOUND_STRING("MUDKIP DOLL   1,000 COINS")},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_GameCornerTMs[] =
{
    {COMPOUND_STRING("TM32{CLEAR_TO 72}1,500 COINS")},
    {COMPOUND_STRING("TM29{CLEAR_TO 72}3,500 COINS")},
    {COMPOUND_STRING("TM35{CLEAR_TO 72}4,000 COINS")},
    {COMPOUND_STRING("TM24{CLEAR_TO 72}4,000 COINS")},
    {COMPOUND_STRING("TM13{CLEAR_TO 72}4,000 COINS")},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_GameCornerCoins[] =
{
    {COMPOUND_STRING("  50 COINS    ¥1,000")},
    {COMPOUND_STRING("500 COINS  ¥10,000")},
    {COMPOUND_STRING("5,000 COINS ¥100,000")},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_HowsFishing[] =
{
    {COMPOUND_STRING("Excellent")},
    {COMPOUND_STRING("Not so good")},
};

const u8 gText_LilycoveCity[] = _("LILYCOVE CITY");

static const struct MenuAction MultichoiceList_SSTidalSlateportWithBF[] =
{
    {gText_LilycoveCity},
    {gText_BattleFrontier},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_SSTidalBattleFrontier[] =
{
    {gText_SlateportCity},
    {gText_LilycoveCity},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_RightLeft[] =
{
    {COMPOUND_STRING("Right")},
    {COMPOUND_STRING("Left")},
};

static const struct MenuAction MultichoiceList_SSTidalSlateportNoBF[] =
{
    {gText_LilycoveCity},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_Floors[] =
{
    {gText_5F},
    {gText_4F},
    {gText_3F},
    {gText_2F},
    {gText_1F},
    {gText_Exit},
};

const u8 gText_RedShard[] = _("RED SHARD");
const u8 gText_YellowShard[] = _("YELLOW SHARD");
const u8 gText_BlueShard[] = _("BLUE SHARD");
const u8 gText_GreenShard[] = _("GREEN SHARD");

static const struct MenuAction MultichoiceList_ShardsR[] =
{
    {gText_RedShard},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_ShardsY[] =
{
    {gText_YellowShard},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_ShardsRY[] =
{
    {gText_RedShard},
    {gText_YellowShard},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_ShardsB[] =
{
    {gText_BlueShard},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_ShardsRB[] =
{
    {gText_RedShard},
    {gText_BlueShard},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_ShardsYB[] =
{
    {gText_YellowShard},
    {gText_BlueShard},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_ShardsRYB[] =
{
    {gText_RedShard},
    {gText_YellowShard},
    {gText_BlueShard},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_ShardsG[] =
{
    {gText_GreenShard},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_ShardsRG[] =
{
    {gText_RedShard},
    {gText_GreenShard},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_ShardsYG[] =
{
    {gText_YellowShard},
    {gText_GreenShard},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_ShardsRYG[] =
{
    {gText_RedShard},
    {gText_YellowShard},
    {gText_GreenShard},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_ShardsBG[] =
{
    {gText_BlueShard},
    {gText_GreenShard},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_ShardsRBG[] =
{
    {gText_RedShard},
    {gText_BlueShard},
    {gText_GreenShard},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_ShardsYBG[] =
{
    {gText_YellowShard},
    {gText_BlueShard},
    {gText_GreenShard},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_ShardsRYBG[] =
{
    {gText_RedShard},
    {gText_YellowShard},
    {gText_BlueShard},
    {gText_GreenShard},
    {gText_Exit},
};

const u8 gText_Opponent[] = _("OPPONENT");
const u8 gText_Tourney_Tree[] = _("TOURNEY TREE");
const u8 gText_ReadyToStart[] = _("Ready to Start");
const u8 gText_Record2[] = _("Record");
const u8 gText_Rest[] = _("Rest");
const u8 gText_Retire[] = _("Retire");

static const struct MenuAction MultichoiceList_TourneyWithRecord[] =
{
    {gText_Opponent},
    {gText_Tourney_Tree},
    {gText_ReadyToStart},
    {gText_Record2},
    {gText_Rest},
    {gText_Retire},
};

static const struct MenuAction MultichoiceList_TourneyNoRecord[] =
{
    {gText_Opponent},
    {gText_Tourney_Tree},
    {gText_ReadyToStart},
    {gText_Rest},
    {gText_Retire},
};

static const struct MenuAction MultichoiceList_Tent[] =
{
    {COMPOUND_STRING("RED TENT")},
    {COMPOUND_STRING("BLUE TENT")},
};

const u8 gText_TradeCenter[] = _("TRADE CENTER");
const u8 gText_Colosseum[] = _("COLOSSEUM");
const u8 gText_RecordCorner[] = _("RECORD CORNER");

static const struct MenuAction MultichoiceList_LinkServicesNoBerry[] =
{
    {gText_TradeCenter},
    {gText_Colosseum},
    {gText_RecordCorner},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_YesNoInfo[] =
{
    {gText_Yes},
    {gText_No},
    {gText_Info2},
};

static const struct MenuAction MultichoiceList_BattleMode[] =
{
    {COMPOUND_STRING("SINGLE BATTLE")},
    {COMPOUND_STRING("DOUBLE BATTLE")},
    {COMPOUND_STRING("MULTI BATTLE")},
    {gText_Info2},
    {gText_Exit},
};

const u8 gText_BerryCrush3[] = _("BERRY CRUSH");

static const struct MenuAction MultichoiceList_LinkServicesNoRecord[] =
{
    {gText_TradeCenter},
    {gText_Colosseum},
    {gText_BerryCrush3},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_LinkServicesAll[] =
{
    {gText_TradeCenter},
    {gText_Colosseum},
    {gText_RecordCorner},
    {gText_BerryCrush3},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_LinkServicesNoRecordBerry[] =
{
    {gText_TradeCenter},
    {gText_Colosseum},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_WirelessMinigame[] =
{
    {COMPOUND_STRING("POKéMON JUMP")},
    {COMPOUND_STRING("DODRIO BERRY-PICKING")},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_LinkLeader[] =
{
    {COMPOUND_STRING("Join Group")},
    {COMPOUND_STRING("Become Leader")},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_ContestRank[] =
{
    {COMPOUND_STRING("NORMAL RANK")},
    {COMPOUND_STRING("SUPER RANK")},
    {COMPOUND_STRING("HYPER RANK")},
    {COMPOUND_STRING("MASTER RANK")},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_FrontierItemChoose[] =
{
    {COMPOUND_STRING("BATTLE BAG")},
    {COMPOUND_STRING("HELD ITEM")},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_LinkContestInfo[] =
{
    {COMPOUND_STRING("LINK CONTEST")},
    {COMPOUND_STRING("ABOUT E-MODE")},
    {COMPOUND_STRING("ABOUT G-MODE")},
    {gText_Cancel2},
};

static const struct MenuAction MultichoiceList_LinkContestMode[] =
{
    {COMPOUND_STRING("E-MODE")},
    {COMPOUND_STRING("G-MODE")},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_ForcedStartMenu[] =
{
    {gText_MenuOptionPokedex},
    {gText_MenuOptionPokemon},
    {gText_MenuOptionBag},
    {gText_MenuOptionPokenav},
    {COMPOUND_STRING("")}, // blank because it's filled by the player's name
    {gText_MenuOptionSave},
    {gText_MenuOptionOption},
    {gText_MenuOptionExit},
};

static const struct MenuAction MultichoiceList_FrontierGamblerBet[] =
{
    {COMPOUND_STRING("  5BP")},
    {COMPOUND_STRING("10BP")},
    {COMPOUND_STRING("15BP")},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_UnusedSSTidal1[] =
{
    {gText_SouthernIsland},
    {gText_BirthIsland},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_UnusedSSTidal2[] =
{
    {gText_SouthernIsland},
    {gText_FarawayIsland},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_UnusedSSTidal3[] =
{
    {gText_BirthIsland},
    {gText_FarawayIsland},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_UnusedSSTidal4[] =
{
    {gText_SouthernIsland},
    {gText_BirthIsland},
    {gText_FarawayIsland},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_Fossil[] =
{
    {COMPOUND_STRING("CLAW FOSSIL")},
    {COMPOUND_STRING("ROOT FOSSIL")},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_YesNo[] =
{
    {gText_Yes},
    {COMPOUND_STRING("No")},
};

static const struct MenuAction MultichoiceList_FrontierRules[] =
{
    {COMPOUND_STRING("TWO STYLES")},
    {COMPOUND_STRING("LV. 50")},
    {COMPOUND_STRING("OPEN LEVEL")},
    {COMPOUND_STRING("{PKMN} TYPE & NO.")},
    {COMPOUND_STRING("HOLD ITEMS")},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_FrontierPassInfo[] =
{
    {COMPOUND_STRING("Symbols")},
    {COMPOUND_STRING("Record")},
    {COMPOUND_STRING("Battle Pts")},
    {gText_Exit},
};

const u8 gText_BattleRules[] = _("BATTLE RULES");
const u8 gText_JudgeMind[] = _("JUDGE: MIND");
const u8 gText_JudgeSkill[] = _("JUDGE: SKILL");
const u8 gText_JudgeBody[] = _("JUDGE: BODY");

static const struct MenuAction MultichoiceList_BattleArenaRules[] =
{
    {gText_BattleRules},
    {gText_JudgeMind},
    {gText_JudgeSkill},
    {gText_JudgeBody},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_BattleTowerRules[] =
{
    {COMPOUND_STRING("TOWER INFO")},
    {COMPOUND_STRING("BATTLE {PKMN}")},
    {COMPOUND_STRING("BATTLE SALON")},
    {COMPOUND_STRING("MULTI-LINK")},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_BattleDomeRules[] =
{
    {COMPOUND_STRING("MATCHUP")},
    {COMPOUND_STRING("TOURNEY TREE")},
    {COMPOUND_STRING("DOUBLE KO")},
    {gText_Exit},
};

const u8 gText_BasicRules[] = _("BASIC RULES");
const u8 gText_SwapPartners[] = _("SWAP: PARTNER");
const u8 gText_SwapNumber[] = _("SWAP: NUMBER");
const u8 gText_SwapNotes[] = _("SWAP: NOTES");

static const struct MenuAction MultichoiceList_BattleFactoryRules[] =
{
    {gText_BasicRules},
    {gText_SwapPartners},
    {gText_SwapNumber},
    {gText_SwapNotes},
    {COMPOUND_STRING("OPEN LEVEL")},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_BattlePalaceRules[] =
{
    {gText_BattleBasics},
    {gText_PokemonNature},
    {gText_PokemonMoves},
    {gText_Underpowered},
    {gText_WhenInDanger},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_BattlePyramidRules[] =
{
    {COMPOUND_STRING("PYRAMID: POKéMON")},
    {COMPOUND_STRING("PYRAMID: TRAINERS")},
    {COMPOUND_STRING("PYRAMID: MAZE")},
    {COMPOUND_STRING("BATTLE BAG")},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_BattlePikeRules[] =
{
    {COMPOUND_STRING("POKéNAV AND BAG")},
    {COMPOUND_STRING("HELD ITEMS")},
    {COMPOUND_STRING("POKéMON ORDER")},
    {gText_Exit},
};

const u8 gText_GoOn[] = _("Go On");

static const struct MenuAction MultichoiceList_GoOnRecordRestRetire[] =
{
    {gText_GoOn},
    {gText_Record2},
    {gText_Rest},
    {gText_Retire},
};

static const struct MenuAction MultichoiceList_GoOnRestRetire[] =
{
    {gText_GoOn},
    {gText_Rest},
    {gText_Retire},
};

static const struct MenuAction MultichoiceList_GoOnRecordRetire[] =
{
    {gText_GoOn},
    {gText_Record2},
    {gText_Retire},
};

static const struct MenuAction MultichoiceList_GoOnRetire[] =
{
    {gText_GoOn},
    {gText_Retire},
};

static const struct MenuAction MultichoiceList_TVLati[] =
{
    {COMPOUND_STRING("RED")},
    {COMPOUND_STRING("BLUE")},
};

static const struct MenuAction MultichoiceList_BattleTowerFeelings[] =
{
    {COMPOUND_STRING("I'll battle now!")},
    {COMPOUND_STRING("I won!")},
    {COMPOUND_STRING("I lost!")},
    {COMPOUND_STRING("I won't tell.")},
};

static const struct MenuAction MultichoiceList_WheresRayquaza[] =
{
    {COMPOUND_STRING("CAVE OF ORIGIN")},
    {COMPOUND_STRING("MT. PYRE")},
    {COMPOUND_STRING("SKY PILLAR")},
    {COMPOUND_STRING("Don't remember")},
};

static const struct MenuAction MultichoiceList_SlateportTentRules[] =
{
    {gText_BasicRules},
    {gText_SwapPartners},
    {gText_SwapNumber},
    {gText_SwapNotes},
    {gText_BattlePokemon},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_FallarborTentRules[] =
{
    {gText_BattleTrainers},
    {gText_BattleRules},
    {gText_JudgeMind},
    {gText_JudgeSkill},
    {gText_JudgeBody},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_TagMatchType[] =
{
    {gText_NormalTagMatch},
    {gText_VarietyTagMatch},
    {gText_UniqueTagMatch},
    {gText_ExpertTagMatch},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_BerryPlot[] =
{
    {COMPOUND_STRING("FERTILIZE")},
    {COMPOUND_STRING("PLANT BERRY")},
    {gText_Exit},
};

static const struct MenuAction sMultichoiceList_BikeShop[] = {
    {COMPOUND_STRING("BICYCLE{CLEAR_TO 73}{FONT_SMALL}¥1,000,000")},
    {COMPOUND_STRING("No Thanks")}
};

static const struct MenuAction sMultichoiceList_Eeveelutions[] = {
    {COMPOUND_STRING("EEVEE")},
    {COMPOUND_STRING("FLAREON")},
    {COMPOUND_STRING("JOLTEON")},
    {COMPOUND_STRING("VAPOREON")},
    {COMPOUND_STRING("Quit looking.")}
};

static const u8 gText_SeviiIslands[] = _("ORANGE ISLANDS");
static const u8 gText_OneIsland[] = _("ONE ISLAND");
static const u8 gText_TwoIsland[] = _("TWO ISLAND");
static const u8 gText_ThreeIsland[] = _("THREE ISLAND");
static const u8 gText_Vermilion[] = _("VERMILION");

static const struct MenuAction sMultichoiceList_Island23[] = {
    {gText_TwoIsland},
    {gText_ThreeIsland},
    {gText_Exit}
};

static const struct MenuAction sMultichoiceList_Island13[] = {
    {gText_OneIsland},
    {gText_ThreeIsland},
    {gText_Exit}
};

static const struct MenuAction sMultichoiceList_Island12[] = {
    {gText_OneIsland},
    {gText_TwoIsland},
    {gText_Exit}
};

static const struct MenuAction sMultichoiceList_SeviiNavel[] = {
    {gText_SeviiIslands},
    {gText_NavelRock},
    {gText_Exit}
};

static const struct MenuAction sMultichoiceList_SeviiBirth[] = {
    {gText_SeviiIslands},
    {gText_BirthIsland},
    {gText_Exit}
};

static const struct MenuAction sMultichoiceList_SeviiNavelBirth[] = {
    {gText_SeviiIslands},
    {gText_NavelRock},
    {gText_BirthIsland},
    {gText_Exit}
};

static const struct MenuAction sMultichoiceList_Seagallop123[] = {
    {gText_OneIsland},
    {gText_TwoIsland},
    {gText_ThreeIsland},
    {gText_Exit}
};

static const struct MenuAction sMultichoiceList_SeagallopV23[] = {
    {gText_Vermilion},
    {gText_TwoIsland},
    {gText_ThreeIsland},
    {gText_Exit}
};

static const struct MenuAction sMultichoiceList_SeagallopV13[] = {
    {gText_Vermilion},
    {gText_OneIsland},
    {gText_ThreeIsland},
    {gText_Exit}
};

static const struct MenuAction sMultichoiceList_SeagallopV12[] = {
    {gText_Vermilion},
    {gText_OneIsland},
    {gText_TwoIsland},
    {gText_Exit}
};

static const struct MenuAction sMultichoiceList_SeagallopVermilion[] = {
    {gText_Vermilion},
    {gText_Exit}
};

const u8 sText_NoThanks[] = _("No Thanks");

static const struct MenuAction sMultichoiceList_GameCornerPokemonPrizes[] = {
    {COMPOUND_STRING("ABRA{CLEAR_TO 85}{FONT_SMALL} 180 COINS")},
    {COMPOUND_STRING("CLEFAIRY{CLEAR_TO 85}{FONT_SMALL} 500 COINS")},
    {COMPOUND_STRING("DRATINI{CLEAR_TO 75}{FONT_SMALL} 2,800 COINS")},
    {COMPOUND_STRING("SCYTHER{CLEAR_TO 75}{FONT_SMALL} 5,500 COINS")},
    {COMPOUND_STRING("PORYGON{CLEAR_TO 75}{FONT_SMALL} 9,999 COINS")},
    {sText_NoThanks}
};

static const struct MenuAction sMultichoiceList_GameCornerTMPrizes[] = {
    {COMPOUND_STRING("TM13{CLEAR_TO 72}{FONT_SMALL}4,000 COINS")},
    {COMPOUND_STRING("TM23{CLEAR_TO 72}{FONT_SMALL}3,500 COINS")},
    {COMPOUND_STRING("TM24{CLEAR_TO 72}{FONT_SMALL}4,000 COINS")},
    {COMPOUND_STRING("TM30{CLEAR_TO 72}{FONT_SMALL}4,500 COINS")},
    {COMPOUND_STRING("TM35{CLEAR_TO 72}{FONT_SMALL}4,000 COINS")},
    {sText_NoThanks}
};

static const struct MenuAction sMultichoiceList_GameCornerBattleItemPrizes[] = {
    {COMPOUND_STRING("SMOKE BALL{CLEAR_TO 90}{FONT_SMALL}800 COINS")},
    {COMPOUND_STRING("MIRACLE SEED{CLEAR_TO 80}{FONT_SMALL}1,000 COINS")},
    {COMPOUND_STRING("CHARCOAL{CLEAR_TO 80}{FONT_SMALL}1,000 COINS")},
    {COMPOUND_STRING("MYSTIC WATER{CLEAR_TO 80}{FONT_SMALL}1,000 COINS")},
    {COMPOUND_STRING("YELLOW FLUTE{CLEAR_TO 80}{FONT_SMALL}1,600 COINS")},
    {sText_NoThanks}
};

static const struct MenuAction sMultichoiceList_DeptStoreElevator[] = {
    {COMPOUND_STRING("5F")},
    {COMPOUND_STRING("4F")},
    {COMPOUND_STRING("3F")},
    {COMPOUND_STRING("2F")},
    {COMPOUND_STRING("1F")},
    {gText_Exit}
};

static const struct MenuAction sMultichoiceList_GameCornerCoinPurchaseCounter[] = {
    {COMPOUND_STRING("{FONT_SMALL} 50 COINS{CLEAR_TO 69}¥1,000")},
    {COMPOUND_STRING("{FONT_SMALL}500 COINS{CLEAR_TO 64}¥10,000")},
    {COMPOUND_STRING("{FONT_SMALL}5,000 COINS{CLEAR_TO 58}¥100,000")},
    {gText_Exit}
};

static const struct MenuAction sMultichoiceList_LinkedDirectUnion[] = {
    {COMPOUND_STRING("LINKED GAME PLAY")},
    {COMPOUND_STRING("DIRECT CORNER")},
    {COMPOUND_STRING("UNION ROOM")},
    {gText_Exit}
};

static const struct MenuAction sMultichoiceList_CeladonVendingMachine[] = {
    {COMPOUND_STRING("FRESH WATER{CLEAR_TO 87}{FONT_SMALL}¥200")},
    {COMPOUND_STRING("SODA POP{CLEAR_TO 87}{FONT_SMALL}¥300")},
    {COMPOUND_STRING("LEMONADE{CLEAR_TO 87}{FONT_SMALL}¥350")},
    {gText_Exit}
};

const u8 sText_FreshWater[] = _("FRESH WATER");
const u8 sText_SodaPop[] = _("SODA POP");
const u8 sText_Lemonade[] = _("LEMONADE");

static const struct MenuAction sMultichoiceList_ThirstyGirlFreshWater[] = {
    {sText_FreshWater},
    {gText_Exit}
};

static const struct MenuAction sMultichoiceList_ThirstyGirlSodaPop[] = {
    {sText_SodaPop},
    {gText_Exit}
};

static const struct MenuAction sMultichoiceList_ThirstyGirlFreshWaterSodaPop[] = {
    {sText_FreshWater},
    {sText_SodaPop},
    {gText_Exit}
};

static const struct MenuAction sMultichoiceList_ThirstyGirlLemonade[] = {
    {sText_Lemonade},
    {gText_Exit}
};

static const struct MenuAction sMultichoiceList_ThirstyGirlFreshWaterLemonade[] = {
    {sText_FreshWater},
    {sText_Lemonade},
    {gText_Exit}
};

static const struct MenuAction sMultichoiceList_ThirstyGirlSodaPopLemonade[] = {
    {sText_SodaPop},
    {sText_Lemonade},
    {gText_Exit}
};

static const struct MenuAction sMultichoiceList_ThirstyGirlFreshWaterSodaPopLemonade[] = {
    {sText_FreshWater},
    {sText_SodaPop},
    {sText_Lemonade},
    {gText_Exit}
};

static const struct MenuAction sMultichoiceList_RocketHideoutElevator[] = {
    {gText_B1F},
    {gText_B2F},
    {gText_B4F},
    {gText_Exit}
};

static const u8 sText_HelixFossil[] = _("HELIX FOSSIL");
static const u8 sText_DomeFossil[] = _("DOME FOSSIL");
static const u8 sText_OldAmber[] = _("OLD AMBER");

static const struct MenuAction sMultichoiceList_Helix[] = {
    {sText_HelixFossil},
    {gText_Exit}
};

static const struct MenuAction sMultichoiceList_Dome[] = {
    {sText_DomeFossil},
    {gText_Exit}
};

static const struct MenuAction sMultichoiceList_Amber[] = {
    {sText_OldAmber},
    {gText_Exit}
};

static const struct MenuAction sMultichoiceList_HelixAmber[] = {
    {sText_HelixFossil},
    {sText_OldAmber},
    {gText_Exit}
};

static const struct MenuAction sMultichoiceList_DomeAmber[] = {
    {sText_DomeFossil},
    {sText_OldAmber},
    {gText_Exit}
};

static const struct MenuAction sMultichoiceList_Mushrooms[] = {
    {COMPOUND_STRING("2 TINYMUSHROOMS")},
    {COMPOUND_STRING("1 BIG MUSHROOM")}
};

static const struct MenuAction sMultichoiceList_RooftopB1F[] = {
    {gText_Rooftop},
    {gText_B1F},
    {gText_Exit}
};

static const struct MenuAction sMultichoiceList_TrainerTowerMode[] = {
    {gText_Single},
    {gText_Double},
    {gText_Knockout},
    {gText_Mixed},
    {gText_Exit}
};

static const struct MenuAction sMultichoiceList_TrainerCardIconTint[] = {
    {gText_Normal},
    {gText_DexSearchColorBlack},
    {gText_DexSearchColorPink},
    {COMPOUND_STRING("SEPIA")}
};

static const u8 sText_Eggs[] = _("EGGS");
static const u8 sText_Victories[] = _("VICTORIES");

static const struct MenuAction sMultichoiceList_HOF_Quit[] = {
    {gText_HallOfFame},
    {gText_ShopQuit}
};

static const struct MenuAction sMultichoiceList_Eggs_Quit[] = {
    {sText_Eggs},
    {gText_ShopQuit}
};

static const struct MenuAction sMultichoiceList_Victories_Quit[] = {
    {sText_Victories},
    {gText_ShopQuit}
};

static const struct MenuAction sMultichoiceList_HOF_Eggs_Quit[] = {
    {gText_HallOfFame},
    {sText_Eggs},
    {gText_ShopQuit}
};

static const struct MenuAction sMultichoiceList_HOF_Victories_Quit[] = {
    {gText_HallOfFame},
    {sText_Victories},
    {gText_ShopQuit}
};

static const struct MenuAction sMultichoiceList_Eggs_Victories_Quit[] = {
    {sText_Eggs},
    {sText_Victories},
    {gText_ShopQuit}
};

static const struct MenuAction sMultichoiceList_HOF_Eggs_Victories_Quit[] = {
    {gText_HallOfFame},
    {sText_Eggs},
    {sText_Victories},
    {gText_ShopQuit}
};

static const struct MenuAction MultichoiceList_Exit[] =
{
    {gText_Exit},
};

struct MultichoiceListStruct
{
    const struct MenuAction *list;
    u8 count;
};

static const struct MenuAction sMultichoiceList_RegionHub[] =
{
    {COMPOUND_STRING("KANTO")},
    {COMPOUND_STRING("JOHTO")},
    {COMPOUND_STRING("HOENN")},
    {COMPOUND_STRING("BATTLE FRONTIER")},
    {gText_Exit},
};

// Region merge (Johto) real multichoice tables (deep-review task 13), replacing the
// johto_compat.h MULTI_YESNO aliases. Option order matches each consumer script's switch.
static const struct MenuAction MultichoiceList_Elevator7Floors[] =
{
    {COMPOUND_STRING("6F")}, {COMPOUND_STRING("5F")}, {COMPOUND_STRING("4F")},
    {COMPOUND_STRING("3F")}, {COMPOUND_STRING("2F")}, {COMPOUND_STRING("1F")},
    {COMPOUND_STRING("B1F")}, {gText_Exit},
};

static const struct MenuAction MultichoiceList_Elevator5Floors[] =
{
    {COMPOUND_STRING("5F")}, {COMPOUND_STRING("4F")}, {COMPOUND_STRING("3F")},
    {COMPOUND_STRING("2F")}, {COMPOUND_STRING("1F")}, {gText_Exit},
};

static const struct MenuAction MultichoiceList_PrizeMons[] =
{
    {COMPOUND_STRING("ABRA{CLEAR_TO 0x40}120 COINS")},
    {COMPOUND_STRING("CLEFAIRY{CLEAR_TO 0x40}500 COINS")},
    {COMPOUND_STRING("WOBBUFFET{CLEAR_TO 0x40}2,800 COINS")},
    {COMPOUND_STRING("DRATINI{CLEAR_TO 0x40}5,500 COINS")},
    {COMPOUND_STRING("PORYGON{CLEAR_TO 0x40}6,500 COINS")},
    {gText_Exit},
};

// SUNDAY first, as in pokemonHnS: the weekday siblings' scripts branch on these row numbers.
static const struct MenuAction MultichoiceList_DaysOfWeek[] =
{
    {COMPOUND_STRING("SUNDAY")}, {COMPOUND_STRING("MONDAY")}, {COMPOUND_STRING("TUESDAY")},
    {COMPOUND_STRING("WEDNESDAY")}, {COMPOUND_STRING("THURSDAY")}, {COMPOUND_STRING("FRIDAY")},
    {COMPOUND_STRING("SATURDAY")}, {gText_Exit},
};

// The Ruins of Alph researcher's choice when the player carries two fossils (pokemonHnS's
// MULTI_FOSSIL; this tree's MULTI_FOSSIL is Devon's two-fossil list).
static const struct MenuAction MultichoiceList_JohtoFossil[] =
{
    {COMPOUND_STRING("CLAW FOSSIL")}, {COMPOUND_STRING("ROOT FOSSIL")}, {COMPOUND_STRING("HELIX FOSSIL")},
    {COMPOUND_STRING("DOME FOSSIL")}, {COMPOUND_STRING("OLD AMBER")}, {gText_Exit},
};

static const struct MenuAction MultichoiceList_GoldSilver[] =
{
    {COMPOUND_STRING("GOLD")}, {COMPOUND_STRING("SILVER")},
};

static const struct MenuAction MultichoiceList_KurtBalls[] =
{
    {COMPOUND_STRING("LOVE BALL")}, {COMPOUND_STRING("LURE BALL")}, {COMPOUND_STRING("FRIEND BALL")},
    {COMPOUND_STRING("HEAVY BALL")}, {COMPOUND_STRING("MOON BALL")}, {COMPOUND_STRING("FAST BALL")},
    {COMPOUND_STRING("LEVEL BALL")}, {gText_Exit},
};

static const struct MenuAction MultichoiceList_OlivineHarbor[] =
{
    {COMPOUND_STRING("VERMILION")}, {COMPOUND_STRING("SOUTHERN ISLAND")}, {COMPOUND_STRING("BIRTH ISLAND")},
    {COMPOUND_STRING("FARAWAY ISLAND")}, {COMPOUND_STRING("BATTLE FRONTIER")}, {gText_Exit},
};

// Battle Net flagship floor (issue #5 P2). Index order is load-bearing: src/battle_net.c maps
// VAR_RESULT straight into these tables, so adding or reordering an entry there requires the
// matching change here.
static const struct MenuAction MultichoiceList_BnetStarterStone[] =
{
    {COMPOUND_STRING("VENUSAURITE")},   {COMPOUND_STRING("CHARIZARDITE X")},
    {COMPOUND_STRING("CHARIZARDITE Y")},{COMPOUND_STRING("BLASTOISINITE")},
    {COMPOUND_STRING("SCEPTILITE")},    {COMPOUND_STRING("BLAZIKENITE")},
    {COMPOUND_STRING("SWAMPERTITE")},   {gText_Exit},
};

// Split across two pages on purpose. A static multichoice window is count * 2 tile rows
// (src/script_menu.c, CreateWindowFromRect) on a 20-row screen, and the static path does not
// scroll -- a single 11-row list rendered 22 rows tall and pushed EXIT off the bottom.
// Index order here is load-bearing against sVendorStones[] in src/battle_net.c: page 1 maps
// 1:1 to indices 0..4, page 2 maps to 5..9 via `addvar VAR_RESULT, 5` in the vendor script.
// In both lists index 5 is the page toggle and index 6 is EXIT; the script must consume both
// BEFORE calling BattleNetVendorStoneFromChoice, since 6 is otherwise a valid stone index.
static const struct MenuAction MultichoiceList_BnetVendorStone[] =
{
    {COMPOUND_STRING("VENUSAURITE{CLEAR_TO 88}35")},    {COMPOUND_STRING("CHARIZARDITE X{CLEAR_TO 88}35")},
    {COMPOUND_STRING("CHARIZARDITE Y{CLEAR_TO 88}35")}, {COMPOUND_STRING("BLASTOISINITE{CLEAR_TO 88}35")},
    {COMPOUND_STRING("SCEPTILITE{CLEAR_TO 88}35")},
    {COMPOUND_STRING("More Stones")},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_BnetVendorStone2[] =
{
    {COMPOUND_STRING("BLAZIKENITE{CLEAR_TO 88}35")},    {COMPOUND_STRING("SWAMPERTITE{CLEAR_TO 88}35")},
    {COMPOUND_STRING("GARDEVOIRITE{CLEAR_TO 88}35")},   {COMPOUND_STRING("PINSIRITE{CLEAR_TO 88}20")},
    {COMPOUND_STRING("MAWILITE{CLEAR_TO 88}20")},
    {COMPOUND_STRING("Back")},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_BnetShardColor[] =
{
    {COMPOUND_STRING("RED SHARD")},    {COMPOUND_STRING("BLUE SHARD")},
    {COMPOUND_STRING("YELLOW SHARD")}, {COMPOUND_STRING("GREEN SHARD")},
    {gText_Exit},
};

// Battle Net P3 menus. The type pages hold 6 types each in sBnetTypes order
// (src/battle_net.c) - the scripts turn (page, index) into ordinal 0..17, so
// order here is load-bearing. Index 6 pages, index 7 exits, like the vendor.
static const struct MenuAction MultichoiceList_BnetSimMenu[] =
{
    {COMPOUND_STRING("Type Trainer")}, {COMPOUND_STRING("Leader Sim")},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_BnetStreakMenu[] =
{
    {COMPOUND_STRING("TOWER STREAK")},  {COMPOUND_STRING("LV50 ROOM")},
    {COMPOUND_STRING("MONOTYPE ROOM")}, {COMPOUND_STRING("LITTLE CUP ROOM")},
    {gText_Exit},
};

static const struct MenuAction MultichoiceList_BnetType1[] =
{
    {COMPOUND_STRING("NORMAL")}, {COMPOUND_STRING("FIGHTING")},
    {COMPOUND_STRING("FLYING")}, {COMPOUND_STRING("POISON")},
    {COMPOUND_STRING("GROUND")}, {COMPOUND_STRING("ROCK")},
    {COMPOUND_STRING("More")},   {gText_Exit},
};

static const struct MenuAction MultichoiceList_BnetType2[] =
{
    {COMPOUND_STRING("BUG")},   {COMPOUND_STRING("GHOST")},
    {COMPOUND_STRING("STEEL")}, {COMPOUND_STRING("FIRE")},
    {COMPOUND_STRING("WATER")}, {COMPOUND_STRING("GRASS")},
    {COMPOUND_STRING("More")},  {gText_Exit},
};

static const struct MenuAction MultichoiceList_BnetType3[] =
{
    {COMPOUND_STRING("ELECTRIC")}, {COMPOUND_STRING("PSYCHIC")},
    {COMPOUND_STRING("ICE")},      {COMPOUND_STRING("DRAGON")},
    {COMPOUND_STRING("DARK")},     {COMPOUND_STRING("FAIRY")},
    {COMPOUND_STRING("Back")},     {gText_Exit},
};

static const struct MenuAction MultichoiceList_BnetRegion[] =
{
    {COMPOUND_STRING("HOENN")}, {COMPOUND_STRING("JOHTO")},
    {COMPOUND_STRING("KANTO")}, {gText_Exit},
};

static const struct MenuAction MultichoiceList_BnetLeaderH1[] =
{
    {COMPOUND_STRING("ROXANNE")},  {COMPOUND_STRING("BRAWLY")},
    {COMPOUND_STRING("WATTSON")},  {COMPOUND_STRING("FLANNERY")},
    {COMPOUND_STRING("More")},     {gText_Exit},
};

static const struct MenuAction MultichoiceList_BnetLeaderH2[] =
{
    {COMPOUND_STRING("NORMAN")},      {COMPOUND_STRING("WINONA")},
    {COMPOUND_STRING("TATE & LIZA")}, {COMPOUND_STRING("JUAN")},
    {COMPOUND_STRING("Back")},        {gText_Exit},
};

static const struct MenuAction MultichoiceList_BnetLeaderJ1[] =
{
    {COMPOUND_STRING("FALKNER")}, {COMPOUND_STRING("BUGSY")},
    {COMPOUND_STRING("WHITNEY")}, {COMPOUND_STRING("MORTY")},
    {COMPOUND_STRING("More")},    {gText_Exit},
};

static const struct MenuAction MultichoiceList_BnetLeaderJ2[] =
{
    {COMPOUND_STRING("CHUCK")}, {COMPOUND_STRING("JASMINE")},
    {COMPOUND_STRING("PRYCE")}, {COMPOUND_STRING("CLAIR")},
    {COMPOUND_STRING("Back")},  {gText_Exit},
};

static const struct MenuAction MultichoiceList_BnetLeaderK1[] =
{
    {COMPOUND_STRING("BROCK")},     {COMPOUND_STRING("MISTY")},
    {COMPOUND_STRING("LT. SURGE")}, {COMPOUND_STRING("ERIKA")},
    {COMPOUND_STRING("More")},      {gText_Exit},
};

static const struct MenuAction MultichoiceList_BnetLeaderK2[] =
{
    {COMPOUND_STRING("KOGA")},    {COMPOUND_STRING("BLAINE")},
    {COMPOUND_STRING("SABRINA")}, {COMPOUND_STRING("GIOVANNI")},
    {COMPOUND_STRING("Back")},    {gText_Exit},
};

static const struct MenuAction sMultichoiceList_VioletSchoolBlackboard[] = {
    {COMPOUND_STRING("SMALL TREE")},
    {COMPOUND_STRING("CRACKED ROCK")},
    {COMPOUND_STRING("WATER")},
    {COMPOUND_STRING("CLOSE")},
};

static const struct MultichoiceListStruct sMultichoiceLists[] =
{
    [MULTI_BRINEY_ON_DEWFORD]          = MULTICHOICE(MultichoiceList_BrineyOnDewford),
    [MULTI_PC]                         = MULTICHOICE(MultichoiceList_Exit),
    [MULTI_ENTERINFO]                  = MULTICHOICE(MultichoiceList_EnterInfo),
    [MULTI_CONTEST_INFO]               = MULTICHOICE(MultichoiceList_ContestInfo),
    [MULTI_CONTEST_TYPE]               = MULTICHOICE(MultichoiceList_ContestType),
    [MULTI_BASE_PC_NO_REGISTRY]        = MULTICHOICE(MultichoiceList_BasePCNoRegistry),
    [MULTI_BASE_PC_WITH_REGISTRY]      = MULTICHOICE(MultichoiceList_BasePCWithRegistry),
    [MULTI_REGISTER_MENU]              = MULTICHOICE(MultichoiceList_RegisterMenu),
    [MULTI_SSTIDAL_LILYCOVE]           = MULTICHOICE(MultichoiceList_Exit),
    [MULTI_UNUSED_9]                   = MULTICHOICE(MultichoiceList_Exit),
    [MULTI_UNUSED_10]                  = MULTICHOICE(MultichoiceList_Exit),
    [MULTI_FRONTIER_PASS_INFO]         = MULTICHOICE(MultichoiceList_FrontierPassInfo),
    [MULTI_BIKE]                       = MULTICHOICE(MultichoiceList_Bike),
    [MULTI_STATUS_INFO]                = MULTICHOICE(MultichoiceList_StatusInfo),
    [MULTI_BRINEY_OFF_DEWFORD]         = MULTICHOICE(MultichoiceList_BrineyOffDewford),
    [MULTI_UNUSED_15]                  = MULTICHOICE(MultichoiceList_Exit),
    [MULTI_VIEWED_PAINTINGS]           = MULTICHOICE(MultichoiceList_ViewedPaintings),
    [MULTI_YESNOINFO]                  = MULTICHOICE(MultichoiceList_YesNoInfo),
    [MULTI_BATTLE_MODE]                = MULTICHOICE(MultichoiceList_BattleMode),
    [MULTI_UNUSED_19]                  = MULTICHOICE(MultichoiceList_Exit),
    [MULTI_YESNOINFO_2]                = MULTICHOICE(MultichoiceList_YesNoInfo2),
    [MULTI_UNUSED_21]                  = MULTICHOICE(MultichoiceList_Exit),
    [MULTI_UNUSED_22]                  = MULTICHOICE(MultichoiceList_Exit),
    [MULTI_CHALLENGEINFO]              = MULTICHOICE(MultichoiceList_ChallengeInfo),
    [MULTI_LEVEL_MODE]                 = MULTICHOICE(MultichoiceList_LevelMode),
    [MULTI_MECHADOLL1_Q1]              = MULTICHOICE(MultichoiceList_Mechadoll1_Q1),
    [MULTI_MECHADOLL1_Q2]              = MULTICHOICE(MultichoiceList_Mechadoll1_Q2),
    [MULTI_MECHADOLL1_Q3]              = MULTICHOICE(MultichoiceList_Mechadoll1_Q3),
    [MULTI_MECHADOLL2_Q1]              = MULTICHOICE(MultichoiceList_Mechadoll2_Q1),
    [MULTI_MECHADOLL2_Q2]              = MULTICHOICE(MultichoiceList_Mechadoll2_Q2),
    [MULTI_MECHADOLL2_Q3]              = MULTICHOICE(MultichoiceList_Mechadoll2_Q3),
    [MULTI_MECHADOLL3_Q1]              = MULTICHOICE(MultichoiceList_Mechadoll3_Q1),
    [MULTI_MECHADOLL3_Q2]              = MULTICHOICE(MultichoiceList_Mechadoll3_Q2),
    [MULTI_MECHADOLL3_Q3]              = MULTICHOICE(MultichoiceList_Mechadoll3_Q3),
    [MULTI_MECHADOLL4_Q1]              = MULTICHOICE(MultichoiceList_Mechadoll4_Q1),
    [MULTI_MECHADOLL4_Q2]              = MULTICHOICE(MultichoiceList_Mechadoll4_Q2),
    [MULTI_MECHADOLL4_Q3]              = MULTICHOICE(MultichoiceList_Mechadoll4_Q3),
    [MULTI_MECHADOLL5_Q1]              = MULTICHOICE(MultichoiceList_Mechadoll5_Q1),
    [MULTI_MECHADOLL5_Q2]              = MULTICHOICE(MultichoiceList_Mechadoll5_Q2),
    [MULTI_MECHADOLL5_Q3]              = MULTICHOICE(MultichoiceList_Mechadoll5_Q3),
    [MULTI_UNUSED_40]                  = MULTICHOICE(MultichoiceList_Exit),
    [MULTI_UNUSED_41]                  = MULTICHOICE(MultichoiceList_Exit),
    [MULTI_VENDING_MACHINE]            = MULTICHOICE(MultichoiceList_VendingMachine),
    [MULTI_MACH_BIKE_INFO]             = MULTICHOICE(MultichoiceList_MachBikeInfo),
    [MULTI_ACRO_BIKE_INFO]             = MULTICHOICE(MultichoiceList_AcroBikeInfo),
    [MULTI_SATISFACTION]               = MULTICHOICE(MultichoiceList_Satisfaction),
    [MULTI_STERN_DEEPSEA]              = MULTICHOICE(MultichoiceList_SternDeepSea),
    [MULTI_UNUSED_ASH_VENDOR]          = MULTICHOICE(MultichoiceList_UnusedAshVendor),
    [MULTI_GAME_CORNER_DOLLS]          = MULTICHOICE(MultichoiceList_GameCornerDolls),
    [MULTI_GAME_CORNER_COINS]          = MULTICHOICE(MultichoiceList_GameCornerCoins),
    [MULTI_HOWS_FISHING]               = MULTICHOICE(MultichoiceList_HowsFishing),
    [MULTI_UNUSED_51]                  = MULTICHOICE(MultichoiceList_Exit),
    [MULTI_SSTIDAL_SLATEPORT_WITH_BF]  = MULTICHOICE(MultichoiceList_SSTidalSlateportWithBF),
    [MULTI_SSTIDAL_BATTLE_FRONTIER]    = MULTICHOICE(MultichoiceList_SSTidalBattleFrontier),
    [MULTI_RIGHTLEFT]                  = MULTICHOICE(MultichoiceList_RightLeft),
    [MULTI_GAME_CORNER_TMS]            = MULTICHOICE(MultichoiceList_GameCornerTMs),
    [MULTI_SSTIDAL_SLATEPORT_NO_BF]    = MULTICHOICE(MultichoiceList_SSTidalSlateportNoBF),
    [MULTI_FLOORS]                     = MULTICHOICE(MultichoiceList_Floors),
    [MULTI_SHARDS_R]                   = MULTICHOICE(MultichoiceList_ShardsR),
    [MULTI_SHARDS_Y]                   = MULTICHOICE(MultichoiceList_ShardsY),
    [MULTI_SHARDS_RY]                  = MULTICHOICE(MultichoiceList_ShardsRY),
    [MULTI_SHARDS_B]                   = MULTICHOICE(MultichoiceList_ShardsB),
    [MULTI_SHARDS_RB]                  = MULTICHOICE(MultichoiceList_ShardsRB),
    [MULTI_SHARDS_YB]                  = MULTICHOICE(MultichoiceList_ShardsYB),
    [MULTI_SHARDS_RYB]                 = MULTICHOICE(MultichoiceList_ShardsRYB),
    [MULTI_SHARDS_G]                   = MULTICHOICE(MultichoiceList_ShardsG),
    [MULTI_SHARDS_RG]                  = MULTICHOICE(MultichoiceList_ShardsRG),
    [MULTI_SHARDS_YG]                  = MULTICHOICE(MultichoiceList_ShardsYG),
    [MULTI_SHARDS_RYG]                 = MULTICHOICE(MultichoiceList_ShardsRYG),
    [MULTI_SHARDS_BG]                  = MULTICHOICE(MultichoiceList_ShardsBG),
    [MULTI_SHARDS_RBG]                 = MULTICHOICE(MultichoiceList_ShardsRBG),
    [MULTI_SHARDS_YBG]                 = MULTICHOICE(MultichoiceList_ShardsYBG),
    [MULTI_SHARDS_RYBG]                = MULTICHOICE(MultichoiceList_ShardsRYBG),
    [MULTI_TOURNEY_WITH_RECORD]        = MULTICHOICE(MultichoiceList_TourneyWithRecord),
    [MULTI_CABLE_CLUB_NO_RECORD_MIX]   = MULTICHOICE(MultichoiceList_LinkServicesNoRecordBerry),
    [MULTI_WIRELESS_NO_RECORD_BERRY]   = MULTICHOICE(MultichoiceList_LinkServicesNoRecordBerry),
    [MULTI_CABLE_CLUB_WITH_RECORD_MIX] = MULTICHOICE(MultichoiceList_LinkServicesNoBerry),
    [MULTI_WIRELESS_NO_BERRY]          = MULTICHOICE(MultichoiceList_LinkServicesNoBerry),
    [MULTI_WIRELESS_NO_RECORD]         = MULTICHOICE(MultichoiceList_LinkServicesNoRecord),
    [MULTI_WIRELESS_ALL_SERVICES]      = MULTICHOICE(MultichoiceList_LinkServicesAll),
    [MULTI_WIRELESS_MINIGAME]          = MULTICHOICE(MultichoiceList_WirelessMinigame),
    [MULTI_LINK_LEADER]                = MULTICHOICE(MultichoiceList_LinkLeader),
    [MULTI_CONTEST_RANK]               = MULTICHOICE(MultichoiceList_ContestRank),
    [MULTI_FRONTIER_ITEM_CHOOSE]       = MULTICHOICE(MultichoiceList_FrontierItemChoose),
    [MULTI_LINK_CONTEST_INFO]          = MULTICHOICE(MultichoiceList_LinkContestInfo),
    [MULTI_LINK_CONTEST_MODE]          = MULTICHOICE(MultichoiceList_LinkContestMode),
    [MULTI_FORCED_START_MENU]          = MULTICHOICE(MultichoiceList_ForcedStartMenu),
    [MULTI_FRONTIER_GAMBLER_BET]       = MULTICHOICE(MultichoiceList_FrontierGamblerBet),
    [MULTI_TENT]                       = MULTICHOICE(MultichoiceList_Tent),
    [MULTI_UNUSED_SSTIDAL_1]           = MULTICHOICE(MultichoiceList_UnusedSSTidal1),
    [MULTI_UNUSED_SSTIDAL_2]           = MULTICHOICE(MultichoiceList_UnusedSSTidal2),
    [MULTI_UNUSED_SSTIDAL_3]           = MULTICHOICE(MultichoiceList_UnusedSSTidal3),
    [MULTI_UNUSED_SSTIDAL_4]           = MULTICHOICE(MultichoiceList_UnusedSSTidal4),
    [MULTI_FOSSIL]                     = MULTICHOICE(MultichoiceList_Fossil),
    [MULTI_YESNO]                      = MULTICHOICE(MultichoiceList_YesNo),
    [MULTI_FRONTIER_RULES]             = MULTICHOICE(MultichoiceList_FrontierRules),
    [MULTI_BATTLE_ARENA_RULES]         = MULTICHOICE(MultichoiceList_BattleArenaRules),
    [MULTI_BATTLE_TOWER_RULES]         = MULTICHOICE(MultichoiceList_BattleTowerRules),
    [MULTI_BATTLE_DOME_RULES]          = MULTICHOICE(MultichoiceList_BattleDomeRules),
    [MULTI_BATTLE_FACTORY_RULES]       = MULTICHOICE(MultichoiceList_BattleFactoryRules),
    [MULTI_BATTLE_PALACE_RULES]        = MULTICHOICE(MultichoiceList_BattlePalaceRules),
    [MULTI_BATTLE_PYRAMID_RULES]       = MULTICHOICE(MultichoiceList_BattlePyramidRules),
    [MULTI_BATTLE_PIKE_RULES]          = MULTICHOICE(MultichoiceList_BattlePikeRules),
    [MULTI_GO_ON_RECORD_REST_RETIRE]   = MULTICHOICE(MultichoiceList_GoOnRecordRestRetire),
    [MULTI_GO_ON_REST_RETIRE]          = MULTICHOICE(MultichoiceList_GoOnRestRetire),
    [MULTI_GO_ON_RECORD_RETIRE]        = MULTICHOICE(MultichoiceList_GoOnRecordRetire),
    [MULTI_GO_ON_RETIRE]               = MULTICHOICE(MultichoiceList_GoOnRetire),
    [MULTI_TOURNEY_NO_RECORD]          = MULTICHOICE(MultichoiceList_TourneyNoRecord),
    [MULTI_TV_LATI]                    = MULTICHOICE(MultichoiceList_TVLati),
    [MULTI_BATTLE_TOWER_FEELINGS]      = MULTICHOICE(MultichoiceList_BattleTowerFeelings),
    [MULTI_WHERES_RAYQUAZA]            = MULTICHOICE(MultichoiceList_WheresRayquaza),
    [MULTI_SLATEPORT_TENT_RULES]       = MULTICHOICE(MultichoiceList_SlateportTentRules),
    [MULTI_FALLARBOR_TENT_RULES]       = MULTICHOICE(MultichoiceList_FallarborTentRules),
    [MULTI_TAG_MATCH_TYPE]             = MULTICHOICE(MultichoiceList_TagMatchType),
    [MULTI_BERRY_PLOT]                 = MULTICHOICE(MultichoiceList_BerryPlot),
    [MULTI_BIKE_SHOP]                  = MULTICHOICE(sMultichoiceList_BikeShop),
    [MULTI_EEVEELUTIONS]               = MULTICHOICE(sMultichoiceList_Eeveelutions),
    [MULTI_ISLAND_23]                  = MULTICHOICE(sMultichoiceList_Island23),
    [MULTI_ISLAND_13]                  = MULTICHOICE(sMultichoiceList_Island13),
    [MULTI_ISLAND_12]                  = MULTICHOICE(sMultichoiceList_Island12),
    [MULTI_SEVII_NAVEL]                = MULTICHOICE(sMultichoiceList_SeviiNavel),
    [MULTI_SEVII_BIRTH]                = MULTICHOICE(sMultichoiceList_SeviiBirth),
    [MULTI_SEVII_NAVEL_BIRTH]          = MULTICHOICE(sMultichoiceList_SeviiNavelBirth),
    [MULTI_SEAGALLOP_123]              = MULTICHOICE(sMultichoiceList_Seagallop123),
    [MULTI_SEAGALLOP_V23]              = MULTICHOICE(sMultichoiceList_SeagallopV23),
    [MULTI_SEAGALLOP_V13]              = MULTICHOICE(sMultichoiceList_SeagallopV13),
    [MULTI_SEAGALLOP_V12]              = MULTICHOICE(sMultichoiceList_SeagallopV12),
    [MULTI_SEAGALLOP_VERMILION]        = MULTICHOICE(sMultichoiceList_SeagallopVermilion),
    [MULTI_GAME_CORNER_POKEMON_PRIZES] = MULTICHOICE(sMultichoiceList_GameCornerPokemonPrizes),
    [MULTI_GAME_CORNER_TMPRIZES]           = MULTICHOICE(sMultichoiceList_GameCornerTMPrizes),
    [MULTI_GAME_CORNER_BATTLE_ITEM_PRIZES] = MULTICHOICE(sMultichoiceList_GameCornerBattleItemPrizes),
    [MULTI_DEPT_STORE_ELEVATOR]            = MULTICHOICE(sMultichoiceList_DeptStoreElevator),
    [MULTI_GAME_CORNER_COIN_PURCHASE_COUNTER] = MULTICHOICE(sMultichoiceList_GameCornerCoinPurchaseCounter),
    [MULTI_LINKED_DIRECT_UNION]         = MULTICHOICE(sMultichoiceList_LinkedDirectUnion),
    [MULTI_CELADON_VENDING_MACHINE]           = MULTICHOICE(sMultichoiceList_CeladonVendingMachine),
    [MULTI_THIRSTY_GIRL_FRESH_WATER]                   = MULTICHOICE(sMultichoiceList_ThirstyGirlFreshWater),
    [MULTI_THIRSTY_GIRL_SODA_POP]                      = MULTICHOICE(sMultichoiceList_ThirstyGirlSodaPop),
    [MULTI_THIRSTY_GIRL_FRESH_WATER_SODA_POP]          = MULTICHOICE(sMultichoiceList_ThirstyGirlFreshWaterSodaPop),
    [MULTI_THIRSTY_GIRL_LEMONADE]                      = MULTICHOICE(sMultichoiceList_ThirstyGirlLemonade),
    [MULTI_THIRSTY_GIRL_FRESH_WATER_LEMONADE]          = MULTICHOICE(sMultichoiceList_ThirstyGirlFreshWaterLemonade),
    [MULTI_THIRSTY_GIRL_SODA_POP_LEMONADE]             = MULTICHOICE(sMultichoiceList_ThirstyGirlSodaPopLemonade),
    [MULTI_THIRSTY_GIRL_FRESH_WATER_SODA_POP_LEMONADE] = MULTICHOICE(sMultichoiceList_ThirstyGirlFreshWaterSodaPopLemonade),
    [MULTI_ROCKET_HIDEOUT_ELEVATOR]                    = MULTICHOICE(sMultichoiceList_RocketHideoutElevator),
    [MULTI_HELIX]                                      = MULTICHOICE(sMultichoiceList_Helix),
    [MULTI_DOME]                                       = MULTICHOICE(sMultichoiceList_Dome),
    [MULTI_AMBER]                                      = MULTICHOICE(sMultichoiceList_Amber),
    [MULTI_HELIX_AMBER]                                = MULTICHOICE(sMultichoiceList_HelixAmber),
    [MULTI_DOME_AMBER]                                 = MULTICHOICE(sMultichoiceList_DomeAmber),
    [MULTI_MUSHROOMS]                                  = MULTICHOICE(sMultichoiceList_Mushrooms),
    [MULTI_ROOFTOP_B1F]                                = MULTICHOICE(sMultichoiceList_RooftopB1F),
    [MULTI_TRAINER_TOWER_MODE]                         = MULTICHOICE(sMultichoiceList_TrainerTowerMode),
    [MULTI_TRAINER_CARD_ICON_TINT]                     = MULTICHOICE(sMultichoiceList_TrainerCardIconTint),
    [MULTI_HOF_QUIT]                                   = MULTICHOICE(sMultichoiceList_HOF_Quit),
    [MULTI_EGGS_QUIT]                                  = MULTICHOICE(sMultichoiceList_Eggs_Quit),
    [MULTI_VICTORIES_QUIT]                             = MULTICHOICE(sMultichoiceList_Victories_Quit),
    [MULTI_HOF_EGGS_QUIT]                              = MULTICHOICE(sMultichoiceList_HOF_Eggs_Quit),
    [MULTI_HOF_VICTORIES_QUIT]                         = MULTICHOICE(sMultichoiceList_HOF_Victories_Quit),
    [MULTI_EGGS_VICTORIES_QUIT]                        = MULTICHOICE(sMultichoiceList_Eggs_Victories_Quit),
    [MULTI_HOF_EGGS_VICTORIES_QUIT]                    = MULTICHOICE(sMultichoiceList_HOF_Eggs_Victories_Quit),
    [MULTI_ELDERQUIIZ1]                                = MULTICHOICE(MultichoiceList_ElderQuiz1),
    [MULTI_ELDERQUIIZ2]                                = MULTICHOICE(MultichoiceList_ElderQuiz2),
    [MULTI_ELDERQUIIZ3]                                = MULTICHOICE(MultichoiceList_ElderQuiz3),
    [MULTI_ELDERQUIIZ4]                                = MULTICHOICE(MultichoiceList_ElderQuiz4),
    [MULTI_ELDERQUIIZ5]                                = MULTICHOICE(MultichoiceList_ElderQuiz5),
    [MULTI_REGION_HUB]                                 = MULTICHOICE(sMultichoiceList_RegionHub),
    [MULTI_5FLOORS]                                    = MULTICHOICE(MultichoiceList_Elevator5Floors),
    [MULTI_7FLOORS]                                    = MULTICHOICE(MultichoiceList_Elevator7Floors),
    [MULTI_PRIZE_MONS]                                 = MULTICHOICE(MultichoiceList_PrizeMons),
    [MULTI_DAYS_OF_WEEK]                               = MULTICHOICE(MultichoiceList_DaysOfWeek),
    [MULTI_GOLDSILVER]                                 = MULTICHOICE(MultichoiceList_GoldSilver),
    [MULTI_KURT_BALLS]                                 = MULTICHOICE(MultichoiceList_KurtBalls),
    [MULTI_OLIVINE_HARBOR]                             = MULTICHOICE(MultichoiceList_OlivineHarbor),
    [MULTI_BNET_STARTER_STONE]                         = MULTICHOICE(MultichoiceList_BnetStarterStone),
    [MULTI_BNET_VENDOR_STONE]                          = MULTICHOICE(MultichoiceList_BnetVendorStone),
    [MULTI_BNET_VENDOR_STONE_2]                        = MULTICHOICE(MultichoiceList_BnetVendorStone2),
    [MULTI_BNET_SHARD_COLOR]                           = MULTICHOICE(MultichoiceList_BnetShardColor),
    [MULTI_BNET_SIM_MENU]                              = MULTICHOICE(MultichoiceList_BnetSimMenu),
    [MULTI_BNET_STREAK_MENU]                           = MULTICHOICE(MultichoiceList_BnetStreakMenu),
    [MULTI_BNET_TYPE_1]                                = MULTICHOICE(MultichoiceList_BnetType1),
    [MULTI_BNET_TYPE_2]                                = MULTICHOICE(MultichoiceList_BnetType2),
    [MULTI_BNET_TYPE_3]                                = MULTICHOICE(MultichoiceList_BnetType3),
    [MULTI_BNET_REGION]                                = MULTICHOICE(MultichoiceList_BnetRegion),
    [MULTI_BNET_LEADER_H1]                             = MULTICHOICE(MultichoiceList_BnetLeaderH1),
    [MULTI_BNET_LEADER_H2]                             = MULTICHOICE(MultichoiceList_BnetLeaderH2),
    [MULTI_BNET_LEADER_J1]                             = MULTICHOICE(MultichoiceList_BnetLeaderJ1),
    [MULTI_BNET_LEADER_J2]                             = MULTICHOICE(MultichoiceList_BnetLeaderJ2),
    [MULTI_BNET_LEADER_K1]                             = MULTICHOICE(MultichoiceList_BnetLeaderK1),
    [MULTI_BNET_LEADER_K2]                             = MULTICHOICE(MultichoiceList_BnetLeaderK2),
    [MULTI_REGIONAL_TEAM] = MULTICHOICE(MultichoiceList_RegionalTeam),
    [MULTI_REGIONAL_ARRIVAL] = MULTICHOICE(MultichoiceList_RegionalArrival),
    [MULTI_JOHTO_FOSSIL] = MULTICHOICE(MultichoiceList_JohtoFossil),
    [MULTI_TRAINER_SCHOOL_WHITEBOARD] = MULTICHOICE(MultichoiceList_TrainerSchoolWhiteboard),
    [MULTI_VIOLET_SCHOOL_BLACKBOARD]                   = MULTICHOICE(sMultichoiceList_VioletSchoolBlackboard),
};

const u8 *const gStdStrings[] =
{
    [STDSTRING_COOL] = gText_Cool,
    [STDSTRING_BEAUTY] = gText_Beauty,
    [STDSTRING_CUTE] = gText_Cute,
    [STDSTRING_SMART] = gText_Smart,
    [STDSTRING_TOUGH] = gText_Tough,
    [STDSTRING_NORMAL] = gText_Normal,
    [STDSTRING_SUPER] = COMPOUND_STRING("SUPER"),
    [STDSTRING_HYPER] = COMPOUND_STRING("HYPER"),
    [STDSTRING_MASTER] = COMPOUND_STRING("MASTER"),
    [STDSTRING_COOL2] = COMPOUND_STRING("COOL"),
    [STDSTRING_BEAUTY2] = COMPOUND_STRING("BEAUTY"),
    [STDSTRING_CUTE2] = COMPOUND_STRING("CUTE"),
    [STDSTRING_SMART2] = COMPOUND_STRING("SMART"),
    [STDSTRING_TOUGH2] = COMPOUND_STRING("TOUGH"),
    [STDSTRING_ITEMS] = COMPOUND_STRING("ITEMS"),
    [STDSTRING_KEYITEMS] = COMPOUND_STRING("KEY ITEMS"),
    [STDSTRING_POKEBALLS] = COMPOUND_STRING("POKé BALLS"),
    [STDSTRING_TMHMS] = COMPOUND_STRING("TMs & HMs"),
    [STDSTRING_BERRIES] = COMPOUND_STRING("BERRIES"),
    [STDSTRING_SINGLE] = COMPOUND_STRING("SINGLE"),
    [STDSTRING_DOUBLE] = COMPOUND_STRING("DOUBLE"),
    [STDSTRING_MULTI] = COMPOUND_STRING("MULTI"),
    [STDSTRING_MULTI_LINK] = COMPOUND_STRING("MULTI-LINK"),
    [STDSTRING_BATTLE_TOWER] = gText_BattleTower2,
    [STDSTRING_BATTLE_DOME] = gText_BattleDome,
    [STDSTRING_BATTLE_FACTORY] = gText_BattleFactory,
    [STDSTRING_BATTLE_PALACE] = gText_BattlePalace,
    [STDSTRING_BATTLE_ARENA] = gText_BattleArena,
    [STDSTRING_BATTLE_PIKE] = gText_BattlePike,
    [STDSTRING_BATTLE_PYRAMID] = gText_BattlePyramid,
    [STDSTRING_BOULDER_BADGE] = gText_Boulderbadge,
    [STDSTRING_CASCADE_BADGE] = gText_Cascadebadge,
    [STDSTRING_THUNDER_BADGE] = gText_Thunderbadge,
    [STDSTRING_RAINBOW_BADGE] = gText_Rainbowbadge,
    [STDSTRING_SOUL_BADGE]    = gText_Soulbadge,
    [STDSTRING_MARSH_BADGE]   = gText_Marshbadge,
    [STDSTRING_VOLCANO_BADGE] = gText_Volcanobadge,
    [STDSTRING_EARTH_BADGE]   = gText_Earthbadge,
    [STDSTRING_COINS]         = COMPOUND_STRING("COINS"),
};

static const u8 sLinkServicesMultichoiceIds[] =
{
    MULTI_CABLE_CLUB_NO_RECORD_MIX,
    MULTI_WIRELESS_NO_RECORD_BERRY,
    MULTI_CABLE_CLUB_WITH_RECORD_MIX,
    MULTI_WIRELESS_NO_BERRY,
    MULTI_WIRELESS_NO_RECORD,
    MULTI_WIRELESS_ALL_SERVICES
};

static const u8 *const sPCCreatorNames[] =
{
    [PC_CREATOR_SOMEONE] = gText_SomeonesPC,
    [PC_CREATOR_LANETTE] = gText_LanettesPC,
    [PC_CREATOR_BILL]    = gText_BillsPc,
};

static const u8 *const sPCNameStrings[] =
{
    gText_SomeonesPC,
    gText_LanettesPC,
    gText_PlayersPC,
    gText_LogOff,
};

static const u8 *const sLilycoveSSTidalDestinations[SSTIDAL_SELECTION_COUNT] =
{
    [SSTIDAL_SELECTION_SLATEPORT]       = gText_SlateportCity,
    [SSTIDAL_SELECTION_BATTLE_FRONTIER] = gText_BattleFrontier,
    [SSTIDAL_SELECTION_SOUTHERN_ISLAND] = gText_SouthernIsland,
    [SSTIDAL_SELECTION_NAVEL_ROCK]      = gText_NavelRock,
    [SSTIDAL_SELECTION_BIRTH_ISLAND]    = gText_BirthIsland,
    [SSTIDAL_SELECTION_FARAWAY_ISLAND]  = gText_FarawayIsland,
    [SSTIDAL_SELECTION_EXIT]            = gText_Exit,
};

static const u8 *const sCableClubOptions_WithRecordMix[] =
{
    CableClub_Text_TradeUsingLinkCable,
    CableClub_Text_BattleUsingLinkCable,
    CableClub_Text_RecordCornerUsingLinkCable,
    CableClub_Text_CancelSelectedItem,
};
static const u8 *const sWirelessOptionsNoBerryCrush[] =
{
    CableClub_Text_YouMayTradeHere,
    CableClub_Text_YouMayBattleHere,
    CableClub_Text_CanMixRecords,
    CableClub_Text_CancelSelectedItem,
};
static const u8 *const sWirelessOptions_NoRecordMix[] =
{
    CableClub_Text_YouMayTradeHere,
    CableClub_Text_YouMayBattleHere,
    CableClub_Text_CanMakeBerryPowder,
    CableClub_Text_CancelSelectedItem,
};
static const u8 *const sWirelessOptions_AllServices[] =
{
    CableClub_Text_YouMayTradeHere,
    CableClub_Text_YouMayBattleHere,
    CableClub_Text_CanMixRecords,
    CableClub_Text_CanMakeBerryPowder,
    CableClub_Text_CancelSelectedItem,
};
static const u8 *const sCableClubOptions_NoRecordMix[] =
{
    CableClub_Text_TradeUsingLinkCable,
    CableClub_Text_BattleUsingLinkCable,
    CableClub_Text_CancelSelectedItem,
};
static const u8 *const sWirelessOptions_NoRecordMixBerryCrush[] =
{
    CableClub_Text_YouMayTradeHere,
    CableClub_Text_YouMayBattleHere,
    CableClub_Text_CancelSelectedItem,
};

static const u8 *const sSeagallopDestStrings[] = {
    [SEAGALLOP_VERMILION_CITY] = gText_Vermilion,
    [SEAGALLOP_ONE_ISLAND]     = gText_OneIsland,
    [SEAGALLOP_TWO_ISLAND]     = gText_TwoIsland,
    [SEAGALLOP_THREE_ISLAND]   = gText_ThreeIsland,
    [SEAGALLOP_FOUR_ISLAND]    = COMPOUND_STRING("FOUR ISLAND"),
    [SEAGALLOP_FIVE_ISLAND]    = COMPOUND_STRING("FIVE ISLAND"),
    [SEAGALLOP_SIX_ISLAND]     = COMPOUND_STRING("SIX ISLAND"),
    [SEAGALLOP_SEVEN_ISLAND]   = COMPOUND_STRING("SEVEN ISLAND"),
};

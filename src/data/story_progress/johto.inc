// Resolve only Johto save-bank milestones; shared HMs are not story evidence.

STORY_OBJECTIVE(sJohtoElm,
    "johto.elm", STORY_PIN(NEW_BARK_TOWN),
    "A new journey",
    "You have arrived in Johto.",
    "Talk to Prof. Elm.",
    "New Bark Town\nPokémon Lab",
    "Elm is looking for you.");

STORY_OBJECTIVE(sJohtoStarter,
    "johto.starter", STORY_PIN(NEW_BARK_TOWN),
    "Elm's errand",
    "Elm offered you a Pokémon.",
    "Choose a partner Pokémon.",
    "New Bark Town\nPokémon Lab",
    "Check the three Poké Balls.");

STORY_OBJECTIVE(sJohtoElmDirections,
    "johto.elm-directions", STORY_PIN(NEW_BARK_TOWN),
    "Elm's errand",
    "You chose a partner Pokémon.",
    "Talk to Prof. Elm again.",
    "New Bark Town\nPokémon Lab",
    "Ask him for directions before\nyou leave the lab.");

STORY_OBJECTIVE(sJohtoMrPokemon,
    "johto.mr-pokemon", STORY_PIN(ROUTE_30),
    "Elm's errand",
    "Elm gave you directions.",
    "Visit Mr. Pokémon.",
    "Route 30\nMr. Pokémon's house",
    "Travel north from Cherrygrove.");

STORY_OBJECTIVE(sJohtoReturnElm,
    "johto.return-elm", STORY_PIN(NEW_BARK_TOWN),
    "Return to Elm",
    "You visited Mr. Pokémon.",
    "Return to Prof. Elm.",
    "New Bark Town\nPokémon Lab",
    "Bring back his discovery.");

STORY_OBJECTIVE(sJohtoFirstBalls,
    "johto.first-balls", STORY_PIN(NEW_BARK_TOWN),
    "Starting the adventure",
    "Elm has examined the Egg.",
    "Speak to Elm's aide.",
    "New Bark Town\nPokémon Lab exit",
    "Make room for his Poké Balls.");

STORY_OBJECTIVE(sJohtoMom,
    "johto.mom", STORY_PIN(NEW_BARK_TOWN),
    "Leaving home",
    "You got Poké Balls from the aide.",
    "Say goodbye to Mom.",
    "New Bark Town\nYour house, downstairs",
    "Talk to Mom before heading\nwest to Route 29.");

STORY_OBJECTIVE(sJohtoSprout,
    "johto.sprout", STORY_PIN(SPROUT_TOWER),
    "Violet City",
    "Your Johto adventure is under\nway.",
    "Climb Sprout Tower.",
    "Violet City\nSprout Tower, top floor",
    "Speak to the sages upstairs.");

STORY_OBJECTIVE(sJohtoFalkner,
    "johto.falkner", STORY_PIN(VIOLET_CITY),
    "Violet Gym",
    "Your Johto journey continues.",
    "Challenge Falkner.",
    "Violet City Gym",
    "Earn the Zephyr Badge.");

STORY_OBJECTIVE(sJohtoEgg,
    "johto.violet-egg", STORY_PIN(VIOLET_CITY),
    "Elm's delivery",
    "You earned the Zephyr Badge.",
    "Meet Elm's aide.",
    "Violet City Pokémon Center",
    "Keep a party slot for the Egg.");

STORY_OBJECTIVE(sJohtoKurt,
    "johto.kurt", STORY_PIN(AZALEA_TOWN),
    "Azalea Town",
    "You have begun your Johto\nadventure.",
    "Talk to Kurt.",
    "Azalea Town\nKurt's house",
    "Ask about the trouble in town.");

STORY_OBJECTIVE(sJohtoWell,
    "johto.well", STORY_PIN(SLOWPOKE_WELL),
    "Slowpoke Well",
    "Kurt has opened the way to\nSlowpoke Well.",
    "Help Kurt in the well.",
    "Azalea Town\nSlowpoke Well, B1F",
    "Deal with Team Rocket.");

STORY_OBJECTIVE(sJohtoKurtReturn,
    "johto.kurt-return", STORY_PIN(AZALEA_TOWN),
    "After the well",
    "Team Rocket left the well.",
    "Speak with Kurt again.",
    "Azalea Town\nKurt's house",
    "Make room for his gift.");

STORY_OBJECTIVE(sJohtoBugsy,
    "johto.bugsy", STORY_PIN(AZALEA_TOWN),
    "Azalea Gym",
    "The well incident is over.",
    "Challenge Bugsy.",
    "Azalea Town Gym",
    "Earn the Hive Badge.");

STORY_OBJECTIVE(sJohtoRival,
    "johto.azalea-rival", STORY_PIN(AZALEA_TOWN),
    "Leaving Azalea",
    "You earned the Hive Badge.",
    "Head west toward the forest.",
    "Azalea Town\nIlex Forest entrance",
    "A challenge awaits outside.");

STORY_OBJECTIVE(sJohtoIlex,
    "johto.ilex", STORY_PIN(ILEX_FOREST),
    "Ilex Forest",
    "You can continue through\nIlex Forest.",
    "Help the lost Farfetch'd.",
    "Ilex Forest\nNear the charcoal apprentice",
    "Guide it back to its trainer.");

STORY_OBJECTIVE(sJohtoIlexCut,
    "johto.ilex-cut", STORY_PIN(ILEX_FOREST),
    "Ilex Forest",
    "Farfetch'd returned safely.",
    "Speak to the charcoal master.",
    "Ilex Forest\nSouth of the cuttable tree",
    "Make room for his Cut HM.");

STORY_OBJECTIVE(sJohtoWhitney,
    "johto.whitney", STORY_PIN(GOLDENROD_CITY),
    "Goldenrod Gym",
    "You can travel to Goldenrod.",
    "Challenge Whitney.",
    "Goldenrod City Gym",
    "Earn the Plain Badge.");

STORY_OBJECTIVE(sJohtoWhitneyBadge,
    "johto.whitney-badge", STORY_PIN(GOLDENROD_CITY),
    "Goldenrod Gym",
    "You defeated Whitney.",
    "Talk to the nearby trainer.\nThen speak to Whitney again.",
    "Goldenrod City Gym",
    "Whitney still owes your badge.");

STORY_OBJECTIVE(sJohtoBottle,
    "johto.squirtbottle", STORY_PIN(GOLDENROD_CITY),
    "The tree on Route 36",
    "You earned the Plain Badge.",
    "Ask for the Squirtbottle.",
    "Goldenrod City\nFlower Shop, northeast of Gym",
    "Make room for the bottle.");

STORY_OBJECTIVE(sJohtoSudo,
    "johto.sudowoodo", STORY_PIN(ROUTE_36),
    "The tree on Route 36",
    "You received the Squirtbottle.",
    "Use the bottle on the tree.",
    "Route 36\nThe tree blocking the road",
    "Face the Pokémon to clear it.");

STORY_OBJECTIVE(sJohtoBurned,
    "johto.burned-tower", STORY_PIN(BURNED_TOWER),
    "Ecruteak City",
    "Your Johto journey continues.",
    "Explore the Burned Tower.",
    "Ecruteak City\nBurned Tower, then basement",
    "Morty is still at the tower.");

STORY_OBJECTIVE(sJohtoMorty,
    "johto.morty", STORY_PIN(ECRUTEAK_CITY),
    "Ecruteak Gym",
    "You explored the Burned Tower.",
    "Challenge Morty.",
    "Ecruteak City Gym",
    "Earn the Fog Badge.");

STORY_OBJECTIVE(sJohtoTheater,
    "johto.theater", STORY_PIN(ECRUTEAK_CITY),
    "Crossing the sea",
    "You earned the Fog Badge.",
    "Help the Kimono Girl.",
    "Ecruteak City\nDance Theater",
    "Talk to her and the intruder.");

STORY_OBJECTIVE(sJohtoSurf,
    "johto.surf", STORY_PIN(ECRUTEAK_CITY),
    "Crossing the sea",
    "You helped at the theater.",
    "Speak to the man with Surf.",
    "Ecruteak City\nDance Theater",
    "Make room for his HM.");

STORY_OBJECTIVE(sJohtoChuck,
    "johto.chuck", STORY_PIN(CIANWOOD_CITY),
    "Cianwood Gym",
    "You earned the Fog Badge.",
    "Challenge Chuck.",
    "Cianwood City Gym\nAcross the sea from Olivine",
    "Use Surf to reach Cianwood.");

STORY_OBJECTIVE(sJohtoLighthouse,
    "johto.lighthouse", STORY_PIN(OLIVINE_LIGHTHOUSE),
    "Olivine Lighthouse",
    "You can visit Olivine City.",
    "Find Jasmine upstairs.",
    "Olivine City\nLighthouse, top floor",
    "The Gym Leader is away.");

STORY_OBJECTIVE(sJohtoMedicine,
    "johto.medicine", STORY_PIN(CIANWOOD_CITY),
    "Medicine for the lighthouse",
    "Jasmine needs medicine for\nthe Lighthouse Pokémon.",
    "Get medicine from the shop.",
    "Cianwood City\nPharmacy",
    "Use Surf; make room and retry.");

STORY_OBJECTIVE(sJohtoDeliver,
    "johto.deliver-medicine", STORY_PIN(OLIVINE_LIGHTHOUSE),
    "Medicine for the lighthouse",
    "You have the requested\nSecretPotion.",
    "Bring the medicine to Jasmine.",
    "Olivine City\nLighthouse, top floor",
    "Give it to her to help Amphy.");

STORY_OBJECTIVE(sJohtoJasmine,
    "johto.jasmine", STORY_PIN(OLIVINE_CITY),
    "Olivine Gym",
    "Amphy has been healed.",
    "Challenge Jasmine.",
    "Olivine City Gym",
    "Earn the Mineral Badge.");

STORY_OBJECTIVE(sJohtoRage,
    "johto.rage", STORY_PIN(LAKE_OF_RAGE),
    "Lake of Rage",
    "Your Johto journey continues.",
    "Investigate the red Gyarados.",
    "Lake of Rage\nNorth of Mahogany Town",
    "Use Surf; keep your bag clear.");

STORY_OBJECTIVE(sJohtoLance,
    "johto.lance", STORY_PIN(LAKE_OF_RAGE),
    "Lake of Rage",
    "You dealt with the red\nGyarados.",
    "Talk to Lance by the lake.",
    "Lake of Rage\nSouthern shore",
    "Accept his request for help.");

STORY_OBJECTIVE(sJohtoShop,
    "johto.shop", STORY_PIN(MAHOGANY_TOWN),
    "Mahogany investigation",
    "You agreed to help Lance.",
    "Enter the souvenir shop.",
    "Mahogany Town\nShop at the center of town",
    "Meet Lance inside.");

STORY_OBJECTIVE(sJohtoHideout,
    "johto.hideout", STORY_PIN(MAHOGANY_TOWN),
    "Inside the hideout",
    "Lance revealed the hideout.",
    "Explore the rooms with Lance.",
    "Mahogany Town\nRocket Hideout, B2F and B3F",
    "Follow Lance's instructions.\nCheck the rooms on each floor.");

STORY_OBJECTIVE(sJohtoGenerator,
    "johto.generator", STORY_PIN(MAHOGANY_TOWN),
    "Stop the radio signal",
    "You reached the generator\nwith Lance.",
    "Deal with the three Pokémon.\nThey are on your side of\nthe room.",
    "Rocket Hideout, B2F\nGenerator room",
    "Do not flee the encounters.");

STORY_OBJECTIVE(sJohtoWhirlpool,
    "johto.whirlpool", STORY_PIN(MAHOGANY_TOWN),
    "After the generator",
    "Your three encounters ended.",
    "Finish speaking with Lance.",
    "Rocket Hideout, B2F\nGenerator room",
    "Make room for Whirlpool.");

STORY_OBJECTIVE(sJohtoPryce,
    "johto.pryce", STORY_PIN(MAHOGANY_TOWN),
    "Mahogany Gym",
    "The hideout signal is stopped.",
    "Challenge Pryce.",
    "Mahogany Town Gym",
    "Earn the Glacier Badge.");

STORY_OBJECTIVE(sJohtoRadioCall,
    "johto.radio-call", STORY_PIN(MAHOGANY_TOWN),
    "After Mahogany Gym",
    "You earned the Glacier Badge.",
    "Step outside in Mahogany.",
    "Mahogany Town",
    "A call will guide your next\nstep.");

STORY_OBJECTIVE(sJohtoRadio,
    "johto.radio", STORY_PIN(GOLDENROD_CITY),
    "Trouble at the Radio Tower",
    "Elm called about Goldenrod.",
    "Investigate the Director.\nClaim the Basement Key.",
    "Goldenrod City\nRadio Tower, fifth floor",
    "Make room and retry the gift.");

STORY_OBJECTIVE(sJohtoUnderground,
    "johto.underground", STORY_PIN(GOLDENROD_CITY),
    "The missing Director",
    "You obtained the local\nBasement Key.",
    "Open the Underground door.\nSearch the basement.",
    "Goldenrod City\nUnderground, northern door",
    "Use the key and the switches.");

STORY_OBJECTIVE(sJohtoRadioRescue,
    "johto.radio-rescue", STORY_PIN(GOLDENROD_CITY),
    "The missing Director",
    "You faced your rival in\nthe Underground.",
    "Find the Director.\nUse his key at the\nRadio Tower.",
    "Underground Storage\nThen Radio Tower, third floor",
    "Make room for the Card Key.\nContinue up the tower.");

STORY_OBJECTIVE(sJohtoRadioDirector,
    "johto.radio-director", STORY_PIN(GOLDENROD_CITY),
    "After the Radio Tower",
    "Team Rocket left the tower.",
    "Speak to the Director.",
    "Goldenrod City\nRadio Tower, fifth floor office",
    "Make room for his gift.");

STORY_OBJECTIVE(sJohtoClair,
    "johto.clair", STORY_PIN(BLACKTHORN_CITY),
    "Blackthorn Gym",
    "Your Johto journey continues.",
    "Travel through Ice Path.\nThen challenge Clair.",
    "Blackthorn City Gym",
    "You need the Storm, Mineral\nand Glacier Badges.");

STORY_OBJECTIVE(sJohtoDen,
    "johto.den", STORY_PIN(DRAGONS_DEN),
    "Clair's challenge",
    "You defeated Clair.",
    "Take the Elder's test.",
    "Dragon's Den\nShrine behind Blackthorn Gym",
    "Use Surf and Whirlpool\nto reach the shrine.");

STORY_OBJECTIVE(sJohtoDenExit,
    "johto.den-exit", STORY_PIN(DRAGONS_DEN),
    "After the Elder's test",
    "You earned the Rising Badge.",
    "Leave the shrine.\nSpeak to Clair in the cavern.",
    "Dragon's Den\nCavern exit",
    "Make room for her TM.");

STORY_OBJECTIVE(sJohtoElmCall,
    "johto.elm-call", STORY_PIN(BLACKTHORN_CITY),
    "Return to New Bark",
    "Clair's challenge is complete.",
    "Step outside in Blackthorn.",
    "Blackthorn City",
    "Listen for Elm's call.");

STORY_OBJECTIVE(sJohtoElmGift,
    "johto.elm-gift", STORY_PIN(NEW_BARK_TOWN),
    "Elm's invitation",
    "Elm asked you to visit.",
    "Speak to Prof. Elm.",
    "New Bark Town\nPokémon Lab",
    "Make room for his gift.");

STORY_OBJECTIVE(sJohtoKimono,
    "johto.kimono", STORY_PIN(ECRUTEAK_CITY),
    "The Kimono Girls' invitation",
    "Elm sent you to the theater.",
    "Meet the Kimono Girls.",
    "Ecruteak City\nDance Theater",
    "Prepare for their battles.");

STORY_OBJECTIVE(sJohtoWhirl,
    "johto.whirl-islands", STORY_PIN(WHIRL_ISLANDS),
    "The Kimono Girls' lead",
    "The Kimono Girls went to\nthe Whirl Islands.",
    "Follow them to the chamber.",
    "Whirl Islands\nDeepest chamber",
    "Bring Surf, Whirlpool and\nFlash to explore the caves.");

STORY_OBJECTIVE(sJohtoTin,
    "johto.tin-tower", STORY_PIN(TIN_TOWER),
    "The Kimono Girls' lead",
    "The Kimono Girls went to\nTin Tower.",
    "Follow them to the roof.",
    "Ecruteak City\nTin Tower roof",
    "Climb the tower.");

STORY_OBJECTIVE(sJohtoLeague,
    "johto.league", STORY_PIN(ROUTE_27),
    "The Pokémon League",
    "You earned all eight badges.",
    "Cross Tohjo Falls.\nTake Victory Road to the\nLeague.",
    "East of New Bark Town\nRoutes 27 and 26",
    "Use Surf and Waterfall.\nPrepare your team for battle.");

STORY_OBJECTIVE(sJohtoVictoryRoad,
    "johto.victory-road", STORY_PIN(JOHTO_VICTORY_ROAD),
    "The Pokémon League",
    "You passed the badge check.",
    "Cross Victory Road.\nHead for Indigo Plateau.",
    "Victory Road\nNorth of Route 26",
    "Use Strength, Rock Smash,\nSurf and Waterfall.");

STORY_OBJECTIVE(sJohtoLeagueNext,
    "johto.league-next", STORY_PIN(JOHTO_INDIGO_PLATEAU),
    "The Pokémon League",
    "Your League challenge is\nunder way.",
    "Continue to the next room.",
    "Johto Pokémon League\nBeyond your last opponent",
    "Heal before the next battle.");

STORY_OBJECTIVE(sJohtoHall,
    "johto.hall-of-fame", STORY_PIN(JOHTO_INDIGO_PLATEAU),
    "League victory",
    "You defeated the Champion.",
    "Follow Lance onward.",
    "Johto Pokémon League\nHall of Fame",
    "Complete your registration.");

STORY_OBJECTIVE(sJohtoTicket,
    "johto.ss-ticket", STORY_PIN(NEW_BARK_TOWN),
    "After becoming Champion",
    "You are Johto's Champion.",
    "Visit Prof. Elm for a ticket.",
    "New Bark Town\nPokémon Lab",
    "Step into town for his call;\nmake room for his gift.");

STORY_OBJECTIVE(sJohtoPostgame,
    "johto.postgame", STORY_NO_PIN(FREE_ROAM),
    "Explore after the League",
    "You are Johto's Champion.",
    "Visit the port or explore.\nThere is more of Johto to see.",
    "Olivine City\nPort",
    "Your S.S. Ticket opens\na new travel option.");

STORY_OBJECTIVE(sJohtoGsKurt,
    "johto.gs-kurt", STORY_PIN(AZALEA_TOWN),
    "Kurt's unusual ball",
    "Kurt examined the GS Ball.",
    "Step outside and talk to Kurt.",
    "Azalea Town\nOutside Kurt's house",
    "Make room for the GS Ball.");

STORY_OBJECTIVE(sJohtoGsShrine,
    "johto.gs-shrine", STORY_PIN(ILEX_FOREST),
    "Kurt's forest lead",
    "Kurt asked you to investigate\nIlex Forest.",
    "Examine the forest shrine.",
    "Ilex Forest\nShrine beyond the Cut tree",
    "Follow Kurt's instructions.");

STORY_OBJECTIVE(sJohtoCelebiRetry,
    "johto.celebi-retry", STORY_PIN(ILEX_FOREST),
    "A forest encounter",
    "You investigated the shrine.",
    "Look for Celebi again.",
    "Ilex Forest\nNear the shrine",
    "It returns now that you are\nJohto's Champion.");

STORY_OBJECTIVE(sJohtoLeagueCheck, "johto.league-check", STORY_NO_PIN(MULTIPLE),
    "Preparing for the League",
    "You earned all eight badges.",
    "Check in with Elm.\nVisit Ecruteak's Dance\nTheater.",
    "New Bark Town Pokémon Lab\nEcruteak City Dance Theater",
    "The League gate needs the\ntheater's story completed.");

STORY_OBJECTIVE(sJohtoLeagueEntry, "johto.league-entry", STORY_PIN(JOHTO_INDIGO_PLATEAU),
    "The Pokémon League",
    "You reached Indigo Plateau.",
    "Challenge the Elite Four.\nPrepare your team first.",
    "Johto Indigo Plateau\nPokémon League entrance",
    "Heal your team before entry.");

STORY_OBJECTIVE(sJohtoCelebiLater, "johto.celebi-later", STORY_NO_PIN(WAITING),
    "The forest encounter",
    "You investigated the shrine.",
    "Continue your Johto journey.",
    "Ilex Forest\nNear the shrine",
    "Celebi returns after you\nbecome Johto's Champion.");

STORY_OBJECTIVE(sJohtoVioletGift, "johto.violet-gift", STORY_PIN(VIOLET_CITY),
    "Elm's delivery",
    "You received the Togepi Egg.",
    "Speak to Elm's aide again.",
    "Violet City Pokémon Center",
    "Make room for his Exp. Share.");

STORY_OBJECTIVE(sJohtoHideoutPasswords, "johto.hideout-passwords", STORY_PIN(MAHOGANY_TOWN),
    "The boss' quarters",
    "Lance explained the room's\ntwo-password lock.",
    "Learn both passwords.",
    "Rocket Hideout, B3F\nRooms near the locked door",
    "Talk to defeated Rockets.");

STORY_OBJECTIVE(sJohtoHideoutDoor, "johto.hideout-door", STORY_PIN(MAHOGANY_TOWN),
    "The boss' quarters",
    "You learned both passwords.",
    "Speak to the man inside.",
    "Rocket Hideout, B3F\nNorth room",
    "If the door is locked,\nuse both passwords.");

STORY_OBJECTIVE(sJohtoHideoutMurkrow, "johto.hideout-murkrow", STORY_PIN(MAHOGANY_TOWN),
    "The voice-locked door",
    "Murkrow knows the password.",
    "Follow Murkrow upstairs.",
    "Rocket Hideout, B3F and B2F",
    "Let it lead you to the door.");

STORY_OBJECTIVE(sJohtoHideoutRoom, "johto.hideout-room", STORY_PIN(MAHOGANY_TOWN),
    "The unlocked hideout room",
    "Murkrow opened the door.",
    "Enter the room with Lance.",
    "Rocket Hideout, B2F\nThrough the unlocked gate",
    "Prepare your team for battle.");

// Ilex Forest's Cut tree and Route 36's Sudowoodo wall Goldenrod off from Azalea. The Cut gift
// with Bugsy's badge (Cut works from the Hive Badge), or any badge from Whitney's on, proves the
// player is past that wall. The gift alone does not: the charcoal master can give it before Bugsy.
bool32 StoryProgress_JohtoPastIlex(void)
{
    return F(FLAG_JOHTO_CHAMPION)
        || ((V(VAR_ILEX_FOREST_FARFETCHD) >= 3 || V(VAR_AZALEA_TOWN_STATE) >= 7) && B(REGION_JOHTO, 1))
        || V(VAR_GOLDENROD_CITY_STATE) >= 3
        || B(REGION_JOHTO, 2) || B(REGION_JOHTO, 3)
        || B(REGION_JOHTO, 4) || B(REGION_JOHTO, 5)
        || B(REGION_JOHTO, 6) || B(REGION_JOHTO, 7);
}

static const struct StoryObjective *ResolveJohto(void)
{
    u16 lab = V(VAR_NEWBARKTOWN_LABSTATE);
    u16 azalea = V(VAR_AZALEA_TOWN_STATE);
    u16 farfetchd = V(VAR_ILEX_FOREST_FARFETCHD);
    u16 goldenrod = V(VAR_GOLDENROD_CITY_STATE);
    u16 mahogany = V(VAR_MAHOGANY_TOWN_STATE);
    u16 olivine = V(VAR_OLIVINE_CITY_STATE);
    u16 theater = V(VAR_ECRUTEAK_CITY_THEATER);
    u16 blackthorn = V(VAR_BLACKTHORN_CITY_STATE);
    u8 i;
    bool32 anyBadge = FALSE;
    bool32 laterBadge = FALSE;
    bool32 allBadges = TRUE;
    bool32 pastViolet;
    bool32 pastIlex;
    bool32 pastOpening;

    // Champion is regional. Generic GAME_CLEAR and held tickets are ignored.
    if (F(FLAG_JOHTO_CHAMPION))
        return lab < 11 ? &sJohtoTicket : &sJohtoPostgame;

    for (i = 0; i < 8; i++)
    {
        if (B(REGION_JOHTO, i))
        {
            anyBadge = TRUE;
            if (i > 0)
                laterBadge = TRUE;
        }
        else
            allBadges = FALSE;
    }

    // Explicit late scenes remain useful on migrated saves with stale early vars.
    // All eight actual badge bits do not require reconstructing old cutscenes.
    if (allBadges)
    {
        if (V(VAR_LEAGUE_STATE) >= 6)
            return &sJohtoHall;
        if (V(VAR_LEAGUE_STATE) >= 2)
            return &sJohtoLeagueNext;
        if (V(VAR_LEAGUE_STATE) == 1)
            return &sJohtoLeagueEntry;
        // The theater writes lab state 9 before its state-7 departure, but an
        // older/stale invitation must not rewind the stronger local scene.
        if (theater >= 8)
        {
            // The outdoor map records arrival before the Center starts the League scene.
            if (F(FLAG_VISITED_INDIGO_PLATEAU))
                return &sJohtoLeagueEntry;
            if (V(VAR_ROUTE27_STATE) == 2)
                return &sJohtoVictoryRoad;
            return &sJohtoLeague;
        }
        if (theater == 7)
        {
            if (V(VAR_COMPLETED_LUGIA) == 2)
                return &sJohtoWhirl;
            if (V(VAR_COMPLETED_HO_OH) == 2)
                return &sJohtoTin;
            return &sJohtoLeagueCheck;
        }
        if (theater >= 4 && theater <= 6)
            return &sJohtoKimono;
        if (blackthorn == 3)
            return &sJohtoDenExit;
        if (blackthorn == 4)
            return &sJohtoElmCall;
        if (lab == 7)
            return &sJohtoElmGift;
        if (lab == 8)
            return &sJohtoKimono;
        // ReceptionGate requires the theater's final scene, in addition to
        // all badges. Badge possession alone cannot complete this prerequisite.
        return &sJohtoLeagueCheck;
    }

    pastViolet = laterBadge || azalea >= 3 || farfetchd >= 3
        || goldenrod >= 3 || theater >= 3 || olivine >= 3
        || mahogany >= 2 || blackthorn >= 2;
    pastOpening = anyBadge || pastViolet || V(VAR_VIOLET_CITY_STATE) >= 5
        || V(VAR_SPROUT_TOWER) >= 1 || F(FLAG_JOHTO_ADVENTURE_STARTED);
    if (!pastOpening && lab < 5)
    {
        if (lab == 4 || V(VAR_CHERRYGROVE_CITY_STATE) >= 2)
            return &sJohtoReturnElm;
        if (lab >= 2)
            return &sJohtoMrPokemon;
        // Taking a ball leaves the exit blocked until Elm gives directions.
        if (F(FLAG_JOHTO_STARTER_CHOSEN))
            return &sJohtoElmDirections;
        return lab == 1 ? &sJohtoStarter : &sJohtoElm;
    }
    if (!anyBadge && !pastViolet && lab == 5)
        return &sJohtoFirstBalls;
    // New Bark's west exit stays closed until Mom advances town state 4 to 5.
    if (!anyBadge && !pastViolet && lab == 6 && V(VAR_NEWBARK_TOWN_STATE) == 4)
        return &sJohtoMom;

    // Route 32 checks Silver's tower scene, Falkner and the aide's Egg.
    // FLASH is shared with Hoenn and is neither the scene nor a travel gate.
    if (!pastViolet && V(VAR_SPROUT_TOWER) == 0 && !F(FLAG_HIDE_SPROUT_TOWER_SILVER))
        return &sJohtoSprout;
    if (!B(REGION_JOHTO, 0))
        return &sJohtoFalkner;
    if (!pastViolet && V(VAR_VIOLET_CITY_STATE) < 5)
    {
        if (!F(FLAG_RECEIVED_TOGEPI_EGG))
            return &sJohtoEgg;
        // The Egg flag is set before the aide's bag-checked second gift. His
        // local departure flag is the successful tail, not held EXP SHARE.
        if (V(VAR_VIOLET_CITY_STATE) >= 4 && !F(FLAG_HIDE_VIOLET_CITY_AIDE))
            return &sJohtoVioletGift;
    }

    pastIlex = StoryProgress_JohtoPastIlex();
    if (!B(REGION_JOHTO, 1) && !pastIlex && azalea < 4)
    {
        if (azalea == 3)
            return &sJohtoKurtReturn;
        // Kurt's north-facing exit sets this flag but omits state 2.
        if (azalea == 2 || F(FLAG_HIDE_AZALEA_TOWN_WELL_ROCKET))
            return &sJohtoWell;
        return &sJohtoKurt;
    }
    if (!B(REGION_JOHTO, 1))
        return &sJohtoBugsy;
    if (!pastIlex)
    {
        if (azalea == 5)
            return &sJohtoRival;
        return farfetchd == 2 ? &sJohtoIlexCut : &sJohtoIlex;
    }
    if (!B(REGION_JOHTO, 2))
        return goldenrod == 3 || goldenrod == 4 ? &sJohtoWhitneyBadge : &sJohtoWhitney;

    if (!B(REGION_JOHTO, 3))
    {
        if (!F(FLAG_HIDE_SUDOWOODO) && theater < 3 && olivine < 3 && mahogany < 2
            && !B(REGION_JOHTO, 4) && !B(REGION_JOHTO, 5) && !B(REGION_JOHTO, 6))
            return F(FLAG_RECEIVED_SQUIRTBOTTLE) && I(ITEM_SQUIRT_BOTTLE)
                ? &sJohtoSudo : &sJohtoBottle;
        if (!F(FLAG_RELEASED_BEASTS))
            return &sJohtoBurned;
        return &sJohtoMorty;
    }

    // Follow an already active eastern route even if Chuck/Jasmine are pending.
    // The Radio Tower is triggered by Pryce, not by a total badge count.
    if (goldenrod >= 6 && goldenrod < 11)
    {
        if (goldenrod == 6)
            return &sJohtoRadio;
        if (goldenrod <= 8)
            return &sJohtoUnderground;
        // The Director's Card Key has no local receipt flag. Possession of the
        // Kanto key cannot establish his rescue: show both actionable steps.
        return goldenrod == 9 ? &sJohtoRadioRescue : &sJohtoRadioDirector;
    }
    if (mahogany >= 2 && mahogany < 14)
    {
        if (mahogany <= 3)
            return &sJohtoLance;
        if (mahogany == 4)
            return &sJohtoShop;
        if (mahogany < 7)
            return &sJohtoHideout;
        if (mahogany < 9)
            return V(VAR_ROCKET_PASSWORD) == 2 ? &sJohtoHideoutDoor : &sJohtoHideoutPasswords;
        if (mahogany < 12)
            return &sJohtoHideoutMurkrow;
        if (mahogany == 12)
            return &sJohtoHideoutRoom;
        return V(VAR_ELECTRODES_FAINTED) >= 3 ? &sJohtoWhirlpool : &sJohtoGenerator;
    }
    // Pharmacists set state 4 even when giveitem fails. Medicine possession is
    // only a prerequisite under a known local scene, never proof of healing.
    if (olivine >= 3 && olivine < 5 && !F(FLAG_AMPHAROS_HEALED)
        && !B(REGION_JOHTO, 5))
        return I(ITEM_SECRET_POTION) ? &sJohtoDeliver : &sJohtoMedicine;

    if (theater < 3 && !B(REGION_JOHTO, 4) && !B(REGION_JOHTO, 5) && mahogany < 14)
        return theater == 2 ? &sJohtoSurf : &sJohtoTheater;
    if (!B(REGION_JOHTO, 4))
        return &sJohtoChuck;
    if (!B(REGION_JOHTO, 5))
    {
        if (olivine < 5 && !F(FLAG_AMPHAROS_HEALED))
            return &sJohtoLighthouse;
        return &sJohtoJasmine;
    }
    if (mahogany < 14 && goldenrod < 11)
        return &sJohtoRage;
    if (!B(REGION_JOHTO, 6))
        return &sJohtoPryce;
    if (goldenrod < 11 && mahogany < 17)
        return &sJohtoRadioCall;
    if (blackthorn == 2)
        return &sJohtoDen;
    return &sJohtoClair;
}

static const struct StoryObjective *ResolveJohtoOptional(void)
{
    u16 azalea = V(VAR_AZALEA_TOWN_STATE);
    u16 legend = V(VAR_LUGIA_OR_HOOH);

    // The Radio Tower scene ends even if the Bag had no room for the Director's Wing.
    // He keeps offering it from his office.
    if (V(VAR_GOLDENROD_CITY_STATE) >= 11
        && ((legend == 1 && !I(ITEM_SILVER_WING)) || (legend == 2 && !I(ITEM_RAINBOW_WING))))
        return &sJohtoRadioDirector;
    if (F(FLAG_CAUGHT_CELEBI))
        return NULL;
    // Item locations/hide flags and GS Ball ownership do not prove the chain
    // started. Kurt's accepted handoff is the first unambiguous saved scene.
    if (azalea == 8)
        return &sJohtoGsKurt;
    if (azalea == 9)
        return &sJohtoGsShrine;
    // The encounter advances to 10 even after a failed catch. The retry object
    // is explicitly hidden until this region's Champion flag is set.
    if (azalea >= 10)
        return F(FLAG_JOHTO_CHAMPION) ? &sJohtoCelebiRetry : &sJohtoCelebiLater;
    return NULL;
}

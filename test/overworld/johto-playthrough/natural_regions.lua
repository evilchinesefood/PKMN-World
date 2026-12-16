-- Per-region data for natural.lua: gym beats with the plan's ace levels and grind allowances,
-- catch beats for the team of three, and done-predicate replacements for beats written around
-- the debug pair.
return {
  johto = {
    -- Route 28 is on the far side of the reset B1F puzzle. Stay by the exit.
    leagueTraining = {
      JohtoIndigoPlateau_PokemonCenter = 'JohtoVictoryRoad_1F',
      JohtoIndigoPlateau = 'JohtoVictoryRoad_1F',
    },
    grindCaves = { JohtoVictoryRoad_1F = true },
    -- The rival blocks the road east to Route 29. Train north of Cherrygrove.
    -- Training west of Ice Path strands the runner behind the ice puzzle.
    grindMap = {
      rival_and_police = 'Route30',
      clair = 'Route45', dragons_den = 'Route45', den_exit = 'Route45', elm_master_ball = 'Route45',
    },
    -- Even at full HP, register locally. A loss can send us to Violet, leaving
    -- us at low-level encounters or on the wrong side of Ice Path.
    registerCenter = { burned_tower = true, clair = true },
    -- After the rival, head for Elm's lab without visiting Mr. Pokémon again.
    -- Amphy is healed. A trip to the Gym can start downstairs or at the nurse.
    -- Elm calls on the way out of Pryce's Gym. After healing, head into town
    -- from the Center without trying to cross the ice back to Pryce.
    -- Head straight to Dragon's Den after losing on the way to the shrine.
    -- On den_exit, retrace the route through the cave to trigger Clair's scene.
    -- Return straight to the theater after a loss instead of visiting Elm again.
    startAnywhere = { 'rival_and_police', 'jasmine', 'hideout_electrodes', 'elm_radio_call', 'dragons_den', 'kimono_dances' },
    gyms = {
      { beat = 'falkner', ace = 11, limit = 1000 }, { beat = 'bugsy', ace = 16, limit = 1000 },
      { beat = 'whitney', ace = 21, limit = 1000 }, { beat = 'morty', ace = 25, limit = 1000 },
      { beat = 'chuck', ace = 31, limit = 1000 }, { beat = 'jasmine', ace = 36, limit = 1000 },
      { beat = 'pryce', ace = 38, limit = 1000 }, { beat = 'clair', ace = 45, limit = 1000 },
      { beat = 'league_entry', ace = 56, limit = 2000 },
    },
    exclude = { 'SPECIES_TOGEPI', 'SPECIES_TOGETIC', 'SPECIES_TOGEKISS' },
    -- Once past the badge check, use the Bag until the League lobby.
    -- The Elite Four doors then seal behind us.
    noDetour = { 'ReceptionGate', 'VictoryRoad', 'JohtoPokemonLeague_' },
    -- The lobby clerk sells Full Restores and Revives. The next standalone
    -- Mart is back across the reset Victory Road puzzle.
    shopMaps = { 'JohtoIndigoPlateau_PokemonCenter' },
    catches = {
      { after = 'mom_farewell', map = 'Route31', species = 'SPECIES_MAREEP', budget = 500 },
      { after = 'route32_gate', map = 'Route32', species = 'SPECIES_WOOPER', budget = 400 },
    },
    done = {
      starter = function(F, N, C) return function() return N.flag(C.FLAG_JOHTO_STARTER_CHOSEN) and N.partyCount() == 1 end end,
    },
  },
  -- Run with PW_STARTER=1 (Squirtle, the Surf carrier); catch_cut_user adds the Cut carrier.
  kanto = {
    gyms = {
      { beat = 'brock', ace = 14, limit = 1000 }, { beat = 'misty', ace = 21, limit = 1000 },
      { beat = 'surge', ace = 24, limit = 1000 }, { beat = 'erika', ace = 29, limit = 1000 },
      { beat = 'koga', ace = 43, limit = 2000 }, { beat = 'sabrina', ace = 43, limit = 1000 },
      { beat = 'blaine', ace = 47, limit = 1000 }, { beat = 'giovanni', ace = 50, limit = 1000 },
      { beat = 'to_league', ace = 63, limit = 2000 },
    },
    noDetour = { 'VictoryRoad' },
    leagueTraining = {
      IndigoPlateau_PokemonCenter_1F_Frlg = 'VictoryRoad_2F_Frlg',
      IndigoPlateau_Exterior_Frlg = 'VictoryRoad_2F_Frlg',
    },
    grindCaves = { VictoryRoad_2F_Frlg = true },
    -- Route 24's grass is past the rival who just beat us. Use the patch west of town.
    grindMap = { bill = 'Route4_Frlg' },
    -- After the Gold Teeth, go straight to the Gym. Do not buy another Safari entry.
    startAnywhere = { 'koga' },
    -- Kanto's Victory Road spans four beats with no Center inside; it once entered at half HP.
    provision = { 'to_victory_road' },
    -- The Plateau lobby's Mart sells Full Restore and Revive, and nothing heals between League rooms.
    shopMaps = { 'IndigoPlateau_PokemonCenter_1F_Frlg' },
    catches = {
      { after = 'brock', map = 'MtMoon_1F_Frlg', species = 'SPECIES_GEODUDE', budget = 600, cave = true },
    },
    done = {
      catch_cut_user = function(F, N, C) return function() return N.partyCount() == 2 end end,
    },
  },
  hoenn = {
    gyms = {
      { beat = 'roxanne', ace = 15, limit = 1000 }, { beat = 'brawly', ace = 19, limit = 1000 },
      { beat = 'wattson', ace = 24, limit = 1000 }, { beat = 'flannery', ace = 29, limit = 1000 },
      { beat = 'norman', ace = 31, limit = 1000 }, { beat = 'winona', ace = 33, limit = 1000 },
      { beat = 'tate_liza', ace = 42, limit = 2000 }, { beat = 'juan', ace = 46, limit = 1000 },
      { beat = 'league_gate', ace = 58, limit = 2000 },
    },
    soloPotions = 3, -- Oldale also sells the Balls needed on Route 101.
    catches = {
      { after = 'pokedex', map = 'Route101', species = 'SPECIES_MUDKIP', budget = 500 },
      { after = 'route110', map = 'Route110', species = 'SPECIES_ELECTRIKE', budget = 400 },
    },
    -- Mainland grass is across the sea. Train on the water in each Gym's
    -- own city and register at the local nurse once Wallace opens Sootopolis.
    -- A full party can reach Brawly without visiting the island nurse.
    -- A loss would then leave the walking planner across the sea in Rustboro.
    registerCenter = { brawly = true, juan = true },
    surfTraining = { MossdeepCity = true, SootopolisCity = true },
    -- Dewford has no grass. Train in Granite Cave, or in Victory Road from the League.
    grindMap = { brawly = 'GraniteCave_1F', flannery = 'FieryPath', tate_liza = 'MossdeepCity', juan = 'SootopolisCity',
      -- Train on the entrance side of the puzzle. The mainland grass is across the sea.
      seafloor_room3 = 'SeafloorCavern_Room1', kyogre_awakens = 'SeafloorCavern_Room1' },
    -- The south Center and the League each have a nearby entrance to 1F.
    leagueTraining = {
      EverGrandeCity_PokemonCenter_1F = 'VictoryRoad_1F',
      EverGrandeCity_PokemonLeague_1F = 'VictoryRoad_1F',
    },
    -- Only the League side of Ever Grande has a counter for supplies.
    shopMaps = { 'EverGrandeCity_PokemonLeague_1F' },
    grindCaves = { SeafloorCavern_Room1 = true, GraniteCave_1F = true, FieryPath = true, VictoryRoad_1F = true },
    exclude = { 'SPECIES_CASTFORM', 'SPECIES_WYNAUT', 'SPECIES_WOBBUFFET' },
    -- Leave Magma Hideout via the scripted Strength pushes and Mossdeep Gym via
    -- the exit pad before looking for a Center. The travel planner cannot do either.
    noDetour = { 'Sootopolis', 'SeafloorCavern', 'CaveOfOrigin', 'SkyPillar', 'VictoryRoad', 'MossdeepCity_Gym', 'MagmaHideout' },
    -- Beats that open with their own travel, so a Center trip need not walk back to the last tile.
    -- After receiving Castform or the Magma Emblem, a loss need not send us back up
    -- the Weather Institute stairs or Mt. Pyre. Head to Route 119 or the cable car.
    -- Once Groudon awakens, losing on the way out of Magma Hideout leaves us
    -- free to go straight to Stern. The hideout itself still needs the cable car.
    startAnywhere = { 'brawly', 'sail_slateport', 'jagged_pass', 'flannery', 'go_goggles',
      'route119_rival', 'jagged_pass_open', 'slateport_harbor', 'tate_liza', 'juan', 'victory_road' },
    done = {},
  },
}

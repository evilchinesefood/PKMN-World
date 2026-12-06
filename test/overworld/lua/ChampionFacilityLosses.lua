-- A Battle Frontier challenge LOST in every facility the shared champion_facility.lua driver
-- plays, fought as a League champion: the Battle Tower in doubles and with a fainted lead, the
-- Dome, the Palace, the Arena and the Factory in singles and doubles. Each loss must move no money
-- (the wallet is set to 123,456 first), print no whiteout line, put the player back in the lobby
-- with the party byte-identical and the follower walking, pay no Battle Points, leave the streak
-- holding only what the run won (the Dome counts titles, not battles) and leave the champion's
-- campaign, badges and HARD difficulty alone. KantoChampionTowerModes loses only a singles Tower
-- round.
--
-- The fainted lead walks in at 0 HP. The Tower heals before every battle (DoTowerBattle, as in
-- pokeemerald), so the case asserts the lead is sent out healed; a fainted lead inside a battle is
-- PyramidTrainerLossKanto's, where the floor never heals.
--
-- The double losses need lib.lua's forcedSwitchKeys to skip a member the game refused: both
-- Pokemon faint together, the second menu answers "already been selected" for the one the first
-- menu chose, and the old helper chose it again until the run was killed.
--
-- PW_REGION: kanto (default), johto or hoenn. PW_FACILITY_LOSS_REGION, set by a wrapper, changes
-- the default. A --case-name ending in one key runs that case alone.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/ChampionFacilityLosses.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path

local SUITE = os.getenv("PW_CASE_NAME") or "ChampionFacilityLosses"
PW_DEFAULT_REGION = PW_FACILITY_LOSS_REGION or "kanto"

require("champion_facility")(SUITE, PW_FACILITY_LOSS_KEYS or { "TowerDoublesLoss", "TowerFaintedLeadLoss",
  "DomeLoss", "PalaceLoss", "ArenaLoss", "FactoryLoss", "FactoryDoublesLoss" })

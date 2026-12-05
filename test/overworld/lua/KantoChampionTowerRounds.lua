-- A whole Battle Tower Lv. 50 singles round fought as a League champion, on the shared
-- champion_facility.lua driver, plus the record screens a champion reads afterwards: the Ranking
-- Hall's Battle Tower board, the Frontier Pokemon Center's storage PC (whose owner follows the
-- campaign, not the Hoenn map underfoot) and the Frontier Pass. It also picks BAG out of the
-- action menu with real input and reads the refusal the battle prints.
--
-- No suite reached the Battle Tower's attendants before this one, so no challenge had ever been
-- played there by anybody; FrontierMidSave only seeds a paused one.
--
-- PW_REGION: kanto (default), johto or hoenn, the controls that tell a region bug from ordinary
-- facility behaviour.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/KantoChampionTowerRounds.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path

local SUITE = os.getenv("PW_CASE_NAME") or "KantoChampionTowerRounds"

require("champion_facility")(SUITE, { "TowerSingles" })

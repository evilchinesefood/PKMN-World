-- Whole Battle Dome, Palace, Arena and Battle Factory rounds fought as a League champion, on the
-- shared champion_facility.lua driver. The Tower's rounds are in KantoChampionTowerRounds.lua and
-- KantoChampionTowerModes.lua; the Pike and the Pyramid have their own suites.
--
-- Every facility suite before these entered the Frontier on the fresh game's own campaign, with no
-- badges, no champion flag and VAR_DIFFICULTY at NORMAL. What a champion's state could break --
-- level scaling, obedience, the badge banks, the campaign, the difficulty tier -- is asserted in
-- every battle of every round by the driver's own hooks.
--
-- PW_REGION: kanto (default), johto or hoenn, the controls that tell a region bug from ordinary
-- facility behaviour.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/KantoChampionFacilityRounds.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path

local SUITE = os.getenv("PW_CASE_NAME") or "KantoChampionFacilityRounds"

require("champion_facility")(SUITE, { "Dome", "Palace", "Arena", "Factory" })

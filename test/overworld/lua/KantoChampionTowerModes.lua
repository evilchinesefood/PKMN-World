-- The Battle Tower's other modes fought as a League champion, on the shared
-- champion_facility.lua driver: a Lv. 50 doubles round (its own streak, two battlers steered), an
-- Open Level round with a Rest and a Continue in the middle (where the player's own levels are the
-- ones that entered), and a round lost on purpose (the player's battlers held at 1 HP), which must
-- pay nothing and leave no streak.
--
-- PW_REGION: kanto (default), johto or hoenn, the controls that tell a region bug from ordinary
-- facility behaviour.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/KantoChampionTowerModes.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path

local SUITE = os.getenv("PW_CASE_NAME") or "KantoChampionTowerModes"

require("champion_facility")(SUITE, { "TowerDoubles", "TowerOpenRest", "TowerLoss" })

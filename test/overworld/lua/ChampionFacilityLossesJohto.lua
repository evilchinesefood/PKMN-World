-- ChampionFacilityLosses.lua fought as a Johto champion, as its own case. The driver, the cases and
-- the checks are that file's.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/ChampionFacilityLossesJohto.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_FACILITY_LOSS_REGION = "johto"
dofile(here .. "ChampionFacilityLosses.lua")

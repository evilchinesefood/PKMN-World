-- ContestStageResets.lua's Cool contest entered by a Pokemon that already holds the Master Cool
-- ribbon, as its own case so it fits the runner's default frame budget. The driver, the checks and
-- the knobs are ContestStageResets.lua's.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/ContestStageResetsHeld.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_CSR_CASE = "Held"
dofile(here .. "ContestStageResets.lua")

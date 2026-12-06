-- The Beauty contest of ContestStageResets.lua, as its own case so it fits the runner's default
-- frame budget. The driver, the checks and the knobs are ContestStageResets.lua's.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/ContestStageResetsBeauty.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_CSR_CASE = "Beauty"
dofile(here .. "ContestStageResets.lua")

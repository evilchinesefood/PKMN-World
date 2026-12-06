-- The Hoenn part of HubRecallResumeSaves.lua, as its own case so it fits the runner's default frame
-- budget. The driver, the checks and the knobs are HubRecallResumeSaves.lua's.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/HubRecallResumeSavesHoenn.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_HRR_REGION = "Hoenn"
dofile(here .. "HubRecallResumeSaves.lua")

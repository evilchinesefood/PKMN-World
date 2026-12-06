-- RideArrivalSaves.lua with a power cut (a core reset, no soft-reset chord) at each moment inside a
-- ride, as its own case so it fits the runner's default frame budget. The driver, the checks and the
-- knobs are RideArrivalSaves.lua's.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/RideArrivalSavesPowerCut.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_RAS_POWER = true
dofile(here .. "RideArrivalSaves.lua")

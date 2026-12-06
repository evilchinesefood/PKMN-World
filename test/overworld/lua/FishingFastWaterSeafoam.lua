-- The Seafoam Islands fast-water part of FishingRodEdgeStress.lua (#1141), as its own case. The
-- driver and the checks are FishingRodEdgeStress.lua's.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/FishingFastWaterSeafoam.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_FRE_ROW = "FishingFastWaterSeafoam"
dofile(here .. "FishingRodEdgeStress.lua")

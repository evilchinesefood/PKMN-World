-- One row of PartySurfWaterEdges.lua, as its own file so each cases.tsv row has its own suite. This
-- one plays SURF on the fast-water shore tiles of Seafoam B3F and B4F, Four Island, Three Island
-- Port and Six Island. The driver and the checks are PartySurfWaterEdges.lua's; the case name picks
-- the row.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/PartySurfFastWaterShores.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
dofile(here .. "PartySurfWaterEdges.lua")

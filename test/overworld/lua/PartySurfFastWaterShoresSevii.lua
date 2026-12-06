-- One row of PartySurfWaterEdges.lua, as its own file so each cases.tsv row has its own suite. This
-- one plays SURF on the fast-water shore tiles of Two Island, Seven Island, Sevault Canyon
-- Entrance, Birth Island and Navel Rock. The driver and the checks are PartySurfWaterEdges.lua's;
-- the case name picks the row.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/PartySurfFastWaterShoresSevii.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
dofile(here .. "PartySurfWaterEdges.lua")

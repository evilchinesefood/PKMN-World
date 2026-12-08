-- One case of BagTmBerrySortHolds.lua, as its own file so that each case has its own runner row:
-- each sort on each pocket through a save, a reset and Continue, and across a gate into Kanto.
-- The driver and the checks are BagTmBerrySortHolds.lua's; the case name picks the case.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/BagTmBerrySortSaved.lua <rom.gba>
BAG_SORT_CASE = "BagTmBerrySortSaved"
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
dofile(here .. "BagTmBerrySortHolds.lua")

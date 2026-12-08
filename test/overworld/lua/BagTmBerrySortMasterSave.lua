-- One case of BagTmBerrySortHolds.lua, as its own file so that each case has its own runner row:
-- a save made on the frozen master ROM with sorted pockets continues in number order and saves again.
-- The driver and the checks are BagTmBerrySortHolds.lua's; the case name picks the case.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/BagTmBerrySortMasterSave.lua <rom.gba> \
--   test/overworld/lua/fixtures/v16_bag_sorted_master.srm
BAG_SORT_CASE = "BagTmBerrySortMasterSave"
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
dofile(here .. "BagTmBerrySortHolds.lua")

-- One case of BagTmBerrySortHolds.lua, as its own file so that each case has its own runner row:
-- a TMs and Berries sort made in the field Bag, saved, and the battle Bag opened first after Continue;
-- then a sort made in the battle Bag, through another battle Bag open, the field Bag after the battle,
-- and a second save and Continue. The driver and the checks are BagTmBerrySortHolds.lua's.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/BattleBagSortSaved.lua <rom.gba>
BAG_SORT_CASE = "BattleBagSortSaved"
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
dofile(here .. "BagTmBerrySortHolds.lua")

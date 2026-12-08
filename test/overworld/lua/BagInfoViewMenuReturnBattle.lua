-- One case of BagInfoViewMenuReturn.lua, as its own file so that each case has its own runner row:
-- the battle Bag's TM and Berries info views with the sort menu, the item menu and a berry's Use.
-- The driver and the checks are BagInfoViewMenuReturn.lua's; the case name picks the case.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/BagInfoViewMenuReturnBattle.lua <rom.gba>
BAG_INFO_CASE = "BagInfoViewMenuReturnBattle"
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
dofile(here .. "BagInfoViewMenuReturn.lua")

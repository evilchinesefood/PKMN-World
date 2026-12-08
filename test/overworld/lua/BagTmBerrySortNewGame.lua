-- One case of BagTmBerrySortHolds.lua, as its own file so that each case has its own runner row:
-- New Game over a save with sorted TMs and Berries starts in number order.
-- The driver and the checks are BagTmBerrySortHolds.lua's; the case name picks the case.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/BagTmBerrySortNewGame.lua <rom.gba>
BAG_SORT_CASE = "BagTmBerrySortNewGame"
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
dofile(here .. "BagTmBerrySortHolds.lua")

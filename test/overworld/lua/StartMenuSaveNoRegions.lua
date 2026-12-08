-- One case of StartMenuSaveNoKeepsMenu.lua, as its own file so that each case has its own runner row:
-- Save's NO in each region indoors and out, then a save, soft reset and Continue, the flying refusal and
-- the classic menu's Save NO. The driver and the checks are StartMenuSaveNoKeepsMenu.lua's; the case
-- name (this file's) picks the case.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/StartMenuSaveNoRegions.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
dofile(here .. "StartMenuSaveNoKeepsMenu.lua")

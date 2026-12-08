-- One case of StartMenuSaveNoKeepsMenu.lua, as its own file so that each case has its own runner row:
-- Rest's NO in a real Battle Pyramid challenge, then Rest and YES. The driver and the checks are
-- StartMenuSaveNoKeepsMenu.lua's; the case name (this file's) picks the case.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/StartMenuRestNoKeepsMenu.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
dofile(here .. "StartMenuSaveNoKeepsMenu.lua")

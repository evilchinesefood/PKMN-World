-- One case of ClassicStartMenuContexts.lua, as its own file so that each case fits the runner's
-- default frame budget. This one takes the real Lv. 50 Battle Pyramid challenge and plays the classic
-- Start menu on floor one: the rows, the Floor box, Rest and Retire answered NO.
-- The driver and the checks are ClassicStartMenuContexts.lua's; the case name picks the case.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/ClassicStartMenuPyramid.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
dofile(here .. "ClassicStartMenuContexts.lua")

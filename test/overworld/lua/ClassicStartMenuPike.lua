-- One case of ClassicStartMenuContexts.lua, as its own file so that each case fits the runner's
-- default frame budget. This one takes the real Lv. 50 Battle Pike challenge and plays the classic
-- Start menu in the three-path room: the BattlePike rows (no Bag, no Save) and their box.
-- On a classic build every screen row is also opened with A and left with B.
-- The driver and the checks are ClassicStartMenuContexts.lua's; the case name picks the case.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/ClassicStartMenuPike.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
dofile(here .. "ClassicStartMenuContexts.lua")

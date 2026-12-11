-- One case of ClassicStartMenuContexts.lua, as its own file so that each case fits the runner's
-- default frame budget. This one takes the real Lv. 50 Battle Tower multi challenge and plays the classic
-- Start menu in the partner room: the MultiPartnerRoom rows (no Pokedex, Bag or Save) and their box.
-- On a classic build every screen row is also opened with A and left with B.
-- The driver and the checks are ClassicStartMenuContexts.lua's; the case name picks the case.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/ClassicStartMenuMulti.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
dofile(here .. "ClassicStartMenuContexts.lua")

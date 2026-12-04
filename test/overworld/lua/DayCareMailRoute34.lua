-- One case of DayCareMailPc.lua, as its own file so that each case fits the runner's default frame
-- budget. This one plays the Route 34 Day Care Mail case (party menu picker).
-- The driver and the checks are DayCareMailPc.lua's; the case name picks the case.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/DayCareMailRoute34.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
dofile(here .. "DayCareMailPc.lua")

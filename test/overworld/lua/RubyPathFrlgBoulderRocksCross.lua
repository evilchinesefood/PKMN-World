-- One scenario of RubyPathFrlgBoulderRocks.lua, as its own case so that each part fits the runner's
-- default frame budget. This one plays the whole floor: both corridor rocks smashed, Strength
-- refused with the Rainbow Badge cleared and granted once it is held, three boulders pushed, and
-- the step onto the B3F ladder.
-- The driver, the checks and the knobs are RubyPathFrlgBoulderRocks.lua's.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/RubyPathFrlgBoulderRocksCross.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_RPB_PART = "cross"
dofile(here .. "RubyPathFrlgBoulderRocks.lua")

-- One scenario of RubyPathFrlgBoulderRocks.lua, as its own case so that each part fits the runner's
-- default frame budget. This one mashes every button but the reset chord through a smash and
-- through a push.
-- The driver, the checks and the knobs are RubyPathFrlgBoulderRocks.lua's.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/RubyPathFrlgBoulderRocksMash.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_RPB_PART = "mash"
dofile(here .. "RubyPathFrlgBoulderRocks.lua")

-- One scenario of RubyPathFrlgBoulderRocks.lua, as its own case so that each part fits the runner's
-- default frame budget. This one lets the follower perform the Rock Smash, so
-- EventScript_FollowerSwap walks the player, and reads back where that leaves them.
-- The driver, the checks and the knobs are RubyPathFrlgBoulderRocks.lua's.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/RubyPathFrlgBoulderRocksFollower.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_RPB_PART = "follower"
dofile(here .. "RubyPathFrlgBoulderRocks.lua")

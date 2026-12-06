-- One scenario of RubyPathFrlgBoulderRocks.lua, as its own case so that each part fits the runner's
-- default frame budget. This one smashes, pushes once, then saves, soft resets and Continues, and
-- finally reloads the map: the rocks stay smashed, the boulder comes back on its template tile.
-- The driver, the checks and the knobs are RubyPathFrlgBoulderRocks.lua's.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/RubyPathFrlgBoulderRocksPersist.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_RPB_PART = "persist"
dofile(here .. "RubyPathFrlgBoulderRocks.lua")

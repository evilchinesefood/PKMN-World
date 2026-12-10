-- The Johto gym leaders part of GymLeaderBattles.lua, as its own case: cases.tsv names each suite
-- and fixture once. The region comes from the case name; the driver and checks are GymLeaderBattles.lua's.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/GymLeaderBattlesJohto.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
dofile(here .. "GymLeaderBattles.lua")

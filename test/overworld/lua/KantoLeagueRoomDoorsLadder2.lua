-- One part of KantoLeagueRoomDoors.lua, as its own case so that each part fits the runner's
-- default frame budget. This one is armed with LORELEI and BRUNO already beaten and wins AGATHA
-- and LANCE, whose room is the long one with the only entry that was walkable to begin with.
-- The driver, the checks and the knobs are KantoLeagueRoomDoors.lua's.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/KantoLeagueRoomDoorsLadder2.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_KLRD_PART = "ladder2"
dofile(here .. "KantoLeagueRoomDoors.lua")

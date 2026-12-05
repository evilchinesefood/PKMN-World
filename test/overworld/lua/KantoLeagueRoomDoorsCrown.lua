-- One part of KantoLeagueRoomDoors.lua, as its own case so that each part fits the runner's
-- default frame budget. This one plays the CHAMPION, the Hall of Fame, Continue, and the rematch
-- whiteout that must leave the title alone. The driver and the checks are KantoLeagueRoomDoors.lua's.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/KantoLeagueRoomDoorsCrown.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_KLRD_PART = "crown"
dofile(here .. "KantoLeagueRoomDoors.lua")

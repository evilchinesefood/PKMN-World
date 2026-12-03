-- One part of KurtBallThrows.lua, as its own case so that each part fits the runner's default frame
-- budget. This one plays sections 2 and 7: a Ball against a type it has no affinity for, and critical captures with a full Pokedex.
-- The driver, the checks and the knobs are KurtBallThrows.lua's.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/KurtBallThrowsPlain.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_KB_PART = "plain"
dofile(here .. "KurtBallThrows.lua")

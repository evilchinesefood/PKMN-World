-- One part of KurtBallThrows.lua, as its own case so that each part fits the runner's default frame
-- budget. This one plays section 6: every CATCH RATE option on an affinity throw, a plain throw and the floor.
-- The driver, the checks and the knobs are KurtBallThrows.lua's.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/KurtBallThrowsOption.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_KB_PART = "option"
dofile(here .. "KurtBallThrows.lua")

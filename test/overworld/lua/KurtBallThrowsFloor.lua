-- One part of KurtBallThrows.lua, as its own case so that each part fits the runner's default frame
-- budget. This one plays section 5: catch rate 3 targets at level 1 and level 100, where the old Heavy Ball wrap showed.
-- The driver, the checks and the knobs are KurtBallThrows.lua's.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/KurtBallThrowsFloor.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_KB_PART = "floor"
dofile(here .. "KurtBallThrows.lua")

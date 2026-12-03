-- One part of KurtBallThrows.lua, as its own case so that each part fits the runner's default frame
-- budget. This one plays section 3: a Ball's own effect together with a matching type, and the Level Ball's own steps.
-- The driver, the checks and the knobs are KurtBallThrows.lua's.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/KurtBallThrowsOwn.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_KB_PART = "own"
dofile(here .. "KurtBallThrows.lua")

-- PyramidWildLossNoBlackoutFee.lua's Pyramid loss, lost to a floor TRAINER as a Kanto champion
-- whose first entrant fainted on the floor before the battle. The driver, the checks and the knobs
-- are that file's.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/PyramidTrainerLossKanto.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_PYRAMID_WILD_REGION = "kanto"
PW_PYRAMID_LOSE_TO = "trainer"
PW_PYRAMID_FAINT_LEAD = true
dofile(here .. "PyramidWildLossNoBlackoutFee.lua")

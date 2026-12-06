-- PyramidWildLossNoBlackoutFee.lua's Pyramid loss, lost to a floor TRAINER as a Johto champion.
-- The driver, the checks and the knobs are that file's.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/PyramidTrainerLossJohto.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_PYRAMID_WILD_REGION = "johto"
PW_PYRAMID_LOSE_TO = "trainer"
dofile(here .. "PyramidWildLossNoBlackoutFee.lua")

-- PyramidWildLossNoBlackoutFee.lua fought as a Kanto champion, as its own case. The driver, the
-- checks and the knobs are that file's.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/PyramidWildLossKanto.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_PYRAMID_WILD_REGION = "kanto"
dofile(here .. "PyramidWildLossNoBlackoutFee.lua")

-- The mash half of RangeInteractMash.lua, as its own case so that each half fits the runner's
-- default frame budget. It visits the subjects PRs #870 to #1008 added (the rows of that file's
-- table marked as new), talks to each, then arrives again and mashes every button while the script
-- holds control. The checks and the knobs are RangeInteractMash.lua's.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/RangeInteractMashAdded.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_RIM_PART = "mash"
dofile(here .. "RangeInteractMash.lua")

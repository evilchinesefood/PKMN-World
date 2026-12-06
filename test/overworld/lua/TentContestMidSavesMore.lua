-- The Tent cases TentContestMidSaves.lua's first row leaves out (Slateport's prompt, corridor and
-- desk, Fallarbor's corridor and desk), as its own case so it fits the runner's default frame
-- budget. The driver, the checks and the knobs are TentContestMidSaves.lua's.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/TentContestMidSavesMore.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_TCM_MORE = true
dofile(here .. "TentContestMidSaves.lua")

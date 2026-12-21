-- A save, soft reset and CONTINUE straight after each Hoenn gym leader's first defeat. The driver is
-- GymLeaderBattles.lua in its save mode; the region comes from the case name.
-- Run via test/overworld/mgba-run.sh test/overworld/lua/SaveAfterBadgesHoenn.lua <rom>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_GLB_SAVE = true
dofile(here .. "GymLeaderBattles.lua")

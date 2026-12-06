-- The Pokemon Center exits after a cancelled terminal visit part of LinkDesksNoPartner.lua, as its own case. The driver, the checks and the
-- knobs are LinkDesksNoPartner.lua's.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/LinkDesksCenterExit.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_LINKDESKS_CASE = "LinkDesksCenterExit"
dofile(here .. "LinkDesksNoPartner.lua")

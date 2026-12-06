-- The main menu with the Mystery Gift and Mystery Event unlocks part of LinkDesksNoPartner.lua, as its own case. The driver, the checks and the
-- knobs are LinkDesksNoPartner.lua's.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/LinkDesksMainMenu.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_LINKDESKS_CASE = "LinkDesksMainMenu"
dofile(here .. "LinkDesksNoPartner.lua")

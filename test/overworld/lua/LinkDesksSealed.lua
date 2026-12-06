-- The sealed link desks part of LinkDesksNoPartner.lua, as its own case. The driver, the checks and the
-- knobs are LinkDesksNoPartner.lua's.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/LinkDesksSealed.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_LINKDESKS_CASE = "LinkDesksSealed"
dofile(here .. "LinkDesksNoPartner.lua")

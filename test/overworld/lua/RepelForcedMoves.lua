-- One row of RepelExpiryEdges.lua, as its own file so each cases.tsv row has its own suite. This
-- one plays the last Repel step on forced-movement tiles, a ledge chain and an escalator. The
-- driver and the checks are RepelExpiryEdges.lua's; the case name picks the row.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/RepelForcedMoves.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
dofile(here .. "RepelExpiryEdges.lua")

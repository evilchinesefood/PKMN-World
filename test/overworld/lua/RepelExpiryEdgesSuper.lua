-- One row of RepelExpiryEdges.lua, as its own file so each cases.tsv row has its own suite. This
-- one plays the Super Repel edges and No to the prompt and to the spray menu. The driver and the
-- checks are RepelExpiryEdges.lua's; the case name picks the row.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/RepelExpiryEdgesSuper.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
dofile(here .. "RepelExpiryEdges.lua")

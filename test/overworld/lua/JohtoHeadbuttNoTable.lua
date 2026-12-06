-- One row of JohtoHeadbuttTreeStress.lua, as its own file so each cases.tsv row has its own suite.
-- This one plays Headbutt on the trees with no encounter table, at four times of day with a full
-- party. The driver and the checks are JohtoHeadbuttTreeStress.lua's; the case name picks the row.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/JohtoHeadbuttNoTable.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
dofile(here .. "JohtoHeadbuttTreeStress.lua")

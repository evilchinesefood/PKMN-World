-- The Fallarbor tent of BattleTentLosses.lua (same file, same checks; see its header and the MANIFEST entry).
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/BattleTentLossesFallarbor.lua <rom>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_TENT_CASE = "BattleTentLossesFallarbor"
dofile(here .. "BattleTentLosses.lua")

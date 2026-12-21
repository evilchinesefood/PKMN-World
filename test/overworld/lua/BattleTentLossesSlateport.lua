-- The Slateport tent of BattleTentLosses.lua (same file, same checks; see its header and the MANIFEST entry).
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/BattleTentLossesSlateport.lua <rom>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_TENT_CASE = "BattleTentLossesSlateport"
dofile(here .. "BattleTentLosses.lua")

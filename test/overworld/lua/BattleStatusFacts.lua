-- Third part of BattleUiStress.lua (same file, same helpers; see its header and the MANIFEST entry):
-- what Battle Status says against what the battle does. A screen broken by Brick Break (#1024), an
-- intact Substitute (#1028), weather under Air Lock and Cloud Nine (#1030), bad poison against
-- ordinary poison (#1034), and the numbers in the Mud Sport, Water Sport and Salt Cure rows (#1041).
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/BattleStatusFacts.lua <rom.gba>
-- Knob: PW_BUI_ONLY=<text> scenario filter (brick, sub, cloud, toxic, facts).

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
PW_BUI_PART = 3
dofile(here .. "BattleUiStress.lua")

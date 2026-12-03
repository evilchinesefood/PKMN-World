-- Stress pass 13, sixth part of BattleUiStress.lua (same file, same helpers; see its header and the
-- MANIFEST entry): moves that set HP without a damage step, and whether the box still shows the
-- real HP (the bar, the player's numbers and the opposing percentage).
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/BattleHpSyncStress.lua <rom.gba>
-- Knobs: PW_BUI_SEED=<n> mash seed, PW_BUI_ONLY=<text> scenario filter.

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
PW_BUI_PART = 6
dofile(here .. "BattleUiStress.lua")

-- Stress pass 12, second part of BattleUiStress.lua (same file, same helpers; see its header and the
-- MANIFEST entry): the held item icon in Knock Off, Thief, Covet, Pickpocket and Magician (#983), the
-- boss line for the player's last Pokemon (#985), the opposing HP percentage in the cases the first
-- part does not play (#984), and Battle Status (#993) in a multi battle, a second wild battle, the
-- catching tutorial, the Safari Zone and around the party screen in a ghost battle.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/BattleItemBossStress.lua <rom.gba>
-- Knobs: PW_BUI_SEED=<n> mash seed, PW_BUI_ONLY=<text> scenario filter (items1, items2, reshow, pct,
-- boss, second, multi, tutorial, safari).

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
PW_BUI_PART = 2
dofile(here .. "BattleUiStress.lua")

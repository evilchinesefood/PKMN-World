-- Stress pass 13, fourth part of BattleUiStress.lua (same file, same helpers; see its header and the
-- MANIFEST entry): the battle features from #983 to #1006 in combinations the earlier parts do not
-- play. instant: the opposing HP percentage when Memento, Explosion or Self-Destruct empties the
-- user's bar in one step. money: Mom's share with an
-- Amulet Coin and Pay Day at the limits. bosssub: Roxanne's last-Pokemon line over a Substitute.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/BattleComboStress.lua <rom.gba>
-- Knobs: PW_BUI_SEED=<n> mash seed, PW_BUI_ONLY=<text> scenario filter.

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
PW_BUI_PART = 4
dofile(here .. "BattleUiStress.lua")

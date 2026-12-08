-- Stress pass 13, fifth part of BattleUiStress.lua (same file, same helpers; see its header and the
-- MANIFEST entry): the held item icon of Knock Off, Thief and Covet after #1054 registered its sheet
-- and palette with the animation. Both sides use the moves in a wild single, a wild double and the
-- tag battle beside Steven, with rain, the HP percentage, Instant text, Battle Status between turns
-- and A/B mashed through the animations.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/HeldItemIconStress.lua <rom.gba>
-- Knobs: PW_BUI_SEED=<n> mash seed, PW_BUI_SHIFT=<n> frames idled first (moves every roll).

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
PW_BUI_PART = 5
dofile(here .. "BattleUiStress.lua")

-- Stress pass 14, seventh part of BattleUiStress.lua (same file, same helpers; see its header and the
-- MANIFEST entry): the self-KO paths #1055 and #1060 did not cover. Recoil, Life Orb, Rocky Helmet,
-- Rough Skin, Aftermath, Perish Song, the foe's side of Destiny Bond, Memento and Explosion in a
-- double battle, and Final Gambit when the move does not land.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/BattleSelfKoStress.lua <rom.gba>
-- Knobs: PW_BUI_SEED=<n> mash seed, PW_BUI_ONLY=<text> scenario filter.

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
PW_BUI_PART = 7
dofile(here .. "BattleUiStress.lua")

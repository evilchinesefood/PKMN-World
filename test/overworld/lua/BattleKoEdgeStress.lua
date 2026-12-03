-- Stress pass 14, eighth part of BattleUiStress.lua (same file, same helpers; see its header and the
-- MANIFEST entry): knockouts with no damage step of their own (the player's own Destiny Bond,
-- Endeavor, Counter, Mirror Coat), the two moves that sit on an exact HP threshold (Belly Drum on
-- half, Substitute on a quarter), both sides going down on the same move, and Roxanne's line for the
-- player's last Pokemon played after five different ways for the Pokemon before it to go down.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/BattleKoEdgeStress.lua <rom.gba>
-- Knobs: PW_BUI_SEED=<n> mash seed, PW_BUI_ONLY=<text> scenario filter (koedge, kodraw, slide8).

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
PW_BUI_PART = 8
dofile(here .. "BattleUiStress.lua")

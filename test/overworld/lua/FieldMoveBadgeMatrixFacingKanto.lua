-- The facing-tile half of FieldMoveBadgeMatrix.lua for a Kanto campaign: A on a Cut tree, a Rock
-- Smash rock and a Strength boulder in each region, at a water edge, a waterfall and Route 124's
-- deep water (and B beneath it), at a Route 41 whirlpool and a Route 29 Headbutt tree, and into
-- each region's dark cave. The driver, the checks and the knobs are FieldMoveBadgeMatrix.lua's.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/FieldMoveBadgeMatrixFacingKanto.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_FMBM_REGION = "kanto"
PW_FMBM_HALF = "facing"
dofile(here .. "FieldMoveBadgeMatrix.lua")

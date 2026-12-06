-- Seeded mashes of every button from the YES of each field use FieldMoveBadgeMatrix.lua's facing
-- half proves (a Cut tree per region, Surf, Waterfall and Dive, a whirlpool, a Headbutt battle) to
-- control. PW_FMBM_SEED picks the sequence. The driver and the checks are FieldMoveBadgeMatrix.lua's.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/FieldMoveBadgeMatrixMash.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_FMBM_REGION = "hoenn"
PW_FMBM_HALF = "mash"
dofile(here .. "FieldMoveBadgeMatrix.lua")

-- The Kanto part of FieldMoveBadgeMatrix.lua, as its own case so each region fits the runner's
-- default frame budget. The driver, the checks and the knobs are FieldMoveBadgeMatrix.lua's.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/FieldMoveBadgeMatrixKanto.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_FMBM_REGION = "kanto"
dofile(here .. "FieldMoveBadgeMatrix.lua")

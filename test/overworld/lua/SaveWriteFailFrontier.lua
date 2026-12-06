-- The Battle Frontier SAVE_LINK part of SaveWriteFailStress.lua, as its own case: cases.tsv
-- names each suite and fixture once. The faults, driver and checks are SaveWriteFailStress.lua's.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/SaveWriteFailFrontier.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_SWF_PART = "SaveWriteFailFrontier"
dofile(here .. "SaveWriteFailStress.lua")

-- SaveSectorCuts.lua, the SaveSectorCutsBothDamaged part.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_SSC_PART = "SaveSectorCutsBothDamaged"
dofile(here .. "SaveSectorCuts.lua")

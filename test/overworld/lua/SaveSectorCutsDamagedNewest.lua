-- SaveSectorCuts.lua, the SaveSectorCutsDamagedNewest part.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_SSC_PART = "SaveSectorCutsDamagedNewest"
dofile(here .. "SaveSectorCuts.lua")

-- The Lance half of PartnerBattleTypeIcons.lua, as its own case: the type icons in the Rocket hideout's
-- partner battle beside Lance, reached by walking onto Ariana's trigger. The checks are
-- PartnerBattleTypeIcons.lua's.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/PartnerBattleTypeIconsLance.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_PBTI_CASE = "PartnerBattleTypeIconsLance"
dofile(here .. "PartnerBattleTypeIcons.lua")

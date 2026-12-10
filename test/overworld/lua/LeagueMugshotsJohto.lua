-- The Johto League part of LeagueMugshots.lua, as its own case: cases.tsv names each suite and
-- fixture once. The region comes from the case name; the driver and checks are LeagueMugshots.lua's.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/LeagueMugshotsJohto.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
dofile(here .. "LeagueMugshots.lua")

-- The double-battle half of MoveCursorClearsText.lua, as its own case: every move box against the
-- pulsing cursor in a wild double battle, then the target choice for Stomping Tantrum on each target.
-- The checks are MoveCursorClearsText.lua's.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/MoveCursorClearsTextDouble.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_MCT_CASE = "MoveCursorClearsTextDouble"
dofile(here .. "MoveCursorClearsText.lua")

-- The older save slot damaged in each of its sectors, and carts of nothing but 0x00 or 0xFF.
-- The suite is BadSectorBootStress.lua; this row runs its second part inside the frame budget.
-- Run via test/overworld/mgba-run.sh test/overworld/lua/BadSectorBootOlderSlot.lua <rom>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
local getenv = os.getenv
os.getenv = function(k)
  if k == "PW_BSB_PART" then return "older" end
  if k == "PW_CASE_NAME" then return "BadSectorBootOlderSlot" end
  return getenv(k)
end
dofile(here .. "BadSectorBootStress.lua")

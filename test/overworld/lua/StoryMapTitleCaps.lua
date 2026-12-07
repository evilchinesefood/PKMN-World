-- The Story destination map titles its pages in capitals, as the TOWN MAP does: HOENN, KANTO,
-- JOHTO and ORANGE IS. 1-3, 4-5 and 6-7, and WHERE / WHO over the details of an objective with no
-- pin (the owner's choice on the map title sheet). It read Hoenn, Kanto, Orange Is. 4-5 and
-- Where / who.
--
-- Story is opened with real input on an objective with no pin (a fresh game in World Transit, no
-- region started), on each region's main objective (Hoenn, Kanto, and Johto's League gate) and on
-- the Kanto optional objectives that pin Kindle Road, Four Island and Ruin Valley (the three island
-- pages). Oracle: the title bar shows exactly the page's title at x 4 and the pinned section's name
-- at x 96, drawn from the ROM's font (glyphtext.lua), on the map and again on the details A opens;
-- the title ends before x 96. Each screen is shot.
--
-- The driver and the screens are RegionMapCancelIconGone.lua's.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/StoryMapTitleCaps.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_RMIP_ROW = "StoryMapTitleCaps"
dofile(here .. "RegionMapCancelIconGone.lua")

-- The Story destination map's hint line names the buttons with the A and B button pictures the
-- PokeNav uses, in place of "A:" and "B:" (the owner's choice on the map title sheet). The words
-- stay: "(A) location details   (B) Story" on the map, "(A) map   (B) Story" on the details A
-- opens, "(B) Story" on the details of an objective with no pin.
--
-- Story is opened with real input on an objective with no pin (a fresh game in World Transit, no
-- region started), on each region's main objective (Hoenn, Kanto, and Johto's League gate) and on
-- the Kanto optional objectives that pin Kindle Road, Four Island and Ruin Valley (the three island
-- pages). Oracle: the hint line shows exactly that text at x 4, the button pictures blitted from
-- the ROM's keypad icons and the words drawn from its font (glyphtext.lua); the map's line, the
-- widest, ends inside the window. Each screen is shot.
--
-- The driver and the screens are RegionMapCancelIconGone.lua's.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/StoryMapHintButtons.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_RMIP_ROW = "StoryMapHintButtons"
dofile(here .. "RegionMapCancelIconGone.lua")

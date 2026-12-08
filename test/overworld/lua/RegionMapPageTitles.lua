-- The TOWN MAP and the PokeNav name the map page shown: the island pages are titled with the
-- islands' own name, as the Story map titles them (the owner's choice on the map title sheet). They
-- read KANTO there, the region the islands belong to.
--
-- The player stands in Littleroot, Pallet, New Bark, One Island, Four Island and Six Island in
-- turn, and from each opens with real input:
-- * the TOWN MAP. Its title window must be 10 tiles wide on the three island pages and 7 on the
--   Hoenn, Kanto and Johto pages, its right edge at column 28 as before, and the screen must show
--   exactly the page's title centred in it (HOENN, KANTO, JOHTO, ORANGE IS. 1-3, 4-5, 6-7), drawn
--   from the ROM's font (glyphtext.lua). On an island page the wider frame is drawn and the cursor
--   visits every cell: no place cell, no cursor drawn on one and not the player icon may touch the
--   box. On the Johto page the cursor on Ice Path and Dragon's Den must clear the 7-tile box (a
--   10-tile box covers them, which is why it grows on the island pages only).
-- * the Fly map, shot as evidence (it draws no title on any page).
-- * the PokeNav map, zoomed out then in: the header's first plate must show the white letters of
--   the page's name (ORANGE IS. on the island pages, KANTO MAP, JOHTO MAP and HOENN MAP on the
--   others), and no other plate.
-- Each screen is shot.
--
-- The driver and the screens are RegionMapCancelIconGone.lua's.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/RegionMapPageTitles.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_RMIP_ROW = "RegionMapPageTitles"
dofile(here .. "RegionMapCancelIconGone.lua")

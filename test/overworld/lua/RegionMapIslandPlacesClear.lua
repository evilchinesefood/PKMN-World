-- Every place on the Orange Islands 1-3 and 4-5 map pages is clear of the screen's boxes (#1182).
-- Those pages drew their lowest places under the TOWN MAP and Fly map name box and the PokeNav info
-- box (Memorial Pillar, Three Isle Port); the owner chose to draw both pages two rows higher.
--
-- The player stands on One Island and on Four Island in turn. From each, with real input:
-- * the TOWN MAP, the Fly map and the PokeNav map (zoomed out): the cursor visits every cell, and
--   each place of the page must be selectable on its own cells, show its own name
--   (gRegionMapEntries) with the cursor drawn on the cell, have its art under the cursor (a pixel
--   of the cell's middle that is not sea), and no cell of it may lie under the screen's boxes
--   (title box and name box; the Fly frame and name box; the PokeNav header, info box and button
--   bar). No other place may be found.
-- * the map entry of every place, and of the caves and paths drawn inside one, lies on that place
--   (the player icon, the Fly icons and the Pokedex area markers are placed from those entries);
--   the TOWN MAP opens on the player's town with the player icon on it; each Fly icon stands on its
--   town.
-- * Fly from town to town over the page: each lands on that town's heal location, as before, and
--   the TOWN MAP opened there starts on that town with the player icon on it.
-- * the Story map for each objective pinned on the page: the pin stands on a drawn cell of its place,
--   clear of the title and hint bars; every place is drawn and clear of those bars; the player icon
--   stands on the player's town.
-- * the Pokedex area page (Tentacool) draws the page where the TOWN MAP does: no pixel the TOWN MAP
--   draws as land is sea there.
-- Each screen is shot, with the cursor on the page's lowest place.
--
-- The driver and the screens are RegionMapCancelIconGone.lua's.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/RegionMapIslandPlacesClear.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_RMIP_ROW = "RegionMapIslandPlacesClear"
dofile(here .. "RegionMapCancelIconGone.lua")

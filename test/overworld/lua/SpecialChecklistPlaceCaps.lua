-- The Special Pokemon checklist's detail page names each entry's place in capitals, as the Town Map,
-- the PokeNav and the Pokedex list name the region and the map, and keeps the detail word in lower
-- case, as the hint below it writes it (#1256, the owner's choice B): KANTO: PALLET TOWN,
-- KANTO: ROUTE 19 shore, JOHTO: GOLDENROD CITY, KANTO: VERMILION CITY Fan Club,
-- JOHTO: AZALEA TOWN charcoal kiln, KANTO: CELADON CITY, JOHTO: OLIVINE CITY waterfront.
--
-- The checklist is opened from the Pokedex START menu with real input, A opens the first entry's
-- details and Right turns to each of the others. Oracle: the place line's box, x 8 to 231 and y 74
-- to 101 (down to the hint), shows exactly the place on one row drawn from the ROM's font
-- (glyphtext.lua), so a line that wrapped or overflowed fails too. Each page is shot.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/SpecialChecklistPlaceCaps.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "SpecialChecklistPlaceCaps")
local G = require("glyphtext").new(F, S)

local FLAG_SYS_POKEDEX_GET = 0x949
local FLAG_SYS_DEXNAV_GET = 0x948 + 0xBE
local USM_ICO_POKEDEX = 0
local PLACES = {
  "KANTO: PALLET TOWN", "KANTO: ROUTE 19 shore", "JOHTO: GOLDENROD CITY", "KANTO: VERMILION CITY Fan Club",
  "JOHTO: AZALEA TOWN charcoal kiln", "KANTO: CELADON CITY", "JOHTO: OLIVINE CITY waterfront",
}
local LINE_X, LINE_Y, LINE_RIGHT, HINT_Y = 8, 74, 231, 102

local function flag(id, value)
  local a, bit = F.sb1() + S.SaveBlock1.flags + id // 8, 1 << (id % 8)
  F.w8(a, value and (F.r8(a) | bit) or (F.r8(a) & ~bit & 0xFF))
end
local function tap(key, wait) F.press(key, 2); F.idle(wait or 24) end
local function menu() return F.r32(S.sSpecialPokemonMenu) end
local function selected() return F.r8(menu() + S.SpecialPokemonMenu.selected) end
local function detail() return F.r8(menu() + S.SpecialPokemonMenu.detail) ~= 0 end

local function placeLine(i)
  local ok, why = G.matches(client.screenshotImage(), LINE_X, LINE_Y, LINE_RIGHT - LINE_X + 1, HINT_Y - LINE_Y,
    { { font = "small", x = 0, y = 0, text = PLACES[i] } })
  F.check(string.format("entry %d: the place line reads %s on one row", i, PLACES[i]), ok, why)
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  flag(FLAG_SYS_POKEDEX_GET, true)
  flag(FLAG_SYS_DEXNAV_GET, true)
  F.press("Start", 2); F.idle(60)
  F.check("Pokedex icon on the start menu", F.selectStartIcon(USM_ICO_POKEDEX))
  F.press("A", 2); F.idle(240)
  tap("Start", 60); tap("Down"); tap("Down"); tap("Down"); tap("A", 120)   -- Special Pokemon
  for _ = 1, 60 do if menu() ~= 0 then break end F.idle(5) end
  F.check("checklist open on the first entry", menu() ~= 0 and selected() == 0)
  if menu() ~= 0 then
    tap("A", 60)
    for i = 1, #PLACES do
      F.check(string.format("entry %d: its details are up", i), detail() and selected() == i - 1,
        string.format("detail %s selected %d", tostring(detail()), selected()))
      F.shot("entry_" .. i)
      placeLine(i)
      if i < #PLACES then tap("Right", 40) end
    end
  end
  for _ = 1, 30 do
    if F.ow() then break end
    tap("B", 40)
  end
  F.check("back on the field", F.ow() and not F.crashScreen())
  F.finish()
end)

-- The PokeNav's map option, its help line and the region map's header must name the map page the
-- option opens. They said HOENN MAP in Johto and Kanto too, and later KANTO MAP on the Orange
-- Islands, whose map page is headed ORANGE IS. (#1223). The suite turns the PokeNav on, then in
-- Hoenn (Route 106), Johto (Goldenrod City), Kanto (Pallet Town), One, Four and Six Island opens it
-- from the Start menu with real input and reads the screen:
-- * the map option, the menu's first row, shows exactly the letters of the page's name (HOENN MAP,
--   JOHTO MAP, KANTO MAP, ORANGE IS.) and no other name's (pokenavlabels.lua);
-- * the help line under the menu is exactly "Check the map of the <REGION> region." or, on the
--   islands, "Check the ORANGE ISLANDS map.", as the islands' own dialogue names them, centred
--   in its window and drawn from the ROM's font (glyphtext.lua). It ends with a period like the
--   menu's other help lines (#1241); "Check the map of the ORANGE ISLANDS." is 195 px and its
--   window 192, so the islands' line is worded to fit;
-- * A opens the map, whose header shows the same name as the option.
-- Screenshots: the menu with its help line, the map as it opens (zoomed in if the last map was) and the
-- map after A toggles the zoom.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/PokenavRegionNames.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "PokenavRegionNames")
local G = require("glyphtext").new(F, S)
local L = require("pokenavlabels")

local FLAG_SYS_POKENAV_GET = 0x94A
local VAR_FOUR_ISLAND = 0xA000 + 0x5F -- 1: past the rival's first scene on Four Island
local USM_ICO_POKENAV = 3
local ISLANDS_HELP = "Check the ORANGE ISLANDS map."
local REGIONS = {
  { name = "hoenn", warp = { 0, 0, 0, 0, 2, 1 }, map = { 0, 21 }, label = "HOENN MAP",
    help = "Check the map of the HOENN region." },
  { name = "johto", warp = { 0, 8, 3, 0, 0, 0 }, map = { 83, 0 }, label = "JOHTO MAP",
    help = "Check the map of the JOHTO region." },
  { name = "kanto", warp = { 0, 3, 7, 0, 0, 0 }, map = { 37, 0 }, label = "KANTO MAP",
    help = "Check the map of the KANTO region." },
  { name = "one island", warp = { 0, 3, 7, 0, 1, 2 }, map = { 37, 12 }, label = "ORANGE IS.", help = ISLANDS_HELP },
  { name = "four island", warp = { 0, 3, 7, 0, 1, 5 }, map = { 37, 15 }, label = "ORANGE IS.", help = ISLANDS_HELP },
  { name = "six island", warp = { 0, 3, 7, 0, 1, 8 }, map = { 37, 18 }, label = "ORANGE IS.", help = ISLANDS_HELP },
}
-- Screen boxes where a label's text origin can be: the map option on the menu's first row (it
-- stands out to the left while selected), and the map's header plate, which slides in from the right.
local OPTION_BOX = { x0 = 100, x1 = 170, y0 = 25, y1 = 50 }
local HEADER_BOX = { x0 = 100, x1 = 150, y0 = 0, y1 = 16 }
-- The help line's window (sOptionDescWindowTemplate): tiles 3..26, rows 17..18.
local HELP_X, HELP_Y, HELP_W, HELP_H = 24, 136, 192, 16

local function flag(id)
  local a = F.sb1() + S.SaveBlock1.flags + id // 8
  F.w8(a, F.r8(a) | (1 << (id % 8)))
end
local function var(id, value) F.w16(F.sb3() + S.SaveBlock3.regionVars + (id - 0xA000) * 2, value) end
local function tap(key, n, wait) for _ = 1, (n or 1) do F.press(key, 2); F.idle(wait or 24) end end

local function label(r, what, box)
  local got, why = L.read(client.screenshotImage(), box)
  F.check(string.format("%s: the %s reads %s", r.name, what, r.label), got == r.label,
    got and ("it reads " .. got) or why)
end

F.run(function()
  assert(F.boot(100), "boot")
  flag(FLAG_SYS_POKENAV_GET)
  var(VAR_FOUR_ISLAND, 1)
  for _, r in ipairs(REGIONS) do
    local w = r.warp
    F.check(r.name .. ": warped", F.warpTo(w[1], w[2], w[3], w[4], w[5], w[6], 0, 0, 0, r.map[1], r.map[2], r.name))
    for _ = 1, 10 do F.press("B", 2); F.idle(20) end
    F.ensureFree()
    F.idle(60)
    local offered = false
    for _ = 1, 3 do
      F.press("Start", 2); F.idle(60)
      offered = F.selectStartIcon(USM_ICO_POKENAV)
      if offered then break end
      for _ = 1, 4 do F.press("B", 2); F.idle(30) end
    end
    F.check(r.name .. ": the Start menu offers the PokeNav", offered)
    F.press("A", 2); F.idle(240)
    local tag = r.name:gsub(" ", "_")
    F.shot(tag .. "_menu")
    label(r, "map option", OPTION_BOX)
    local helpW = G.width("normal", r.help)
    local ok, why = G.matches(client.screenshotImage(), HELP_X, HELP_Y, HELP_W, HELP_H,
      { { font = "normal", x = (HELP_W - helpW) // 2, y = 1, text = r.help } })
    F.check(string.format('%s: the help line reads "%s"', r.name, r.help), ok and helpW <= HELP_W,
      why or string.format("%d px wide", helpW))
    tap("A", 1, 150); F.shot(tag .. "_map")
    label(r, "map header", HEADER_BOX)
    tap("A", 1, 90); F.shot(tag .. "_map_toggled")
    for _ = 1, 8 do if F.ow() then break end tap("B", 1, 90) end
    for _ = 1, 10 do if F.ensureFree() then break end F.press("B", 2); F.idle(20) end
    F.check(r.name .. ": back on the field", F.ow())
    if F.reportCrash(r.name) then break end
  end
  F.finish()
end)

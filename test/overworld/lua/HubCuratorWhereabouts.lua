-- The World Transit tour ends by telling a new traveler where to find the Charm Curator, who gives
-- the HUB PASS and is the only source of the POKeVIAL. A fresh game accepts the tour on arrival, the
-- closing line is read as it prints, and the player goes to the place it names. The Curator must be
-- on screen from there, and talking to him must hand over both items.
-- Oracles: the closing line names a place in the hall; standing there, the Curator is within the
-- 15x9 tiles around the player; after his talk the Bag has the HUB PASS and the POKeVIAL.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/HubCuratorWhereabouts.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "HubCuratorWhereabouts")

local HUB = 100
local CURATOR = 13 -- LOCALID_REGION_HUB_CURATOR
-- Places the closing line can name, with the tile a player stands on there and the walk from the
-- arrival crest (16,4). The front desk is the counter the tour itself shows.
local PLACES = {
  { name = "HOENN gate", route = { { 21, 4 }, { 21, 3 } } },
  { name = "JOHTO gate", route = { { 16, 3 } } },
  { name = "KANTO gate", route = { { 11, 4 }, { 11, 3 } } },
  { name = "counter", route = { { 3, 4 }, { 3, 7 }, { 2, 7 } } },
}

local GLYPHS = {}
for i = 0, 25 do GLYPHS[0xBB + i] = string.char(65 + i); GLYPHS[0xD5 + i] = string.char(97 + i) end
GLYPHS[0x00] = " "; GLYPHS[0xAD] = "."; GLYPHS[0xAE] = "-"; GLYPHS[0xB8] = ","
GLYPHS[0xFA] = " "; GLYPHS[0xFB] = "/"; GLYPHS[0xFE] = " "
local function message()
  local t = {}
  for i = 0, 399 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF then break end
    t[#t + 1] = GLYPHS[c] or "~"
  end
  return table.concat(t)
end
local function curator()
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if F.r8(b) & 1 == 1 and F.r8(b + S.ObjectEvent.localId) == CURATOR then
      return F.rs16(b + S.ObjectEvent.x) - 7, F.rs16(b + S.ObjectEvent.y) - 7
    end
  end
  return nil
end
local function keyItems()
  local _, dump = F.keyItemSlot(-1)
  return #dump
end

F.run(function()
  -- keepScene: the arrival offer is the way into the tour.
  if not F.check("boots to the hub", F.boot(HUB, true)) then F.finish(); return end
  F.idle(400)
  F.check("the arrival offer is open", not F.ensureFree())
  -- The offer rests on YES, so A alone takes the tour. B only after that, as HubIntroTour does.
  for _ = 1, 40 do
    local x = F.pos()
    if x ~= 16 then break end
    F.press("A", 2); F.idle(30)
  end
  local closing
  for _ = 1, 1500 do
    F.press("B", 2); F.idle(20)
    local m = message()
    if m:find("HUB PASS", 1, true) and m:find("Safe travels", 1, true) then closing = m; break end
  end
  if not F.check("the tour reaches its closing line", closing ~= nil) then F.finish(); return end
  F.idle(120); F.press("B", 2); F.idle(200) -- onto the page that names the place
  F.shot("closing")
  local line = closing:match("/(One more.-)Every") or closing
  F.L("  CLOSING " .. line)
  for _ = 1, 60 do if F.ensureFree() then break end; F.press("B", 2); F.idle(30) end
  F.check("the player is released after the tour", F.ensureFree())

  local place
  for _, p in ipairs(PLACES) do if line:find(p.name, 1, true) then place = p; break end end
  if not F.check("the closing line names a place in the hall", place ~= nil, line) then F.finish(); return end
  F.check("back at the arrival crest", F.warpTo(1, 0, 0, 0, 0, 0, 0, 0, 0, HUB, 0, "crest"))
  F.idle(200)
  local ok = F.route(place.route, "to_place")
  F.idle(30)
  F.shot("at_place")
  local px, py = F.pos()
  local cx, cy = curator()
  F.check("from the " .. place.name .. " the Curator is on screen",
    ok and cx ~= nil and math.abs(cx - px) <= 7 and math.abs(cy - py) <= 4,
    string.format("player (%d,%d) Curator %s", px, py, cx and string.format("(%d,%d)", cx, cy) or "not loaded"))
  if cx == nil then F.finish(); return end

  local before = keyItems()
  F.check("walks up to the Curator", F.route({ { 22, 4 }, { 22, 6 } }, "to_curator"))
  -- He offers the tour again first, resting on NO, so A alone goes on to his gifts.
  F.face("Down"); F.press("A", 2)
  for _ = 1, 200 do
    F.idle(24)
    if keyItems() >= before + 2 and F.ensureFree() then break end
    F.press(keyItems() >= before + 2 and "B" or "A", 2)
  end
  F.check("he hands over the HUB PASS and the POKeVIAL", keyItems() == before + 2,
    string.format("key items %d -> %d", before, keyItems()))
  F.check("the player is released", F.ensureFree())
  F.finish()
end)

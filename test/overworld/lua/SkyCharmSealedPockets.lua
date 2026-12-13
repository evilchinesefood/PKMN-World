-- A Sky Charm flier may not land in a sealed pocket (a ring of trees, a roof, a fenced yard, scenery
-- outside a map's walls, from which no walk reaches a warp) when a walk from the landing brings a
-- neighbour drawn with the wrong tilesets on screen, a seam no walker ever sees (issue #1162).
-- Harmless pockets, from which no walk sees such a seam, stay landable. The generated table
-- src/data/flight_pockets.h (test/overworld/GenFlightSeams.py) lists every refused cell, and the
-- landing check refuses it with the Sky Charm's usual message and sound.
--
--   pockets: on each of the eight maps the issue lists, fly from the nearest open cell to a refused
--     pocket cell, press Select: the landing is refused ("You can't land here!" with SE_BOO), the
--     player is still flying over the pocket. Fly back: the open cell lands and walks.
--   harmless: Route 38's pasture, Mt. Silver's snowfield, Bellchime Trail's forest floor outside
--     its fence, the walk around Lilycove's Contest Hall and a Fuchsia City pen land; the player
--     then walks to each edge of the pocket (shot at every one), and stays on the map.
--   bag: the same refusal from the Bag's Use, then the Bag's Use lands on the open cell (the
--     second caller, ItemUseOnFieldCB_SkyCharm, rechecks the landing on the field).
--   route5: Route 5's pocket at (24,39) stays out of reach; flight down column 24 stops at (24,35).
--   open: ten ordinary landing spots across the three regions still land and walk, among them
--     Cherrygrove City's island reached only by Surf (a landing over its water is refused first,
--     the control for the message and sound) and Route 8's ledge behind a Cut tree.
--   old save: a real save made on the ROM before this change, standing in Ecruteak City's pocket
--     at (8,39), continues on foot; the Sky Charm lifts off, the pocket refuses a landing, and the
--     player flies out and lands on the open cell north.
--
-- Setup writes badges, gives the Sky Charm on Select and warps by the debug menu; every takeoff,
-- flight, landing and step uses real input. PW_POCKET_CASE=<text> runs matching cases.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/SkyCharmSealedPockets.lua pokemonworld.gba

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "SkyCharmSealedPockets")
local W = require("livewalk").new(S, F)

local HUB = 100
local OUT = os.getenv("PW_OUT") or "./"
local ONLY = os.getenv("PW_POCKET_CASE")
local ITEM_SKY_CHARM = 891
local FLAG_SYS_POKEMON_GET = 0x948
local FLAG_HOENN_FEATHER_BADGE = 0x948 + 0xC
local FLAG_KANTO_THUNDER_BADGE = 0xA40 + 0x0D
local FLAG_JOHTO_STORM_BADGE = 0x63FC
local SPECIES_MEW = 151
local MOVE_POUND = 1
local SE_BOO = 22
local POCKET_KEY_ITEMS, USM_ICO_BAG = 4, 2
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local REFUSAL = "You can't land here!"

local function flying() return F.r8(S.sFlightActive) ~= 0 end
local function on(g, m) return F.grp() == g and F.mapn() == m end
local function at(g, m, x, y)
  local px, py = F.pos()
  return on(g, m) and px == x and py == y
end
local function where()
  local x, y = F.pos()
  return string.format("%d/%d (%d,%d) flying=%s", F.grp(), F.mapn(), x, y, tostring(flying()))
end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function settle()
  for i = 1, 900 do
    if hasControl() then F.idle(10); if hasControl() then return true end end
    if i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return hasControl()
end

local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 200 do F.idle(4); if hasControl() then break end end
  F.idle(20)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for i = 1, 4 do le16(b, (moves and moves[i]) or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function setFlag(id) local b = { 0x29 }; le16(b, id); b[#b + 1] = 0x02; runScript(b) end
local function addItem(id) local b = { 0x44 }; le16(b, id); le16(b, 1); b[#b + 1] = 0x02; runScript(b) end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function repel() F.w16(F.sb1() + S.SaveBlock1.vars + (0x4021 - 0x4000) * 2, 250) end
-- The campaign a save in this map group would be playing: Hoenn below 34, Kanto below 75, Johto.
local function setCampaign(g)
  local r = 2
  if g < 34 then r = 3 elseif g < 75 then r = 1 end
  F.w32(S.gCurrentRegion, r)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, r)
end
local function d3(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end

-- Debug "Warp to map warp" to the map, with the destination overridden to the tile.
local function warpToCoords(g, m, x, y, tag)
  for _ = 1, 4 do
    F.dbg(); F.sel(0); F.sel(1); F.idle(20)
    F.spin(d3(g)); F.spin(d3(m))
    F.press("A", 2)
    for _ = 1, 400 do
      F.w8(S.sWarpDestination + 2, 0xFF)
      F.w16(S.sWarpDestination + 4, x)
      F.w16(S.sWarpDestination + 6, y)
      F.idle(1)
      if F.ow() and at(g, m, x, y) then F.idle(120); settle(); return true end
    end
    F.bOut(5)
  end
  F.shot(tag .. "_warpfail")
  return false
end

-- One tile in `dir`, flying or on foot.
local function move(dir)
  local g0, m0 = F.grp(), F.mapn()
  local x0, y0 = F.pos()
  for _ = 1, 30 do
    joypad.set({ [dir] = true }); emu.frameadvance()
    local x, y = F.pos()
    if x ~= x0 or y ~= y0 or F.grp() ~= g0 or F.mapn() ~= m0 then F.idle(20); return true end
  end
  F.idle(10)
  return false
end
-- Fly straight to column x or row y on the current map.
local function flyTo(axis, v)
  for _ = 1, 40 do
    local x, y = F.pos()
    local c = axis == "x" and x or y
    if c == v then return true end
    local dir
    if axis == "x" then dir = c < v and "Right" or "Left" else dir = c < v and "Down" or "Up" end
    if not move(dir) then return false end
  end
  return false
end
local function skyCharm()
  F.press("Select", 2); F.idle(150)
  for _ = 1, 10 do
    if hasControl() then break end
    F.press("B", 2); F.idle(40)
  end
  F.idle(20)
end
local function walkable()
  local x0, y0 = F.pos()
  for _, pair in ipairs({ { "Left", "Right" }, { "Right", "Left" }, { "Down", "Up" }, { "Up", "Down" } }) do
    if F.step(pair[1]) then
      F.step(pair[2])
      local x, y = F.pos()
      return x == x0 and y == y0
    end
  end
  return false
end
local function want(tag) return not ONLY or tag:find(ONLY, 1, true) end

local CH = {}
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
CH[0x00] = " "; CH[0xAD] = "."; CH[0xB4] = "'"; CH[0xAB] = "!"
local function shownText()
  local s = {}
  for i = 0, 199 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF then break end
    s[#s + 1] = CH[c] or " "
  end
  return table.concat(s)
end

-- SE_BOO started on its player: its header loaded with the clock reset, or the header changed to it.
local function booHeader() return F.r32(S.gSongTable + SE_BOO * 8) end
local function seWatch()
  local h0, c0 = F.r32(S.gMPlayInfo_SE1), F.r32(S.gMPlayInfo_SE1 + 12)
  local heard = false
  return function()
    local h, c = F.r32(S.gMPlayInfo_SE1), F.r32(S.gMPlayInfo_SE1 + 12)
    if h == booHeader() and (h0 ~= h or c < c0) then heard = true end
    c0 = c
    return heard
  end
end

-- Wait up to `frames` for the refusal message, listening for SE_BOO; returns the text and the sound.
local function awaitRefusal(frames, heard)
  local said, boo = "", false
  for _ = 1, frames do
    F.idle(1)
    boo = heard() or boo
    said = shownText()
    if said:find("here", 1, true) then break end
  end
  for _ = 1, 20 do F.idle(1); boo = heard() or boo end
  return said, boo
end

-- Press Select while flying. A refusal leaves its message, which B closes; a landing leaves none.
local function pressSelect(tag)
  F.w8(S.gStringVar4, 0xFF)
  local heard = seWatch()
  F.press("Select", 2)
  local said, boo = awaitRefusal(150, heard)
  F.shot(tag)
  for _ = 1, 10 do
    if hasControl() then break end
    F.press("B", 2); F.idle(40)
  end
  F.idle(20)
  return said, boo
end

local function refused(tag, g, m, x, y, said, boo)
  F.check(tag .. string.format(": the landing is refused, still flying over (%d,%d)", x, y),
    at(g, m, x, y) and flying(), where())
  F.check(tag .. ": with the Sky Charm's refusal message", said:find(REFUSAL, 1, true) == 1, "'" .. said .. "'")
  F.check(tag .. ": and its refusal sound", boo)
end

local function start(tag, g, m, x, y)
  -- Prevent wild encounters during arrival, before the first flight.
  repel()
  if not F.check(tag .. ": warped to the walker's tile", warpToCoords(g, m, x, y, tag), where()) then return false end
  setCampaign(g); instantText(); repel()
  skyCharm()
  return F.check(tag .. ": took off", flying(), where())
end

-- {tag, group, num, pocket cell, nearest open cell}
local POCKETS = {
  { "ecruteak", 85, 0, 8, 39, 8, 37 },
  { "lilycove", 0, 5, 77, 3, 72, 15 },
  { "route7", 37, 25, 20, 6, 18, 6 },
  { "route8", 37, 26, 3, 6, 8, 6 },
  { "route33", 80, 1, 37, 24, 31, 24 },
  -- Route 36's south edge has no neighbour below x 28, so the cell is reached flying west: facing
  -- south there, the camera's own edge check would refuse the landing on any ROM.
  { "route36", 83, 2, 27, 29, 28, 27 },
  { "route38", 85, 1, 32, 6, 32, 8 },
  { "route128", 0, 43, 82, 10, 82, 15 },
}

local function pocket(c)
  local tag, g, m, px, py, nx, ny = c[1], c[2], c[3], c[4], c[5], c[6], c[7]
  if not start(tag, g, m, nx, ny) then return end
  flyTo("y", py); flyTo("x", px)
  if not F.check(tag .. string.format(": flew over the pocket (%d,%d)", px, py), at(g, m, px, py) and flying(), where()) then
    return
  end
  refused(tag, g, m, px, py, pressSelect(tag .. "_pocket"))
  if not flying() then skyCharm() end -- landed in the pocket: lift off again to go on
  flyTo("x", nx); flyTo("y", ny)
  F.check(tag .. string.format(": flew back over the open cell (%d,%d)", nx, ny), at(g, m, nx, ny) and flying(), where())
  pressSelect(tag .. "_open")
  F.check(tag .. string.format(": lands on the open cell (%d,%d)", nx, ny), at(g, m, nx, ny) and not flying(), where())
  F.check(tag .. ": walkable after the landing", walkable(), where())
end

-- ------------------------------------------------------------------- harmless pockets
-- Sealed, but no walk from them shows a wrongly drawn seam: the landing works, and the player walks
-- to each edge of the pocket with the camera on it (the shots show what a walker sees there).
-- {tag, group, num, walker tile, landing cell, edge cells in walking order}
local HARMLESS = {
  { "route38_pasture", 85, 1, { 21, 13 }, { 21, 11 }, { { 18, 11 }, { 24, 11 }, { 21, 10 } } },
  { "mt_silver_snowfield", 97, 7, { 10, 40 }, { 10, 10 }, { { 0, 10 }, { 10, 0 }, { 54, 10 }, { 10, 63 } } },
  { "bellchime_forest_floor", 85, 3, { 30, 8 }, { 30, 2 }, { { 30, 0 }, { 67, 0 }, { 0, 2 }, { 0, 68 } } },
  { "lilycove_contest_hall", 0, 5, { 17, 8 }, { 17, 6 }, { { 6, 6 }, { 14, 0 }, { 17, 6 } } },
  { "fuchsia_pen", 37, 7, { 15, 6 }, { 15, 8 }, { { 13, 9 }, { 17, 8 } } },
}

-- A flying player can overlap a wandering NPC (such as Route 38's Doduo).
-- Both tiles of a moving object block landing until the step finishes.
local function occupied(x, y)
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if F.r8(o) & 1 ~= 0 and F.r8(o + S.ObjectEvent.localId) < 254 then -- skip player and follower
      for _, offset in ipairs({ 0, 4 }) do -- current and previous coordinates
        if F.rs16(o + S.ObjectEvent.x + offset) == x + 7
           and F.rs16(o + S.ObjectEvent.y + offset) == y + 7 then return true end
      end
    end
  end
  return false
end
local function waitForLanding(x, y)
  for _ = 1, 100 do
    if not occupied(x, y) then return end
    F.idle(12)
  end
end
local function harmless(c)
  local tag, g, m, from, to, edges = c[1], c[2], c[3], c[4], c[5], c[6]
  if not start(tag, g, m, from[1], from[2]) then return end
  flyTo("y", to[2]); flyTo("x", to[1])
  if not F.check(tag .. string.format(": flew over the pocket (%d,%d)", to[1], to[2]), at(g, m, to[1], to[2]) and flying(), where()) then
    return
  end
  waitForLanding(to[1], to[2])
  local said = pressSelect(tag .. "_landed")
  if not F.check(tag .. string.format(": lands in the pocket at (%d,%d), no refusal", to[1], to[2]),
    at(g, m, to[1], to[2]) and not flying() and not said:find(REFUSAL, 1, true), where() .. " '" .. said .. "'") then
    return
  end
  for _, e in ipairs(edges) do
    repel()
    local ok = false
    for _ = 1, 5 do -- a wandering Pokemon may stand on the edge cell for a while
      ok = W.go(e[1], e[2], tag)
      if ok then break end
      F.idle(120)
    end
    F.shot(string.format("%s_edge_%d_%d", tag, e[1], e[2]))
    F.check(tag .. string.format(": walks to the pocket's edge (%d,%d) on the same map", e[1], e[2]),
      ok and at(g, m, e[1], e[2]) and not flying(), where())
  end
end

-- ------------------------------------------------------------------- the Bag's Use
local function inBag() return F.cb2() == (S.CB2_BagMenuRun & ~1) end
local function openKeyItemsOn(slot)
  F.w8(S.gBagPosition + 5, POCKET_KEY_ITEMS)
  F.w16(S.gBagPosition + 8 + POCKET_KEY_ITEMS * 2, slot)
  F.w16(S.gBagPosition + 18 + POCKET_KEY_ITEMS * 2, 0)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_BAG) then return false end
  F.press("A", 2)
  for _ = 1, 150 do
    if inBag() then F.idle(60); return true end
    F.idle(2)
  end
  return false
end
local function backToField()
  for _ = 1, 40 do
    if F.ow() then break end
    F.press("B", 2); F.idle(20)
  end
  F.idle(60)
  settle()
  return F.ow()
end

local function bag()
  local tag = "bag"
  if not start(tag, 85, 0, 8, 37) then return end
  flyTo("y", 39)
  if not F.check(tag .. ": flew over the pocket (8,39)", at(85, 0, 8, 39) and flying(), where()) then return end
  local slot = F.keyItemSlot(ITEM_SKY_CHARM)
  F.check(tag .. ": the Sky Charm is in the Key Items pocket", slot >= 0, slot)
  if not F.check(tag .. ": the Bag opens on the Sky Charm", openKeyItemsOn(slot)) then return end
  F.w8(S.gStringVar4, 0xFF)
  local heard = seWatch()
  F.press("A", 2); F.idle(40) -- action menu: Use | Register / Cancel
  F.press("A", 2)             -- Use
  local said, boo = awaitRefusal(200, heard)
  F.shot(tag .. "_refused")
  F.check(tag .. ": back on the field", backToField(), string.format("cb2=%08X", F.cb2()))
  refused(tag, 85, 0, 8, 39, said, boo)
  if not flying() then skyCharm() end
  flyTo("y", 37)
  waitForLanding(8, 37) -- Vulpix also wanders over the Bag landing.
  if not F.check(tag .. ": the Bag opens again over (8,37)", at(85, 0, 8, 37) and flying() and openKeyItemsOn(slot), where()) then
    return
  end
  F.press("A", 2); F.idle(40)
  F.press("A", 2); F.idle(30)
  for _ = 1, 300 do if F.ow() then break end; F.idle(2) end
  F.idle(150)
  settle()
  F.shot(tag .. "_landed")
  F.check(tag .. ": the Bag's Use lands on the open cell (8,37)", at(85, 0, 8, 37) and not flying(), where())
end

-- ------------------------------------------------------------------- Route 5 stays closed
local function route5()
  local tag = "route5"
  if not start(tag, 37, 23, 25, 32) then return end
  flyTo("x", 24)
  for _ = 1, 10 do if not move("Down") then break end end
  F.shot(tag .. "_stop")
  F.check(tag .. ": flying down column 24 stops at (24,35)", at(37, 23, 24, 35) and flying(), where())
  F.check(tag .. ": a second press Down is refused, (24,39) out of reach", not move("Down") and at(37, 23, 24, 35), where())
  flyTo("y", 32); flyTo("x", 25)
  pressSelect(tag .. "_landed")
  F.check(tag .. ": lands back at (25,32)", at(37, 23, 25, 32) and not flying(), where())
end

-- ------------------------------------------------------------------- ordinary landings
-- {tag, group, num, walker tile, landing cell, water cell on the way or nil}
local OPEN = {
  { "hoenn_route101", 0, 16, 14, 10, 10, 10 },
  { "hoenn_petalburg", 0, 0, 11, 15, 15, 15 },
  { "hoenn_rustboro", 0, 3, 20, 34, 20, 30 },
  { "kanto_pallet", 37, 0, 8, 10, 12, 10 },
  { "kanto_cerulean", 37, 3, 20, 20, 24, 20 },
  { "kanto_route8_behind_cut_tree", 37, 26, 40, 7, 40, 14 },
  { "johto_new_bark", 75, 0, 19, 17, 15, 17 },
  { "johto_goldenrod", 83, 0, 33, 23, 29, 23 },
  { "johto_route30", 75, 3, 33, 30, 29, 30 },
  { "johto_cherrygrove_surf_island", 75, 1, 26, 18, 14, 18, 20 },
}

local function open(c)
  local tag, g, m, tx, ty, sx, sy, water = c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8]
  if not start(tag, g, m, tx, ty) then return end
  local axis = tx == sx and "y" or "x"
  if water then
    flyTo("x", water)
    refused(tag .. "_water", g, m, water, sy, pressSelect(tag .. "_water"))
  end
  flyTo(axis, axis == "x" and sx or sy)
  F.check(tag .. string.format(": flew over (%d,%d)", sx, sy), at(g, m, sx, sy) and flying(), where())
  pressSelect(tag .. "_landed")
  F.check(tag .. string.format(": lands at (%d,%d)", sx, sy), at(g, m, sx, sy) and not flying(), where())
  F.check(tag .. ": walkable after the landing", walkable(), where())
end

-- ------------------------------------------------------------------- a save from the older ROM
local function continueFixture(name, g, m)
  local f = io.open(here .. "fixtures/" .. name .. ".srm", "rb")
  if not f then return false, "no fixture" end
  local img = f:read("a"); f:close()
  local p = OUT .. name .. ".sav"
  f = assert(io.open(p, "wb")); f:write(img:sub(1, 0x20000)); f:close()
  client.loadsave(p)
  client.reboot_core()
  F.idle(60)
  if not F.boot(nil, true) then return false, "no boot" end
  settle()
  F.idle(30)
  return on(g, m), where()
end

local function oldSave()
  local tag = "old_save"
  local ok, why = continueFixture("v15_p21_ecruteak_pocket", 85, 0)
  if not F.check(tag .. ": the older ROM's save continues in Ecruteak City", ok, why) then return end
  instantText()
  F.shot(tag .. "_continued")
  F.check(tag .. ": on foot in the pocket at (8,39)", at(85, 0, 8, 39) and not flying(), where())
  F.check(tag .. ": the saved party", F.r8(S.gPartiesCount) == 1, "count " .. F.r8(S.gPartiesCount))
  F.check(tag .. ": the Sky Charm is still on Select",
    F.r16(F.sb1() + S.SaveBlock1.registeredItem) == ITEM_SKY_CHARM, F.r16(F.sb1() + S.SaveBlock1.registeredItem))
  F.check(tag .. ": control after Continue", hasControl())
  F.check(tag .. ": no crash screen after Continue", not F.reportCrash(tag))
  F.check(tag .. ": the pocket walks", move("Left") and move("Right") and at(85, 0, 8, 39), where())
  skyCharm()
  F.check(tag .. ": the Sky Charm lifts off in the pocket", flying() and at(85, 0, 8, 39), where())
  refused(tag, 85, 0, 8, 39, pressSelect(tag .. "_pocket"))
  if not flying() then skyCharm() end
  flyTo("y", 37)
  pressSelect(tag .. "_landed")
  F.check(tag .. ": flies out and lands on the open cell (8,37)", at(85, 0, 8, 37) and not flying(), where())
  F.check(tag .. ": walkable after the landing", walkable(), where())
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  for i = 0, 6 * S.Pokemon.size - 4, 4 do F.w32(S.gParties + i, 0) end
  F.w8(S.gPartiesCount, 0)
  createMon(SPECIES_MEW, 100, { MOVE_POUND })
  setFlag(FLAG_SYS_POKEMON_GET)
  setFlag(FLAG_HOENN_FEATHER_BADGE)
  setFlag(FLAG_KANTO_THUNDER_BADGE)
  setFlag(FLAG_JOHTO_STORM_BADGE)
  addItem(ITEM_SKY_CHARM)
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_SKY_CHARM)

  local cases = {}
  for _, c in ipairs(OPEN) do cases[#cases + 1] = { c[1], function() open(c) end } end
  for _, c in ipairs(POCKETS) do cases[#cases + 1] = { c[1], function() pocket(c) end } end
  for _, c in ipairs(HARMLESS) do cases[#cases + 1] = { c[1], function() harmless(c) end } end
  cases[#cases + 1] = { "bag", bag }
  cases[#cases + 1] = { "route5", route5 }
  cases[#cases + 1] = { "old_save", oldSave }
  for _, c in ipairs(cases) do
    if want(c[1]) then
      F.L("== " .. c[1])
      local ok, err = pcall(c[2])
      if not ok then F.check(c[1] .. ": ran without a Lua error", false, tostring(err)) end
      if F.reportCrash(c[1]) then break end
    end
  end
  F.check("no crash screen", not F.crashSeen and not F.reportCrash("end"))
  F.finish()
end)

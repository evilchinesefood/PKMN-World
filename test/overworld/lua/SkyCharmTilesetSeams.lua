-- A Sky Charm flier stops short of every map seam whose far side this map's tilesets draw wrongly
-- (issue #1150). The engine draws a connected map's edge cells with the current map's tilesets, so
-- where two maps use different tilesets a flier's camera showed the neighbour as garbage. The
-- generated table src/data/flight_seams.h (test/overworld/GenFlightSeams.py) keeps the flier a
-- screen's width back from each such seam: at most 7 columns from an east or west seam and 5 rows
-- from a north or south one, less where fewer wrong cells reach the screen.
--
--   blocked: the eight seams the issue lists stop where the table says, still in flight on the same
--     map, and a second press the same way is refused. Each stop is shot; the shots must show no
--     garbage. Ecruteak City checks a corner, two edges at once. Violet City checks a step across a
--     seam into Route 31's own closed strip, refused one tile before the edge.
--   open: three seams that draw correctly, one per region, still fly to the edge and across.
--   split: fly across the last row of one neighbour and the first row of the next.
--   border: fly from Route 39 to Route 38 and back. The four rows above the farm must look
--     exactly as they did before crossing, with no leftover soil from Route 38.
--   old save: a real save made on the ROM before this change, landed in Route 5's sealed pocket at
--     (24,39), now inside the closed strip. It continues on foot, the pocket walks, the Sky Charm
--     lifts off, every step that goes deeper or sideways inside the strip is refused, and flight
--     climbs out north, cannot drop back in, and lands outside.
--
-- Setup writes badges, gives the Sky Charm on Select and warps by the debug menu; every takeoff,
-- flight, landing and step uses real input. PW_SEAM_CASE=<text> runs matching cases.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/SkyCharmTilesetSeams.lua pokemonworld.gba

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "SkyCharmTilesetSeams")

local HUB = 100
local OUT = os.getenv("PW_OUT") or "./"
local ONLY = os.getenv("PW_SEAM_CASE")
local ITEM_SKY_CHARM = 891
local FLAG_SYS_POKEMON_GET = 0x948
local FLAG_HOENN_FEATHER_BADGE = 0x948 + 0xC
local FLAG_KANTO_THUNDER_BADGE = 0xA40 + 0x0D
local FLAG_JOHTO_STORM_BADGE = 0x63FC
local SPECIES_MEW = 151
local MOVE_POUND = 1
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2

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

-- One tile in `dir`, flying or on foot; a map seam counts, since the map changes across it.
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
-- Fly in `dir` until the player stops or `limit` tiles pass.
local function pressOn(dir, limit)
  for _ = 1, limit do if not move(dir) then break end end
  F.idle(20)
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
local function want(tag) return not ONLY or tag:find(ONLY, 1, true) end

local function start(tag, g, m, x, y)
  if not F.check(tag .. ": warped to the walker's tile", warpToCoords(g, m, x, y, tag), where()) then return false end
  setCampaign(g); instantText(); repel()
  skyCharm()
  return F.check(tag .. ": took off", flying(), where())
end

-- Fly `dir` until stopped; the stop must be (sx, sy) on the same map, still flying, and a second
-- press the same way must be refused.
local function stopsAt(tag, g, m, dir, sx, sy)
  pressOn(dir, 25)
  F.shot(tag .. "_stop")
  F.check(tag .. string.format(": flying %s stops at (%d,%d) on the same map", dir, sx, sy),
    at(g, m, sx, sy) and flying(), where())
  local moved = move(dir)
  F.check(tag .. ": a second press " .. dir .. " is refused", not moved and at(g, m, sx, sy) and flying(), where())
end

-- {tag, group, num, walker tile, {axis, value} to fly to first or nil, direction, expected stop}
local BLOCKED = {
  { "route34_ilex", 80, 2, 29, 84, { "x", 46 }, "Down", 46, 84 },
  { "route22_route23", 37, 41, 5, 6, nil, "Up", 5, 5 },
  { "route6_saffron", 37, 24, 12, 6, { "x", 11 }, "Up", 11, 3 },
  { "route5_saffron", 37, 23, 25, 32, nil, "Down", 25, 35 },
  { "route7_saffron", 37, 25, 18, 5, nil, "Right", 20, 5 },
  { "route8_saffron", 37, 26, 8, 5, nil, "Left", 3, 5 },
  { "route111_route112", 0, 26, 9, 45, nil, "Left", 4, 45 },
  { "route38_ecruteak", 85, 1, 41, 7, { "y", 5 }, "Right", 44, 5 },
  { "violet_route31", 75, 6, 49, 46, nil, "Right", 52, 46 },
}

local function blocked(c)
  local tag, g, m = c[1], c[2], c[3]
  if not start(tag, g, m, c[4], c[5]) then return end
  if c[6] then F.check(tag .. ": flew to the seam's line", flyTo(c[6][1], c[6][2]), where()) end
  stopsAt(tag, g, m, c[7], c[8], c[9])
end

local function ecruteakCorner()
  local tag = "ecruteak_corner"
  if not start(tag, 85, 0, 53, 37) then return end
  stopsAt(tag .. "_east", 85, 0, "Right", 58, 37)
  stopsAt(tag .. "_south", 85, 0, "Down", 58, 55)
  F.check(tag .. ": east is still refused in the corner", not move("Right") and at(85, 0, 58, 55), where())
end

-- {tag, group, num, walker tile, {axis, value}, edge tile, direction, neighbour, its first tile}
local OPEN = {
  { "hoenn_route101_oldale", 0, 16, 5, 4, { "x", 2 }, 2, 0, "Up", 0, 10, 2, 19 },
  { "kanto_route1_pallet", 37, 19, 5, 35, nil, 5, 39, "Down", 37, 0, 5, 0 },
  { "johto_route30_cherrygrove", 75, 3, 24, 53, { "x", 10 }, 10, 57, "Down", 75, 1, 19, 0 },
}

-- Two maps share the same side of each route. The junctions are above impassable terrain.
local SPLIT = {
  { "split_route111_route113", 0, 26, 0, 10, { "y", 19 }, 0, 19, "Left", 0, 28, 99, 19 },
  { "split_route111_route112", 0, 26, 0, 28, { "y", 20 }, 0, 20, "Left", 0, 27, 39, 0 },
  { "split_route124_route125", 0, 39, 73, 44, { "y", 39 }, 79, 39, "Right", 0, 40, 0, 39 },
  { "split_route124_mossdeep", 0, 39, 73, 44, { "y", 40 }, 79, 40, "Right", 0, 6, 0, 0 },
}

local function openSeam(c)
  local tag, g, m, ex, ey, dir = c[1], c[2], c[3], c[7], c[8], c[9]
  if not start(tag, g, m, c[4], c[5]) then return end
  if c[6] then flyTo(c[6][1], c[6][2]) end
  local axis, v = (dir == "Up" or dir == "Down") and "y" or "x", (dir == "Up" or dir == "Down") and ey or ex
  flyTo(axis, v)
  F.shot(tag .. "_edge")
  F.check(tag .. string.format(": flew to the edge (%d,%d)", ex, ey), at(g, m, ex, ey) and flying(), where())
  move(dir)
  F.check(tag .. string.format(": and across into %d/%d (%d,%d), still flying", c[10], c[11], c[12], c[13]),
    at(c[10], c[11], c[12], c[13]) and flying(), where())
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
  local ok, why = continueFixture("v15_p19_route5_pocket", 37, 23)
  if not F.check(tag .. ": the older ROM's save continues on Route 5", ok, why) then return end
  F.shot(tag .. "_continued")
  F.check(tag .. ": on foot in the pocket at (24,39)", at(37, 23, 24, 39) and not flying(), where())
  F.check(tag .. ": the saved party", F.r8(S.gPartiesCount) == 1, "count " .. F.r8(S.gPartiesCount))
  F.check(tag .. ": the Sky Charm is still on Select",
    F.r16(F.sb1() + S.SaveBlock1.registeredItem) == ITEM_SKY_CHARM, F.r16(F.sb1() + S.SaveBlock1.registeredItem))
  F.check(tag .. ": control after Continue", hasControl())
  F.check(tag .. ": no crash screen after Continue", not F.reportCrash(tag))
  move("Down")
  F.check(tag .. ": walking south stays on Route 5", on(37, 23), where())
  F.check(tag .. ": the pocket walks", move("Left") and move("Right") and at(37, 23, 24, 39), where())

  skyCharm()
  F.check(tag .. ": the Sky Charm lifts off inside the strip", flying() and at(37, 23, 24, 39), where())
  F.check(tag .. ": west along the strip is refused", not move("Left") and at(37, 23, 24, 39), where())
  F.check(tag .. ": east along the strip is refused", not move("Right") and at(37, 23, 24, 39), where())
  F.check(tag .. ": south is refused", not move("Down") and at(37, 23, 24, 39), where())
  for _ = 1, 4 do move("Up") end
  F.shot(tag .. "_out")
  F.check(tag .. ": four steps north climb out to (24,35)", at(37, 23, 24, 35) and flying(), where())
  F.check(tag .. ": and flight cannot drop back in", not move("Down") and at(37, 23, 24, 35), where())
  move("Right"); flyTo("y", 32)
  skyCharm()
  F.shot(tag .. "_landed")
  F.check(tag .. ": lands outside the strip at (25,32)", at(37, 23, 25, 32) and not flying(), where())
  F.check(tag .. ": walkable after the landing", F.step("Up") and F.step("Down"), where())
end

-- At row zero, the top four full rows of border are metatile rows 3..6 in the camera's
-- circular buffer. Read all three layers, compensating for the camera's scroll position.
local function farmBorder()
  local left, top = F.r8(S.sFieldCameraOffset + 2), F.r8(S.sFieldCameraOffset + 3)
  local tiles = {}
  for _, buf in ipairs({ S.gOverworldTilemapBuffer_Bg1, S.gOverworldTilemapBuffer_Bg2, S.gOverworldTilemapBuffer_Bg3 }) do
    local base = F.r32(buf)
    for y = 6, 13 do
      local row = (top + y) % 32 * 32
      for x = 0, 29 do
        tiles[#tiles + 1] = F.r16(base + (row + (left + x) % 32) * 2)
      end
    end
  end
  return table.concat(tiles, ",")
end

local function farmRoundTrip()
  if not start("farm_border", 85, 2, 36, 20) then return end
  if not F.check("farm: reach Route 39's northeast corner",
    flyTo("y", 0) and flyTo("x", 39) and at(85, 2, 39, 0) and flying(), where()) then return end
  F.shot("farm_before")
  local before = farmBorder()
  pressOn("Right", 9)
  if not F.check("farm: fly east into Route 38", at(85, 1, 8, 0) and flying(), where()) then return end
  pressOn("Left", 9)
  if not F.check("farm: return to the same corner", at(85, 2, 39, 0) and flying(), where()) then return end
  F.check("farm: Route 39's border is unchanged after the round trip", farmBorder() == before)
  F.idle(24) -- Let the route name finish sliding in for the screenshot.
  F.shot("farm_return")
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
  for _, c in ipairs(BLOCKED) do cases[#cases + 1] = { c[1], function() blocked(c) end } end
  cases[#cases + 1] = { "ecruteak_corner", ecruteakCorner }
  for _, c in ipairs(OPEN) do cases[#cases + 1] = { c[1], function() openSeam(c) end } end
  cases[#cases + 1] = { "old_save", oldSave }
  cases[#cases + 1] = { "farm_border", farmRoundTrip }
  for _, c in ipairs(SPLIT) do
    cases[#cases + 1] = { c[1], function()
      openSeam(c)
      F.idle(40)
      F.shot(c[1] .. "_arrival")
    end }
  end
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

-- Stepping over a map connection redraws the neighbour's cells with the tilesets it brings in.
-- Before, the cells already on screen kept the tile entries of the map just left, read through the
-- new map's tiles and palettes: north of the Olivine port the sailboat became a square of scraps,
-- and it stayed one until it scrolled off.
--
-- Each case is warped to a few cells from the edge (setup) and crosses it with the D-pad; the
-- Cherrygrove case first takes off on the Sky Charm, from where the far side of the town shows. On
-- the first cell of the new map and three steps in, every tile of the camera's view, on all three
-- layers, must be the one the loaded grid and the loaded map's tilesets give for its cell. Loading
-- the same spot afresh must put the same secondary metatiles in view: one kept from a map that is no
-- neighbour of the new map (Route 30's houses, seen from Route 29) would draw as something else.
package.path = "test/overworld/lua/?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "SeamCrossingRedraw")

local HUB = 100
local CASES = {
  -- name, group, map, x, y, key, group and map beyond the edge, rows to fly up before it
  { "port_to_olivine", 88, 9, 1, 2, "Up", 87, 0 },
  { "olivine_to_port", 87, 0, 6, 71, "Down", 88, 9 },
  { "safari_entrance_to_area", 96, 4, 14, 2, "Up", 96, 6 },
  { "safari_area_to_entrance", 96, 6, 18, 28, "Down", 96, 4 },
  { "cherrygrove_to_route29_flight", 75, 1, 60, 11, "Right", 75, 2, 9 },  -- fly up nine rows first
}
local ITEM_SKY_CHARM = 891

local function where() return string.format("%d.%d (%d,%d)", F.grp(), F.mapn(), F.pos()) end

-- warp group map x y, waitstate, end, run from EWRAM.
local function warp(g, m, x, y)
  local buf = S.gStringVar4 + 900
  for i, v in ipairs({ 0x39, g, m, 0xFF, x & 255, x >> 8, y & 255, y >> 8, 0x27, 0x02 }) do F.w8(buf + i - 1, v) end
  F.w8(S.sLockFieldControls, 1)
  F.w8(S.sGlobalScriptContext, 0); F.w8(S.sGlobalScriptContext + 1, 1); F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, buf)
  F.w8(S.sGlobalScriptContextStatus, 0)
  for _ = 1, 200 do F.idle(1); if not F.ow() then break end end
  for _ = 1, 600 do
    F.idle(1)
    if F.ow() and F.grp() == g and F.mapn() == m and F.r8(S.sLockFieldControls) == 0 then break end
  end
  F.idle(60)
  local px, py = F.pos()
  return F.grp() == g and F.mapn() == m and px == x and py == y
end

local function script(bytes)
  local buf = S.gStringVar4 + 900
  for i, v in ipairs(bytes) do F.w8(buf + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0); F.w8(S.sGlobalScriptContext + 1, 1); F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, buf)
  F.w8(S.sGlobalScriptContextStatus, 0)
  F.idle(30)
end
-- setflag for the Storm Badge, giveitem, end; then the real Select button lifts off.
local function takeOff()
  script({ 0x29, 0xFC, 0x63, 0x44, ITEM_SKY_CHARM & 255, ITEM_SKY_CHARM >> 8, 1, 0, 0x02 })
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_SKY_CHARM)
  F.press("Select", 2); F.idle(150)
  return F.r8(S.sFlightActive) == 1
end

-- One cell with the D-pad, however long the turn or the map load takes.
local function step(key)
  local x0, y0 = F.pos()
  local m0 = F.mapn()
  for _ = 1, 60 do
    joypad.set({ [key] = true }); emu.frameadvance()
    local x, y = F.pos()
    if x ~= x0 or y ~= y0 or F.mapn() ~= m0 then F.idle(40); return true end
  end
  return false
end

-- The metatile of a grid cell, and the border's where no map owns the cell.
local function metatileAt(x, y)
  local v = F.r16(F.r32(S.gBackupMapLayout + 8) + (F.r32(S.gBackupMapLayout) * y + x) * 2) & 0x3FF
  if v ~= 0x3FF then return v end
  local border = F.r32(F.r32(S.gMapHeader) + 8)
  return F.r16(border + (((x + 1) & 1) + ((y + 1) & 1) * 2) * 2) & 0x3FF
end

-- Tiles of the 15x11 cells in view that are not what DrawMetatile puts there, and the first such cell.
local PRIMARY = 640   -- metatiles in a Johto primary tileset
local METATILES = 0xC -- Tileset.metatiles
local function stale()
  local layout = F.r32(S.gMapHeader)
  local primary, secondary = F.r32(F.r32(layout + 16) + METATILES), F.r32(F.r32(layout + 20) + METATILES)
  local left, top = F.r8(S.sFieldCameraOffset + 2), F.r8(S.sFieldCameraOffset + 3)
  local bg1, bg2, bg3 = F.r32(S.gOverworldTilemapBuffer_Bg1), F.r32(S.gOverworldTilemapBuffer_Bg2), F.r32(S.gOverworldTilemapBuffer_Bg3)
  local px, py = F.pos()
  local n, first = 0, "all right"
  for y = 4, 25 do
    for x = 0, 29 do
      local id = metatileAt(px + x // 2, py + y // 2)
      local base = id < PRIMARY and primary + id * 16 or secondary + (id - PRIMARY) * 16
      local quarter = (y % 2 * 2 + x % 2) * 2
      local low, high = F.r16(base + quarter), F.r16(base + 8 + quarter)
      local at = ((top + y) % 32 * 32 + (left + x) % 32) * 2
      local t1, t2, t3 = F.r16(bg1 + at), F.r16(bg2 + at), F.r16(bg3 + at)
      if not ((t3 == low and t2 == 0 and t1 == high) or (t3 == low and t2 == high and t1 == 0)
              or (t3 == 0x3014 and t2 == low and t1 == high)) then
        if n == 0 then first = string.format("metatile %d at (%d,%d) from the player", id, x // 2 - 7, y // 2 - 7) end
        n = n + 1
      end
    end
  end
  return n, first
end

-- The secondary tileset's metatiles in view, by place.
local function secondaries()
  local px, py = F.pos()
  local out = {}
  for y = 2, 12 do
    for x = 0, 14 do
      local id = metatileAt(px + x, py + y)
      out[#out + 1] = id >= PRIMARY and id or 0
    end
  end
  return out
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  local anchor = F.out .. "seam_anchor.ss"
  client.savestate(anchor)
  for _, c in ipairs(CASES) do
    local name, g, m, x, y, key, g2, m2, climb = table.unpack(c)
    client.loadstate(anchor); F.idle(5)
    if F.check(name .. ": start", warp(g, m, x, y), where()) then
      if climb then
        F.check(name .. ": in flight", takeOff())
        for _ = 1, climb do step("Up") end
      end
      for _ = 1, 6 do if F.mapn() == m and F.grp() == g then step(key) end end
      if F.check(name .. ": crossed the seam", F.grp() == g2 and F.mapn() == m2, where()) then
        F.shot(name .. "_crossed")
        for _, spot in ipairs({ "at the edge", "three steps in" }) do
          if spot ~= "at the edge" then for _ = 1, 3 do step(key) end end
          local n, first = stale()
          F.check(name .. ": drawn with the new map's tiles " .. spot, n == 0, n .. " of 660 wrong, " .. first)
        end
        local kept, px, py = secondaries(), F.pos()
        client.loadstate(anchor); F.idle(5)
        if F.check(name .. ": loaded afresh", warp(g2, m2, px, py), where()) then
          local n = 0
          for i, id in ipairs(secondaries()) do if id ~= kept[i] then n = n + 1 end end
          F.check(name .. ": the same secondary metatiles in view", n == 0, n .. " of 165 cells differ")
        end
      end
    end
  end
  F.finish()
end)

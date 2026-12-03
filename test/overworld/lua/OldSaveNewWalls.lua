-- A save made before #870 on a tile that is a wall on this ROM, resumed by Continue.
--
-- Between 8024639d41 and this ROM, single cells of four layouts turned from open floor into walls
-- (TwoIsland (32,10), the Johto Safari Zone's middle area (21,27), Hoenn's Safari Zone South (30,34),
-- Johto Route 23 (19,21)) and the Goldenrod Game Corner gained the Voltorb Flip table, which walls in
-- (18..19,10..11) and puts an object on (18,10). A save standing on one of those cells keeps its
-- saved view of the old floor around it, unless Continue reloads the map in place (the Game Corner
-- also gained an object, so it does), in which case this ROM's walls are under and around the
-- player at once.
--
-- Each fixture is a new game on 8024639d41 (ROM MD5 decd404b55899b5d607875dbecac8ded) warped onto
-- the cell and saved from the Start menu. After Continue the player must have control on the saved
-- map, stand on an open tile, and walk out with real input: a breadth-first search over the live
-- map grid (collision, elevation and objects) must find a path to one of the map's warps or to a
-- cell outside the saved view, and the walk along it must arrive. One step is not enough: the old
-- floor can be an island inside this ROM's walls.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/OldSaveNewWalls.lua pokemonworld.gba
-- PW_WALL_CASE=<fixture suffix> runs one fixture.

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "OldSaveNewWalls")

local CONTEXT_SHUTDOWN = 2
local OUT = os.getenv("PW_OUT") or "./"
local MAP_OFFSET = 7
local OBJ_STRIDE = S.ObjectEvent.stride

-- fixture suffix, map group, map number, saved tile
local CASES = {
  { "gamecorner_19_10", 84, 12, 19, 10 },
  { "gamecorner_18_10", 84, 12, 18, 10 },
  { "gamecorner_18_11", 84, 12, 18, 11 },
  { "gamecorner_19_11", 84, 12, 19, 11 },
  { "johto_route23", 99, 11, 19, 21 },
  { "johto_safari_mid", 96, 6, 21, 27 },
  { "hoenn_safari_south", 26, 3, 30, 34 },
  { "two_island", 37, 13, 32, 10 },
}

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function awaitControl(n) for _ = 1, n do if hasControl() then return true end; F.idle(1) end; return hasControl() end

local function grid() return F.r32(S.gBackupMapLayout), F.r32(S.gBackupMapLayout + 4), F.r32(S.gBackupMapLayout + 8) end
local function block(x, y)
  local w, h, map = grid()
  local gx, gy = x + MAP_OFFSET, y + MAP_OFFSET
  if gx < 0 or gy < 0 or gx >= w or gy >= h then return 0x0C00 end
  return F.r16(map + 2 * (gx + w * gy))
end
local function collides(x, y) return (block(x, y) >> 10) & 3 ~= 0 end
local function elevation(x, y) return block(x, y) >> 12 end
local function where()
  local x, y = F.pos()
  return string.format("%d/%d (%d,%d) block %04X", F.grp(), F.mapn(), x, y, block(x, y))
end

-- Live objects other than the player and its follower, by map tile.
local function objectTiles()
  local t = {}
  local player = F.r8(S.gPlayerAvatar + 5)
  for i = 0, 15 do
    local o = S.gObjectEvents + i * OBJ_STRIDE
    local follower = F.r8(o + 8) == 0xFE
    if (F.r8(o) & 1) == 1 and i ~= player and not follower then
      local ox, oy = F.rs16(o + 0x10) - MAP_OFFSET, F.rs16(o + 0x12) - MAP_OFFSET
      t[ox .. "," .. oy] = true
    end
  end
  return t
end

local function warpTiles()
  local events = F.r32(S.gMapHeader + 4)
  local count, list = F.r8(events + 1), F.r32(events + 8)
  local t = {}
  for i = 0, count - 1 do
    t[F.rs16(list + i * 8) .. "," .. F.rs16(list + i * 8 + 2)] = true
  end
  return t, count
end

-- Breadth-first search on the live grid from the player's tile to a warp or to a cell outside the
-- saved view (more than 7 columns or 6 rows away). Returns the list of directions, or nil.
local DIRS = { { "Up", 0, -1 }, { "Down", 0, 1 }, { "Left", -1, 0 }, { "Right", 1, 0 } }
local function escapePath()
  local sx, sy = F.pos()
  local w, h = grid()
  local objs, warps = objectTiles(), warpTiles()
  local startElev = elevation(sx, sy)
  local prev, queue, head = { [sx .. "," .. sy] = false }, { { sx, sy, startElev } }, 1
  while head <= #queue do
    local x, y, e = queue[head][1], queue[head][2], queue[head][3]
    head = head + 1
    local key = x .. "," .. y
    if (x ~= sx or y ~= sy) and (warps[key] or math.abs(x - sx) > 7 or math.abs(y - sy) > 6) then
      local path, k = {}, key
      while prev[k] do table.insert(path, 1, prev[k][2]); k = prev[k][1] end
      return path, x, y
    end
    for _, d in ipairs(DIRS) do
      local nx, ny = x + d[2], y + d[3]
      local nk = nx .. "," .. ny
      if prev[nk] == nil and nx >= 0 and ny >= 0 and nx < w - 2 * MAP_OFFSET and ny < h - 2 * MAP_OFFSET
        and not objs[nk] and (not collides(nx, ny) or warps[nk]) then
        local ne = elevation(nx, ny)
        if e == 0 or ne == 0 or ne == 15 or ne == e then
          prev[nk] = { key, d[1] }
          queue[#queue + 1] = { nx, ny, (ne == 0 or ne == 15) and e or ne }
        end
      end
    end
  end
  return nil
end

local function walk(path, g, n)
  for i, dir in ipairs(path) do
    if F.grp() ~= g or F.mapn() ~= n then return true, i end
    local x0, y0 = F.pos()
    if not F.step(dir) then
      F.idle(30)
      if F.grp() ~= g or F.mapn() ~= n then return true, i end
      local x, y = F.pos()
      if x == x0 and y == y0 then return false, i end
    end
  end
  return true, #path
end

local function resumed(c)
  local tag, g, n, sx, sy = c[1], c[2], c[3], c[4], c[5]
  awaitControl(900); F.idle(60)
  F.shot(tag .. "_continued")
  F.L("  " .. tag .. " after Continue: " .. where())
  F.check(tag .. ": Continue lands on the saved map with control", F.grp() == g and F.mapn() == n and hasControl(), where())
  F.check(tag .. ": no crash", F.crashScreen() == nil)
  local x, y = F.pos()
  F.check(tag .. ": the player stands on an open tile", not collides(x, y) and not objectTiles()[x .. "," .. y], where())
  local path, tx, ty = escapePath()
  F.check(tag .. ": a path leads out of the saved view or to a warp", path ~= nil,
    path and string.format("%d steps to (%d,%d)", #path, tx, ty) or where())
  if path then
    local ok, at = walk(path, g, n)
    F.shot(tag .. "_walked_out")
    local px, py = F.pos()
    local left = F.grp() ~= g or F.mapn() ~= n
    F.check(tag .. ": the walk out arrives", ok and (left or (px == tx and py == ty)),
      string.format("step %d of %d, now %s", at, #path, where()))
  end
  F.check(tag .. ": control at the end", awaitControl(300) and F.crashScreen() == nil, where())
end

F.run(function()
  local only = os.getenv("PW_WALL_CASE") or ""
  for _, c in ipairs(CASES) do
    if only == "" or only == c[1] then
      local fixture = "v14_wall_" .. c[1]
      local f = io.open(here .. "fixtures/" .. fixture .. ".srm", "rb")
      local img = f and f:read("a")
      if f then f:close() end
      if F.check(fixture .. ": fixture present", img ~= nil and #img >= 0x20000) then
        local p = OUT .. fixture .. ".sav"
        f = assert(io.open(p, "wb")); f:write(img:sub(1, 0x20000)); f:close()
        client.loadsave(p)
        client.reboot_core()
        F.idle(60)
        if F.check(fixture .. ": Continue", F.boot(nil, true)) then resumed(c) end
      end
    end
  end
  F.finish()
end)

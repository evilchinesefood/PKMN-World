-- Ice Path B1F, the four boulders in every drop order, with real pushes.
-- Also: a save and Continue with a boulder half way to its hole,
-- and a seeded button mash while a boulder falls and while the player follows it down.
-- python3 test/overworld/johto-playthrough/run.py --suite IcePathOrders.lua
local here = (debug.getinfo(1, 'S').source:sub(2)):match('^(.*[/\\])')
package.path = here .. '?.lua;' .. here .. '../lua/?.lua;' .. assert(os.getenv('PW_PLAY_LUA')) .. '/?.lua;' .. package.path
local S = require('symbols')
local F = require('lib').new(S, os.getenv('PW_CASE_NAME') or 'IcePathOrders')
local N = require('nav')(F, S)
local C = require('pwconst')
local rocks = {
  { x = 13, y = 12, stopX = 13, stopY = 12, moves = 'LLUUUDLD' },
  { x = 14, y = 13, stopX = 12, stopY = 17, moves = 'RDDDULLLLLDR' },
  { x = 17, y = 11, stopX = 18, stopY = 7, moves = 'UULUURRUL' },
  { x = 23, y = 11, stopX = 19, stopY = 18, moves = 'RDDDDDLLLDLLL' },
}
local dirs = { D = 1, U = 2, L = 3, R = 4 }
local function env(k, d) local v = os.getenv(k); if v == nil or v == '' then return d end return v end

local function check(label, ok, detail)
  return F.check(label, ok, detail or string.format('%s (%d,%d)', N.mapName(), F.pos()))
end

local function fixtureFlag(id)
  local base = F.sb1() + S.SaveBlock1.flags
  if id >= C.FLAG_JOHTO_BASE then
    base = F.sb3() + S.SaveBlock3.johtoFlags
    id = id - C.FLAG_JOHTO_BASE
  end
  local a = base + id // 8
  F.w8(a, F.r8(a) | (1 << (id % 8)))
end

-- Push boulder `id` along `moves` from (x, y). Returns the tile it stops on, or nil once it falls.
local function pushAlong(id, x, y, moves, mash)
  for k in moves:gmatch('.') do
    local d = dirs[k]
    if not N.go(x - N.DX[d], y - N.DY[d]) then return x, y, 'cannot reach the pushing side for ' .. k end
    N.face(d)
    if not N.flag(C.FLAG_SYS_USE_STRENGTH) then
      N.press('A'); N.idle(20); N.settle()
      if not N.flag(C.FLAG_SYS_USE_STRENGTH) then return x, y, 'Strength did not activate' end
    end
    local moved = false
    for _ = 1, 80 do
      N.press(N.KEY[d], 1)
      local o = N.object(7 + id)
      if not o or o.x ~= x or o.y ~= y then moved = true; break end
    end
    if mash then mash() else N.idle(65) end
    x, y = x + N.DX[d], y + N.DY[d]
    local o = N.object(7 + id)
    if not moved or (o and (o.x ~= x or o.y ~= y)) then
      return x, y, string.format('push %s to (%d,%d) failed (object at %s)', k, x, y, o and (o.x .. ',' .. o.y) or 'gone')
    end
  end
  return x, y
end

-- Where each boulder stands and what is left of its route. Boulder 2 blocks the corridor from the
-- entrance, so an order that starts with another boulder first pushes boulder 2 PARK moves along
-- its own route and comes back to finish it in its turn.
local PARK = 3
local at
local function resetBoulders()
  at = {}
  for id, r in ipairs(rocks) do at[id] = { x = r.x, y = r.y, moves = r.moves } end
end
local function park(tag)
  local b = at[2]
  local x, y, err = pushAlong(2, b.x, b.y, b.moves:sub(1, PARK))
  if not check(tag .. ': boulder 2 is pushed out of the corridor', not err, err) then return false end
  b.x, b.y, b.moves = x, y, b.moves:sub(PARK + 1)
  return true
end
local function drop(id, tag)
  local b = at[id]
  local _, _, err = pushAlong(id, b.x, b.y, b.moves)
  local fell = N.flag(C['FLAG_ICE_PATH_BOULDER_' .. id .. '_DROPPED'])
  check(tag .. ': boulder ' .. id .. ' falls through its hole', not err and fell and not N.object(7 + id), err)
  return not err and fell
end

local function stops()
  local grid = N.liveGrid()
  local t = {}
  for id, r in ipairs(rocks) do
    local tile = grid.get(r.stopX, r.stopY)
    t[id] = (tile & 0xC00) ~= 0 and (tile & 0x3FF) == (C.METATILE_IcePath_FrozenBoulder or 0x33F)
  end
  return t
end

local function descend()
  if not N.go(24, 7) then return false end
  F.step('Up'); F.idle(180)
  local x, y = F.pos()
  return N.mapName() == 'IcePath_B2F' and x == 26 and y == 6
end

local function permutations(list)
  local out = {}
  local function rec(a, n)
    if n == 0 then out[#out + 1] = { table.unpack(a) } return end
    for i = 1, n do
      a[i], a[n] = a[n], a[i]
      rec(a, n - 1)
      a[i], a[n] = a[n], a[i]
    end
  end
  rec({ table.unpack(list) }, #list)
  return out
end

local function saveContinue(tag)
  local beforeX, beforeY = F.pos()
  F.w16(S.gSaveAttemptStatus, 0xFFFF)
  F.press('Start', 2); F.idle(60)
  if not F.selectStartIcon(7) then return check(tag .. ': open Save', false) end
  for frame = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= 0xFFFF then break end
    joypad.set(frame % 20 == 1 and { A = true } or {}); emu.frameadvance()
  end
  check(tag .. ': the game saves', F.r16(S.gSaveAttemptStatus) == 1)
  F.idle(90)
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({}); F.idle(60)
  if not check(tag .. ': Continue', F.boot(nil, true)) then return false end
  N.resetPlanCaches(); N.mapMemory = {}
  local x, y = F.pos()
  return check(tag .. ': Continue returns to the saved tile', x == beforeX and y == beforeY)
end

F.run(function()
  assert(F.boot(100))
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, 2)
  F.w32(S.gCurrentRegion, 2)
  fixtureFlag(C.FLAG_SYS_POKEMON_GET)
  assert(N.giveMon({ species = C.SPECIES_MACHAMP, level = 60, moves = { C.MOVE_STRENGTH } }))
  assert(F.warpTo(0, 9, 4, 0, 0, 8, 0, 0, 0, 94, 8, 'entry'))
  fixtureFlag(C.FLAG_JOHTO_BADGE_3)
  assert(N.checkpoint('entry'))
  local only = env('PW_DETOUR', '')

  -- Every order of the four drops the room allows, then the rink below. Boulder 2 stands in the
  -- only corridor from the entrance: it goes first, or boulder 1 goes first past a parked boulder 2
  -- and boulder 2 second. Boulders 3 and 4 cannot be reached until boulder 2 has fallen.
  for _, order in ipairs(permutations({ 1, 2, 3, 4 })) do
    local tag = table.concat(order)
    if (only == '' or only == tag) and (order[1] == 2 or (order[1] == 1 and order[2] == 2)) then
      assert(N.restore('entry'))
      resetBoulders()
      local ok = order[1] == 2 or park(tag)
      for n, id in ipairs(order) do
        if not ok then F.shot('order_' .. tag .. '_stuck'); break end
        ok = ok and drop(id, tag)
        if not ok then F.shot('order_' .. tag .. '_stuck'); break end
        -- The other boulders stay where they were and stay upstairs.
        for other = 1, 4 do
          local gone = false
          for k = 1, n do if order[k] == other then gone = true end end
          local o = N.object(7 + other)
          if not gone and o and (o.x ~= at[other].x or o.y ~= at[other].y) then
            check(tag .. ': boulder ' .. other .. ' did not move while ' .. id .. ' was pushed', false, o.x .. ',' .. o.y)
          end
          if N.flag(C['FLAG_ICE_PATH_BOULDER_' .. other .. '_DROPPED']) ~= gone then
            check(tag .. ': only the pushed boulders are marked dropped', false, 'boulder ' .. other)
          end
        end
      end
      if ok and check(tag .. ': descend by the ladder', descend()) then
        local s = stops()
        check(tag .. ': all four stops are frozen boulders', s[1] and s[2] and s[3] and s[4])
        check(tag .. ': slide to the middle ladder', N.go(15, 16) and N.takeWarp(16, 15) and N.mapName() == 'IcePath_B4F')
      end
      check(tag .. ': no crash', not F.crashScreen())
    end
  end

  if only == '' or only == 'extras' then
    -- Save with boulder 2 three pushes along, Continue, and finish the same route.
    assert(N.restore('entry'))
    local x, y, err = pushAlong(2, rocks[2].x, rocks[2].y, 'RDD')
    check('mid: boulder 2 is three pushes along', not err and x == 15 and y == 15, err)
    if saveContinue('mid') then
      local o = N.object(9)
      check('mid: the boulder is where it was left', o and o.x == 15 and o.y == 15, o and (o.x .. ',' .. o.y) or 'gone')
      check('mid: Strength is still active after Continue', N.flag(C.FLAG_SYS_USE_STRENGTH))
      local _, _, err2 = pushAlong(2, 15, 15, 'DULLLLLDR')
      check('mid: the rest of the route drops it', not err2 and N.flag(C.FLAG_ICE_PATH_BOULDER_2_DROPPED), err2)
      F.shot('mid_dropped')
    end

    -- Mash while each boulder falls, then mash while following it down its hole.
    local seed = tonumber(env('PW_JITTER', '1202'))
    local keys = { 'A', 'B', 'Start', 'Select', 'L', 'R', 'Up', 'Down', 'Left', 'Right' }
    for id = 1, 4 do
      assert(N.restore('entry'))
      math.randomseed(seed + id)
      local moves = rocks[id].moves
      resetBoulders()
      if id ~= 2 then drop(2, 'mash ' .. id) end
      local _, _, err3 = pushAlong(id, rocks[id].x, rocks[id].y, moves:sub(1, #moves - 1))
      local d = dirs[moves:sub(#moves)]
      local bx, by = rocks[id].x, rocks[id].y
      for k in moves:sub(1, #moves - 1):gmatch('.') do bx, by = bx + N.DX[dirs[k]], by + N.DY[dirs[k]] end
      if check('mash ' .. id .. ': boulder beside its hole', not err3, err3) and N.go(bx - N.DX[d], by - N.DY[d]) then
        N.face(d)
        for f = 1, 260 do
          local pad = {}
          if f <= 30 then pad[N.KEY[d]] = true end
          pad[keys[math.random(#keys)]] = true
          joypad.set(pad); emu.frameadvance()
        end
        joypad.set({})
        for _ = 1, 40 do if N.free() then break end F.press('B', 2); F.idle(20) end
        N.settle()
        check('mash ' .. id .. ': no crash', not F.crashScreen())
        check('mash ' .. id .. ': control returns', N.free(), string.format('seed %d', seed + id))
        local fell = N.flag(C['FLAG_ICE_PATH_BOULDER_' .. id .. '_DROPPED'])
        local o = N.object(7 + id)
        check('mash ' .. id .. ': the boulder is either dropped and gone or still upstairs',
          N.mapName() ~= 'IcePath_B1F' or (fell and not o) or (not fell and o ~= nil), string.format('seed %d fell=%s', seed + id, tostring(fell)))
        F.shot('mash_' .. id)
      end
    end
  end
  F.finish()
end)

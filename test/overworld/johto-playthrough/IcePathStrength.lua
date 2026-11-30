-- Stage the party and third Johto badge. Walk both floors with controller input.
-- python3 test/overworld/johto-playthrough/run.py --suite IcePathStrength.lua
local here = (debug.getinfo(1, 'S').source:sub(2)):match('^(.*[/\\])')
package.path = here .. '?.lua;' .. here .. '../lua/?.lua;' .. assert(os.getenv('PW_PLAY_LUA')) .. '/?.lua;' .. package.path
local S = require('symbols')
local F = require('lib').new(S, 'IcePathStrength')
local N = require('nav')(F, S)
local C = require('pwconst')
local rocks = {
  { x = 13, y = 12, stopX = 13, stopY = 12, moves = 'LLUUUDLD' },
  { x = 14, y = 13, stopX = 12, stopY = 17, moves = 'RDDDULLLLLDR' },
  { x = 17, y = 11, stopX = 18, stopY = 7, moves = 'UULUURRUL' },
  { x = 23, y = 11, stopX = 19, stopY = 18, moves = 'RDDDDDLLLDLLL' },
}
local dirs = { D = 1, U = 2, L = 3, R = 4 }

local function check(label, ok)
  F.check(label, ok, string.format('%s (%d,%d)', N.mapName(), F.pos()))
  assert(ok, label)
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

local function drop(id, moves)
  local x, y = rocks[id].x, rocks[id].y
  moves = moves or rocks[id].moves
  for k in moves:gmatch('.') do
    local d = dirs[k]
    assert(N.go(x - N.DX[d], y - N.DY[d]), 'reach the pushing side of boulder ' .. id)
    N.face(d)
    if not N.flag(C.FLAG_SYS_USE_STRENGTH) then
      N.press('A'); N.idle(20); N.settle()
      check('the party activates Strength at the boulder', N.flag(C.FLAG_SYS_USE_STRENGTH))
    end
    -- The player walks in place while the boulder advances. Release the direction
    -- as soon as the boulder moves, before it can be pushed a second time.
    local moved = false
    for _ = 1, 80 do
      N.press(N.KEY[d], 1)
      local o = N.object(7 + id)
      if not o or o.x ~= x or o.y ~= y then moved = true; break end
    end
    N.idle(65)
    x, y = x + N.DX[d], y + N.DY[d]
    local o = N.object(7 + id)
    assert(moved and (not o or (o.x == x and o.y == y)), 'push boulder ' .. id .. ' ' .. k .. ' to ' .. x .. ',' .. y)
  end
  local fell = N.flag(C['FLAG_ICE_PATH_BOULDER_' .. id .. '_DROPPED'])
  check('boulder ' .. id .. (moves == rocks[id].moves and ' falls through its hole' or ' stays upstairs after the bad push'),
    fell == (moves == rocks[id].moves))
end

local function descend()
  assert(N.go(24, 7))
  F.step('Up'); F.idle(180)
  local x, y = F.pos()
  return N.mapName() == 'IcePath_B2F' and x == 26 and y == 6
end

local function checkStops(want)
  local grid = N.liveGrid()
  for id, r in ipairs(rocks) do
    local tile = grid.get(r.stopX, r.stopY)
    local blocked = (tile & 0xC00) ~= 0
    local ice = grid.beh(tile & 0x3FF) == C.MB_ICE
    check('B2F stop ' .. id .. (want[id] and ' is solid' or ' is open ice'), blocked == (want[id] == true) and (blocked or ice))
  end
end

local function followBoulder(holeX, holeY, dir, landingX, landingY, stops)
  assert(N.go(holeX - N.DX[dir], holeY - N.DY[dir]))
  F.step(N.KEY[dir]); F.idle(220)
  local x, y = F.pos()
  check('follow the boulder through its hole onto B2F', N.mapName() == 'IcePath_B2F' and x == landingX and y == landingY)
  checkStops(stops)
  assert(N.go(26, 7))
  F.step('Up'); F.idle(180)
  check('slide back to the outside ladder and climb to B1F', N.mapName() == 'IcePath_B1F')
end

local function saveContinue()
  local beforeX, beforeY = F.pos()
  F.w16(S.gSaveAttemptStatus, 0xFFFF)
  F.press('Start', 2); F.idle(60)
  assert(F.selectStartIcon(7), 'open Save')
  for frame = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= 0xFFFF then break end
    joypad.set(frame % 20 == 1 and { A = true } or {}); emu.frameadvance()
  end
  check('save with one boulder downstairs', F.r16(S.gSaveAttemptStatus) == 1)
  F.idle(90)
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({}); F.idle(60)
  assert(F.boot(nil, true))
  local x, y = F.pos()
  check('Continue returns to the saved tile on B2F', N.mapName() == 'IcePath_B2F' and x == beforeX and y == beforeY)
end

F.run(function()
  assert(F.boot(100))
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, 2)
  F.w32(S.gCurrentRegion, 2)
  fixtureFlag(C.FLAG_SYS_POKEMON_GET)
  assert(N.giveMon({ species = C.SPECIES_MACHAMP, level = 60, moves = { C.MOVE_STRENGTH } }))
  assert(F.warpTo(0, 9, 4, 0, 0, 8, 0, 0, 0, 94, 8, 'entry'))
  assert(N.checkpoint('entry'))

  check('read the entrance notice and take the accessible skip', N.talkFrom(8, 19, 2) and N.mapName() == 'IcePath_B2F')
  checkStops({})
  check('the skip reaches the onward floor without Strength', N.takeWarp(16, 15) and N.mapName() == 'IcePath_B4F')
  assert(N.restore('entry'))
  assert(N.talkFrom(8, 19, 2, { policy = function() return 'no' end }))
  check('declining the skip keeps the player on B1F', N.mapName() == 'IcePath_B1F')
  assert(N.talk(9))
  check('the boulder stays put without the Plain Badge', not N.flag(C.FLAG_SYS_USE_STRENGTH))
  fixtureFlag(C.FLAG_JOHTO_BADGE_3)
  F.shot('upper_floor')
  drop(2)
  drop(1, 'RR') -- the right wall traps this boulder
  check('use the ladder with only one boulder dropped', descend())
  checkStops({ [2] = true })
  saveContinue()
  checkStops({ [2] = true })
  assert(N.go(26, 7))
  check('climb back to the puzzle', N.takeWarp(26, 6) and N.mapName() == 'IcePath_B1F')
  assert(N.go(14, 12))
  local reset = N.object(8)
  check('the stuck boulder resets while the dropped one stays gone', reset and reset.x == 13 and reset.y == 12 and not N.object(9))
  drop(1)
  followBoulder(10, 11, dirs.D, 12, 11, { true, true })
  drop(4)
  followBoulder(18, 17, dirs.L, 20, 19, { true, true, [4] = true })
  drop(3)
  check('descend to the ice rink', descend())
  checkStops({ true, true, true, true })
  -- This route starts on the outer ladder and slides off all four new stops.
  check('slide to the central island using the fallen boulders', N.go(15, 16))
  F.shot('lower_floor')
  check('walk into the onward ladder after solving', N.takeWarp(16, 15) and N.mapName() == 'IcePath_B4F')
  F.finish()
end)

-- python3 test/overworld/johto-playthrough/run.py --suite TakeWarp.lua
-- Stage each map with the debug menu, then test travel by controller input.
local here = (debug.getinfo(1, 'S').source:sub(2)):match('^(.*[/\\])')
package.path = here .. '?.lua;' .. here .. '../lua/?.lua;' .. assert(os.getenv('PW_PLAY_LUA')) .. '/?.lua;' .. package.path
local S = require('symbols')
local F = require('lib').new(S, 'TakeWarp')
local N = require('nav')(F, S)
local C = require('pwconst')

local function region(id)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, id)
  F.w32(S.gCurrentRegion, id)
end

F.run(function()
  assert(F.boot(100))
  region(2)
  assert(N.giveMon({ species = C.SPECIES_MEWTWO, level = 100,
    moves = { C.MOVE_PSYSTRIKE, C.MOVE_AURA_SPHERE, C.MOVE_ICE_BEAM, C.MOVE_FLAMETHROWER } }))
  N.setMetLevel(0, 5)
  assert(F.warpTo(0, 8, 4, 0, 2, 6, 0, 0, 1, 84, 26, 'switches'))
  N.settle()
  assert(N.go(33, 2))
  F.shot('closed')
  local crossed = N.takeWarp(30, 11)
  local x, y = F.pos()
  F.check('closed shutters keep the player upstairs',
    N.mapName() == 'GoldenrodCity_UndergroundSwitches' and x == 33 and y == 2)
  F.check('an unreachable exit reports failure', not crossed)
  F.shot('blocked')
  F.check('the entrance still leads back to the tunnel',
    N.takeWarp(34, 2) and N.mapName() == 'GoldenrodCity_UndergroundTunnel')
  F.shot('tunnel')

  region(1)
  assert(F.warpTo(0, 4, 8, 0, 0, 3, 0, 0, 1, 48, 3, 'saffron'))
  N.settle()
  local pad = N.takeWarp(18, 20)
  x, y = F.pos()
  F.check('a teleport pad can succeed on the same map',
    pad and N.mapName() == 'SaffronCity_Gym_Frlg' and x == 28 and y == 23,
    string.format('%s (%d,%d)', N.mapName(), x, y))
  F.check('control returns after the pad', N.free())
  F.shot('pad')

  -- This ladder finishes changing floors during the wait before a retry.
  -- Reusing the upstairs coordinates downstairs can send us off the landing.
  region(2)
  assert(F.warpTo(0, 9, 9, 0, 0, 0, 0, 0, 4, 99, 0, 'victory_road'))
  N.settle()
  assert(F.step('Down'))
  x, y = F.pos()
  F.check('next to the first-floor ladder',
    N.mapName() == 'JohtoVictoryRoad_1F' and x == 9 and y == 15)
  F.shot('beside_ladder')
  local walk = N.walk
  local wrongFloor = false
  function N.walk(...)
    if N.mapName() ~= 'JohtoVictoryRoad_1F' then wrongFloor = true end
    return walk(...)
  end
  local descended = N.takeWarp(9, 14)
  N.walk = walk
  x, y = F.pos()
  F.check('the ladder reaches the basement',
    descended and N.mapName() == 'JohtoVictoryRoad_B1F' and x == 8 and y == 3)
  F.check('no further approach to the upstairs ladder after descending', not wrongFloor)
  F.shot('basement')

  -- A wanderer blocked (7,5) on the way out of Dewford's Pokémon Center.
  -- That coordinate also lies on the only path through the Gym to Brawly.
  region(3)
  assert(F.warpTo(0, 0, 0, 0, 1, 1, 0, 0, 1, 0, 11, 'dewford'))
  N.settle()
  N.region = { lo = 0, hi = 33 }
  local target = { tile = { 4, 4 } }
  N.avoid = {}
  F.check('a clear route through the Gym exists', N.route('DewfordTown_Gym', target) ~= nil)
  N.avoid['7,5'] = true
  local entered = N.travel('DewfordTown_Gym', target)
  F.check('a blocked tile in the Center does not hide the route inside the Gym',
    entered and N.mapName() == 'DewfordTown_Gym')
  F.shot('gym')
  F.finish()
end)

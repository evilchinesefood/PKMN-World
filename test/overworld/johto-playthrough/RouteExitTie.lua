-- python3 test/overworld/johto-playthrough/run.py --suite RouteExitTie.lua
-- Two equally short ways into Route 121 can put the player on different sides of Cale.
local here = (debug.getinfo(1, 'S').source:sub(2)):match('^(.*[/\\])')
package.path = here .. '?.lua;' .. here .. '../lua/?.lua;' .. assert(os.getenv('PW_PLAY_LUA')) .. '/?.lua;' .. package.path
local S = require('symbols')
local F = require('lib').new(S, 'RouteExitTie')

-- Vary the iteration order of the real flood result without changing the cost of any tile.
-- Give only the planner this iterator so the test is independent of Lua's hash seed.
local reverse = false
local function orderedPairs(t)
  if not (t['39,87'] and t['39,89']) then return pairs(t) end
  local keys = {}
  for k in pairs(t) do keys[#keys + 1] = k end
  table.sort(keys)
  local i = 0
  return function()
    i = i + 1
    local k = keys[i]
    if reverse then
      if k == '39,87' then k = '39,89' elseif k == '39,89' then k = '39,87' end
    end
    if k then return k, t[k] end
  end
end
local env = setmetatable({ pairs = orderedPairs }, { __index = _G })
local N = assert(loadfile(here .. 'nav.lua', 't', env))()(F, S)

F.run(function()
  assert(F.boot(100))
  assert(F.warpById(0, 35, 0, 'Route120'))
  N.settle()
  N.region = { lo = 0, hi = 33 }
  N.canSurf, N.canSmash = true, true
  local reach = N.floodLive()
  F.check('both crossings take 66 steps', reach['39,87'] == 66 and reach['39,89'] == 66)
  local function crossing(label, row)
    local exit, dest = N.route('Route121')
    F.check(label, exit and exit.edgeX == 39 and exit.edgeY == row and dest.x == 0 and dest.y == row - 80,
      exit and string.format('edge (%d,%d) to (%d,%d)', exit.edgeX, exit.edgeY, dest.x, dest.y) or 'no route')
  end
  crossing('forward order enters at row 7', 87)
  reverse = true
  crossing('reverse order enters at row 7', 87)
  N.avoid['39,87'] = true
  crossing('blocking the first crossing leaves row 9 reachable', 89)
  F.finish()
end)

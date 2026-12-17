-- python3 test/overworld/johto-playthrough/run.py --campaign hoenn --suite ../hoenn-playthrough/WaterLaunchTie.lua
-- The two nearest Dive tiles from the Cave of Origin lead to the same scripted landing.
local here = (debug.getinfo(1, 'S').source:sub(2)):match('^(.*[/\\])')
package.path = here .. '?.lua;' .. here .. '../johto-playthrough/?.lua;' .. here .. '../lua/?.lua;'
  .. assert(os.getenv('PW_PLAY_LUA')) .. '/?.lua;' .. package.path
local S = require('symbols')
local F = require('lib').new(S, 'WaterLaunchTie')
local C = require('pwconst')
local N = require('nav')(F, S)

-- Enumerate the live flood map in two orders, swapping only the equally cheap tiles.
local reverse = false
local function orderedPairs(t)
  if not (t['24,55'] and t['25,54']) then return pairs(t) end
  local keys = {}
  for k in pairs(t) do keys[#keys + 1] = k end
  table.sort(keys)
  local i = 0
  return function()
    i = i + 1
    local k = keys[i]
    if reverse then
      if k == '24,55' then k = '25,54' elseif k == '25,54' then k = '24,55' end
    end
    if k then return k, t[k] end
  end
end
local env = setmetatable({ pairs = orderedPairs }, { __index = _G })
assert(loadfile(here .. 'water.lua', 't', env))()(F, N, C)

F.run(function()
  assert(F.boot(100))
  assert(F.warpById(0, 7, 3, 'SootopolisCity'))
  N.settle()
  N.region = { lo = 0, hi = 33 }
  N.canSurf = true
  local flag = N.flag
  N.flag = function(id) return id == C.FLAG_BADGE07_GET or flag(id) end
  local reach = N.floodLive()
  F.check('both launch tiles cost 113 steps', reach['24,55'] == 113 and reach['25,54'] == 113,
    tostring(reach['24,55']) .. ', ' .. tostring(reach['25,54']))
  local function launch(label, x, y)
    local path = N.planWater('Underwater_SootopolisCity')
    local h = path and path[1]
    F.check(label, h and #path == 1 and h.kind == 'dive' and h.x == x and h.y == y and h.ex == 9 and h.ey == 6,
      h and string.format('Dive at (%d,%d) to (%d,%d)', h.x, h.y, h.ex, h.ey) or 'no route')
  end
  launch('first order chooses the west tile', 24, 55)
  reverse = true
  launch('second order chooses the west tile', 24, 55)
  N.avoid['24,55'] = true
  launch('the other tile works when the west tile is blocked', 25, 54)
  F.finish()
end)

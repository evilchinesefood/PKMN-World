-- The walker leaves Route 39's pocket at night by the ledge hop onto the Magnemite's cell.
--
--   python3 test/overworld/johto-playthrough/run.py --campaign world \
--     --suite route39_pocket_hop.lua --resume-dir <prior world case> [--from j_theater_surf]
--
-- Needs a checkpoint made by the same build in --resume-dir: j_theater_surf by default (a world
-- campaign), or the one --from names (theater_surf from a Johto campaign). Derek must still be
-- unbeaten there, as he is at the beat.
--
-- (29,40) ends Derek's lane (object 4, WALK_LEFT_AND_RIGHT, range 6): walled above and to the
-- right, and a ledge below drops onto (29,42), where the night Magnemite (object 13) stands. When
-- Derek comes home to (28,40) he walks in place against the player for good. The game still lets
-- the player out, since GetLedgeJumpDirection never looks at objects (as in pokeemerald):
-- WalkerPocketTraps.lua hops it on the bike. Pass 22's campaign B reached the pocket at 03:00 and
-- gave up there, because its path finder refused a hop whose landing held an object. Setup is the
-- clock only (22:30); the walk in, Derek's battle and the way out are the walker's own.
local here = (debug.getinfo(1, 'S').source:sub(2)):match('^(.*[/\\])')
package.path = here .. '?.lua;' .. here .. '../lua/?.lua;' .. assert(os.getenv('PW_PLAY_LUA')) .. '/?.lua;' .. package.path
local S = require('symbols')
local F = require('lib').new(S, 'Route39PocketHop')
local N = require('nav')(F, S)
local C = require('pwconst')
local L = F.L

N.knowMove(C.MOVE_PSYSTRIKE, C.TYPE_PSYCHIC, 100)
N.knowMove(C.MOVE_AURA_SPHERE, C.TYPE_FIGHTING, 80)
N.knowMove(C.MOVE_ICE_BEAM, C.TYPE_ICE, 90)
N.knowMove(C.MOVE_FLAMETHROWER, C.TYPE_FIRE, 90)
N.knowMove(C.MOVE_EARTHQUAKE, C.TYPE_GROUND, 100)
N.knowMove(C.MOVE_THUNDERBOLT, C.TYPE_ELECTRIC, 90)

local DEREK, MAGNEMITE = 4, 13

local function objAt(localId)
  local o = N.object(localId)
  if o and not o.invisible then return o.x, o.y end
end
local function where(localId)
  local x, y = objAt(localId)
  return tostring(x) .. ',' .. tostring(y)
end

-- gLocalTime = sRtc - localTimeOffset, so winding the offset forward winds the clock back
-- (WalkerPocketTraps.lua). Set before the walk, so every map load on the way applies the hour.
local function setHour(hour)
  local off = F.sb2() + S.SaveBlock2.localTimeOffset
  local h, m = F.rs8(S.gLocalTime + S.Time.hours), F.rs8(S.gLocalTime + S.Time.minutes)
  local delta = ((h * 60 + m) - (hour * 60 + 30)) % (24 * 60)
  local newMin, carry = F.rs8(off + S.Time.minutes) + delta % 60, 0
  if newMin >= 60 then newMin, carry = newMin - 60, 1 end
  F.w8(off + S.Time.minutes, newMin % 60)
  F.w8(off + S.Time.hours, (F.rs8(off + S.Time.hours) + delta // 60 + carry) % 24)
  F.w16(S.gTimeUpdateCounter, 0)
end

F.run(function()
  local ckpt = os.getenv('PW_FROM') or 'j_theater_surf'
  F.check('checkpoint ' .. ckpt .. ' restored', N.restore(ckpt, os.getenv('PW_RESUME_DIR')))
  F.idle(30); N.debugHeal()
  L(string.format('  checkpoint clock %02d:%02d', F.rs8(S.gLocalTime + S.Time.hours), F.rs8(S.gLocalTime + S.Time.minutes)))
  N.canSurf = N.flag(C.FLAG_JOHTO_BADGE_4)
  N.run = true
  setHour(22); F.idle(10)
  F.check('it is 22:xx', F.rs8(S.gLocalTime + S.Time.hours) == 22, tostring(F.rs8(S.gLocalTime + S.Time.hours)))

  F.check('walk to Route 39', N.travel('Route39'), N.mapName())
  F.check('walk into the pocket (29,40)', N.go(29, 40, { attempts = 30 }), string.format('(%d,%d)', F.pos()))
  -- Derek comes home: unbeaten, he battles the player first.
  for _ = 1, 40 do
    local dx, dy = objAt(DEREK)
    if dx == 28 and dy == 40 and N.free() then break end
    if not N.free() then N.settle() end
    F.idle(60)
  end
  local x, y = F.pos()
  F.check('pinned: player on (29,40), Derek walking in place on (28,40)', x == 29 and y == 40 and where(DEREK) == '28,40',
    string.format('(%d,%d) derek %s', x, y, where(DEREK)))
  F.check('night: the Magnemite stands on the ledge landing (29,42)', where(MAGNEMITE) == '29,42', where(MAGNEMITE))
  F.shot('pinned')

  -- The planner, on the live map and live objects, from the pocket to anywhere past the ledges.
  local path = N.bfs(N.liveGrid(), x, y, N.elevation(), N.surfing(), function(_, py) return py >= 44 end)
  local first = path and path[1]
  F.check('the walker plans the hop down onto the Magnemite cell', first ~= nil and first.kind == 'jump'
    and first.d == 1 and first.x == 29 and first.y == 42,
    first and string.format('%s d=%d to (%d,%d)', first.kind, first.d, first.x, first.y) or 'no path')

  F.check('the walker reaches Olivine City', N.travel('OlivineCity') and N.mapName() == 'OlivineCity', N.mapName())
  F.check('no crash screen', not F.reportCrash('route39_pocket_hop'))
  F.shot('olivine')
  L(string.format('  end at %s (%d,%d) hour=%d', N.mapName(), F.pos(), select(2, F.pos()), F.rs8(S.gLocalTime + S.Time.hours)))
  F.finish()
end)

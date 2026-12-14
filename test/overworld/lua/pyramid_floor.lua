-- Reads a live Battle Pyramid floor out of the map grid and walks it.
--
-- Every earlier Pyramid suite (PyramidRestUsm, PyramidBagRefusalAdvice, KantoChampionPyramidRound)
-- stopped at the first floor, because the floors are dark procedurally laid mazes and F.leg is a
-- greedy axis-first walk, not a pathfinder: it gives up at the first wall. The floor's collision is
-- in gBackupMapLayout all the same, dark or not, so a breadth-first search over that grid walks the
-- maze. That is what lets a suite reach a second trainer, the exit stairs, the next floor and the
-- Pyramid King.
--
-- The caller owns the frame loop (a wandering trainer or a wild Pokemon can start a battle on any
-- step), so this module hands out one step at a time and never spins frames on its own.

local M = {}

local EXIT_METATILE = 0x28E              -- METATILE_BattlePyramid_Exit, the stairs to the next floor
local MAX_PYRAMID_TRAINERS = 8
local TRAINER_IDS = 0xCB4                -- SaveBlock2.frontier.trainerIds, u16[20]
local TRAINER_FLAGS = 0xE2A              -- SaveBlock2.frontier.pyramidTrainerFlags, one bit each
local FLOOR_NUM = 0xCB2                  -- SaveBlock2.frontier.curChallengeBattleNum
local TEMPLATES = 0xF94                  -- SaveBlock1.objectEventTemplates
local TEMPLATE_SIZE = 0x18               -- struct ObjectEventTemplate: localId 0, x 4, y 6 (packed)
local DIRS = { { "Up", 0, -1 }, { "Down", 0, 1 }, { "Left", -1, 0 }, { "Right", 1, 0 } }

function M.new(F, S)
  local P = {}

  -- ------------------------------------------------------------------ the grid
  -- gBackupMapLayout is { width, height, u16 *map }; the map is inset by MAP_OFFSET on both axes.
  local function gridW() return F.r32(S.gBackupMapLayout) end
  local function gridH() return F.r32(S.gBackupMapLayout + 4) end
  local function entry(x, y)
    local p = F.r32(S.gBackupMapLayout + 8)
    if p < 0x02000000 then return 0x03FF end
    return F.r16(p + 2 * ((y + 7) * gridW() + (x + 7)))
  end
  P.width = function() return gridW() - 15 end
  P.height = function() return gridH() - 14 end
  P.metatileAt = function(x, y) return entry(x, y) & 0x3FF end
  local function passable(x, y)
    if x < 0 or y < 0 or x >= P.width() or y >= P.height() then return false end
    return ((entry(x, y) >> 10) & 3) == 0
  end
  P.passable = passable

  -- --------------------------------------------------------------- the objects
  -- Everything the floor spawned but the player. Struct coordinates are map coordinates + 7.
  P.objects = function()
    local out = {}
    for i = 1, 15 do
      local a = S.gObjectEvents + i * S.ObjectEvent.stride
      if (F.r8(a) & 1) ~= 0 then
        out[#out + 1] = {
          slot = i,
          localId = F.r8(a + S.ObjectEvent.localId),
          x = F.r16(a + S.ObjectEvent.x) - 7,
          y = F.r16(a + S.ObjectEvent.y) - 7,
          gfx = F.r16(a + S.ObjectEvent.graphicsId),
          hidden = (F.r8(a + 1) & 0x20) ~= 0,
        }
      end
    end
    return out
  end

  -- A floor's trainers are object templates 0 to numTrainers-1, so local ids 1 upwards, and
  -- LoadBattlePyramidObjectEventTemplates fills trainerIds[localId - 1] for exactly those.
  P.trainerId = function(localId)
    if localId < 1 or localId > MAX_PYRAMID_TRAINERS then return 0xFFFF end
    return F.r16(F.sb2() + TRAINER_IDS + 2 * (localId - 1))
  end
  P.isTrainer = function(localId) return P.trainerId(localId) ~= 0xFFFF end

  -- ONLY the objects inside the camera's spawn window are in gObjectEvents, and a Pyramid floor is
  -- 32x32, so most of its trainers are not spawned yet. Their placed positions are in SaveBlock1's
  -- object event templates, which LoadBattlePyramidObjectEventTemplates rewrites for every floor.
  P.templates = function()
    local out = {}
    for i = 0, 15 do
      local t = F.sb1() + TEMPLATES + i * TEMPLATE_SIZE
      local localId = F.r8(t)
      local x, y = F.rs16(t + 4), F.rs16(t + 6)
      if localId >= 1 and x ~= 0x7FFF and y ~= 0x7FFF then
        out[#out + 1] = { localId = localId, x = x, y = y,
                          gfx = F.r8(t + 1) | (F.r8(t + 2) << 8) }
      end
    end
    return out
  end

  -- Where a trainer is right now: its live tile if the floor has spawned it, else where the floor
  -- placed it.
  P.trainerSpot = function(localId)
    for _, o in ipairs(P.objects()) do
      if o.localId == localId and not o.hidden then return o.x, o.y, o.slot end
    end
    for _, t in ipairs(P.templates()) do
      if t.localId == localId then return t.x, t.y end
    end
  end

  P.trainers = function()
    local out = {}
    for _, t in ipairs(P.templates()) do
      if P.isTrainer(t.localId) then
        local x, y = P.trainerSpot(t.localId)
        out[#out + 1] = { localId = t.localId, x = x, y = y }
      end
    end
    table.sort(out, function(a, b) return a.localId < b.localId end)
    return out
  end

  P.battledFlags = function() return F.r8(F.sb2() + TRAINER_FLAGS) end
  -- The bit MarkPyramidTrainerAsBattled sets for this trainer: index localId - 1, as the setter and
  -- Trainer Hill's GetHillTrainerFlag both number them.
  P.battled = function(localId) return (P.battledFlags() >> (localId - 1)) & 1 == 1 end
  P.floor = function() return F.r16(F.sb2() + FLOOR_NUM) end

  -- ------------------------------------------------------------------ the walk
  -- One breadth-first step towards the nearest tile `accept` takes. Objects block their own tile,
  -- so a wandering trainer standing in a corridor is routed around rather than walked into.
  -- Pass ignoreObjects to ask the other question -- whether the floor's own walls allow a route at
  -- all -- which separates a corridor a wild Pokemon happens to be standing in from a walled-off
  -- part of the floor.
  -- During a direct challenge, approach from the side if possible so a trainer
  -- does not start the battle before the player can speak to them.
  P.firstStep = function(accept, ignoreObjects, avoidSight)
    local px, py = F.pos()
    local blocked = {}
    if not ignoreObjects then
      for _, o in ipairs(P.objects()) do
        if not o.hidden then blocked[o.y * 1000 + o.x] = true end
        if avoidSight and not o.hidden and P.isTrainer(o.localId) and not P.battled(o.localId) then
          local ptr = S.gObjectEvents + o.slot * S.ObjectEvent.stride
          local facing = F.r8(ptr + S.ObjectEvent.facing) & 15
          local delta = ({ 1000, -1000, -1, 1 })[facing]
          if delta then
            for i = 1, F.r8(ptr + 0x1D) do  -- ObjectEvent.trainerRange_berryTreeId
              blocked[o.y * 1000 + o.x + i * delta] = true
            end
          end
        end
      end
    end
    local seen = { [py * 1000 + px] = true }
    local q, head = { { x = px, y = py } }, 1
    while head <= #q do
      local n = q[head]; head = head + 1
      for _, d in ipairs(DIRS) do
        local nx, ny = n.x + d[2], n.y + d[3]
        local k = ny * 1000 + nx
        if not seen[k] then
          seen[k] = true
          if passable(nx, ny) and not blocked[k] then
            local first = n.first or d[1]
            if accept(nx, ny) then return first, nx, ny end
            q[#q + 1] = { x = nx, y = ny, first = first }
          end
        end
      end
    end
    return nil
  end

  -- The stairs: scan the whole floor for the exit metatile. The hint code finds it the same way.
  P.exitTile = function()
    for y = 0, P.height() - 1 do
      for x = 0, P.width() - 1 do
        if P.metatileAt(x, y) == EXIT_METATILE then return x, y end
      end
    end
  end

  P.EXIT_METATILE = EXIT_METATILE
  P.MAX_PYRAMID_TRAINERS = MAX_PYRAMID_TRAINERS
  return P
end

return M

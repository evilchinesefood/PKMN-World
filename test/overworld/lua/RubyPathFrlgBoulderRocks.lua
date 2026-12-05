-- Mt. Ember's Ruby Path, the only Strength-and-Rock-Smash puzzle built out of the FRLG-variant
-- obstacles, played from the B1F ladder with real pushes.
--
-- Why this map. Every boulder suite so far drove Hoenn's or Johto's objects: the Ice Path and
-- Seafoam drops (BoulderHolesAndPanels), Chuck's gym (CianwoodGymBoulders), the Seafoam reveals
-- (SeafoamBoulderDrops). Kanto's own graphics ids -- OBJ_EVENT_GFX_PUSHABLE_BOULDER_FRLG and
-- OBJ_EVENT_GFX_BREAKABLE_ROCK_FRLG -- go down separate arms of every check that matters
-- (CheckObjectGraphicsInFrontOfPlayer in fldeff_strength.c and fldeff_rocksmash.c,
-- IsObstacleGraphicsId in event_object_movement.c, the boulder test in field_player_avatar.c),
-- and nothing had ever pushed or smashed one. Ruby Path B2F is where they meet: four FRLG rocks
-- seal the way up out of the arrival pocket and three FRLG boulders stand between that and the
-- B3F ladder, so the floor cannot be crossed without both moves.
--
-- Kanto's badges, as src/field_move.c assigns them: FLASH Boulder (0), CUT Cascade (1),
-- FLY Thunder (2), STRENGTH Rainbow (3), SURF Soul (4), ROCK SMASH Marsh (5). Mt. Ember is a
-- Kanto mapsec, so the campaign read by IsFieldMoveUnlocked is Kanto's bank here.
--
-- Scenarios. Each has its own cases.tsv row, and the row's name picks it; by hand,
-- PW_RPB_ONLY=<name> runs one and PW_RPB_ONLY=all runs them all.
--   refuse    row RubyPathFrlgBoulderRocks. No Kanto badge: A on the arrival rock only describes
--             it, and with every JOHTO badge instead it still only describes it, because the
--             unlock follows the campaign's own bank. Then the Marsh Badge alone smashes it.
--   cross     row ...Cross. The whole floor played: two rocks smashed out of the way, Strength
--             refused with the Rainbow Badge cleared and granted once it is held, three boulders
--             pushed, out by the B3F ladder at (13,9).
--   persist   row ...Persist. A smash and a push, then a save, soft reset and Continue (the rocks
--             stay smashed out of clearedObstacleBits, the boulder stays pushed), then a map
--             reload, which puts the boulder back on its template tile and leaves the rocks gone.
--   mash      row ...Mash. A seeded mash of every button but the reset chord through a smash and
--             through a push.
--   follower  row ...Follower. Mew performs the Rock Smash, so EventScript_FollowerSwap walks the
--             PLAYER one tile with applymovement; this reads back where that leaves them.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/RubyPathFrlgBoulderRocks.lua <rom> --timeout 1800
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "RubyPathFrlgBoulderRocks")

local HUB_GROUP = 100
local CONTEXT_SHUTDOWN = 2
local PARTY_SIZE = 6
local MON = S.Pokemon.size
local REGION_KANTO = 1

local B2F = { g = 35, m = 105, w = 0 }   -- MtEmber_RubyPath_B2F, warp 0 is the B1F ladder (1,7)
local B3F = { g = 35, m = 106 }          -- MtEmber_RubyPath_B3F
local ROCK_ARRIVAL = { 1, 8 }
local ROCK_UP      = { 4, 5 }
local ROCK_RIGHT   = { 5, 5 }
local BOULDER_ROW  = { 9, 3 }
local BOULDER_MID  = { 12, 5 }
local BOULDER_TOP  = { 12, 2 }

local FLAG_KANTO_BASE = 0xA40
local FLAG_JOHTO_BASE = 0x6000
local function FLAG_KANTO_BADGE(i) return FLAG_KANTO_BASE + 0x0B + i end
local function FLAG_JOHTO_BADGE(i) return FLAG_JOHTO_BASE + 0x3F8 + i end
local SYSTEM_FLAGS = 0x948
local FLAG_SYS_POKEMON_GET = SYSTEM_FLAGS + 0x0
local FLAG_SYS_USE_STRENGTH = SYSTEM_FLAGS + 0x29
local VARS_START = 0x4000
local VAR_REPEL_STEP_COUNT = 0x4021

local SPECIES_MEW = 151
local MOVE_ROCK_SMASH, MOVE_STRENGTH, MOVE_SURF, MOVE_FLASH = 249, 70, 57, 148

local BASE = tonumber(os.getenv("PW_RPB_SEED")) or 31337

-- Each scenario is its own cases.tsv row so that each fits the runner's default frame budget, and
-- the row's own one-line file sets PW_RPB_PART before loading this one. PW_RPB_ONLY=<name>
-- overrides it for a hand run, and PW_RPB_ONLY=all plays every scenario in order.
local ONLY = os.getenv("PW_RPB_ONLY") or PW_RPB_PART or "refuse"
if ONLY == "all" then ONLY = nil end
local seed = BASE
local function rnd(n)
  seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF
  return (seed >> 8) % n
end
local function reseed(tag)
  local h = BASE & 0x7FFFFFFF
  for i = 1, #tag do h = ((h ~ tag:byte(i)) * 16777619) & 0x7FFFFFFF end
  seed = h
  F.L(string.format("== %s == seed=%d", tag, seed))
end

----------------------------------------------------------------------------------------------
-- state readers

local function locked() return F.r8(S.sLockFieldControls) ~= 0 end
local function hasControl()
  return F.ow() and not locked() and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function awaitControl(maxT)
  for _ = 1, (maxT or 600) do
    if hasControl() then return true end
    F.idle(1)
  end
  return hasControl()
end
local function at() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end

local function gridEntry(x, y)
  local w = F.r32(S.gBackupMapLayout)
  local p = F.r32(S.gBackupMapLayout + 8)
  if p < 0x02000000 then return 0x03FF end
  return F.r16(p + 2 * ((y + 7) * w + (x + 7)))
end
local function walkableHere()
  local x, y = F.pos()
  return ((gridEntry(x, y) >> 10) & 3) == 0
end

-- the live object list: an obstacle is "there" only if the game has one standing on that tile
local function objectAt(x, y)
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) ~= 0 and F.r16(o + S.ObjectEvent.x) == x + 7 and F.r16(o + S.ObjectEvent.y) == y + 7 then
      return o, F.r16(o + 0x04)
    end
  end
end
-- The player (255) and the follower (254) are not obstacles. The follower trails the player onto
-- the tile a pushed boulder just left, so "the boulder is gone from here" must not count it.
local function obstacleAt(x, y)
  local o = objectAt(x, y)
  if not o then return nil end
  local localId = F.r8(o + S.ObjectEvent.localId)
  if localId == 255 or localId == 254 then return nil end
  return o
end

local function objDump(tag)
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) ~= 0 then
      F.L(string.format("    %s obj %2d gfx=%3d local=%d (%d,%d) elev=%d", tag, i, F.r16(o + 0x04),
        F.r8(o + S.ObjectEvent.localId), F.r16(o + S.ObjectEvent.x) - 7,
        F.r16(o + S.ObjectEvent.y) - 7, F.r8(o + 0x0B)))
    end
  end
end

local function flagAddr(n)
  if n >= FLAG_JOHTO_BASE then return F.sb3() + S.SaveBlock3.johtoFlags + (n - FLAG_JOHTO_BASE) // 8 end
  return F.sb1() + S.SaveBlock1.flags + n // 8
end
local function setFlag(n, on)
  local a, m = flagAddr(n), 1 << (n % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function getFlag(n) return (F.r8(flagAddr(n)) & (1 << (n % 8))) ~= 0 end
local function setVar(id, v) F.w16(F.sb1() + S.SaveBlock1.vars + (id - VARS_START) * 2, v) end

-- Only the badges named are held. `kanto` and `johto` are lists of 0-based badge indices.
local function badges(kanto, johto)
  local k, j = {}, {}
  for _, i in ipairs(kanto or {}) do k[i] = true end
  for _, i in ipairs(johto or {}) do j[i] = true end
  for i = 0, 7 do
    setFlag(FLAG_KANTO_BADGE(i), k[i] or false)
    setFlag(FLAG_JOHTO_BADGE(i), j[i] or false)
  end
end

local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end

local function decode(addr, max)
  local out = {}
  for i = 0, (max or 240) - 1 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c == 0x00 then out[#out + 1] = " "
    elseif c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c == 0xAB then out[#out + 1] = "!"
    elseif c == 0xAD then out[#out + 1] = "."
    elseif c == 0xB8 then out[#out + 1] = ","
    elseif c == 0xB4 then out[#out + 1] = "'"
    elseif c == 0xAC then out[#out + 1] = "?"
    elseif c == 0xFE or c == 0xFA or c == 0xFB then out[#out + 1] = " "
    else out[#out + 1] = "~" end
  end
  return table.concat(out)
end
local function clearText() F.w8(S.gStringVar4, 0xFF) end

----------------------------------------------------------------------------------------------
-- party setup (debug menu), copied shape from JohtoBadgeFieldMoves

local OFF_CHECKSUM, OFF_SECURE = 28, 32
local SUB_STRIDE, NRAW = 12, 12
local SUB1 = { [0]=1,1,2,3,2,3,0,0,0,0,0,0,2,3,1,1,3,2,2,3,1,1,3,2 }
local function xorSecure(mon)
  local key = F.r32(mon) ~ F.r32(mon + 4)
  for i = 0, NRAW - 1 do
    local a = mon + OFF_SECURE + i * 4
    F.w32(a, F.r32(a) ~ key)
  end
end
local function checksumDecrypted(mon)
  local sum = 0
  for i = 0, NRAW - 1 do
    local w = F.r32(mon + OFF_SECURE + i * 4)
    sum = (sum + w + (w >> 16)) & 0xFFFFFFFF
  end
  return sum & 0xFFFF
end
local function writeMoves(mon, moves)
  xorSecure(mon)
  local sub = mon + OFF_SECURE + SUB1[F.r32(mon) % 24] * SUB_STRIDE
  for slot, mv in ipairs(moves) do
    local a = sub + (slot - 1) * 2
    F.w16(a, (F.r16(a) & 0xF800) | mv)
    F.w8(sub + 8 + slot - 1, 15)
  end
  F.w16(mon + OFF_CHECKSUM, checksumDecrypted(mon))
  xorSecure(mon)
end
local function readMoves(mon)
  xorSecure(mon)
  local sub = mon + OFF_SECURE + SUB1[F.r32(mon) % 24] * SUB_STRIDE
  local t = {}
  for slot = 0, 3 do t[#t + 1] = F.r16(sub + slot * 2) & 0x7FF end
  xorSecure(mon)
  return t
end
local function zeroParty()
  for off = 0, PARTY_SIZE * MON - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
end
local function digits(n) n = n - 1; return n // 100, (n // 10) % 10, n % 10 end
local function giveMon(species, level)
  for _ = 1, 3 do
    zeroParty()
    F.dbg(); F.idle(30); F.bOut(4)
    F.dbg(); F.sel(3); F.sel(1); F.idle(20)
    F.spin(digits(species)); F.idle(20)
    F.spin(digits(level)); F.idle(60); F.bOut(4)
    if F.r8(S.gPartiesCount) == 1 then return true end
    F.idle(60)
  end
  return false
end

local function d3(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function go(dst, tag)
  local gh, gt, go_ = d3(dst.g)
  local mh, mt, mo = d3(dst.m)
  local wh, wt, wo = d3(dst.w or 0)
  local ok = F.warpTo(gh, gt, go_, mh, mt, mo, wh, wt, wo, dst.g, dst.m, tag)
  F.idle(40)
  instantText()
  setVar(VAR_REPEL_STEP_COUNT, 250)
  return ok
end

----------------------------------------------------------------------------------------------
-- walking and pushing

local DELTA = { Up = { 0, -1 }, Down = { 0, 1 }, Left = { -1, 0 }, Right = { 1, 0 } }

-- one tile of walking; a push is not a walk, see pushStep
local function walkStep(dir)
  local x0, y0 = F.pos()
  for _ = 1, 48 do
    joypad.set({ [dir] = true }); emu.frameadvance()
    local x, y = F.pos()
    if x ~= x0 or y ~= y0 then
      for _ = 1, 14 do joypad.set({ [dir] = true }); emu.frameadvance() end
      joypad.set({}); F.idle(4)
      return true
    end
    if locked() or not F.ow() then break end
  end
  joypad.set({}); F.idle(4)
  return false
end

-- PushBoulder_Move walks the player IN PLACE while the boulder slides, so a push and the step
-- into the tile it left are two separate presses.
local function pushStep(dir)
  local px, py = F.pos()
  local d = DELTA[dir]
  local bx, by = px + d[1], py + d[2]
  if not obstacleAt(bx, by) then return false, "nothing to push" end
  for _ = 1, 240 do
    joypad.set({ [dir] = true }); emu.frameadvance()
    if not obstacleAt(bx, by) and hasControl() then
      joypad.set({}); F.idle(10)
      local nx, ny = F.pos()
      if nx == px and ny == py then return walkStep(dir), "pushed" end
      return true, "pushed and walked"
    end
  end
  joypad.set({}); F.idle(10)
  return false, "boulder did not move"
end


-- A field move the FOLLOWER performs swaps the two of them (EventScript_FollowerSwap in
-- data/scripts/field_move_scripts.inc walks the player one tile back), so a fixed step list
-- slides off course after every smash. Walk to coordinates over the live map grid instead: this
-- re-plans after each move and cannot drift.
local MAPW, MAPH = 16, 11
local function passable(x, y)
  if x < 0 or y < 0 or x >= MAPW or y >= MAPH then return false end
  if ((gridEntry(x, y) >> 10) & 3) ~= 0 then return false end
  local o = objectAt(x, y)
  if not o then return true end
  local localId = F.r8(o + S.ObjectEvent.localId)
  return localId == 255 or localId == 254   -- the player and the follower are not obstacles
end

local function pathTo(tx, ty)
  local sx, sy = F.pos()
  if sx == tx and sy == ty then return {} end
  local prev, q, head = {}, { { sx, sy } }, 1
  prev[sy * 64 + sx] = true
  while head <= #q do
    local cx, cy = q[head][1], q[head][2]; head = head + 1
    for _, d in ipairs({ { "Up", 0, -1 }, { "Down", 0, 1 }, { "Left", -1, 0 }, { "Right", 1, 0 } }) do
      local nx, ny = cx + d[2], cy + d[3]
      local key = ny * 64 + nx
      if prev[key] == nil and passable(nx, ny) then
        prev[key] = { cx, cy, d[1] }
        if nx == tx and ny == ty then
          local steps, x, y = {}, nx, ny
          while true do
            local p = prev[y * 64 + x]
            if p == true then break end
            table.insert(steps, 1, p[3]); x, y = p[1], p[2]
          end
          return steps
        end
        q[#q + 1] = { nx, ny }
      end
    end
  end
  return nil
end

local function walkTo(tx, ty, tag)
  for attempt = 1, 6 do
    local steps = pathTo(tx, ty)
    if steps == nil then
      objDump(tag)
      F.shot(tag .. "_nopath")
      return F.check(tag .. string.format(": a path to (%d,%d) exists", tx, ty), false, at())
    end
    local ok = true
    for _, dir in ipairs(steps) do
      if not walkStep(dir) then ok = false; break end
      setVar(VAR_REPEL_STEP_COUNT, 250)
      if F.reportCrash(tag) then
        return F.check(tag .. ": no crash screen while walking", false, at())
      end
    end
    local x, y = F.pos()
    if x == tx and y == ty then return true end
    if ok then F.L(string.format("    %s: plan ended at %s, want (%d,%d), re-planning", tag, at(), tx, ty)) end
    awaitControl(300)
  end
  objDump(tag)
  F.shot(tag .. "_lost")
  return F.check(tag .. string.format(": walking reaches (%d,%d)", tx, ty), false, at())
end

-- ObjectEvent.facingDirection is the low nibble of the u16 at 0x18 (include/global.fieldmap.h),
-- and DIR_SOUTH..DIR_EAST are 1..4 (include/constants/global.h).
local DIRCODE = { Down = 1, Up = 2, Left = 3, Right = 4 }
local function playerObj()
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) ~= 0 and F.r8(o + S.ObjectEvent.localId) == 255 then return o end
  end
end
local function facing()
  local o = playerObj()
  return o and (F.r16(o + S.ObjectEvent.facing) & 0xF) or 0
end

-- Face the tile given, ready for a press of A.
-- F.face holds the direction for four frames, which is a real step input: with Strength switched
-- on and a boulder in front that press PUSHES the boulder instead of only turning the player.
-- Skip it when the player already faces the tile.
local function faceTile(x, y)
  local px, py = F.pos()
  local dir
  if x == px and y == py - 1 then dir = "Up"
  elseif x == px and y == py + 1 then dir = "Down"
  elseif x == px - 1 and y == py then dir = "Left"
  elseif x == px + 1 and y == py then dir = "Right"
  else return false end
  if facing() ~= DIRCODE[dir] then F.face(dir) end
  return true
end


-- Press A on the obstacle in front, page its messages with A (YES is the default on a yes/no),
-- and keep every distinct gStringVar4 line seen on the way.
local function interact(tag)
  clearText()
  local seen, last = {}, nil
  F.press("A", 2)
  for i = 1, 900 do
    local t = decode(S.gStringVar4)
    if t ~= last and t ~= "" then seen[#seen + 1] = t; last = t; F.L("  " .. tag .. ": " .. t) end
    if i > 30 and hasControl() then break end
    if i % 8 == 0 and F.reportCrash(tag) then break end
    joypad.set((i % 30 < 2) and { A = true } or {})
    emu.frameadvance()
  end
  joypad.set({})
  F.idle(30)
  F.shot(tag)
  awaitControl(400)
  return table.concat(seen, " | ")
end

----------------------------------------------------------------------------------------------
-- save / reset

local USM_ICO_SAVE = 7
local SAVE_SENTINEL = 0xFFFF
local function openStart()
  for _ = 1, 200 do
    if hasControl() then break end
    F.press("B", 2); F.idle(8)
  end
  for _ = 1, 40 do
    F.press("Start", 1); F.idle(1)
    if locked() then F.idle(60); return true end
  end
  return false
end
local function driveSave()
  F.w16(S.gSaveAttemptStatus, SAVE_SENTINEL)
  if not openStart() then return "nomenu" end
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SAVE_SENTINEL then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == 1 and "done" or "failed"
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout"
end
local function softReset()
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
end

----------------------------------------------------------------------------------------------
-- the floor

local cases = {}

local function enterB2F(tag)
  -- warpTo's success test is group+map only: called while already on B2F it would return true
  -- having warped nobody and leave the debug menu open, which then eats every later step.
  if F.grp() == B2F.g and F.mapn() == B2F.m then
    if not F.check(tag .. ": step off B2F before warping back", go(B3F, tag .. "_off"), at()) then return false end
  end
  if not F.check(tag .. ": warp into Ruby Path B2F", go(B2F, tag), at()) then return false end
  local x, y = F.pos()
  return F.check(tag .. ": the B1F ladder lands on (1,7)", x == 1 and y == 7, at())
end

-- Clear every obstacle bit so the rocks are standing whatever an earlier scenario smashed.
local function regrowObstacles()
  for o = 0, 63 do F.w8(F.sb3() + S.SaveBlock3.clearedObstacleBits + o, 0) end
end

-- There is no way to send the follower away: B_FLAG_FOLLOWERS_DISABLED is 0 in
-- include/config/overworld.h and followerSlot 0 means "the lead follows" (include/global.h), so
-- every scenario below is played with a follower out, and walking is coordinate-driven because a
-- follower-performed field move swaps the pair. `follower` measures the swap itself.

cases.refuse = function()
  reseed("refuse")
  regrowObstacles()
  badges({}, {})
  if not enterB2F("refuse") then return end
  F.check("the arrival rock stands below the ladder", obstacleAt(ROCK_ARRIVAL[1], ROCK_ARRIVAL[2]) ~= nil, at())
  faceTile(ROCK_ARRIVAL[1], ROCK_ARRIVAL[2])
  local said = interact("rock_nobadge")
  F.check("no badge: the rock is only described, ROCK SMASH is not offered",
    said:find("rugged rock", 1, true) ~= nil and said:find("ROCK SMASH", 1, true) == nil
      and obstacleAt(ROCK_ARRIVAL[1], ROCK_ARRIVAL[2]) ~= nil, said)

  -- Every Johto badge, no Kanto badge: the unlock reads the campaign's own bank, and Mt. Ember is
  -- a Kanto mapsec, so eight foreign badges must change nothing.
  badges({}, { 0, 1, 2, 3, 4, 5, 6, 7 })
  faceTile(ROCK_ARRIVAL[1], ROCK_ARRIVAL[2])
  said = interact("rock_johtobadges")
  F.check("eight JOHTO badges do not unlock ROCK SMASH on a Kanto map",
    said:find("rugged rock", 1, true) ~= nil and said:find("ROCK SMASH", 1, true) == nil
      and obstacleAt(ROCK_ARRIVAL[1], ROCK_ARRIVAL[2]) ~= nil, said)

  -- The Marsh Badge alone is Kanto's Rock Smash badge (sFieldMoveBadges, src/field_move.c).
  badges({ 5 }, {})
  faceTile(ROCK_ARRIVAL[1], ROCK_ARRIVAL[2])
  said = interact("rock_marsh")
  F.check("the Marsh Badge offers ROCK SMASH", said:find("ROCK SMASH", 1, true) ~= nil, said)
  F.check("the Marsh Badge smashes the FRLG rock",
    obstacleAt(ROCK_ARRIVAL[1], ROCK_ARRIVAL[2]) == nil, at())
  F.check("control comes back on a walkable tile", awaitControl(600) and walkableHere(), at())
end

-- Smash the two rocks that stand in the corridor out of the arrival pocket.
local function clearCorridorRocks(tag)
  if not walkTo(4, 6, tag .. "_toRock") then return false end
  F.check(tag .. ": the rock above (4,6) is standing", obstacleAt(ROCK_UP[1], ROCK_UP[2]) ~= nil, at())
  faceTile(ROCK_UP[1], ROCK_UP[2])
  local said = interact(tag .. "_smash1")
  if not F.check(tag .. ": the rock above (4,6) smashes", obstacleAt(ROCK_UP[1], ROCK_UP[2]) == nil, said) then
    return false
  end
  if not walkTo(4, 5, tag .. "_onRock1") then return false end
  faceTile(ROCK_RIGHT[1], ROCK_RIGHT[2])
  said = interact(tag .. "_smash2")
  return F.check(tag .. ": the rock east of it smashes", obstacleAt(ROCK_RIGHT[1], ROCK_RIGHT[2]) == nil, said)
end

-- Switch Strength on the way a player does: A on the row boulder with the Rainbow Badge, YES.
-- It leaves the player on the pushing tile already facing the boulder, which matters: F.face holds
-- a direction for four frames, which is a real step input, so a turning press on the pushing tile
-- would push the boulder by itself once Strength is on.
local function switchOnStrength(tag)
  if not walkTo(8, 3, tag .. "_toBoulder") then return false end
  faceTile(BOULDER_ROW[1], BOULDER_ROW[2])
  local said = interact(tag .. "_strengthOn")
  return F.check(tag .. ": the boulder prompt switches STRENGTH on", getFlag(FLAG_SYS_USE_STRENGTH), said)
end

cases.cross = function()
  reseed("cross")
  regrowObstacles()
  badges({ 5 }, {})          -- Rock Smash only; Strength (Rainbow, 3) deliberately absent
  setFlag(FLAG_SYS_USE_STRENGTH, false)
  if not enterB2F("cross") then return end
  if not clearCorridorRocks("cross") then return end

  if not walkTo(8, 3, "cross_toBoulder") then return end
  F.check("the row boulder stands at (9,3)", obstacleAt(BOULDER_ROW[1], BOULDER_ROW[2]) ~= nil, at())

  -- Strength's own gate, reached by A on the boulder with the Rainbow Badge cleared.
  faceTile(BOULDER_ROW[1], BOULDER_ROW[2])
  local said = interact("boulder_nobadge")
  F.check("no Rainbow Badge: the boulder is only described, STRENGTH is not offered",
    said:find("big boulder", 1, true) ~= nil and said:find("STRENGTH", 1, true) == nil
      and not getFlag(FLAG_SYS_USE_STRENGTH), said)
  F.check("the boulder has not moved without the badge",
    obstacleAt(BOULDER_ROW[1], BOULDER_ROW[2]) ~= nil, at())

  badges({ 3, 5 }, {})       -- Rainbow unlocks Strength, Marsh keeps Rock Smash
  if not walkTo(8, 3, "cross_backToBoulder") then return end
  faceTile(BOULDER_ROW[1], BOULDER_ROW[2])
  said = interact("boulder_rainbow")
  F.check("the Rainbow Badge offers STRENGTH", said:find("STRENGTH", 1, true) ~= nil, said)
  F.check("STRENGTH is switched on after the prompt", getFlag(FLAG_SYS_USE_STRENGTH),
    tostring(getFlag(FLAG_SYS_USE_STRENGTH)))

  -- The floor's own solution: two pushes east on the row boulder open the way down to the middle
  -- boulder, one push east on that opens the climb to the top boulder, and one push north on that
  -- opens the east wall and the B3F ladder.
  if not walkTo(8, 3, "cross_push0") then return end
  faceTile(BOULDER_ROW[1], BOULDER_ROW[2])
  for i = 1, 2 do
    local ok, why = pushStep("Right")
    if not F.check(string.format("push %d moves the row boulder east", i), ok, (why or "") .. " " .. at()) then
      objDump("cross_push"); F.shot("cross_push_stuck"); return
    end
  end
  F.check("the row boulder ends two tiles east at (11,3)",
    obstacleAt(11, 3) ~= nil and obstacleAt(BOULDER_ROW[1], BOULDER_ROW[2]) == nil, at())

  if not walkTo(11, 5, "cross_toMid") then return end
  faceTile(BOULDER_MID[1], BOULDER_MID[2])
  local ok, why = pushStep("Right")
  if not F.check("the middle boulder takes a push east", ok, (why or "") .. " " .. at()) then
    objDump("cross_mid"); F.shot("cross_mid_stuck"); return
  end
  F.check("the middle boulder ends at (13,5)", obstacleAt(13, 5) ~= nil, at())

  if not walkTo(12, 3, "cross_toTop") then return end
  faceTile(BOULDER_TOP[1], BOULDER_TOP[2])
  ok, why = pushStep("Up")
  if not F.check("the top boulder takes a push north", ok, (why or "") .. " " .. at()) then
    objDump("cross_top"); F.shot("cross_top_stuck"); return
  end
  F.check("the top boulder ends at (12,1)", obstacleAt(12, 1) ~= nil, at())
  F.shot("cross_solved")

  if not walkTo(14, 9, "cross_toLadder") then return end
  if not walkStep("Left") then
    F.check("the step onto the B3F ladder lands", false, at()); F.shot("cross_ladder_stuck"); return
  end
  F.idle(200)
  F.shot("cross_ladder")
  F.check("the ladder at (13,9) leads to Ruby Path B3F", F.grp() == B3F.g and F.mapn() == B3F.m, at())
  F.check("control comes back on B3F", awaitControl(900) and walkableHere(), at())
end

cases.persist = function()
  reseed("persist")
  regrowObstacles()
  badges({ 3, 5 }, {})
  setFlag(FLAG_SYS_USE_STRENGTH, false)
  if not enterB2F("persist_in") then return end
  if not clearCorridorRocks("persist") then return end

  if not switchOnStrength("persist") then return end
  if not F.check("the row boulder takes one push", pushStep("Right"), at()) then return end
  F.check("the row boulder moved one tile east",
    obstacleAt(BOULDER_ROW[1], BOULDER_ROW[2]) == nil
      and obstacleAt(BOULDER_ROW[1] + 1, BOULDER_ROW[2]) ~= nil, at())

  -- A save, soft reset and Continue. Object events are part of the save (SaveObjectEvents,
  -- src/load_save.c), so the pushed boulder must come back where it was pushed, and the smashed
  -- rocks must stay gone because their bits are in SaveBlock3.
  F.check("the game saves on B2F", driveSave() == "done", at())
  local sx, sy = F.pos()
  softReset()
  F.check("Continue comes back to Ruby Path B2F", F.boot(B2F.g, true), at())
  F.idle(150)
  local x, y = F.pos()
  F.check("Continue lands on the saved tile", x == sx and y == sy,
    string.format("%s want (%d,%d)", at(), sx, sy))
  F.shot("persist_continue")
  F.check("the smashed rocks are still smashed after Continue",
    obstacleAt(ROCK_UP[1], ROCK_UP[2]) == nil and obstacleAt(ROCK_RIGHT[1], ROCK_RIGHT[2]) == nil, at())
  F.check("the pushed boulder is still where it was pushed after Continue",
    obstacleAt(BOULDER_ROW[1] + 1, BOULDER_ROW[2]) ~= nil, at())
  F.check("control comes back after Continue", awaitControl(900) and walkableHere(), at())

  -- Leave the floor and come back: only a map reload puts the boulders back.
  F.check("warp off B2F", go(B3F, "persist_out"), at())
  if not enterB2F("persist_back") then return end
  objDump("persist_back")
  F.check("the row boulder is back on its template tile after a map reload",
    obstacleAt(BOULDER_ROW[1], BOULDER_ROW[2]) ~= nil
      and obstacleAt(BOULDER_ROW[1] + 1, BOULDER_ROW[2]) == nil, at())
  F.check("the smashed rocks do not grow back after a map reload",
    obstacleAt(ROCK_UP[1], ROCK_UP[2]) == nil and obstacleAt(ROCK_RIGHT[1], ROCK_RIGHT[2]) == nil, at())
  F.check("the arrival rock is still standing, never smashed in this scenario",
    obstacleAt(ROCK_ARRIVAL[1], ROCK_ARRIVAL[2]) ~= nil, at())
end

local MASH = { "A", "B", "Select", "L", "R", "Up", "Down", "Left", "Right" }
-- The mash presses Start and Select as well, so a menu may be standing open when it stops. Close
-- it the way a player would before reading the field back.
local function settle()
  F.idle(60)
  for _ = 1, 6 do F.press("B", 2); F.idle(20) end
  F.idle(60)
end

local function mashFor(frames, tag)
  for i = 1, frames do
    local keys = {}
    if rnd(3) == 0 then keys[MASH[1 + rnd(#MASH)]] = true end
    if rnd(7) == 0 then keys[MASH[1 + rnd(#MASH)]] = true end
    joypad.set(keys); emu.frameadvance()
    if i % 60 == 0 and F.reportCrash(tag) then return false end
  end
  joypad.set({})
  return true
end

cases.mash = function()
  reseed("mash")
  regrowObstacles()
  badges({ 3, 5 }, {})
  setFlag(FLAG_SYS_USE_STRENGTH, false)
  if not enterB2F("mash_in") then return end

  -- Mash away from the arrival tile: (1,7) IS the B1F ladder. The mash still owns the D-pad, so
  -- it may walk off the floor on its own; that is allowed, and the floor is re-entered below.
  if not walkTo(4, 6, "mash_toRock") then return end

  -- Answer the smash prompt with A, then hammer every other button through the animation.
  faceTile(ROCK_UP[1], ROCK_UP[2])
  clearText()
  F.press("A", 2); F.idle(30)
  for _ = 1, 8 do F.press("A", 2); F.idle(10) end
  F.check("no crash screen during the smash mash", mashFor(420, "mash_smash"), at())
  settle()
  F.shot("mash_smash")
  -- Off the floor the object is simply not spawned, so the re-entry below is what proves it.
  F.check("the corridor rock smashed under the mash", obstacleAt(ROCK_UP[1], ROCK_UP[2]) == nil, at())
  F.check("control comes back after the smash mash", awaitControl(900), at())
  F.check("the player stands on a walkable tile", walkableHere(), at())

  -- Back on the floor from a known tile, whatever the mash did with the D-pad.
  if not enterB2F("mash_back") then return end
  F.check("the rock smashed under the mash is still gone after the re-entry",
    obstacleAt(ROCK_UP[1], ROCK_UP[2]) == nil, at())
  if not walkTo(4, 5, "mash_onRock1") then return end
  faceTile(ROCK_RIGHT[1], ROCK_RIGHT[2])
  local said = interact("mash_smash2")
  if not F.check("the rock east of it smashes", obstacleAt(ROCK_RIGHT[1], ROCK_RIGHT[2]) == nil, said) then
    return
  end
  if not switchOnStrength("mash") then return end

  -- A push under a mash: hold Right so the push starts, then let the mash fight it.
  for _ = 1, 20 do joypad.set({ Right = true }); emu.frameadvance() end
  F.check("no crash screen during the push mash", mashFor(420, "mash_push"), at())
  settle()
  F.shot("mash_push")
  F.check("control comes back after the push mash", awaitControl(900), at())
  F.check("the player is on a walkable tile after the push mash", walkableHere(), at())
  local px, py = F.pos()
  F.check("the player is not standing inside a boulder", obstacleAt(px, py) == nil, at())
  objDump("mash_push")
end

-- The follower performs the field move when it is the mon that knows it, and
-- EventScript_FollowerSwap then walks the PLAYER one tile with applymovement, which checks no
-- collision. Smash a rock with the follower directly behind, beside and diagonal to the player
-- and check where the player lands each time.
cases.follower = function()
  reseed("follower")
  regrowObstacles()
  badges({ 3, 5 }, {})
  F.w8(F.sb2() + S.SaveBlock2.followerSlot, 1)
  if not enterB2F("follower_in") then return end
  F.check("a follower is out on arrival", (function()
    for i = 0, 15 do
      local o = S.gObjectEvents + i * S.ObjectEvent.stride
      if (F.r8(o) & 1) ~= 0 and F.r8(o + S.ObjectEvent.localId) == 254 then return true end
    end
    return false
  end)(), at())

  -- Walk a few tiles so the follower is off the player's own tile, then smash with it behind.
  if not walkTo(4, 6, "follower_walk") then return end
  local fx, fy
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) ~= 0 and F.r8(o + S.ObjectEvent.localId) == 254 then
      fx, fy = F.r16(o + S.ObjectEvent.x) - 7, F.r16(o + S.ObjectEvent.y) - 7
    end
  end
  F.L(string.format("    follower at (%s,%s), player at %s", tostring(fx), tostring(fy), at()))
  faceTile(ROCK_UP[1], ROCK_UP[2])
  local said = interact("follower_smash")
  F.check("the follower's ROCK SMASH breaks the rock", obstacleAt(ROCK_UP[1], ROCK_UP[2]) == nil, said)
  local px, py = F.pos()
  F.check("the player is left on a walkable tile after the follower swap",
    ((gridEntry(px, py) >> 10) & 3) == 0, at())
  F.check("the player is not left inside the follower or an object",
    (function()
      local o = objectAt(px, py)
      if not o then return true end
      return F.r8(o + S.ObjectEvent.localId) == 255
    end)(), at())
  F.check("control comes back after the follower swap", awaitControl(900), at())
  F.check("the floor is still crossable from where the swap left the player",
    pathTo(8, 3) ~= nil, at())
  F.shot("follower_after")
end

local ORDER = { "refuse", "cross", "persist", "mash", "follower" }

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  instantText()
  F.check("Mew joins the party", giveMon(SPECIES_MEW, 50), "count " .. F.r8(S.gPartiesCount))
  writeMoves(S.gParties, { MOVE_ROCK_SMASH, MOVE_STRENGTH, MOVE_SURF, MOVE_FLASH })
  local mv = readMoves(S.gParties)
  F.check("Mew knows ROCK SMASH and STRENGTH",
    mv[1] == MOVE_ROCK_SMASH and mv[2] == MOVE_STRENGTH, table.concat(mv, ","))
  setFlag(FLAG_SYS_POKEMON_GET, true)
  F.w32(S.gCurrentRegion, REGION_KANTO)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_KANTO)

  for _, name in ipairs(ORDER) do
    if not ONLY or ONLY == name then
      F.L("")
      cases[name]()
    end
  end
  F.finish()
end)

-- FLY from the party menu with a Pokemon walking behind the player, in each region.
-- Party: Caterpie leads, Pidgeot knows FLY, Pelipper knows FLY and is chosen with Follow. In each region the
-- player flies twice: carried by Pidgeot while Pelipper is the one walking behind, then back carried by
-- Pelipper itself. After every landing Pelipper must be out again, one step away on a walkable tile, still
-- the choice and still in its party slot, once the player has taken a step.
-- FollowerChoiceOddMovement covers the SKY CHARM's flight; this is the field move and its map.
-- Real input: Follow, the walks, the party menu, FLY and the map cursor. Setup: the party, badges, the
-- region, script warps to two towns, and the two Johto towns marked visited.
-- PW_FFF_ONLY=<hoenn|kanto|johto> runs one.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "FollowerFlyFieldMove")
local W = require("livewalk").new(S, F, 24)
local ONLY = os.getenv("PW_FFF_ONLY") or ""
local HUB = 100
local USM_ICO_PARTY = 1
local PIDGEOT, PELIPPER, CATERPIE = 18, 279, 10
local MOVE_FLY = 19
local FOLLOWER, OBJ_EVENT_MON = 0xFE, 0x4000
local CANFLY = 2
local REGIONS = {
  { name = "hoenn", id = 3, a = { g = 0, m = 1 }, axy = { 19, 21 }, b = { g = 0, m = 2 }, bxy = { 22, 7 } },
  { name = "kanto", id = 1, a = { g = 37, m = 5 }, axy = { 15, 8 }, b = { g = 37, m = 3 }, bxy = { 22, 21 } },
  { name = "johto", id = 2, a = { g = 75, m = 1 }, axy = { 47, 9 }, b = { g = 75, m = 6 }, bxy = { 39, 47 } },
}

local where = W.where
local function species(i)
  local a = S.gParties + i * S.Pokemon.size
  local p = F.r32(a)
  return (F.r32(a + 32 + F.r8(S.sSubstructOffsets + p % 24) * 12) ~ p ~ F.r32(a + 4)) & 0x7FF
end
local function choice() return F.r8(F.sb2() + S.SaveBlock2.followerSlot) end
local function follower()
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) ~= 0 and F.r8(o + S.ObjectEvent.localId) == FOLLOWER then
      return { species = F.r16(o + S.ObjectEvent.graphicsId) & 0xFFF, shown = (F.r8(o + 1) >> 5) & 1 == 0,
               frozen = F.r8(o + 1) & 1 == 1, x = F.rs16(o + 0x10) - 7, y = F.rs16(o + 0x12) - 7 }
    end
  end
end
local function text(f) return f and string.format("%d %s (%d,%d) at %s", f.species, f.shown and "shown" or "hidden", f.x, f.y, where()) or "none at " .. where() end
local function follows(tag)
  F.idle(30)
  local f, x, y = follower(), F.pos()
  local t = f and W.tile(f.x, f.y)
  F.shot(tag)
  F.check(tag .. ": Pelipper walks behind, one step away on open ground", f ~= nil and f.species == PELIPPER and f.shown and not f.frozen
    and math.abs(f.x - x) + math.abs(f.y - y) == 1 and t ~= nil and t.col == 0, text(f))
  F.check(tag .. ": still the choice, still third", choice() == 3 and species(2) == PELIPPER, "choice=" .. choice())
end

-- Start menu, PARTY, the slot's menu open.
local function partySlot(slot)
  W.awaitControl(600)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_PARTY) then return false end
  F.press("A", 2); F.idle(90)
  if F.cb2() ~= (S.CB2_UpdatePartyMenu & ~1) then return false end
  for _ = 1, slot do F.press("Down", 2); F.idle(12) end
  F.press("A", 2); F.idle(40)
  return true
end
local function chooseFollow()
  if not partySlot(2) then return false end
  for _ = 1, 12 do
    if F.mcur() == W.menuMax() - 2 then break end     -- the list ends Follow, Nickname, Cancel
    F.press("Down", 2); F.idle(12)
  end
  F.press("A", 2); F.idle(60); F.press("A", 2); F.idle(40)
  for _ = 1, 6 do if F.ow() then break end; F.press("B", 2); F.idle(60) end
  return W.awaitControl(600)
end
local function flyMap()
  local c, p = F.cb2(), F.r32(S.sRegionMap)
  if (c ~= S.CB2_FlyMap and c ~= S.CB2_OpenFlyMap) or p < 0x02000000 or p >= 0x02040000 then return nil end
  return { sec = F.r16(p), kind = F.r8(p + 2), x = F.r16(p + 0x54), y = F.r16(p + 0x56) }
end
-- FLY sits right under SUMMARY for a Pokemon whose only field move it is. Then sweep the map's rows for
-- the other visited town.
local function flyFrom(slot, tag)
  if not partySlot(slot) then return false end
  F.press("Down", 2); F.idle(12); F.press("A", 3)
  for _ = 1, 300 do F.idle(4); if flyMap() then break end end
  F.idle(60)
  local m = flyMap()
  if not m then F.shot(tag .. "_nomap"); return false end
  local home = m.sec
  for _ = 1, 16 do if m.y <= 2 then break end; F.press("Up", 2); F.idle(20); m = flyMap() end
  local dir = "Left"
  for _ = 1, 700 do
    m = flyMap()
    if m.kind == CANFLY and m.sec ~= home then break end
    local x = m.x
    F.press(dir, 2); F.idle(16)
    if flyMap().x == x then F.press("Down", 2); F.idle(16); dir = dir == "Left" and "Right" or "Left" end
  end
  F.shot(tag .. "_map")
  if m.kind ~= CANFLY or m.sec == home then return false end
  F.press("A", 2)
  return true
end
local function flight(slot, from, dest, tag)
  F.check(tag .. ": FLY and the map", flyFrom(slot, tag), where())
  local seen
  for i = 1, 3000 do
    emu.frameadvance()
    if F.ow() and i % 90 == 0 and not W.hasControl() and (seen or 0) < 3 then seen = (seen or 0) + 1; F.shot(tag .. "_air" .. seen) end
    if W.mapIs(dest) and W.hasControl() then break end
  end
  F.check(tag .. ": lands in the other town", W.mapIs(dest) and W.awaitControl(600), where())
  -- Any arrival leaves the follower in its ball on the player's tile; it comes out on the first step.
  local f, x, y = follower(), F.pos()
  F.shot(tag .. "_landed")
  F.check(tag .. ": lands with Pelipper in its ball", f ~= nil and f.species == PELIPPER and not f.shown and f.x == x and f.y == y, text(f))
  F.check(tag .. ": the player walks", W.walkable(tag .. "_walk"), where())
  follows(tag .. "_walked")
end

F.run(function()
  if not F.check("setup", F.boot(HUB), where()) then F.finish(); return end
  for off = 0, 6 * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
  W.createMon(CATERPIE, 20, { 33, 0, 0, 0 })
  W.createMon(PIDGEOT, 50, { MOVE_FLY, 0, 0, 0 })
  W.createMon(PELIPPER, 50, { MOVE_FLY, 0, 0, 0 })
  W.flagSet(0x948, true)                                       -- FLAG_SYS_POKEMON_GET
  for i = 0, 7 do
    W.flagSet(0x94F + i, true); W.flagSet(0xA4B + i, true)
    local j = 0x63F8 + i; W.runScript({ 0x29, j & 0xFF, j >> 8, 0x02 })
  end
  -- FLAG_VISITED_CHERRYGROVE_CITY and _VIOLET_CITY: tiles on their roads set these, not the arrival.
  W.runScript({ 0x29, 0x26, 0x60, 0x29, 0x2E, 0x60, 0x02 })
  F.check("Follow chosen on Pelipper", chooseFollow() and choice() == 3, "choice=" .. choice())
  for _, r in ipairs(REGIONS) do
    if ONLY == "" or ONLY == r.name then
      F.w32(S.gCurrentRegion, r.id); F.w8(F.sb2() + S.SaveBlock2.currentRegion, r.id)
      F.check(r.name .. ": the first town", W.warpScript(r.b, r.bxy[1], r.bxy[2]), where())
      F.check(r.name .. ": the second town", W.warpScript(r.a, r.axy[1], r.axy[2]), where())
      W.walkable(r.name)
      follows(r.name .. "_start")
      flight(1, r.a, r.b, r.name .. "_pidgeot")
      flight(2, r.b, r.a, r.name .. "_pelipper")
    end
  end
  F.check("no crash", not F.reportCrash("end"))
  F.L("  frames " .. emu.framecount())
  F.finish()
end)

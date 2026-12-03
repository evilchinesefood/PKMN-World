-- Two loaded Pokeblock feeders on one Hoenn Safari map (#1026). The Northwest area has feeders at
-- (33,15) and (31,29). The wild nature roll asks which loaded feeder is within five steps of the
-- player; with both loaded that lookup must answer for the nearer one in either placement order,
-- and for neither when the player is out of range of both.
--
-- Real input: the gate, every block placed from the case at the feeder's prompt, every step in the
-- grass, every Run. The session is entered through the Route 121 gate. Blocks are pure spicy and
-- pure dry in turn, so the two feeders favour disjoint natures. For each order the suite stands on
-- tiles inside and outside each radius and asks the game's own lookup (the one the encounter roll
-- calls) which block is active, then walks the grass two steps from the second feeder and reads the
-- nature of every wild Pokemon met: 80% of rolls follow the active block, so most must like it.
-- Setup only: the case and its blocks, money, the step counter top-up, warps between tiles.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/SafariFeederPair.lua
-- PW_FEEDER_MEETS=<n> sets how many wild Pokemon are sampled (default 12).

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "SafariFeederPair")

local HG, NW = 26, 0 -- MAP_SAFARI_ZONE_NORTHWEST
local FLAG_SYS_SAFARI_MODE = 0x974
local ITEM_POKEBLOCK_CASE = 722
local METATILE_FEEDER, METATILE_LOADED = 0x310, 0x35F
local FEEDER_SIZE, FEEDER_COLOR, FEEDER_STEPS = 16, 8, 5
local NONE = 0xFFFF
local A, B = { name = "north", x = 33, y = 15 }, { name = "south", x = 31, y = 29 }
local SPICY, DRY = { [1] = true, [2] = true, [3] = true, [4] = true }, { [15] = true, [16] = true, [17] = true, [19] = true }
local MEETS = tonumber(os.getenv("PW_FEEDER_MEETS") or "12")
local BUF = S.gStringVar4 + 960

local function scriptLive()
  local p = F.r32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr)
  return F.r8(S.sGlobalScriptContextStatus) ~= 2 and p >= 0x08000000 and p < 0x0A000000
end
local function free() return F.ow() and not scriptLive() and F.r8(S.sLockFieldControls) == 0 end
local function settle(btn, n)
  local calm = 0
  for _ = 1, n or 200 do
    if free() then calm = calm + 1; if calm >= 4 then return true end; F.idle(20)
    else calm = 0; F.press(btn, 2); F.idle(18) end
  end
  return false
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0); F.w8(S.sGlobalScriptContext + 1, 1); F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
  F.idle(20)
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function swarp(g, m, x, y)
  runScript({ 0x39, g, m, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
  for _ = 1, 900 do
    F.idle(2)
    local px, py = F.pos()
    if F.grp() == g and F.mapn() == m and px == x and py == y and free() then break end
  end
  F.idle(40)
  local px, py = F.pos()
  local ok = F.grp() == g and F.mapn() == m and px == x and py == y
  if not ok then F.L(string.format("  SWARP FAIL want %d/%d (%d,%d) at %s", g, m, x, y, where())) end
  return ok
end
local function tile(x, y)
  local w = F.r32(S.gBackupMapLayout)
  local map = F.r32(S.gBackupMapLayout + 8)
  return F.r16(map + 2 * ((x + 7) + w * (y + 7))) & 0x3FF
end
local function steps() return F.r16(S.gSafariZoneStepCounter) end
local function flag(id) return (F.r8(F.sb1() + S.SaveBlock1.flags + (id // 8)) & (1 << (id % 8))) ~= 0 end
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end

-- Blocks alternate pure spicy (even slots) and pure dry (odd slots), each its own colour.
local function fillCase()
  for i = 0, 39 do
    local a = F.sb1() + S.SaveBlock1.pokeblocks + i * 8
    local spicy = i % 2 == 0
    local b = { (i % 14) + 1, spicy and 40 or 0, spicy and 0 or 40, 0, 0, 0, 20 }
    for k = 0, 6 do F.w8(a + k, b[k + 1]) end
  end
end
-- The case lists its blocks without the gaps a placed block leaves, so the first one shown is the
-- first slot still filled. Returns its colour and whether it is a spicy one.
local function firstBlock()
  for i = 0, 39 do
    local a = F.sb1() + S.SaveBlock1.pokeblocks + i * 8
    if F.r8(a) ~= 0 then return F.r8(a), F.r8(a + 1) > 0 end
  end
end

-- Standing below a feeder: open the case from its prompt and place the first block.
local function placeBlock(fd)
  F.face("Up")
  local inCase = false
  fd.color, fd.spicy = firstBlock()
  for _ = 1, 40 do
    F.press("A", 2)
    for _ = 1, 10 do F.idle(2); if not F.ow() then inCase = true; break end end
    if inCase then break end
  end
  F.idle(120)
  F.press("A", 2); F.idle(40)   -- the first block in the case
  F.press("A", 2)               -- place it
  for _ = 1, 400 do F.idle(2); if F.ow() then break end end
  F.idle(90)
  settle("A", 40)
  return inCase and tile(fd.x, fd.y) == METATILE_LOADED + fd.color - 1
end
local function isLoaded(fd) return tile(fd.x, fd.y) ~= METATILE_FEEDER end
local function load(fd, tag)
  local ok = swarp(HG, NW, fd.x, fd.y + 1) and placeBlock(fd)
  F.check(tag .. ": the " .. fd.name .. " feeder takes a " .. (fd.spicy and "spicy" or "dry") .. " block", ok,
    string.format("%03X", tile(fd.x, fd.y)))
  return ok
end

-- The game's own lookup, as PickWildMonNature calls it: the colour of the active block, or nil.
local function activeColor()
  local b = { 0x23 }; le32(b, S.GetPokeblockFeederWithinRange | 1); b[#b + 1] = 0x02
  F.w16(S.gSpecialVar_Result, 0x1234)
  runScript(b)
  local r = F.r16(S.gSpecialVar_Result)
  if r == NONE then return nil end
  return F.r8(S.sPokeblockFeeders + r * FEEDER_SIZE + FEEDER_COLOR), r
end
local function slots()
  local parts = {}
  for i = 0, 10 do
    local a = S.sPokeblockFeeders + i * FEEDER_SIZE
    if F.r8(a + FEEDER_STEPS) ~= 0 then
      parts[#parts + 1] = string.format("slot%d (%d,%d) colour %d steps %d", i, F.rs16(a) - 7, F.rs16(a + 2) - 7, F.r8(a + FEEDER_COLOR), F.r8(a + FEEDER_STEPS))
    end
  end
  return table.concat(parts, "; ")
end

-- tile, the feeder whose block must be active there (nil: none), distance note
local PROBES = {
  { 33, 16, A, "one step from north" }, { 33, 20, A, "five steps from north" }, { 30, 18, nil, "six steps from north" },
  { 28, 17, nil, "far from both" },
  { 31, 27, B, "two steps from south" }, { 28, 27, B, "five steps from south" }, { 28, 26, nil, "six steps from south" },
  { 31, 30, B, "one step from south" },
}
local function probes(tag)
  F.L("  " .. tag .. " feeders: " .. slots())
  for _, p in ipairs(PROBES) do
    if swarp(HG, NW, p[1], p[2]) then
      local color, slot = activeColor()
      local want = p[3] and p[3].color or nil
      F.check(string.format("%s: at (%d,%d), %s, the active block is %s", tag, p[1], p[2], p[4], p[3] and ("the " .. p[3].name .. " feeder's") or "none"),
        color == want, "active colour " .. tostring(color) .. " slot " .. tostring(slot) .. ", want " .. tostring(want))
    else
      F.check(tag .. ": reached " .. p[4], false, where())
    end
  end
end

-- One real step; a wild Pokemon's nature is noted and the battle is left with Run.
local met = {}
local function grassStep(dir)
  F.step(dir)
  local calm, noted = 0, false
  for f = 1, 9000 do
    F.idle(1)
    if F.ow() and F.r8(S.sLockFieldControls) == 0 then calm = calm + 1; if calm > 24 then break end else calm = 0 end
    if inBattle() then
      if not noted and F.r8(S.gBattlersCount) > 0 then
        noted = true
        met[#met + 1] = F.r32(S.gParties + 6 * S.Pokemon.size) % 25
      end
      if f % 45 == 0 then F.press("Right", 2); F.idle(6); F.press("Down", 2); F.idle(6); F.press("A", 2) end
    end
  end
  return noted
end

local function gate()
  if not F.warpTo(0, 2, 3, 0, 0, 0, 0, 0, 2, 23, 0, "gate") then return false end
  settle("B", 30)
  F.leg(14, 4); F.leg(9, 4); F.step("Left")
  for _ = 1, 500 do F.press("A", 2); F.idle(18); if F.grp() == HG and F.mapn() == 3 and F.ow() then break end end
  settle("B", 60)
  return F.grp() == HG and F.mapn() == 3 and flag(FLAG_SYS_SAFARI_MODE)
end

F.run(function()
  if not F.boot(nil) then return F.finish() end
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6; le16(b, 263); le16(b, 20)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  le16(b, 33); le16(b, 0); le16(b, 0); le16(b, 0); b[#b + 1] = 0x02
  runScript(b)
  runScript({ 0x44, ITEM_POKEBLOCK_CASE & 0xFF, ITEM_POKEBLOCK_CASE >> 8, 1, 0, 0x02 })
  b = { 0x90 }; le32(b, 9000); b[#b + 1] = 0; b[#b + 1] = 0x02
  runScript(b)
  F.dbg(); F.idle(30); F.bOut(3)
  fillCase()
  if not F.check("the Route 121 gate opens a Safari session", gate(), where()) then return F.finish() end
  F.w16(S.gSafariZoneStepCounter, 600)

  -- Order 1: north first, then south.
  load(A, "north first"); load(B, "north first")
  F.shot("north_first_loaded")
  probes("north first")

  -- Walk the grass two steps from the south feeder. Both feeders run down together, so when the
  -- south one empties they are loaded again in the same order.
  local guard = 0
  swarp(HG, NW, 31, 27)
  while #met < MEETS and guard < 600 do
    guard = guard + 1
    if not (isLoaded(A) and isLoaded(B)) then
      F.L("  feeders ran down after " .. guard .. " steps; loading them again")
      if isLoaded(A) or isLoaded(B) then
        for _ = 1, 120 do if not (isLoaded(A) or isLoaded(B)) then break end; local x = F.pos(); grassStep(x == 31 and "Right" or "Left") end
      end
      if not (load(A, "again") and load(B, "again")) then break end
      swarp(HG, NW, 31, 27)
    end
    F.w16(S.gSafariZoneStepCounter, 600)
    local x = F.pos()
    grassStep(x == 31 and "Right" or "Left")
    if F.reportCrash("grass") then break end
  end
  local likeSouth, likeNorth = 0, 0
  for _, n in ipairs(met) do
    if DRY[n] then likeSouth = likeSouth + 1 end
    if SPICY[n] then likeNorth = likeNorth + 1 end
  end
  F.L(string.format("  natures met beside the south feeder: %s (%d like its dry block, %d like the north feeder's spicy block)",
    table.concat(met, ","), likeSouth, likeNorth))
  F.shot("grass_walk")
  F.check("grass: " .. MEETS .. " wild POKeMON met beside the south feeder", #met >= MEETS, #met .. " met in " .. guard .. " steps")
  F.check("grass: most natures follow the south feeder's block", likeSouth * 2 >= #met and #met > 0, likeSouth .. " of " .. #met)

  -- Order 2: run both down, then south first, then north.
  F.w16(S.gSafariZoneStepCounter, 600)
  swarp(HG, NW, 31, 27)
  for _ = 1, 220 do
    if not (isLoaded(A) or isLoaded(B)) then break end
    local x = F.pos()
    grassStep(x == 31 and "Right" or "Left")
  end
  F.check("both feeders ran down", not isLoaded(A) and not isLoaded(B), slots())
  F.w16(S.gSafariZoneStepCounter, 600)
  load(B, "south first"); load(A, "south first")
  F.shot("south_first_loaded")
  probes("south first")

  F.check("no crash and the field is free", not F.crashScreen() and settle("B", 60), where())
  F.finish()
end)

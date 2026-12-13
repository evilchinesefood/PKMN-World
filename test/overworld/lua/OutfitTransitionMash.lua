-- Mash every button at the World Transit wardrobe so presses land on its message, the picker's
-- first frame, Apply, Cancel and the field reload that follows. Whatever the mash commits must be
-- a valid outfit drawn on the player, the follower must stay out, and once input stops the field
-- must hold no leftover picker, task or sprite.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/OutfitTransitionMash.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "OutfitTransitionMash")

local VAR_PLAYER_PALETTE = 0x40FC
local WARDROBE_FRONT = { 7, 8 }
local FOLLOWER = 0xFE
local USM_SAVE = 7

local function outfit() return F.r16(F.sb1() + S.SaveBlock1.vars + (VAR_PLAYER_PALETTE - 0x4000) * 2) end
local function active() return F.r8(S.gPlayerOutfitPicker + 2) ~= 0 end
local function partyCount() return F.r8(S.gPartiesCount) end

local function activeTasks()
  local n = 0
  for i = 0, S.Task.count - 1 do
    if F.r8(S.gTasks + i * S.Task.stride + S.Task.isActive) ~= 0 then n = n + 1 end
  end
  return n
end

local function activeSprites()
  local n = 0
  for i = 0, S.Sprite.count - 1 do
    if (F.r8(S.gSprites + i * S.Sprite.stride + S.Sprite.inUse) & 1) ~= 0 then n = n + 1 end
  end
  return n
end

local function objectByLocalId(id)
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1 and F.r8(b + S.ObjectEvent.localId) == id then return b end
  end
  return nil
end

local function playerGraphics()
  local b = S.gObjectEvents + F.r8(S.gPlayerAvatar + 5) * S.ObjectEvent.stride
  return F.r16(b + S.ObjectEvent.graphicsId)
end

-- Closing the start menu can leave a save prompt or a save in progress.
-- The overworld callback runs during both, but movement is still locked.
local function fieldReady()
  return F.ow() and not active() and F.r32(S.sUsmMemory) == 0
    and F.r8(S.sGlobalScriptContextStatus) == 2 and F.r8(S.sLockFieldControls) == 0
end

local function settle(tag)
  for _ = 1, 60 do
    if F.reportCrash(tag) then return false end
    if fieldReady() then
      F.idle(30)
      if fieldReady() then return true end
    end
    F.press("B", 2); F.idle(30)
  end
  F.shot(tag .. "_unsettled")
  return false
end

-- The mash holds the D-pad too, so it walks the player off the wardrobe. Walk back by trying a
-- few routes around the wardrobe and the plants beside it (leg is greedy, not a pathfinder).
local function atFront()
  local x, y = F.pos()
  return x == WARDROBE_FRONT[1] and y == WARDROBE_FRONT[2]
end
local function backToFront()
  if atFront() then F.face("Up"); return true end
  local x, y = F.pos()
  local east = { WARDROBE_FRONT[1] + 1, WARDROBE_FRONT[2] }
  local routes = {
    { WARDROBE_FRONT },
    { { x, WARDROBE_FRONT[2] }, WARDROBE_FRONT },
    { { east[1], y }, east, WARDROBE_FRONT },
    { { 9, y }, { 9, 6 }, { 8, 6 }, east, WARDROBE_FRONT },
    { { x, 4 }, { 9, 4 }, { 9, 6 }, { 8, 6 }, east, WARDROBE_FRONT },
  }
  for _, pts in ipairs(routes) do
    local ok = true
    for _, p in ipairs(pts) do if not F.leg(p[1], p[2]) then ok = false; break end end
    if ok and atFront() then F.face("Up"); return true end
  end
  return false
end

local seed = 41
local KEYS = { "A", "A", "A", "B", "B", "Up", "Down", "Left", "Right", "Start", "Select" }
local function mash(frames, tag)
  for i = 1, frames do
    seed = (seed * 1103515245 + 12345) % 2147483648
    if i % 2 == 0 then joypad.set({ [KEYS[seed % #KEYS + 1]] = true }) else joypad.set({}) end
    emu.frameadvance()
    if i % 200 == 0 then
      if F.reportCrash(tag .. "_" .. i) then return false end
      if fieldReady() then
        backToFront()
      end
    end
  end
  return true
end

F.run(function()
  assert(F.boot(100), "Fresh game did not boot")
  F.dbg(); F.sel(2); F.sel(9); F.idle(180)
  for _ = 1, 10 do if F.ensureFree() then break end F.press("B", 3); F.idle(30) end
  F.check("debug party gives a follower", partyCount() >= 1, "party=" .. partyCount())
  assert(F.route({ { 9, 4 }, { 9, 6 }, { 8, 6 }, { 8, 8 }, WARDROBE_FRONT }, "wardrobe"), "Could not reach the wardrobe")
  F.idle(60); F.face("Up")
  F.check("follower is out beside the wardrobe", objectByLocalId(FOLLOWER) ~= nil)
  local tasks0, sprites0, gfx0 = activeTasks(), activeSprites(), playerGraphics()
  F.shot("before")

  local committed = {}
  for round = 1, 8 do
    local ok = mash(1200, "round" .. round)
    F.check("round " .. round .. ": no crash while mashing", ok)
    if not ok then break end
    F.check("round " .. round .. ": field settles with the picker closed", settle("round" .. round))
    local saved = outfit()
    committed[#committed + 1] = saved
    F.check("round " .. round .. ": committed outfit is valid", saved < 24, "saved=" .. saved)
    F.check("round " .. round .. ": follower still out", objectByLocalId(FOLLOWER) ~= nil)
    -- Which objects are on screen depends on where the mash left the player, so count from the
    -- tile the baseline was taken on.
    local px, py = F.pos()
    F.check("round " .. round .. ": player walks back to the wardrobe", backToFront() and F.idle(30) == nil,
      string.format("mash left the player at (%d,%d)", px, py))
    F.check("round " .. round .. ": tasks back to the field's own", activeTasks() == tasks0,
      string.format("tasks %d -> %d", tasks0, activeTasks()))
    F.check("round " .. round .. ": sprites back to the field's own", activeSprites() == sprites0,
      string.format("sprites %d -> %d", sprites0, activeSprites()))
    F.shot(string.format("round%d_outfit%d", round, saved))
  end
  F.L("  committed outfits: " .. table.concat(committed, ","))
  F.check("player walks after the mash", F.ensureFree())
  F.check("player graphics follow the outfit style", (outfit() // 6 == 0) == (playerGraphics() == gfx0),
    string.format("outfit=%d gfx=%d start=%d", outfit(), playerGraphics(), gfx0))
  F.finish()
end)

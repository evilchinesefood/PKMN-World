-- A save made standing on the tile where a later ROM put a new object, continued on that ROM.
--
-- Pass 12 taught Continue to reload a map whose object table grew since the save
-- (SavedMapPredatesAppendedObjects): the new object now spawns from this ROM's template. When the
-- player saved on the very tile the new object stands on, the reload spawned it under the player:
-- two figures on one tile until the player walked off. Kirk's Shuckie (#1011) was fixed for the
-- same picture.
--
-- Each case warps beside the tile, takes the added object out and zero-fills its template slot
-- (the layout the older ROM saved, where the object did not exist), walks onto the tile with real
-- input, saves from the Start menu, soft resets and picks Continue. It then asserts the added object
-- is back on its own tile, nothing but the player (and the follower) stands on the player's tile,
-- control returns, and the player can walk away and back without walking through the object.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "ContinueOnAddedObjectTile")

local USM_ICO_SAVE, SENTINEL = 7, 0xFFFF
local TEMPLATES, TEMPLATE_STRIDE = 3988, 24 -- SaveBlock1.objectEventTemplates

-- The added object's slot (1-based local id) and tile; the player arrives at (ax, ay) and steps
-- onto it with dir.
local CASES = {
  { name = "Petalburg Woods ranger", g = 24, n = 11, region = 3, lid = 14, x = 19, y = 36, ax = 19, ay = 37, dir = "Up" },
  { name = "Ilex Forest ranger", g = 80, n = 3, region = 2, lid = 20, x = 20, y = 61, ax = 20, ay = 62, dir = "Up" },
  { name = "Viridian Forest camper", g = 35, n = 0, region = 1, lid = 12, x = 26, y = 60, ax = 26, ay = 61, dir = "Up", added = { 12, 13 } },
}

local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function scriptStatus() return F.r8(S.sGlobalScriptContextStatus) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
end
local function hasControl() return F.ow() and F.r8(S.sLockFieldControls) == 0 and scriptStatus() ~= 0 end
local function awaitControl(frames)
  for _ = 1, frames do
    if hasControl() then F.idle(8); if hasControl() then return true end end
    F.idle(1)
  end
  return false
end
local function warp(c, x, y)
  local b = { 0x39, c.g, c.n, 0xFF }; le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 900 do
    F.idle(1)
    local px, py = F.pos()
    if F.ow() and F.grp() == c.g and F.mapn() == c.n and px == x and py == y and scriptStatus() ~= 0 then break end
  end
  F.idle(60)
  F.w32(S.gCurrentRegion, c.region)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, c.region)
  local px, py = F.pos()
  return F.grp() == c.g and F.mapn() == c.n and px == x and py == y
end
local function driveSave()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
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

local function templateAddr(slot) return F.sb1() + TEMPLATES + slot * TEMPLATE_STRIDE end
local function liveObjects()
  local out = {}
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1 then
      out[#out + 1] = { slot = i, lid = F.r8(b + S.ObjectEvent.localId), gfx = F.r16(b + S.ObjectEvent.graphicsId),
                        x = F.rs16(b + S.ObjectEvent.x) - 7, y = F.rs16(b + S.ObjectEvent.y) - 7 }
    end
  end
  return out
end
local function find(lid) for _, o in ipairs(liveObjects()) do if o.lid == lid then return o end end end
local function describe()
  local parts = {}
  for _, o in ipairs(liveObjects()) do parts[#parts + 1] = string.format("lid%d@(%d,%d)", o.lid, o.x, o.y) end
  return table.concat(parts, " ")
end
-- Map objects (not the player 0xFF or the follower) standing on (x, y).
local function objectsOn(x, y)
  local n = {}
  for _, o in ipairs(liveObjects()) do
    if o.lid >= 1 and o.lid < 0xF0 and o.x == x and o.y == y then n[#n + 1] = o.lid end
  end
  return n
end

F.run(function()
  if not F.check("fresh game boots in the hub", F.boot(100)) then F.finish(); return end
  for _, c in ipairs(CASES) do
    F.L("== " .. c.name)
    if F.check(c.name .. ": warped beside the tile", warp(c, c.ax, c.ay), string.format("at %d/%d", F.pos())) then
      local o = find(c.lid)
      F.check(c.name .. ": the added object stands on its tile", o ~= nil and o.x == c.x and o.y == c.y, describe())
      -- Take it out the way an older ROM had it: no live object and no template in its slot.
      for _, lid in ipairs(c.added or { c.lid }) do
        runScript({ 0x53, lid, 0, 0x02 }) -- removeobject
        F.idle(20)
        for k = 0, TEMPLATE_STRIDE - 1 do F.w8(templateAddr(lid - 1) + k, 0) end
      end
      F.check(c.name .. ": the object is gone", find(c.lid) == nil, describe())
      F.step(c.dir); F.idle(20)
      local px, py = F.pos()
      if F.check(c.name .. ": walked onto the tile", px == c.x and py == c.y, string.format("(%d,%d)", px, py)) then
        F.check(c.name .. ": saved", driveSave() == "done")
        softReset()
        if F.check(c.name .. ": Continue lands in the map", F.boot(c.g, true) and F.mapn() == c.n) then
          awaitControl(600); F.idle(60)
          px, py = F.pos()
          F.L(string.format("  on Continue: player (%d,%d) %s", px, py, describe()))
          F.shot(c.name:gsub("[^%w]", "") .. "_continue")
          local back = find(c.lid)
          F.check(c.name .. ": the added object is back on its own tile", back ~= nil and back.x == c.x and back.y == c.y, describe())
          local under = objectsOn(px, py)
          F.check(c.name .. ": no object stands on the player's tile", #under == 0,
            string.format("player (%d,%d) shares it with lid %s", px, py, table.concat(under, ",")))
          F.check(c.name .. ": no crash and the player keeps control", not F.reportCrash(c.name) and awaitControl(300))
          -- The object is solid: stepping back onto its tile from beside it does not get there.
          local bx, by = F.pos()
          if bx ~= c.x or by ~= c.y then
            F.face(bx < c.x and "Right" or bx > c.x and "Left" or by < c.y and "Down" or "Up")
            local dir = bx < c.x and "Right" or bx > c.x and "Left" or by < c.y and "Down" or "Up"
            F.step(dir); F.idle(20)
            local nx, ny = F.pos()
            F.check(c.name .. ": the object blocks its tile", not (nx == c.x and ny == c.y), string.format("(%d,%d)", nx, ny))
          else
            F.step(c.dir == "Up" and "Down" or "Up"); F.idle(20)
          end
          F.shot(c.name:gsub("[^%w]", "") .. "_after")
          F.check(c.name .. ": the field is walkable afterwards", awaitControl(300))
          warp({ g = 100, n = 0, region = c.region }, 16, 4)
        end
      end
    end
  end
  F.finish()
end)

-- A save made inside a map, continued on a ROM whose map has one more object than the save knows.
--
-- The gift Pokemon that now stand beside their givers (Bill's Eevee, the Weather Institute
-- Castform, the Silph Co. Lapras) were appended to their maps' object tables. A save made in one
-- of those rooms before that holds no template in the new slot: the map loader zero-fills the
-- table and copies only the objects the map had. On Continue the templates stay as saved, but the
-- spawn loop runs to the ROM's object count, so the empty slot must not become an object. An empty
-- template has local id 0, graphics 0 and position (0,0): spawned, it is a player-shaped figure
-- standing in the top-left corner of the map, inside the wall.
--
-- Each case warps into the room, puts the save in the layout the older ROM wrote (the appended
-- slot zero-filled; the gift Pokemon is hidden on a fresh game, so no live object goes with it),
-- saves from the Start menu, soft resets, picks Continue and walks toward the corner with real
-- input. It then asserts nothing spawned from the empty slot, the room's other objects are still
-- there, and that leaving and coming back loads the full table again.
--
-- PW_OSA_REAL=<group> skips the setup: the save passed to the runner is a real one from the
-- parent ROM, standing in a room of map group <group>, and only the Continue half runs.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "OldSaveAddedObjects")

local REAL = tonumber(os.getenv("PW_OSA_REAL") or "")
local USM_ICO_SAVE, SENTINEL = 7, 0xFFFF
local TEMPLATES, TEMPLATE_STRIDE = 3988, 24                  -- SaveBlock1.objectEventTemplates
local LOCALID_PLAYER = 0xFF

-- group, num, region, arrival tile, steps toward the corner, story flags the room needs first.
local ROOMS = {
  { name = "Bill's House", g = 84, n = 1, region = 2, x = 4, y = 6, steps = { "Up", "Left", "Up", "Left" } },
  { name = "Weather Institute 2F", g = 32, n = 1, region = 3, x = 2, y = 6, steps = { "Up", "Up", "Up", "Up" } },
  -- The Silph Lapras stands by its giver until it is given away; FLAG_GOT_LAPRAS_FROM_SILPH hides it.
  { name = "Silph Co. 7F", g = 35, n = 53, region = 1, x = 3, y = 5, steps = { "Up", "Down", "Up" }, flags = { 0xC86 } },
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
local function warp(room, x, y)
  local b = { 0x39, room.g, room.n, 0xFF }; le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 900 do
    F.idle(1)
    local px, py = F.pos()
    if F.ow() and F.grp() == room.g and F.mapn() == room.n and px == x and py == y and scriptStatus() ~= 0 then break end
  end
  F.idle(60)
  F.w32(S.gCurrentRegion, room.region)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, room.region)
  local px, py = F.pos()
  return F.grp() == room.g and F.mapn() == room.n and px == x and py == y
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

local function romObjectCount() return F.r8(F.r32(S.gMapHeader + 4)) end
local function templateAddr(slot) return F.sb1() + TEMPLATES + slot * TEMPLATE_STRIDE end
local function templateLocalId(slot) return F.r8(templateAddr(slot)) end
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
local function describe(objs)
  local parts = {}
  for _, o in ipairs(objs) do parts[#parts + 1] = string.format("lid%d gfx%d@(%d,%d)", o.lid, o.gfx, o.x, o.y) end
  return table.concat(parts, " ")
end
local function mapObjects()
  local ids = {}
  for _, o in ipairs(liveObjects()) do if o.lid >= 1 and o.lid < 0xF0 then ids[#ids + 1] = o.lid end end
  table.sort(ids)
  return table.concat(ids, ",")
end

-- After Continue: walk with real input, then nothing may have spawned from the empty slot.
local function continued(name, steps, before)
  awaitControl(600); F.idle(60)
  F.L("  on Continue: " .. describe(liveObjects()))
  if before then
    F.check(name .. ": the room's own objects come back as saved", mapObjects() == before,
      string.format("saved=%s continued=%s", before, mapObjects()))
  end
  for _, d in ipairs(steps) do F.step(d) end
  F.idle(40)
  local objs = liveObjects()
  F.L("  after steps: " .. describe(objs))
  F.shot(name:gsub("[^%w]", "") .. "_corner")
  local ghost
  for _, o in ipairs(objs) do if o.lid == 0 then ghost = o end end
  F.check(name .. ": nothing spawned from the empty template slot", ghost == nil,
    ghost and string.format("object slot %d local id 0 graphics %d at (%d,%d)", ghost.slot, ghost.gfx, ghost.x, ghost.y) or "")
  local x, y = F.pos()
  F.check(name .. ": no crash and the player keeps control", not F.reportCrash(name) and awaitControl(300),
    string.format("pos=(%d,%d)", x, y))
end

F.run(function()
  if REAL then
    if not F.check("Continue lands in the saved room", F.boot(REAL, true)) then F.finish(); return end
    F.L(string.format("  ROM objects=%d, last saved template local id=%d", romObjectCount(), templateLocalId(romObjectCount() - 1)))
    continued("real save", { "Up", "Left", "Up", "Left", "Up", "Left" }, nil)
    F.finish(); return
  end
  if not F.check("fresh game boots in the hub", F.boot(100)) then F.finish(); return end
  for _, room in ipairs(ROOMS) do
    F.L("== " .. room.name)
    for _, id in ipairs(room.flags or {}) do
      local addr = F.sb1() + S.SaveBlock1.flags + id // 8
      F.w8(addr, F.r8(addr) | (1 << (id % 8)))
    end
    if F.check(room.name .. ": warped in", warp(room, room.x, room.y)) then
      local n = romObjectCount()
      local last = n - 1
      F.check(room.name .. ": the saved table matches the ROM table before the edit",
        templateLocalId(0) == 1 and templateLocalId(last) == n and templateLocalId(n) == 0,
        string.format("count=%d first=%d last=%d next=%d", n, templateLocalId(0), templateLocalId(last), templateLocalId(n)))
      local giftShown = false
      for _, o in ipairs(liveObjects()) do if o.lid == n then giftShown = true end end
      F.check(room.name .. ": the added Pokemon is not out", not giftShown)
      local before = mapObjects()
      -- The layout the older ROM saved: the map had one object fewer, so this slot was never filled.
      for k = 0, TEMPLATE_STRIDE - 1 do F.w8(templateAddr(last) + k, 0) end
      F.check(room.name .. ": saved", driveSave() == "done")
      softReset()
      if F.check(room.name .. ": Continue lands in the room", F.boot(room.g, true) and F.mapn() == room.n) then
        continued(room.name, room.steps, before)
        -- Leaving and coming back reloads the whole table from the ROM.
        warp({ g = 100, n = 0, region = room.region }, 16, 4)
        if F.check(room.name .. ": came back in", warp(room, room.x, room.y)) then
          F.check(room.name .. ": the full table loads on the next entry", templateLocalId(last) == n,
            "last=" .. templateLocalId(last))
        end
      end
    end
  end
  F.finish()
end)

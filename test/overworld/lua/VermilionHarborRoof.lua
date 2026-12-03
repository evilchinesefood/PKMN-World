-- Vermilion's Port Terminal stands in the harbor water south of the pier. The two top corners of
-- its roof, (32,33) and (36,33), were left passable at the water's elevation, so a surfing player
-- could ride onto the roof from the water beside the short pier.
--
-- The suite walks out of the terminal's door onto the pier, walks one tile to each side, starts Surf
-- through the field prompt, and holds Down toward the roof corner. The player must stay on the
-- water tile, still surfing on ocean water.

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "VermilionHarborRoof")

local HUB_GROUP, KANTO, VERMILION = 100, 37, 5
local PORT_GROUP, PORT_INSIDE = 43, 2
local AVATAR_SURFING = 0x08
local CONTEXT_SHUTDOWN = 2
local MB_OCEAN_WATER = 21

local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
  F.idle(20)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function addItem(id, qty) runScript({ 0x44, id & 0xFF, id >> 8, qty & 0xFF, qty >> 8, 0x02 }) end
local function setFlag(id) runScript({ 0x29, id & 0xFF, id >> 8, 0x02 }) end
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function surfing() return (F.r8(S.gPlayerAvatar) & AVATAR_SURFING) ~= 0 end
local function blockAt(x, y)
  local w = F.r32(S.gBackupMapLayout + S.BackupMapLayout.width)
  local p = F.r32(S.gBackupMapLayout + S.BackupMapLayout.map)
  return F.r16(p + 2 * ((x + 7) + (y + 7) * w))
end
local function behaviorAt(x, y)
  local id = blockAt(x, y) & S.Metatiles.idMask
  local layout = F.r32(S.gMapHeader + S.MapHeader.mapLayout)
  local split = S.Metatiles.inPrimaryFrlg
  local tileset = F.r32(layout + (id < split and S.MapLayout.primaryTileset or S.MapLayout.secondaryTileset))
  local attrs, n = F.r32(tileset + S.Tileset.metatileAttributes), id < split and id or id - split
  return F.r32(attrs + n * 4) & S.Metatiles.behaviorMaskFrlg
end
local function where()
  local x, y = F.pos()
  return string.format("(%d,%d) block=%04X behavior=%d avatar=%02X", x, y, blockAt(x, y), behaviorAt(x, y), F.r8(S.gPlayerAvatar))
end

local function d3(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
-- Warp inside the terminal, then walk out of its door onto the pier.
local function warpToPort()
  local gh, gt, go = d3(PORT_GROUP)
  local mh, mt, mo = d3(PORT_INSIDE)
  if not F.warpTo(gh, gt, go, mh, mt, mo, 0, 0, 0, PORT_GROUP, PORT_INSIDE, "port terminal") then return false end
  for _ = 1, 600 do
    joypad.set({ Up = true }); emu.frameadvance()
    if F.grp() == KANTO and F.mapn() == VERMILION then break end
  end
  for _ = 1, 300 do
    if F.grp() == KANTO and F.mapn() == VERMILION and F.ow() and F.r8(S.sLockFieldControls) == 0 then break end
    emu.frameadvance()
  end
  F.idle(40)
  return F.grp() == KANTO and F.mapn() == VERMILION
end

-- Hold a direction for one step's worth of frames; true when the player changed tile.
local function hold(dir)
  local x0, y0 = F.pos()
  for _ = 1, 40 do
    joypad.set({ [dir] = true }); emu.frameadvance()
    local x, y = F.pos()
    if x ~= x0 or y ~= y0 then
      for _ = 1, 16 do joypad.set({ [dir] = true }); emu.frameadvance() end
      F.idle(8)
      return true
    end
  end
  F.idle(8)
  return false
end

-- One side of the pier: step off the doorstep, surf onto the water beside it, hold Down.
local function side(name, stepDir, cornerX)
  if not F.check(name .. ": walked out of the terminal", warpToPort(), where()) then return end
  local x, y = F.pos()
  F.check(name .. ": doorstep is (34,32)", x == 34 and y == 32, where())
  F.check(name .. ": stepped along the pier", hold(stepDir), where())
  -- Facing the water now; one more press turns nothing and bumps the shore, then A asks to Surf.
  F.press(stepDir, 2); F.idle(20)
  F.press("A", 2)
  for i = 1, 900 do
    if surfing() and hasControl() then break end
    joypad.set((i % 20 == 0) and { A = true } or {})
    emu.frameadvance()
  end
  F.idle(30)
  x, y = F.pos()
  if not F.check(name .. ": surfing beside the pier", surfing() and x == cornerX and y == 32, where()) then return end
  F.shot(name .. "_on_water")
  local moved = hold("Down")
  x, y = F.pos()
  F.shot(name .. "_after_down")
  F.L(string.format("  %s: held Down, moved=%s, now %s", name, tostring(moved), where()))
  F.check(name .. ": the roof corner refuses the surfer", not moved and x == cornerX and y == 32, where())
  F.check(name .. ": the surfer floats on water", behaviorAt(x, y) == MB_OCEAN_WATER, where())
  return true
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  for i = 0, 7 do setFlag(0x94F + i); setFlag(0xA40 + 0x0B + i); setFlag(0x6000 + 0x3F8 + i) end
  for id = 875, 880 do addItem(id, 1) end
  createMon(131, 100, { 57, 58, 0, 0 })
  F.check("a party to surf with", F.r8(S.gPartiesCount) >= 1, "n=" .. F.r8(S.gPartiesCount))

  side("west", "Left", 32)
  side("east", "Right", 36)
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)

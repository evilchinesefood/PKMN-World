-- The gold vein in the dug-out Dunsparce Tunnel (8b4e974f31), played on the dug-out layout.
--
-- With the National Pokedex the tunnel's ON_TRANSITION swaps in the dug-out layout, whose rock face
-- at (21,2) shows a gold vein above the boulder (21,3) that hides a Nugget. Setup enables the
-- National Pokedex and warps in at the west end; every step, facing and A press is real input.
--   before the Nugget  the vein, read from the left (20,2) and from above (21,1), points at the
--                      boulder;
--   the Nugget         A at the boulder from (20,3) finds it (one Nugget, the hidden-item flag set);
--   after              the vein reports the seam picked clean, from both sides, after leaving and
--                      coming back, and after a save, soft reset and Continue in the tunnel.
-- Without the National Pokedex the layout is the short one: the vein's cell is solid rock that no
-- open tile touches, and the prospector stands at the west wall.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/DunsparceTunnelVein.lua pokemonworld.gba

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "DunsparceTunnelVein")

local CONTEXT_SHUTDOWN, SENTINEL, USM_ICO_SAVE = 2, 0xFFFF, 7
local TUNNEL, PORT = { 36, 34 }, { 37, 49 }
local VEIN, BOULDER = { 21, 2 }, { 21, 3 }
local ITEM_NUGGET = 135
local FLAG_HIDDEN_NUGGET = 0xF00 + 0x113
local METATILE_VEIN = 0x329
local BUF = S.gStringVar4 + 900
local NOT_PICKED, PICKED = "dips behind the boulder", "picked clean"

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function awaitControl(n) for _ = 1, n do if hasControl() then return true end; F.idle(1) end; return hasControl() end
local function runScript(bytes)
  for i, v in ipairs(bytes) do F.w8(BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0); F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
  for _ = 1, 300 do F.idle(1); if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then return end end
end
local function callnative(fn)
  local p = fn | 1
  runScript({ 0x23, p & 0xFF, (p >> 8) & 0xFF, (p >> 16) & 0xFF, (p >> 24) & 0xFF, 0x02 })
end
local function warp(m, x, y)
  for i, v in ipairs({ 0x39, m[1], m[2], 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 }) do F.w8(BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0); F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
  for _ = 1, 600 do
    F.idle(4)
    local px, py = F.pos()
    if F.grp() == m[1] and F.mapn() == m[2] and px == x and py == y and hasControl() then F.idle(40); return true end
  end
  return false
end

local function block(x, y)
  local w = F.r32(S.gBackupMapLayout)
  return F.r16(F.r32(S.gBackupMapLayout + 8) + 2 * ((x + 7) + w * (y + 7)))
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function flagGet(id) return (F.r8(F.sb1() + S.SaveBlock1.flags + id // 8) >> (id % 8)) & 1 == 1 end

local function pokeChar(b)
  if b == 0xFE then return "\n" end
  if b == 0x00 then return " " end
  if b >= 0xA1 and b <= 0xAA then return string.char(48 + (b - 0xA1)) end
  if b >= 0xBB and b <= 0xD4 then return string.char(65 + (b - 0xBB)) end
  if b >= 0xD5 and b <= 0xEE then return string.char(97 + (b - 0xD5)) end
  if b == 0xAD then return "." end
  if b == 0xAB then return "!" end
  return ""
end
local function text()
  local t = {}
  for i = 0, 200 do
    local b = F.r8(S.gStringVar4 + i)
    if b == 0xFF then break end
    t[#t + 1] = pokeChar(b)
  end
  return (table.concat(t):gsub("\n", " "))
end

local function walkTo(tx, ty)
  for _ = 1, 60 do
    local x, y = F.pos()
    if x == tx and y == ty then return true end
    local dir = (x < tx and "Right") or (x > tx and "Left") or (y < ty and "Down") or "Up"
    if not F.step(dir) then return false end
  end
  return false
end

-- Face dir, press A, wait for the message, shoot it, close it. Returns the message text.
local function examine(tag, dir)
  F.w8(S.gStringVar4, 0xFF)
  F.face(dir); F.idle(10)
  F.press("A", 2)
  for _ = 1, 120 do if F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_SHUTDOWN then break end; F.idle(1) end
  F.idle(90)
  local first = text()
  F.shot(tag)
  for _ = 1, 12 do
    if hasControl() then break end
    F.press("B", 2); F.idle(30)
  end
  F.check(tag .. ": control returns", awaitControl(300), where())
  F.L("  " .. tag .. ": " .. first)
  return first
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

-- Read the vein from the left and from above. want is the text it must contain.
local function readVein(tag, want)
  F.check(tag .. ": walk to the left of the vein", walkTo(20, 3) and F.step("Up") and walkTo(20, 2), where())
  local a = examine(tag .. "_from_left", "Right")
  F.check(tag .. ": the vein from the left says '" .. want .. "'", a:find(want, 1, true) ~= nil, a)
  F.check(tag .. ": walk above the vein", F.step("Up") and walkTo(21, 1), where())
  local b = examine(tag .. "_from_above", "Down")
  F.check(tag .. ": the vein from above says '" .. want .. "'", b:find(want, 1, true) ~= nil, b)
  F.check(tag .. ": walk back down", walkTo(20, 1) and walkTo(20, 3), where())
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end

  -- The short layout first: no National Pokedex.
  F.check("short: enter the tunnel", warp(TUNNEL, 4, 3), where())
  local solid = (block(VEIN[1], VEIN[2]) >> 10) & 3 ~= 0
  local touched = false
  for _, n in ipairs({ { 0, 1 }, { 0, -1 }, { 1, 0 }, { -1, 0 } }) do
    if (block(VEIN[1] + n[1], VEIN[2] + n[2]) >> 10) & 3 == 0 then touched = true end
  end
  F.check("short: the vein's cell is solid rock no open tile touches", solid and not touched,
    string.format("block %04X", block(VEIN[1], VEIN[2])))
  F.shot("short_layout")

  callnative(S.EnableNationalPokedex)
  F.check("dug out: enter from Three Island", warp(PORT, 10, 10) and warp(TUNNEL, 4, 3), where())
  F.check("dug out: the vein metatile is drawn at (21,2)", block(VEIN[1], VEIN[2]) & 0x3FF == METATILE_VEIN,
    string.format("block %04X", block(VEIN[1], VEIN[2])))
  readVein("before", NOT_PICKED)

  local before = F.itemCount(ITEM_NUGGET)
  local found = examine("boulder", "Right")
  F.check("the boulder hides a Nugget", F.itemCount(ITEM_NUGGET) == before + 1 and flagGet(FLAG_HIDDEN_NUGGET),
    string.format("nuggets %d -> %d flag %s: %s", before, F.itemCount(ITEM_NUGGET), tostring(flagGet(FLAG_HIDDEN_NUGGET)), found))
  local again = examine("boulder_again", "Right")
  F.check("nothing more behind the boulder", F.itemCount(ITEM_NUGGET) == before + 1, again)
  readVein("after", PICKED)

  F.check("revisit: out to Three Island and back", warp(PORT, 10, 10) and warp(TUNNEL, 4, 3), where())
  readVein("revisit", PICKED)

  F.check("continue: save in the tunnel", driveSave() == "done")
  softReset()
  if F.check("continue: Continue", F.boot(nil, true)) then
    awaitControl(600); F.idle(30)
    F.check("continue: back in the tunnel on the dug-out layout",
      F.grp() == TUNNEL[1] and F.mapn() == TUNNEL[2] and block(VEIN[1], VEIN[2]) & 0x3FF == METATILE_VEIN, where())
    readVein("continued", PICKED)
    F.check("continue: one Nugget", F.itemCount(ITEM_NUGGET) == before + 1)
  end
  F.check("no crash", F.crashScreen() == nil)
  F.finish()
end)

-- The Kanto Hall of Fame's trainer panel with every Options frame type (5fac7e7f4d).
--
-- The panel used to load its own frame (LoadStdWindowGfx at BG0 0x21D, palette 13). It now draws
-- SetStandardWindowBorderStyle (tiles STD_WINDOW_BASE_TILE_NUM, palette 14) with the text on the
-- dialogue palette, and relies on InitTextBoxGfxAndPrinters having loaded the player's frame there.
-- HofCreditsMash checks the panel's tilemap entry for the default frame only. For each of the 20
-- frame types this suite inducts the debug party through the room's own script (a savestate taken
-- in the hub before the first induction is reloaded for each), and when the panel appears reads
-- BG0's tiles 0x21A..0x222 and palette 14 from VRAM and palette RAM and compares them with that
-- frame type's ROM art and palette, and that the panel's corners and edges use those tiles with
-- palette 14 and its interior palette 15. Frame types 3, 11 and 17 get there under a seeded mash.
-- Last, the Viridian PC's Hall of Fame viewer opens on the record with real input.
--
-- PW_HKF_SEED=<n> reseeds the mash; PW_HKF_TYPES=a,b,... limits the frame types.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "HofKantoFrames")

local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local KANTO_HOF = { 35, 80, 5, 12 }
local VIRIDIAN_PC = { 39, 4, 11, 2 }
local MASHED = { [3] = true, [11] = true, [17] = true }
local BUTTONS = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }
local SEED = tonumber(os.getenv("PW_HKF_SEED") or "") or 2151
local TYPES = {}
if os.getenv("PW_HKF_TYPES") then
  for v in os.getenv("PW_HKF_TYPES"):gmatch("%d+") do TYPES[#TYPES + 1] = tonumber(v) end
else
  for t = 0, 19 do TYPES[#TYPES + 1] = t end
end

local rngState = SEED
local function rnd(n)
  rngState = (rngState * 1103515245 + 12345) & 0x7FFFFFFF
  return rngState % n
end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function runScript(bytes)
  local buf = S.gStringVar4 + 960
  for i, b in ipairs(bytes) do F.w8(buf + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, buf)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function warpScript(g, n, x, y)
  local b = { 0x39, g, n, 0xFF }; le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 400 do
    F.idle(4)
    if F.reportCrash("warp") then return false end
    if F.grp() == g and F.mapn() == n then return true end
  end
  return false
end
local function setFrameType(t)
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~(31 << 3)) | (t << 3))
end
local function bytes(addr, n)
  local t = {}
  for i = 0, n - 1, 4 do t[#t + 1] = string.format("%08X", F.r32(addr + i)) end
  return table.concat(t)
end
local function isHof(c) return c == S.CB2_DoHallOfFameScreenFrlg or c == S.CB2_HofIdle end

-- The panel spans (1,1)-(19,8) on BG0 screenblock 31 (window (2,2) 17x6 plus its frame).
local MAP = 0x06000000 + 31 * 0x800
local function entry(x, y) return F.r16(MAP + (y * 32 + x) * 2) end
local function panelUp()
  local first = entry(1, 1)
  return first ~= 0 and entry(19, 1) == first + 2 and (entry(2, 2) & 0x3FF) == 1
end

local function checkPanel(tag, t)
  local tiles, palPtr = F.r32(S.sWindowFrames + t * 8), F.r32(S.sWindowFrames + t * 8 + 4)
  local bg0 = F.r16(S.sGpuRegBuffer + 8)
  local tileBase = 0x06000000 + ((bg0 >> 2) & 3) * 0x4000
  F.check(tag .. ": frame tiles 0x21A..0x222 hold this frame type's art",
    bytes(tileBase + 0x21A * 32, 288) == bytes(tiles, 288))
  F.check(tag .. ": palette 14 holds this frame type's palette",
    bytes(0x05000000 + 14 * 32, 32) == bytes(palPtr, 32), bytes(0x05000000 + 14 * 32, 16))
  local want = { { 1, 1, 0 }, { 2, 1, 1 }, { 19, 1, 2 }, { 1, 2, 3 }, { 19, 2, 5 }, { 1, 8, 6 }, { 2, 8, 7 }, { 19, 8, 8 } }
  local badEdges = {}
  for _, w in ipairs(want) do
    local e = entry(w[1], w[2])
    if e ~= 0xE000 + 0x21A + w[3] then badEdges[#badEdges + 1] = string.format("(%d,%d)=%04X", w[1], w[2], e) end
  end
  F.check(tag .. ": corners and edges use the frame tiles with palette 14", #badEdges == 0, table.concat(badEdges, " "))
  F.check(tag .. ": interior uses palette 15", (entry(2, 2) >> 12) == 15 and (entry(18, 7) >> 12) == 15)
  F.check(tag .. ": BG0 shown", (F.r16(0x04000000) & 0x100) ~= 0)
end

local function induct(t, state)
  client.loadstate(state)
  F.idle(2)
  setFrameType(t)
  local tag = "frame" .. t .. (MASHED[t] and "_mash" or "")
  if not F.check(tag .. ": warped into the Hall of Fame", warpScript(KANTO_HOF[1], KANTO_HOF[2], KANTO_HOF[3], KANTO_HOF[4])) then return end
  local seenHof, seenPanel = false, false
  for i = 1, 20000 do
    local c = F.cb2()
    if isHof(c) then seenHof = true end
    if seenHof and isHof(c) and panelUp() then
      F.idle(30)
      checkPanel(tag, t)
      F.shot(tag .. "_panel")
      seenPanel = true
      break
    end
    if seenHof and not isHof(c) then break end
    if i % 600 == 0 and F.reportCrash(tag) then break end
    if MASHED[t] and seenHof then
      local b = BUTTONS[rnd(#BUTTONS) + 1]
      for _ = 1, 2 + rnd(4) do joypad.set({ [b] = true }); emu.frameadvance() end
      F.idle(rnd(6))
    elseif not seenHof and i % 12 == 0 then
      F.press("A", 2)
    else
      F.idle(1)
    end
  end
  F.check(tag .. ": the Hall of Fame screen ran", seenHof)
  F.check(tag .. ": the trainer panel appeared", seenPanel, string.format("cb2=%08X", F.cb2()))
  F.check(tag .. ": no crash screen", not F.crashScreen())
end

local function viewHallOfFame()
  if not warpScript(VIRIDIAN_PC[1], VIRIDIAN_PC[2], VIRIDIAN_PC[3], VIRIDIAN_PC[4]) then F.check("PC: reached the PC", false); return end
  for _ = 1, 300 do if hasControl() then break end F.press("B", 2); F.idle(10) end
  F.face("Up")
  F.w8(S.sMenu + S.Menu.cursorPos, 0); F.w8(S.sMenu + S.Menu.maxCursorPos, 0)
  F.press("A", 2)
  local live = false
  for _ = 1, 120 do
    F.idle(10)
    if F.r8(S.sMenu + S.Menu.maxCursorPos) == 3 then live = true; break end
    F.press("A", 2)
  end
  if not F.check("PC: menu with HALL OF FAME opened", live) then F.shot("pc_no_menu"); return end
  F.idle(20)
  for _ = 1, 8 do if F.mcur() == 2 then break end F.press("Down", 2); F.idle(12) end
  F.press("A", 2)
  local opened = false
  for _ = 1, 600 do F.idle(5); if F.cb2() == S.CB2_HofIdle then opened = true; break end end
  F.idle(240)
  F.check("PC: the Kanto Hall of Fame viewer opened", opened, string.format("cb2=%08X", F.cb2()))
  F.shot("pc_viewer")
  for _ = 1, 30 do
    local b = BUTTONS[rnd(#BUTTONS) + 1]
    if b ~= "Start" then F.press(b, 2); F.idle(rnd(30)) end
    if not (F.cb2() == S.CB2_HofIdle) then break end
  end
  for _ = 1, 400 do if hasControl() then break end F.press("B", 2); F.idle(10) end
  F.check("PC: back in the field with control", hasControl())
  F.check("PC: no crash screen", not F.crashScreen())
end

F.run(function()
  if not F.boot(100) then F.finish(); return end
  F.w16(F.sb2() + S.SaveBlock2.optionsU16, (F.r16(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | 3)
  F.dbg(); F.idle(40); F.sel(2); F.idle(40)
  for _ = 1, 9 do F.press("Down", 2); F.idle(12) end
  F.press("A", 2); F.idle(180); F.bOut(6); F.idle(60)
  F.check("debug party", F.r8(S.gPartiesCount) >= 1)
  F.ensureFree()
  local state = F.out .. "HofKantoFrames_hub.ss"
  client.savestate(state)
  for _, t in ipairs(TYPES) do induct(t, state) end
  -- Let the last induction finish and Continue, then open the record at the Viridian PC.
  for _ = 1, 4000 do
    if not isHof(F.cb2()) then break end
    F.press("A", 2); F.idle(10)
  end
  if F.check("Continue after the last induction", F.boot(nil, true)) then
    for _ = 1, 300 do if hasControl() then break end F.press("B", 2); F.idle(10) end
    viewHallOfFame()
  end
  os.remove(state)
  F.finish()
end)

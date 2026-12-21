-- Falkner's TM32 speech, read as it prints. The Gym is marked beaten with his TM still owed (a full
-- Bag at the badge leaves exactly this), so talking to him by real input gives the TM and explains it.
-- Oracles: TM32 reaches the Bag; the speech is the DOUBLE TEAM one; its verb agrees with "It".
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/FalknerTmWording.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. here .. "../story-progress/?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "FalknerTmWording")

local HUB, GYM = { 100, 0 }, { 78, 0 }
local FLAG_BADGE_1, FLAG_DEFEATED_VIOLET_GYM = 25592, 24621
local ITEM_TM32 = 613
local OP_END, OP_SETFLAG, OP_WARP = 0x02, 0x29, 0x39

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function mapIs(m) return F.grp() == m[1] and F.mapn() == m[2] end

-- Run a byte script on the global context and wait for its end (StoryTrackerScreens.lua).
local function runScript(bytes)
  local buf = S.gStringVar4
  for i, v in ipairs(bytes) do F.w8(buf + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, buf)
  F.w8(S.sGlobalScriptContextStatus, 0)
  for _ = 1, 120 do
    F.idle(1)
    if F.r8(S.sGlobalScriptContextStatus) == 2 then return true end
  end
  return false
end
local function u16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = v >> 8 end
local function cmd(t, op, ...) t[#t + 1] = op; for _, v in ipairs({ ... }) do u16(t, v) end end
local function warp(m, x, y)
  runScript({ OP_WARP, m[1], m[2], 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, OP_END })
  for _ = 1, 400 do
    F.idle(4)
    if mapIs(m) and F.ow() then F.dismiss(20); return true end
  end
  return false
end

local GLYPHS = {}
for i = 0, 25 do GLYPHS[0xBB + i] = string.char(65 + i); GLYPHS[0xD5 + i] = string.char(97 + i) end
for i = 0, 9 do GLYPHS[0xA1 + i] = string.char(48 + i) end
GLYPHS[0x00] = " "; GLYPHS[0xAD] = "."; GLYPHS[0xB8] = ","; GLYPHS[0xFE] = "/"
GLYPHS[0xAE] = "-"; GLYPHS[0xB4] = "'"; GLYPHS[0x1B] = "e"
local function text(p)
  local t = {}
  for i = 0, 127 do
    local c = F.r8(p + i)
    if c == 0xFF then break end
    t[#t + 1] = GLYPHS[c] or string.format("<%02X>", c)
  end
  return table.concat(t)
end


F.run(function()
  if not F.check("boots to the hub", F.boot(HUB[1])) then F.finish(); return end
  local t = {}
  cmd(t, OP_SETFLAG, FLAG_BADGE_1); cmd(t, OP_SETFLAG, FLAG_DEFEATED_VIOLET_GYM)
  t[#t + 1] = OP_END
  if not F.check("setup: Gym beaten, TM owed", runScript(t) and F.itemCount(ITEM_TM32) == 0) then F.finish(); return end
  if not F.check("setup: in front of Falkner", warp(GYM, 9, 5), where()) then F.finish(); return end

  F.face("Up"); F.press("A", 3)
  local speech
  for _ = 1, 60 do
    F.idle(40)
    local now = text(S.gStringVar4)
    if now:find("DOUBLE TEAM. ", 1, true) or now:find("evasion", 1, true) then speech = now; break end
    F.press("A", 2)
  end
  F.check("Falkner gave TM32", F.itemCount(ITEM_TM32) == 1)
  if not F.check("he explains DOUBLE TEAM", speech ~= nil) then F.finish(); return end
  for i = 1, 8 do
    F.idle(180)
    F.shot("speech_" .. i)
    if F.r8(S.sLockFieldControls) == 0 then break end
    F.press("A", 2)
  end
  local line = speech:match("It increase[^.]*%.") or speech
  F.L("  LINE " .. line)
  F.check("the line reads \"It increases\"", speech:find("It increases a POKeMON's evasion.", 1, true) ~= nil, line)
  F.finish()
end)

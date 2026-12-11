-- Professor Elm's phone calls name him the way the rest of Johto does.
-- Three scripted pokenavcall lines ring on the field: Violet City's Egg call (VAR_VIOLET_CITY_STATE 3),
-- Blackthorn City's call after the Rising Badge (VAR_BLACKTHORN_CITY_STATE 4) and New Bark Town's call
-- after the League (VAR_NEWBARK_TOWN_STATE 6). Each one's speaker label must read "PROF.ELM:", as in
-- the other Elm lines and in HnS, both in the expanded message (gStringVar4) and on the screen, where
-- the label is drawn from the ROM's font (glyphtext.lua) at the call window's text origin.
-- A scan of the cartridge then finds no "PROF. ELM" anywhere, so the whiteout heal line, the Mystery
-- Egg's description and the New Bark arrival line agree as well.
-- Setup is RAM writes for the three story vars and script warps; the calls are answered with A.
-- Run via test/overworld/mgba-run.sh test/overworld/lua/ElmCallSpeakerLabel.lua <rom>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "ElmCallSpeakerLabel")
local G = require("glyphtext").new(F, S)

local HUB = 100
local CONTEXT_RUNNING = 0
local FLAG_SYS_POKENAV_GET = 0x94A
local VAR_NEWBARK_TOWN_STATE, VAR_VIOLET_CITY_STATE, VAR_BLACKTHORN_CITY_STATE = 0xA080, 0xA085, 0xA0AB
local NEW_BARK, VIOLET, BLACKTHORN = { 75, 0, 10, 10 }, { 75, 6, 23, 40 }, { 93, 0, 20, 20 }
-- sMatchCallTextWindow: tilemap (1,15), text printed at x 32, y 1 in FONT_NORMAL.
local TEXT_X, TEXT_Y = 8 + 32, 15 * 8 + 1
local LABEL = "PROF.ELM:"

local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
-- warp group, num, 0xFF, x, y; waitstate; end
local function warp(m)
  local b = { 0x39, m[1], m[2], 0xFF }
  le16(b, m[3]); le16(b, m[4])
  b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
end
local function setVar(id, v) F.w16(F.sb3() + S.SaveBlock3.regionVars + (id - 0xA000) * 2, v) end
local function flagSet(id) local a = F.sb1() + S.SaveBlock1.flags + id // 8; F.w8(a, F.r8(a) | (1 << (id % 8))) end
local function ringing()
  for i = 0, S.Task.count - 1 do
    local t = S.gTasks + i * S.Task.stride
    if F.r8(t + S.Task.isActive) ~= 0 and (F.r32(t + S.Task.func) & ~1) == (S.ExecuteMatchCall & ~1) then return true end
  end
  return false
end
local DECODE = { [0x00] = " ", [0xAD] = ".", [0xF0] = ":", [0xAB] = "!", [0xAC] = "?", [0xB8] = ",", [0xFE] = "|" }
for i = 0, 25 do DECODE[0xBB + i] = string.char(65 + i); DECODE[0xD5 + i] = string.char(97 + i) end
local function decode(addr, n)
  local out = {}
  for i = 0, n - 1 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    out[#out + 1] = DECODE[c] or "~"
  end
  return table.concat(out)
end
local function settle()
  for _ = 1, 600 do
    if F.reportCrash("settle") then return false end
    if hasControl() then F.idle(20); if hasControl() then return true end end
    F.idle(2)
  end
  return false
end

-- Rings one scripted call by warping onto its map, then reads its first page.
local function call(tag, setup, dest)
  F.w8(S.gStringVar4, 0xFF)
  setup()
  warp(dest)
  local rang = false
  for _ = 1, 900 do
    F.idle(2)
    if F.reportCrash(tag) then break end
    if ringing() then rang = true; break end
  end
  F.check(tag .. ": the call rings", rang, where())
  if not rang then return end
  -- The "……" page comes first and waits for A; the message replaces it. Watch the label's place
  -- on the screen for either spelling.
  local function shows(label)
    return G.matches(client.screenshotImage(), TEXT_X, TEXT_Y, G.width("normal", label), 15,
      { { font = "normal", x = 0, y = 0, text = label } })
  end
  local seen = nil
  for i = 1, 300 do
    F.idle(2)
    if shows(LABEL) then seen = LABEL; break end
    if shows("PROF. ELM:") then seen = "PROF. ELM:"; break end
    if i % 30 == 0 then F.press("A", 2) end
  end
  local text = decode(S.gStringVar4, 48)
  F.shot(tag)
  F.check(tag .. ": the message starts with " .. LABEL, text:sub(1, #LABEL) == LABEL, text)
  F.check(tag .. ": the screen shows " .. LABEL, seen == LABEL, "label on screen: " .. tostring(seen))
  for _ = 1, 60 do
    if not ringing() and hasControl() then break end
    F.press("A", 2); F.idle(20)
  end
  F.check(tag .. ": the call ends with control back", settle(), where())
end

local function romCount(pattern)
  local n, CHUNK = 0, 0x100000
  for base = 0x08000000, 0x09FFFFFF, CHUNK do
    local s = memory.readbyterange(base, CHUNK + #pattern - 1)
    local i = 1
    while true do
      local j = s:find(pattern, i, true)
      if not j or j > CHUNK then break end
      n, i = n + 1, j + 1
    end
  end
  return n
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  flagSet(FLAG_SYS_POKENAV_GET)
  local opt = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(opt, (F.r16(opt) & ~7) | 3)

  -- Blackthorn first, with its call not yet due, so the Violet warp is a real map change.
  warp(BLACKTHORN)
  F.check("Blackthorn reached", settle() and F.grp() == BLACKTHORN[1] and F.mapn() == BLACKTHORN[2], where())
  call("Violet Egg call", function() setVar(VAR_VIOLET_CITY_STATE, 3) end, VIOLET)
  call("Blackthorn call", function() setVar(VAR_BLACKTHORN_CITY_STATE, 4) end, BLACKTHORN)
  call("New Bark call after the League", function() setVar(VAR_NEWBARK_TOWN_STATE, 6) end, NEW_BARK)

  local enc = string.char(0xCA, 0xCC, 0xC9, 0xC0, 0xAD)
  local tight = romCount(enc .. string.char(0xBF, 0xC6, 0xC7))
  local spaced = romCount(enc .. string.char(0x00, 0xBF, 0xC6, 0xC7))
  F.check("the cartridge holds PROF.ELM", tight > 0, "count=" .. tight)
  F.check("no text in the cartridge spells PROF. ELM", spaced == 0, "count=" .. spaced)
  F.check("no crash screen", not F.reportCrash("end"))
  F.L("  frames: " .. emu.framecount())
  F.finish()
end)

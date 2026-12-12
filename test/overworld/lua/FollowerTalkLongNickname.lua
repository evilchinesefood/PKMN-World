-- Talking to a follower with a twelve-letter nickname: every line fits the message box.
--
-- The follower's lines (src/data/text/follower_messages.h, src/follower_helper.c) start with the
-- nickname and break by hand. The message window is 26 tiles, 208 pixels (SWSH_MESSAGE_BOX), and
-- the printer clips a glyph at its edge. A nickname is up to twelve letters, and twelve 6-pixel
-- letters ("m") are 72 pixels, so a first row longer than 136 pixels after the name loses its last
-- letter. "sensed something strange" is 138: the "e" was cut at the frame.
--
-- Zigzagoon nicknamed "Mmmmmmmmmmmm" leads on Route 104's beach and walks behind the player, who
-- turns to face it. gRngValue is held at a seed from the A press until the line starts printing, so
-- the follower's roll (emotion, basic line, conditional lines) is that seed's on every run:
--   strange  seed 100127 rolls "... sensed something strange ..." (sSurpriseMsg16)
--   sample   seeds 1..30, thirty more lines of every mood the beach offers
-- Each line is read from gStringVar4, and its widest row is measured with the ROM's own glyph
-- widths (gFontNormalLatinGlyphWidths). A row must fit 208 pixels, and a line that names the
-- Pokemon must name all twelve letters. Setup (party, nickname, warp) uses script writes and the
-- debug warp; the step, the turn and every A press are real input.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/FollowerTalkLongNickname.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "FollowerTalkLongNickname")

local HUB_GROUP = 100
local CONTEXT_RUNNING = 0
local FOLLOWER = 0xFE
local SPECIES_ZIGZAGOON, MOVE_TACKLE = 263, 33
local VAR_REPEL_STEP_COUNT = 0x4021
local NICK = "Mmmmmmmmmmmm"
local WINDOW_PX = 208
local SEED_STRANGE = 100127

local CH = { [0x00] = " ", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xB4] = "'", [0xB8] = ",",
             [0xFE] = "|", [0xFA] = "|", [0xFB] = "|", [0xAE] = "-", [0x1B] = "e" }
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
local function decode(a)
  local t = {}
  for i = 0, 300 do
    local c = F.r8(a + i)
    if c == 0xFF or c == 0xFC then break end
    t[#t + 1] = CH[c] or string.format("<%02X>", c)
  end
  return table.concat(t)
end
-- Widest row of gStringVar4 in FONT_NORMAL pixels (rows end at FE, FA and FB).
local function widest()
  local best, cur = 0, 0
  for i = 0, 300 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF or c == 0xFC then break end
    if c == 0xFE or c == 0xFA or c == 0xFB then
      best = math.max(best, cur); cur = 0
    else
      cur = cur + F.r8(S.gFontNormalLatinGlyphWidths + c)
    end
  end
  return math.max(best, cur)
end

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function waitFor(pred, budget)
  for _ = 1, budget or 400 do if pred() then return true end; F.idle(1) end
  return pred()
end
local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 200 do F.idle(4); if hasControl() then break end end
  F.idle(20)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function createMon(species)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, 30)
  le32(b, 1 << 17); le16(b, MOVE_TACKLE)
  b[#b + 1] = 0x02
  runScript(b)
end

-- Twelve-letter nickname: ten letters in the box header, the 11th and 12th in substruct 0.
local function mon(i) return S.gParties + i * S.Pokemon.size end
local function order(p)
  local o = {}
  for i = 0, 3 do o[i] = F.r8(S.sSubstructOffsets + i * 24 + p % 24) * 3 end
  return o
end
local function setNickname(i, name)
  local a = mon(i)
  local t = {}
  for k = 1, #name do
    local b = name:byte(k)
    t[k] = (b >= 97) and (0xD5 + b - 97) or (0xBB + b - 65)
  end
  for k = 0, 9 do F.w8(a + 8 + k, t[k + 1] or 0xFF) end
  local key = F.r32(a) ~ F.r32(a + 4)
  local w = {}
  for k = 0, 11 do w[k] = F.r32(a + 32 + k * 4) ~ key end
  local o = order(F.r32(a))
  w[o[0] + 1] = (w[o[0] + 1] & ~(0xFF << 21)) | ((t[11] or 0xFF) << 21)
  w[o[0] + 2] = (w[o[0] + 2] & ~(0xFF << 22)) | ((t[12] or 0xFF) << 22)
  local sum = 0
  for k = 0, 11 do
    F.w32(a + 32 + k * 4, w[k] ~ key)
    sum = sum + (w[k] & 0xFFFF) + (w[k] >> 16)
  end
  F.w16(a + 28, sum & 0xFFFF)
end

local function follower()
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1 and F.r8(b + S.ObjectEvent.localId) == FOLLOWER then
      return { shown = (F.r8(b + S.ObjectEvent.flags1) & 0x20) == 0,
               x = F.rs16(b + S.ObjectEvent.x) - 7, y = F.rs16(b + S.ObjectEvent.y) - 7 }
    end
  end
  return nil
end

local function warpToCoords(g, m, x, y, tag)
  local function dg(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
  for _ = 1, 4 do
    F.dbg(); F.sel(0); F.sel(1); F.idle(20)
    F.spin(dg(g)); F.spin(dg(m))
    F.press("A", 2)
    for _ = 1, 400 do
      F.w8(S.sWarpDestination + 2, 0xFF)
      F.w16(S.sWarpDestination + 4, x)
      F.w16(S.sWarpDestination + 6, y)
      F.idle(1)
      local px, py = F.pos()
      if F.ow() and F.grp() == g and F.mapn() == m and px == x and py == y then
        F.idle(120)
        for i = 1, 900 do
          if hasControl() then break end
          if i % 20 == 0 then F.press("B", 2) else F.idle(1) end
        end
        F.L(string.format("  WARP %s ok (%d,%d)", tag, px, py))
        return true
      end
    end
    F.bOut(5)
  end
  F.shot(tag .. "_warpfail")
  return false
end

local function seedWords(k)
  return { (k * 2654435761) & 0xFFFFFFFF, (k * 40503 + 0x9E3779B9) & 0xFFFFFFFF, (k ~ 0x5A5A5A5A) & 0xFFFFFFFF, k }
end
-- A in front of the follower with gRngValue held at seed k; returns the line and its widest row.
local function talk(k)
  local w = seedWords(k)
  F.w8(S.gStringVar4, 0xFF)
  for i = 1, 240 do
    for j = 1, 4 do F.w32(S.gRngValue + (j - 1) * 4, w[j]) end
    joypad.set({ A = i <= 2 })
    emu.frameadvance()
    if F.r32(S.sFirstTextPrinter) ~= 0 then break end
  end
  joypad.set({})
  waitFor(function() return F.r32(S.sFirstTextPrinter) == 0 end, 600)
  F.idle(6)
  return decode(S.gStringVar4), widest()
end
local function close()
  for i = 1, 600 do
    if hasControl() then break end
    if i % 15 == 0 then F.press("A", 2) else F.idle(1) end
  end
  F.idle(10)
end
local function namesWhole(line) return not line:find("Mmm", 1, true) or line:find(NICK, 1, true) ~= nil end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.w16(F.sb1() + S.SaveBlock1.vars + (VAR_REPEL_STEP_COUNT - 0x4000) * 2, 9999)
  createMon(SPECIES_ZIGZAGOON)
  setNickname(0, NICK)
  if not F.check("setup: a Zigzagoon leads", F.r8(S.gPartiesCount) == 1) then F.finish(); return end
  if not F.check("setup: warped to Route 104's beach", warpToCoords(0, 19, 14, 55, "beach")) then F.finish(); return end
  F.step("Right"); F.idle(20)
  F.face("Left"); F.idle(20)
  local f = follower()
  local px, py = F.pos()
  if not F.check("setup: the Zigzagoon walks behind the player, who faces it",
      f ~= nil and f.shown and f.x == px - 1 and f.y == py,
      f and string.format("follower (%d,%d) player (%d,%d)", f.x, f.y, px, py) or "no follower") then
    F.finish(); return
  end

  local line, w = talk(SEED_STRANGE)
  F.shot("strange")
  F.L(string.format("  strange: %dpx \"%s\"", w, line))
  F.check("strange: seed " .. SEED_STRANGE .. " rolls the \"sensed something strange\" line",
    line:find(NICK .. " sensed something", 1, true) == 1, line)
  F.check("strange: every row fits the 208-pixel message box", w <= WINDOW_PX, w .. "px \"" .. line .. "\"")
  close()

  local worst, worstLine, cut, n = 0, "", 0, 0
  for k = 1, 30 do
    local l, wd = talk(k)
    if l ~= "" then
      n = n + 1
      F.L(string.format("  sample %2d: %3dpx \"%s\"", k, wd, l))
      if wd > worst then worst, worstLine = wd, l end
      if not namesWhole(l) then cut = cut + 1 end
    end
    close()
  end
  F.check("sample: thirty talks print thirty lines", n == 30, "lines=" .. n)
  F.check("sample: every row fits the 208-pixel message box", worst <= WINDOW_PX, worst .. "px \"" .. worstLine .. "\"")
  F.check("sample: every line that names the Pokemon names all twelve letters", cut == 0, "cut=" .. cut)
  F.check("no crash screen", not F.crashScreen())
  F.L("frames used: " .. emu.framecount())
  F.finish()
end)

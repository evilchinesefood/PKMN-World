-- The summary's title bar prints the nickname at x=2 of its window, "Lv." at x=90 and, with a
-- status, the status badge (a sprite whose left edge is at x=56) right before "Lv." (#1197). A
-- nickname is up to twelve letters, and twelve of the widest letters the naming screen offers ("m",
-- "w") are 72 pixels wide in the summary's font, so it ran under "Lv." or under the badge (#1181).
-- The PC storage panel and the party menu already narrow a long nickname to fit; the title must
-- keep it clear the same way.
--
-- Setup builds the party (createmon, then the nickname and status written to the Pokemon); the
-- summary is opened from the Start menu's party and scrolled with Down, all by real input. For each
-- Pokemon the suite reads the title window's own pixel buffer:
--   no status: no ink in columns 86..89, the gap before "Lv.", and "Lv." still drawn;
--   status shown: no ink in columns 56..89, under the badge, and "Lv." still drawn;
--   every nickname still drawn in full (ink reaches column 36), and a short one left unchanged.
-- A name of symbols, which FONT_SHORT_NARROWER does not narrow, is SymbolNicknameFit's case.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/SummaryTitleLongNickname.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "SummaryTitleLongNickname")

local HUB_GROUP = 100
local MON = S.Pokemon.size
local USM_ICO_PARTY = 1
local FLAG_SYS_POKEMON_GET = 0x948
local SPECIES_KANGASKHAN, MOVE_TACKLE = 115, 33
local STATUS_POISON, STATUS_PARALYSIS = 0x08, 0x40
local NAME_X, BADGE_LEFT, LEVEL_LEFT = 2, 56, 90

-- name, level, status
local PARTY = {
  { "mmmmmmmmmmmm", 100, 0 },
  { "wwwwwwwwwwww", 100, 0 },
  { "mwmwmwmwmwmw", 5, 0 },
  { "Kanga", 100, 0 },
  { "mmmmmmmmmmmm", 100, STATUS_POISON },
  { "wwwwwwwwwww", 50, STATUS_PARALYSIS },
}

local function slot(i) return S.gParties + i * MON end
local function order(p)
  local o = {}
  for i = 0, 3 do o[i] = F.r8(S.sSubstructOffsets + i * 24 + p % 24) * 3 end
  return o
end
local function words(a)
  local key = F.r32(a) ~ F.r32(a + 4)
  local w = {}
  for i = 0, 11 do w[i] = F.r32(a + 32 + i * 4) ~ key end
  return w, order(F.r32(a))
end
local function writeAll(a, w)
  local key = F.r32(a) ~ F.r32(a + 4)
  local sum = 0
  for i = 0, 11 do
    F.w32(a + 32 + i * 4, w[i] ~ key)
    sum = sum + (w[i] & 0xFFFF) + (w[i] >> 16)
  end
  F.w16(a + 28, sum & 0xFFFF)
end
local function encode(str)
  local t = {}
  for k = 1, #str do
    local b = str:byte(k)
    if b >= 65 and b <= 90 then t[#t + 1] = 0xBB + b - 65
    elseif b >= 97 and b <= 122 then t[#t + 1] = 0xD5 + b - 97
    else t[#t + 1] = 0x00 end
  end
  return t
end
-- Ten letters live in the box header, the 11th and 12th in substruct 0.
local function setNickname(i, name)
  local a = slot(i)
  local t = encode(name)
  for k = 0, 9 do F.w8(a + 8 + k, t[k + 1] or 0xFF) end
  local w, o = words(a)
  w[o[0] + 1] = (w[o[0] + 1] & ~(0xFF << 21)) | ((t[11] or 0xFF) << 21)
  w[o[0] + 2] = (w[o[0] + 2] & ~(0xFF << 22)) | ((t[12] or 0xFF) << 22)
  writeAll(a, w)
end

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
local function createMon(species, level)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, 1 << 17)
  le16(b, MOVE_TACKLE)
  b[#b + 1] = 0x02
  runScript(b)
end

-- The title window: bg 0 at (13,1), 15x2 tiles, base block 503. Returns a column -> ink count map.
local function titleInk()
  for i = 0, 31 do
    local w = S.gWindows + i * S.Window.stride
    if F.r8(w) == 0 and F.r8(w + 1) == 13 and F.r8(w + 2) == 1 and F.r8(w + 3) == 15 and F.r16(w + 6) == 503 then
      local data = F.r32(w + 8)
      if data == 0 then return nil end
      local cols = {}
      for x = 0, 119 do
        local n = 0
        for y = 0, 15 do
          local b = F.r8(data + ((x // 8) + (y // 8) * 15) * 32 + (y % 8) * 4 + (x % 8) // 2)
          if ((x % 2 == 0) and (b & 0xF) or (b >> 4)) ~= 0 then n = n + 1 end
        end
        cols[x] = n
      end
      return cols
    end
  end
  return nil
end
local function inkIn(cols, x0, x1)
  local n = 0
  for x = x0, x1 do n = n + (cols[x] or 0) end
  return n
end
local function lastInk(cols, x1)
  local last = -1
  for x = 0, x1 do if (cols[x] or 0) > 0 then last = x end end
  return last
end

local function inSummary() return F.cb2() ~= (S.CB2_UpdatePartyMenu & ~1) and not F.ow() end
local function inParty() return F.cb2() == (S.CB2_UpdatePartyMenu & ~1) end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  do local b = { 0x29 }; le16(b, FLAG_SYS_POKEMON_GET); b[#b + 1] = 0x02; runScript(b) end
  for i = 0, 5 do for o = 0, MON - 4, 4 do F.w32(slot(i) + o, 0) end end
  F.w8(S.gPartiesCount, 0)
  for i, p in ipairs(PARTY) do
    createMon(SPECIES_KANGASKHAN, p[2])
    setNickname(i - 1, p[1])
    F.w32(slot(i - 1) + S.Pokemon.status, p[3])
  end
  F.check("setup: six in the party", F.r8(S.gPartiesCount) == 6, tostring(F.r8(S.gPartiesCount)))
  F.idle(30); F.ensureFree()

  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_PARTY) then F.check("the Start menu offers the party", false); F.finish(); return end
  F.press("A", 2)
  for _ = 1, 200 do F.idle(3); if inParty() then break end end
  F.idle(60)
  F.press("A", 2); F.idle(40)           -- the lead's action menu; Summary is first
  F.press("A", 2)
  for _ = 1, 200 do F.idle(3); if inSummary() then break end end
  F.idle(120)
  F.check("the summary opened", inSummary(), string.format("cb2=%08X", F.cb2()))

  for i, p in ipairs(PARTY) do
    local name, status = p[1], p[3]
    local tag = string.format("%d_%s%s", i - 1, name:gsub("%?", "q"), status ~= 0 and "_status" or "")
    F.shot(tag)
    local cols = titleInk()
    if not cols then
      F.check(tag .. ": the title window is up", false)
    else
      local stop = (status == 0) and LEVEL_LEFT - 4 or BADGE_LEFT
      local last = lastInk(cols, LEVEL_LEFT - 1)
      F.L(string.format("  %s: nickname ink ends at x=%d, ink in %d..%d=%d, Lv. ink=%d", tag, last, stop, LEVEL_LEFT - 1,
        inkIn(cols, stop, LEVEL_LEFT - 1), inkIn(cols, LEVEL_LEFT, 119)))
      if status == 0 then
        F.check(tag .. ": the nickname stays clear of Lv. (no ink in x 86..89)", inkIn(cols, stop, LEVEL_LEFT - 1) == 0,
          "ink=" .. inkIn(cols, stop, LEVEL_LEFT - 1))
      else
        F.check(tag .. ": the nickname stays clear of the status badge (no ink in x 56..89)", inkIn(cols, stop, LEVEL_LEFT - 1) == 0,
          "ink=" .. inkIn(cols, stop, LEVEL_LEFT - 1) .. " last=" .. last)
      end
      F.check(tag .. ": Lv. and the level are drawn", inkIn(cols, LEVEL_LEFT, 119) > 20, "ink=" .. inkIn(cols, LEVEL_LEFT, 119))
      if #name >= 11 then
        F.check(tag .. ": the whole nickname is drawn (ink reaches x 36)", lastInk(cols, stop - 1) >= NAME_X + 34,
          "last=" .. lastInk(cols, stop - 1))
      else
        -- "Kanga" fits the summary's own font, FONT_SHORT_NARROW: its ink ends 24 px after it starts.
        F.check(tag .. ": a short nickname keeps the summary's font", lastInk(cols, stop - 1) == NAME_X + 24,
          "last=" .. lastInk(cols, stop - 1))
      end
    end
    F.press("Down", 2); F.idle(90)
  end

  for _ = 1, 30 do
    if F.ow() then break end
    F.press("B", 2); F.idle(30)
  end
  F.check("back on the field", F.ow())
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)

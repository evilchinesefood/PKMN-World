-- A nickname of symbols fits the summary title and the PC info panel like one of letters (#1181).
--
-- Both screens narrow a long nickname with GetFontIdToFit, FONT_SHORT_NARROW then
-- FONT_SHORT_NARROWER. The narrower font narrows letters only: "?", "♂", "♀", "/", "…" and the
-- quotes are 6 px in both, so a name of twelve of them stayed 72 px wide. It ran under "Lv." and
-- the badge on the summary title, and the PC panel cut its last letters off at the window's edge
-- (64 px) with the gender mark drawn over the level. FONT_SMALL_NARROWER draws those symbols 4 px
-- wide; the party menu already falls back to it. The PC also placed the gender mark by the font
-- that fits 56 px while it printed the name in the font that fits 58 px, so a name 57 or 58 px wide
-- ("Squawkabilly") had the mark drawn over its last letters.
--
-- Setup: five Kangaskhan (female) with nicknames "????????????", "??11??11??11" (the widest mix
-- of symbols and "1", which the small font draws wider), "Squawkabilly", "????????????" poisoned
-- and "Kanga"; box 1 holds copies. The summary opens from the Start menu's party and Down walks
-- the five; then the Violet City PC's storage opens and Start shows the info panel while Right walks
-- the box. Every nickname is read from its window's own pixels:
--   summary: the nickname ends before the badge or "Lv.", a twelve-letter one is drawn in full, and
--     "Kanga" keeps the summary's font;
--   PC: the nickname is drawn in full and the gender mark starts 2 px right of its last ink, where
--     the panel puts it after the whole name (a name cut off at the window's edge leaves a wider gap).
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/SymbolNicknameFit.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "SymbolNicknameFit")
local advance, frames = emu.frameadvance, 0
emu.frameadvance = function() advance(); frames = frames + 1 end

local HUB_GROUP, MON, BOXMON = 100, S.Pokemon.size, S.BoxPokemon.size
local USM_ICO_PARTY = 1
local FLAG_SYS_POKEMON_GET = 0x948
local SPECIES_KANGASKHAN, MOVE_TACKLE = 115, 33
local PSN = 0x08
local VIOLET_PC = { 78, 4, 11, 2 }
local NAMES = { "????????????", "??11??11??11", "Squawkabilly", "????????????", "Kanga" }
local STATUS = { 0, 0, 0, PSN, 0 }

local function slot(i) return S.gParties + i * MON end
local function storage() return F.r32(S.gPokemonStoragePtr) end
local function boxSlot(i) return storage() + 4 + i * BOXMON end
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
    local c = str:sub(k, k)
    local b = c:byte()
    if b >= 65 and b <= 90 then t[#t + 1] = 0xBB + b - 65
    elseif b >= 97 and b <= 122 then t[#t + 1] = 0xD5 + b - 97
    elseif b >= 48 and b <= 57 then t[#t + 1] = 0xA1 + b - 48
    elseif c == "?" then t[#t + 1] = 0xAC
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
local function runScript(bytes, frames_)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
  F.idle(frames_ or 20)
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

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= 1
end
local function warp(g, n, x, y)
  for _ = 1, 30 do if hasControl() then break end; F.press("B", 2); F.idle(20) end
  local b = { 0x39, g, n, 0xFF }; le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 600 do
    F.idle(4)
    local px, py = F.pos()
    if F.grp() == g and F.mapn() == n and px == x and py == y and hasControl() then F.idle(30); return true end
  end
  return false
end
local function tap(b, n) F.press(b, 2); F.idle(n or 40) end
local function inParty() return F.cb2() == (S.CB2_UpdatePartyMenu & ~1) end
local function findTask(fn)
  for i = 0, 15 do
    local t = S.gTasks + i * 40
    if F.r8(t + 4) ~= 0 and (F.r32(t) & ~1) == (fn & ~1) then return i end
  end
  return nil
end
local function storageUp() return findTask(S.Task_PokeStorageMain) ~= nil end

-- A bg 0 window's pixels: the first drawn window matching `match` (most of it `bgColor`, the
-- window's fill, which is not ink), as (column -> ink count, left px, width px).
local function windowInk(match, bgColor)
  for i = 0, 31 do
    local w = S.gWindows + i * S.Window.stride
    if F.r8(w) == 0 and match(F.r8(w + 1), F.r8(w + 2), F.r8(w + 3), F.r8(w + 4)) then
      local data, width = F.r32(w + 8), F.r8(w + 3)
      if data ~= 0 then
        local cols, total = {}, 0
        for x = 0, width * 8 - 1 do
          local n = 0
          for y = 0, 15 do
            local b = F.r8(data + ((x // 8) + (y // 8) * width) * 32 + (y % 8) * 4 + (x % 8) // 2)
            local v = (x % 2 == 0) and (b & 0xF) or (b >> 4)
            if v ~= bgColor then n = n + 1 end
          end
          cols[x] = n; total = total + n
        end
        if total > 0 and total < width * 8 * 16 // 2 then return cols, F.r8(w + 1) * 8, width * 8 end
      end
    end
  end
  return nil
end
local function span(cols, x0, x1)
  local first, last
  for x = x0, x1 do if (cols[x] or 0) > 0 then first = first or x; last = x end end
  return first, last
end
local function sprite(shape, size, y)
  for i = 0, S.Sprite.count - 1 do
    local s = S.gSprites + i * S.Sprite.stride
    local flags = F.r16(s + S.Sprite.inUse)
    if (flags & 1) ~= 0 and (flags & 4) == 0 and (F.r16(s) >> 14) == shape and (F.r16(s + 2) >> 14) == size
      and F.r16(s + 34) == y then
      return F.r16(s + 32)
    end
  end
  return nil
end

-- The summary title: bg 0, tilemap row 1, two tiles tall.
local function titleWindow(l, t, w, h) return t == 1 and h == 2 end
local function summaryCheck(tag, name, status)
  F.shot(tag)
  local cols, left = windowInk(titleWindow, 0)
  if not F.check(tag .. ": the title window is up", cols ~= nil) then return end
  local stop
  local badge = sprite(1, 1, 16)        -- the 32x8 status badge on the title row
  if status ~= 0 then
    if not F.check(tag .. ": the badge shows", badge ~= nil) then return end
    stop = badge - 16 - left
  else
    -- "Lv." is the first ink after a gap of 8 or more columns.
    local first, last = span(cols, 0, 255)
    local gap
    for x = first, last do
      if cols[x] == 0 then gap = gap or x
      else
        if gap and x - gap >= 8 then stop = x; break end
        gap = nil
      end
    end
    if not F.check(tag .. ": Lv. is drawn after the nickname", stop ~= nil) then return end
  end
  local first, last = span(cols, 0, stop - 1)
  F.L(string.format("  %s: nickname ink %s..%s, stop %d", tag, tostring(first), tostring(last), stop))
  F.check(tag .. ": the nickname ends before the " .. (status ~= 0 and "badge" or "level"), last ~= nil and last < stop - 1,
    "last=" .. tostring(last) .. " stop=" .. stop)
  if #name == 12 and first then
    F.check(tag .. ": the whole nickname is drawn", last - first >= 40, "width=" .. (last - first + 1))
  elseif first then
    -- "Kanga" in FONT_SHORT_NARROW is 25 px from its first ink to its last.
    F.check(tag .. ": a short nickname keeps the summary's font", last - first + 1 == 25, "width=" .. (last - first + 1))
  end
end

-- The PC info panel's nickname window: bg 0, eight tiles wide, two tall, on tilemap row 23 (left
-- panel) or 43 (right); its fill is colour 4.
local function pcNameWindow(l, t, w, h) return (t == 23 or t == 43) and w == 8 and h == 2 end
local function pcCheck(tag, name)
  F.shot(tag)
  local cols, left, width = windowInk(pcNameWindow, 4)
  if not F.check(tag .. ": the panel's nickname window is drawn", cols ~= nil) then return end
  local first, last = span(cols, 0, width - 1)
  local mark = sprite(2, 0, 32)          -- the 8x16 gender mark
  F.L(string.format("  %s: nickname ink %s..%s of %d, gender mark x=%s", tag, tostring(first), tostring(last), width, tostring(mark)))
  if #name == 12 and first then
    F.check(tag .. ": the whole nickname is drawn", last - first >= 40, "width=" .. (last - first + 1))
  end
  local gap = (mark and last) and (mark - 4 - left - last) or nil
  F.check(tag .. ": the gender mark starts right of the nickname", gap ~= nil and gap > 0,
    string.format("mark left=%s last=%s", mark and (mark - 4 - left) or "none", tostring(last)))
  F.check(tag .. ": the gender mark sits right after the whole name (nothing cut off)", gap ~= nil and gap <= 3,
    "gap=" .. tostring(gap))
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  do local b = { 0x29 }; le16(b, FLAG_SYS_POKEMON_GET); b[#b + 1] = 0x02; runScript(b) end
  F.check("setup: at the Violet City PC", warp(table.unpack(VIOLET_PC)))
  for i = 0, 5 do for o = 0, MON - 4, 4 do F.w32(slot(i) + o, 0) end end
  F.w8(S.gPartiesCount, 0)
  for i, name in ipairs(NAMES) do
    createMon(SPECIES_KANGASKHAN, (i == 5) and 5 or 100)
    setNickname(i - 1, name)
    F.w32(slot(i - 1) + S.Pokemon.status, STATUS[i])
  end
  F.w8(storage(), 0)
  for i = 0, 29 do for o = 0, BOXMON - 4, 4 do F.w32(boxSlot(i) + o, 0) end end
  for i = 0, #NAMES - 1 do for o = 0, BOXMON - 4, 4 do F.w32(boxSlot(i) + o, F.r32(slot(i) + o)) end end
  F.check("setup: five in the party and in box 1", F.r8(S.gPartiesCount) == #NAMES)
  F.idle(30); F.ensureFree()

  -- The summary, from the Start menu's party.
  tap("Start", 60)
  if F.check("the Start menu offers the party", F.selectStartIcon(USM_ICO_PARTY)) then
    tap("A", 2)
    for _ = 1, 200 do F.idle(3); if inParty() then break end end
    F.idle(60)
    tap("A", 40); tap("A", 10)              -- Summary is the first action
    for _ = 1, 200 do F.idle(3); if not inParty() and not F.ow() then break end end
    F.idle(120)
    for i, name in ipairs(NAMES) do
      if i > 1 then tap("Down", 90) end
      summaryCheck(string.format("summary_%d", i - 1), name, STATUS[i])
    end
  end
  for _ = 1, 30 do if hasControl() then break end; tap("B", 40) end
  F.check("B and B again reach the field", hasControl())

  -- The PC: Move Pokemon (the first option), Start shows the info panel, Right walks box 1.
  F.face("Up")
  local opened = false
  F.w8(S.sMenu + S.Menu.maxCursorPos, 0)
  for _ = 1, 100 do
    tap("A", 15)
    if F.rs8(S.sMenu + S.Menu.maxCursorPos) == 4 and F.mcur() == 0 then
      tap("A", 160)
      opened = storageUp()
      break
    end
  end
  if F.check("the PC's storage opens", opened) then
    tap("Start", 60)
    for i, name in ipairs(NAMES) do
      if i > 1 then tap("Right", 60) end
      pcCheck(string.format("pc_%d", i - 1), name)
    end
  end
  for _ = 1, 40 do if hasControl() then break end; tap("B", 30) end
  F.check("back on the field", hasControl())
  F.check("no crash screen", not F.crashScreen())
  F.L("  frames: " .. frames)
  F.finish()
end)

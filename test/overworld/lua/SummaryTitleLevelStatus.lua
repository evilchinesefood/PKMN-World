-- The summary's title bar shows the level and the status badge together (#1197).
--
-- The title printed the nickname, then either "Lv." and the level or, with a status, the status
-- badge in the level's place, so a poisoned Pokemon's level was not on the summary at all. The
-- owner chose to keep the party rows and have the summary title show both. The title now starts
-- just right of the caught ball, the badge sits right against "Lv.", and "Lv." stays where it was;
-- the nickname narrows only as far as it must to end before the badge (or before "Lv." without one).
--
-- Setup: six in the party, built with createmon and raw writes of nickname, status, HP and Pokerus:
--   0 Kangaskhan (female) "mmmmmmmmmmmm" Lv.100   1 Tauros (male) "Tau" Lv.5
--   2 Kangaskhan "wwwwwwwwwwww" Lv.50             3 Tauros, no nickname, Lv.100
--   4 Kangaskhan "mmmmmmmmmmmm" Lv.100, never a status (the reference)   5 an Egg
-- The summary opens from the Start menu's party and Down walks slots 0..5 with PSN, PAR, SLP and
-- FRZ on 0..3; on the Egg the suite gives 0..3 BRN, FRB, Pokerus and a faint (HP 0), and Up walks
-- back. A wild battle's POKEMON menu then opens the Egg's summary and Up walks the party again. On
-- every page the suite reads the title window's own pixels and the badge and gender sprites:
--   with a status: the badge shows that status, "Lv." and the level are drawn right of it with the
--     same pixels as the reference Pokemon of that level, and no title text runs under the badge;
--   without one: no badge, the level drawn the same way;
--   the nickname ends before the badge or "Lv.", a twelve-letter one is drawn in full, and the
--     reference's twelve letters keep the summary's own font while slot 0's narrow under a badge;
--   the gender mark shows female for Kangaskhan and male for Tauros, none for the Egg, and the
--     Egg's title starts where the nicknames start.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/SummaryTitleLevelStatus.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "SummaryTitleLevelStatus")
local advance, frames = emu.frameadvance, 0
emu.frameadvance = function() advance(); frames = frames + 1 end

local HUB_GROUP, MON = 100, S.Pokemon.size
local USM_ICO_PARTY = 1
local FLAG_SYS_POKEMON_GET = 0x948
local SPECIES_KANGASKHAN, SPECIES_TAUROS, SPECIES_TOGEPI, SPECIES_RATTATA = 115, 128, 175, 19
local MOVE_TACKLE = 33
local CONTEXT_RUNNING = 1
local ACTION_RUN = 3
-- status1 bits and the badge (animation) each one shows; Pokerus and a faint have no status bits.
local PSN, PAR, SLP, FRZ, BRN, FRB = 0x08, 0x40, 0x03, 0x20, 0x10, 0x1000
local BADGE = { PSN = 0, PAR = 1, SLP = 2, FRZ = 3, BRN = 4, PKRS = 5, FNT = 6, FRB = 7 }
local TITLE_RIGHT = 223                 -- the last screen column before the gender mark

-- slot: species, nickname (nil keeps the species name), level, gender animation (0 female, 1 male)
local PARTY = {
  { SPECIES_KANGASKHAN, "mmmmmmmmmmmm", 100, 0 },
  { SPECIES_TAUROS, "Tau", 5, 1 },
  { SPECIES_KANGASKHAN, "wwwwwwwwwwww", 50, 0 },
  { SPECIES_TAUROS, nil, 100, 1 },
  { SPECIES_KANGASKHAN, "mmmmmmmmmmmm", 100, 0 },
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
-- Pokerus is the first byte of substruct 3: strain in the high nibble, days left in the low one.
local function setPokerus(i, v)
  local a = slot(i)
  local w, o = words(a)
  w[o[3]] = (w[o[3]] & ~0xFF) | v
  writeAll(a, w)
end

local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes, frames)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
  F.idle(frames or 20)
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
local function giveEgg(species) local b = { 0x7A }; le16(b, species); b[#b + 1] = 0x02; runScript(b) end

-- The title window (bg 0, tilemap row 1, two tiles tall), as screen column -> ink count, and the
-- raw pixels of a screen column range.
local function titleWindow()
  for i = 0, 31 do
    local w = S.gWindows + i * S.Window.stride
    if F.r8(w) == 0 and F.r8(w + 2) == 1 and F.r8(w + 4) == 2 and F.r8(w + 3) > 0 then
      local data = F.r32(w + 8)
      if data ~= 0 then return data, F.r8(w + 1) * 8, F.r8(w + 3) end
    end
  end
  return nil
end
local function titlePixels()
  local data, left, width = titleWindow()
  if not data then return nil end
  local px = {}
  for x = 0, width * 8 - 1 do
    for y = 0, 15 do
      local b = F.r8(data + ((x // 8) + (y // 8) * width) * 32 + (y % 8) * 4 + (x % 8) // 2)
      px[(left + x) * 16 + y] = (x % 2 == 0) and (b & 0xF) or (b >> 4)
    end
  end
  return px
end
local function ink(px, x0, x1)
  local n = 0
  for x = x0, x1 do for y = 0, 15 do if (px[x * 16 + y] or 0) ~= 0 then n = n + 1 end end end
  return n
end
local function inkSpan(px, x0, x1)
  local first, last
  for x = x0, x1 do
    if ink(px, x, x) > 0 then first = first or x; last = x end
  end
  return first, last
end
local function block(px, x0, x1)
  local t = {}
  for x = x0, x1 do for y = 0, 15 do t[#t + 1] = string.format("%X", px[x * 16 + y] or 0) end end
  return table.concat(t)
end

-- In-use sprites by shape: the badge is the 32x8 one on the title row, the gender mark the 16x16 at x 231.
local function sprite(shape, size, x, y)
  for i = 0, S.Sprite.count - 1 do
    local s = S.gSprites + i * S.Sprite.stride
    local flags = F.r16(s + S.Sprite.inUse)
    if (flags & 1) ~= 0 and (F.r16(s) >> 14) == shape and (F.r16(s + 2) >> 14) == size
      and F.r16(s + 34) == y and (x == nil or F.r16(s + 32) == x) then
      return { x = F.r16(s + 32), anim = F.r8(s + S.Sprite.animNum), visible = (flags & 4) == 0 }
    end
  end
  return nil
end
local function badge() return sprite(1, 1, nil, 16) end
local function gender() return sprite(0, 1, 231, 17) end

local function inParty() return F.cb2() == (S.CB2_UpdatePartyMenu & ~1) end
local function inSummary() return not F.ow() and not inParty() and titleWindow() ~= nil end
local function tap(b, n) F.press(b, 2); F.idle(n or 40) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function ctl() return F.r32(S.gBattlerControllerFuncs) & ~1 end
local function actionReady()
  local fn = ctl()
  for _, p in ipairs(S.ActionInputFunctions) do if fn == (p & ~1) then return true end end
  return false
end
local function steer(want)
  for _ = 1, 8 do
    local cur = F.r8(S.gActionSelectionCursor)
    if cur == want then return true end
    local key
    if (cur & 1) ~= (want & 1) then key = (cur & 1) < (want & 1) and "Right" or "Left"
    else key = (cur & 2) < (want & 2) and "Down" or "Up" end
    F.press(key, 2); F.idle(10)
  end
  return F.r8(S.gActionSelectionCursor) == want
end
local function waitAction(frames)
  for i = 1, frames do
    if actionReady() then F.idle(20); return true end
    if i % 30 == 0 then F.press("B", 2) end
    F.idle(1)
  end
  return false
end

-- The summary shows slot i: it keeps its own copy of the Pokemon at the start of a heap block.
local function shows(i)
  local pid, otid = F.r32(slot(i)), F.r32(slot(i) + 4)
  for a = S.gHeap, S.gHeap + 0x1C000 - 8, 4 do
    if F.r32(a) == pid and F.r32(a + 4) == otid then return true end
  end
  return false
end
local function await(i)
  for _ = 1, 300 do
    F.idle(2)
    if inSummary() and shows(i) then F.idle(60); return true end
  end
  return false
end

-- Press a direction and wait for slot i (a scroll in progress drops the press, so press once per slot).
local function go(key, i)
  F.press(key, 2)
  return await(i)
end

local levelBlock = {}                   -- level -> the reference's pixels right of the badge column
local nameStart
local LEVEL_FROM                        -- first screen column of "Lv." on the reference

local function checkTitle(tag, i, badgeName)
  F.shot(tag)
  local px = titlePixels()
  if not F.check(tag .. ": the title window is up", px ~= nil) then return end
  local b, g = badge(), gender()
  if i == 5 then
    F.check(tag .. ": the Egg shows no badge", b == nil or not b.visible)
    F.check(tag .. ": the Egg shows no gender mark", g == nil or not g.visible)
    local first, last = inkSpan(px, 0, TITLE_RIGHT)
    F.check(tag .. ": the Egg's title starts where the nicknames start", first ~= nil and first == nameStart,
      string.format("first=%s names=%s", tostring(first), tostring(nameStart)))
    F.check(tag .. ": the steps end before the gender mark", last ~= nil and last <= TITLE_RIGHT, "last=" .. tostring(last))
    return
  end
  local p = PARTY[i + 1]
  F.check(tag .. ": the gender mark shows " .. (p[4] == 0 and "female" or "male"),
    g ~= nil and g.visible and g.anim == p[4], g and string.format("anim=%d visible=%s", g.anim, tostring(g.visible)) or "none")
  local stop                            -- the first column the nickname must stay left of
  if badgeName then
    if not F.check(tag .. ": the badge shows " .. badgeName, b ~= nil and b.visible and b.anim == BADGE[badgeName],
      b and string.format("anim=%d visible=%s x=%d", b.anim, tostring(b.visible), b.x) or "none") then return end
    local left, right = b.x - 16, b.x + 15
    F.check(tag .. ": no title text runs under the badge", ink(px, left, right) == 0, "ink=" .. ink(px, left, right))
    local lv = block(px, right + 1, TITLE_RIGHT)
    F.check(tag .. ": Lv. and the level are drawn right of the badge", ink(px, right + 1, TITLE_RIGHT) > 20,
      "ink=" .. ink(px, right + 1, TITLE_RIGHT))
    if levelBlock[p[3]] and LEVEL_FROM and LEVEL_FROM > right then
      F.check(tag .. ": the level reads as it does without a status", block(px, LEVEL_FROM, TITLE_RIGHT) == levelBlock[p[3]])
    end
    stop = left
  else
    F.check(tag .. ": no badge without a status", b == nil or not b.visible)
    stop = LEVEL_FROM or (inkSpan(px, 0, TITLE_RIGHT))
  end
  local first, last = inkSpan(px, 0, stop - 1)
  F.L(string.format("  %s: nickname ink %s..%s, stop %s", tag, tostring(first), tostring(last), tostring(stop)))
  F.check(tag .. ": the nickname ends before the " .. (badgeName and "badge" or "level"), last ~= nil and last < stop - 1,
    "last=" .. tostring(last) .. " stop=" .. tostring(stop))
  F.check(tag .. ": the nickname starts where the others do", nameStart == nil or first == nameStart,
    string.format("first=%s names=%s", tostring(first), tostring(nameStart)))
  if p[2] and #p[2] == 12 and first and last then
    F.check(tag .. ": the twelve-letter nickname is drawn in full", last - first >= 40, "width=" .. (last - first + 1))
    if i == 4 then
      F.check(tag .. ": without a badge it keeps the summary's font (72 px)", last - first >= 66, "width=" .. (last - first + 1))
    end
  end
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  do local b = { 0x29 }; le16(b, FLAG_SYS_POKEMON_GET); b[#b + 1] = 0x02; runScript(b) end
  for i = 0, 5 do for o = 0, MON - 4, 4 do F.w32(slot(i) + o, 0) end end
  F.w8(S.gPartiesCount, 0)
  for i, p in ipairs(PARTY) do
    createMon(p[1], p[3])
    if p[2] then setNickname(i - 1, p[2]) end
  end
  giveEgg(SPECIES_TOGEPI)
  local pass1 = { PSN, PAR, SLP, FRZ }
  for i = 0, 3 do F.w32(slot(i) + S.Pokemon.status, pass1[i + 1]) end
  F.check("setup: five Pokemon and an Egg", F.r8(S.gPartiesCount) == 6 and (F.r8(slot(5) + 19) & 4) ~= 0,
    tostring(F.r8(S.gPartiesCount)))
  F.idle(30); F.ensureFree()

  -- The reference first: its level and where its nickname and "Lv." start.
  tap("Start", 60)
  if not F.check("the Start menu offers the party", F.selectStartIcon(USM_ICO_PARTY)) then F.finish(); return end
  tap("A", 2)
  for _ = 1, 200 do F.idle(3); if inParty() then break end end
  F.idle(60)
  for _ = 1, 4 do tap("Down", 20) end
  tap("A", 40); tap("A", 10)               -- Summary is the first action
  if not F.check("field: the summary opens on the reference", await(4)) then F.finish(); return end
  do
    local px = titlePixels()
    if F.check("field: the reference's title window is up", px ~= nil) then
      local first, last = inkSpan(px, 0, TITLE_RIGHT)
      -- "Lv." starts at the first ink after a gap of 8 or more columns.
      local gapStart
      for x = first, last do
        if ink(px, x, x) == 0 then
          gapStart = gapStart or x
        else
          if gapStart and x - gapStart >= 8 then LEVEL_FROM = x; break end
          gapStart = nil
        end
      end
      nameStart = first
      F.check("field: the reference shows a nickname and Lv.", LEVEL_FROM ~= nil, string.format("ink %s..%s", first, last))
      if LEVEL_FROM then levelBlock[100] = block(px, LEVEL_FROM, TITLE_RIGHT) end
      F.L(string.format("  reference: nickname from x=%s, Lv. from x=%s", tostring(first), tostring(LEVEL_FROM)))
    end
  end
  checkTitle("field_4_reference", 4, nil)
  if F.check("field: Down shows the Egg", go("Down", 5)) then checkTitle("field_5_egg", 5, nil) end
  for i = 4, 0, -1 do F.check("field: Up shows slot " .. i, go("Up", i)) end
  local names = { "PSN", "PAR", "SLP", "FRZ" }
  for i = 0, 3 do
    if i == 0 or F.check("field: Down shows slot " .. i, go("Down", i)) then
      checkTitle(string.format("field_%d_%s", i, names[i + 1]), i, names[i + 1])
    end
  end

  -- On the Egg, the other four: BRN, FRB, Pokerus and a faint. Up walks back over them.
  F.check("field: Down shows slot 4", go("Down", 4))
  F.check("field: Down shows the Egg", go("Down", 5))
  F.w32(slot(0) + S.Pokemon.status, BRN)
  F.w32(slot(1) + S.Pokemon.status, FRB)
  F.w32(slot(2) + S.Pokemon.status, 0); setPokerus(2, 0x12)
  F.w32(slot(3) + S.Pokemon.status, 0); F.w16(slot(3) + S.Pokemon.hp, 0)
  local names2 = { "BRN", "FRB", "PKRS", "FNT" }
  F.check("field: Up shows slot 4", go("Up", 4))
  for i = 3, 0, -1 do
    if F.check("field: Up shows slot " .. i, go("Up", i)) then checkTitle(string.format("field_%d_%s", i, names2[i + 1]), i, names2[i + 1]) end
  end
  -- The title is the same on every page: Right turns to the stats page.
  tap("Right", 120)
  checkTitle("field_0_BRN_stats_page", 0, "BRN")
  for _ = 1, 30 do if hasControl() then break end; tap("B", 40) end
  F.check("field: B and B again reach the field", hasControl())

  -- A wild battle: POKEMON, the Egg, SUMMARY, then Up through the party.
  local b = { 0xB6 }; le16(b, SPECIES_RATTATA); b[#b + 1] = 2; le16(b, 0); le16(b, 0); b[#b + 1] = 0; le16(b, 0)
  b[#b + 1] = 0xB7; b[#b + 1] = 0x02
  runScript(b, 60)
  if F.check("battle: the action menu is up", waitAction(3000)) then
    F.check("battle: the cursor is on POKEMON", steer(2))
    tap("A", 10)
    for _ = 1, 300 do F.idle(2); if inParty() then break end end
    F.idle(90)
    for _ = 1, 5 do tap("Down", 20) end
    tap("A", 40); tap("A", 10)
    if F.check("battle: SUMMARY opens on the Egg", await(5)) then
      checkTitle("battle_5_egg", 5, nil)
      for i = 4, 0, -1 do
        if F.check("battle: Up shows slot " .. i, go("Up", i)) then
          checkTitle(string.format("battle_%d_%s", i, names2[i + 1] or "none"), i, names2[i + 1])
        end
      end
    end
    for _ = 1, 10 do if actionReady() then break end; tap("B", 60) end
    F.check("battle: B returns to the action menu", waitAction(600))
    F.check("battle: the cursor is on RUN", steer(ACTION_RUN))
    tap("A", 10)
  end
  for i = 1, 3000 do
    if i % 30 == 0 and hasControl() then break end
    joypad.set((i % 24 < 2) and { B = true } or {}); emu.frameadvance()
  end
  F.check("battle: ran and control returns", hasControl())
  F.check("no crash screen", not F.crashScreen())
  F.L("  frames: " .. frames)
  F.finish()
end)

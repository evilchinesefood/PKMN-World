-- The Day Care's "take back" level menu with a twelve-letter nickname, at the three Day Cares that
-- have one (Route 117, Four Island, Route 34).
--
-- The menu prints each Pokemon's nickname and gender sign from x 8 and its level right-aligned to
-- x 112. The window was laid out for the ten-letter names of the source games; a twelve-letter
-- nickname in capitals drew its gender sign over the "Lv" of "Lv100".
--
-- Each Day Care gets two Rattata from the party picker by real input: one nicknamed THUNDERBOLTS
-- (twelve capitals, 72 px) and one SHADOWFANG (ten letters, the longest name the source games
-- allow). Their steps are set so both have reached level 100, the player talks to the lady and
-- answers YES to "Will you take your POKeMON back?", and the menu's window is read from RAM. Each
-- Pokemon row must hold, pixel for pixel, its name and gender sign from x 8 and "Lv100" ending at
-- x 112, with the name ending by the column the level starts at:
--   - the ten-letter name in the normal font, as the source games draw it;
--   - the twelve-letter name in the normal, narrow or narrower font, whichever the row shows, but
--     only a font in which the whole name ends by the column "Lv100" starts at.
-- Then A on the twelve-letter row withdraws that Pokemon, which must join the party, and control
-- comes back.
--
-- Setup (the party, nicknames, Day Care steps and money) is RAM and injected script; the deposit,
-- the talk, the answers and the menu choice are real input.
-- `PW_DCLM_ONLY=<route117|fourisland|route34>` runs one Day Care.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "DayCareLevelMenuLongName")
local G = require("glyphtext").new(F, S)

local HUB = 100
local ONLY = os.getenv("PW_DCLM_ONLY") or ""
local MON = S.Pokemon.size
local PARTY_SIZE = 6
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local SPECIES_RATTATA, SPECIES_LAPRAS, SPECIES_MARILL = 19, 131, 183
local RATTATA_GENDER_RATIO = 127
local DAYCARE_MON_SIZE, DAYCARE_STEPS = 140, 136
local LEVEL_100_EXP = 1000000 -- Rattata is Medium Fast: level L needs L^3 Exp
local CHAR_LV, CHAR_MALE, CHAR_FEMALE, CHAR_0, CHAR_1 = 0x34, 0xB5, 0xB6, 0xA1, 0xA2
local LONG, SHORT = "THUNDERBOLTS", "SHADOWFANG"
-- the menu window (sDaycareLevelMenuWindowTemplate) and its rows (upText_Y 1, 16 px apart)
local WIN_LEFT, WIN_TOP, WIN_W, WIN_H = 15, 1, 14, 6
local NAME_X, LEVEL_END, ROW_H = 8, 112, 15
local function rowY(i) return 1 + 16 * i end

-- ---- memory -------------------------------------------------------------------------------------
local function key32() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) end
local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ key32()) end
local function partyCount() return F.r8(S.gPartiesCount) end
local function partyAddr(i) return S.gParties + i * MON end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function words(a)
  local key = F.r32(a) ~ F.r32(a + 4)
  local w, o = {}, {}
  for i = 0, 11 do w[i] = F.r32(a + 32 + i * 4) ~ key end
  for i = 0, 3 do o[i] = F.r8(S.sSubstructOffsets + i * 24 + F.r32(a) % 24) * 3 end
  return w, o
end
local function writeAll(a, w)
  local key = F.r32(a) ~ F.r32(a + 4)
  local sum = 0
  for i = 0, 11 do F.w32(a + 32 + i * 4, w[i] ~ key); sum = sum + (w[i] & 0xFFFF) + (w[i] >> 16) end
  F.w16(a + 28, sum & 0xFFFF)
end
local function species(a) local w, o = words(a); return w[o[0]] & 0x7FF end
local function exp(a) local w, o = words(a); return w[o[0] + 1] & 0x1FFFFF end
local function encode(str)
  local t = {}
  for k = 1, #str do local b = str:byte(k); t[k] = (b >= 65 and b <= 90) and (0xBB + b - 65) or (0xD5 + b - 97) end
  return t
end
-- A nickname: ten letters in the box header, the 11th and 12th in substruct 0.
local function setNickname(a, name)
  local t = encode(name)
  for k = 0, 9 do F.w8(a + 8 + k, t[k + 1] or 0xFF) end
  local w, o = words(a)
  w[o[0] + 1] = (w[o[0] + 1] & ~(0xFF << 21)) | ((t[11] or 0xFF) << 21)
  w[o[0] + 2] = (w[o[0] + 2] & ~(0xFF << 22)) | ((t[12] or 0xFF) << 22)
  writeAll(a, w)
end
-- The name as the menu prints it: the nickname and the Rattata's gender sign.
local function nameCodes(name, pid)
  local t = encode(name)
  t[#t + 1] = (pid & 0xFF) < RATTATA_GENDER_RATIO and CHAR_FEMALE or CHAR_MALE
  return t
end

local function findTask(fn)
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & ~1) == (fn & ~1) then return a end
  end
end
local function scriptLive()
  local p = F.r32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr)
  return F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_SHUTDOWN and p >= 0x08000000 and p < 0x0A000000
end
local function fieldFree() return F.ow() and not scriptLive() and F.r8(S.sLockFieldControls) == 0 end
local function yesNoUp() return findTask(S.Task_HandleYesNoInput) ~= nil end
local function levelMenuUp() return findTask(S.Task_HandleDaycareLevelMenuInput) ~= nil end
local function textSpeed(v) local a = F.sb2() + S.SaveBlock2.optionsU16; F.w16(a, (F.r16(a) & ~7) | v) end

-- ---- injected scripts (setup only) --------------------------------------------------------------
local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0); F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 300 do F.idle(1); if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then break end end
end
local function createmon(sp, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, sp); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function clearParty()
  for i = 0, PARTY_SIZE - 1 do for o = 0, MON - 4, 4 do F.w32(partyAddr(i) + o, 0) end end
  F.w8(S.gPartiesCount, 0)
end

-- ---- talking ------------------------------------------------------------------------------------
-- A through the lines; each Yes/No answered from `answers` ("yes", else B); `onMenu` runs once
-- when the level menu is up. Returns whether control came back.
local function converse(tag, answers, stop, onMenu)
  local used, calm = 0, 0
  for f = 1, 6000 do
    if F.reportCrash(tag) then return false end
    if stop and stop() then return false end
    if yesNoUp() then
      F.idle(10)
      used = used + 1
      if answers[used] == "yes" then
        for _ = 1, 4 do if F.mcur() == 0 then break end F.press("Up", 2); F.idle(8) end
        F.press("A", 2)
      else
        F.press("B", 2)
      end
      for _ = 1, 120 do F.idle(1); if not yesNoUp() then break end end
      F.idle(20)
      calm = 0
    elseif levelMenuUp() and onMenu then
      F.idle(30)
      onMenu()
      onMenu = nil
      for _ = 1, 120 do F.idle(1); if not levelMenuUp() then break end end
      calm = 0
    elseif fieldFree() then
      calm = calm + 1
      if calm >= 30 then return true end
      F.idle(1)
    else
      calm = 0
      if f % 16 == 0 then F.press("A", 2) else F.idle(1) end
    end
  end
  F.shot(tag .. "_stuck")
  return false
end
local function leftField() return not F.ow() end

-- ---- the menu window ----------------------------------------------------------------------------
local function menuWindow()
  for i = 0, 31 do
    local w = S.gWindows + i * S.Window.stride
    if F.r8(w + S.Window.bg) == 0 and F.r8(w + S.Window.tilemapLeft) == WIN_LEFT and F.r8(w + S.Window.tilemapTop) == WIN_TOP
      and F.r8(w + S.Window.width) == WIN_W and F.r8(w + S.Window.height) == WIN_H then
      local data = F.r32(w + S.Window.tileData)
      if data ~= 0 then return data end
    end
  end
end
local function pixel(data, x, y)
  local b = F.r8(data + ((x // 8) + (y // 8) * WIN_W) * 32 + (y % 8) * 4 + (x % 8) // 2)
  return (x % 2 == 0) and (b & 0xF) or (b >> 4)
end
-- True when the band x0..x1-1 of row `y0` shows exactly the rendered items (items' x are window
-- coordinates); otherwise false and the first pixel that differs.
local function rowShows(data, y0, x0, x1, items)
  local w = x1 - x0
  local shifted = {}
  for i, it in ipairs(items) do shifted[i] = { font = it.font, x = it.x - x0, y = 0, codes = it.codes } end
  local buf = G.render(w, ROW_H, shifted)
  local colour = {}
  for y = 0, ROW_H - 1 do
    for x = 0, w - 1 do
      local code, c = buf[y * w + x], pixel(data, x0 + x, y0 + y)
      colour[code] = colour[code] or c
      if colour[code] ~= c then return false, string.format("(%d,%d) is colour %d, code %d wants %d", x0 + x, y0 + y, c, code, colour[code]) end
    end
  end
  if colour[1] == nil or colour[1] == colour[0] then return false, "no ink" end
  return true
end
local LEVEL = { CHAR_LV, CHAR_1, CHAR_0, CHAR_0 }
-- Which font row `i` shows `codes` in, among `fonts` whose whole name ends left of the level.
local function rowFont(data, i, codes, fonts)
  local lvX = LEVEL_END - G.width("normal", LEVEL)
  local why = {}
  for _, font in ipairs(fonts) do
    local nameEnd = NAME_X + G.width(font, codes)
    local ok, diff = rowShows(data, rowY(i), NAME_X, LEVEL_END, {
      { font = font, x = NAME_X, codes = codes }, { font = "normal", x = lvX, codes = LEVEL } })
    if ok and nameEnd <= lvX then return font end
    why[#why + 1] = string.format("%s: %s, name ends at %d, Lv100 starts at %d", font, ok and "matches" or diff, nameEnd, lvX)
  end
  return nil, table.concat(why, "; ")
end

-- ---- the Day Cares ------------------------------------------------------------------------------
local DCS = {
  { tag = "route117", w = { 0, 2, 2, 0, 0, 0, 0, 0, 0 }, g = 22, m = 0, path = { { 2, 4 } }, face = "Up" },
  { tag = "fourisland", w = { 0, 6, 7, 0, 0, 0, 0, 0, 0 }, g = 67, m = 0, path = { { 2, 7 }, { 2, 4 } }, face = "Up" },
  { tag = "route34", w = { 0, 8, 1, 0, 0, 5, 0, 0, 0 }, g = 81, m = 5, path = { { 3, 4 }, { 3, 6 } }, face = "Down" },
}
local function goTo(d)
  if not (F.grp() == d.g and F.mapn() == d.m) then
    if not F.warpTo(d.w[1], d.w[2], d.w[3], d.w[4], d.w[5], d.w[6], d.w[7], d.w[8], d.w[9], d.g, d.m, d.tag) then return false end
  end
  for _, p in ipairs(d.path) do if not F.leg(p[1], p[2]) then return false end end
  F.face(d.face)
  return true
end
local function slot(i) return F.sb1() + S.SaveBlock1.daycare + i * DAYCARE_MON_SIZE end
-- The party picker: the last member, A, A (Store).
local function pickLast(tag)
  for _ = 1, 300 do F.idle(1); if not F.ow() then break end end
  F.idle(200)
  if F.ow() then F.shot(tag .. "_no_picker"); return false end
  for _ = 1, partyCount() - 1 do F.press("Down", 2); F.idle(40) end
  F.press("A", 2); F.idle(40)
  F.press("A", 2); F.idle(60)
  return true
end

local function run(d)
  local tag = d.tag
  textSpeed(3)
  if not F.check(tag .. ": reached the Day Care counter", goTo(d), where()) then return end
  clearParty()
  createmon(SPECIES_LAPRAS, 40, { 57 })
  createmon(SPECIES_MARILL, 20, { 33 })
  createmon(SPECIES_RATTATA, 5, { 33 })
  createmon(SPECIES_RATTATA, 5, { 33 })
  setNickname(partyAddr(2), SHORT)
  setNickname(partyAddr(3), LONG)
  local longPid, shortPid = F.r32(partyAddr(3)), F.r32(partyAddr(2))
  if not F.check(tag .. ": party of four", partyCount() == 4 and species(partyAddr(3)) == SPECIES_RATTATA, "count=" .. partyCount()) then return end

  -- Deposit the last member twice: the twelve-letter Rattata, then the ten-letter one.
  F.press("A", 2)
  converse(tag .. " deposit", { "yes" }, leftField)
  if not pickLast(tag) then return end
  converse(tag .. " deposit 2", { "yes" }, leftField)
  if not pickLast(tag .. "_2") then return end
  converse(tag .. " deposit end", {})
  if not F.check(tag .. ": both Rattata are in the Day Care", F.r32(slot(0)) == longPid and F.r32(slot(1)) == shortPid and partyCount() == 2,
    string.format("dc0=%08X dc1=%08X party=%d", F.r32(slot(0)), F.r32(slot(1)), partyCount())) then return end

  for i = 0, 1 do F.w32(slot(i) + DAYCARE_STEPS, LEVEL_100_EXP - exp(slot(i))) end
  setMoney(999999)
  if not goTo(d) then return end
  local seen = false
  F.press("A", 2)
  local back = converse(tag .. " take back", { "yes", "yes", "yes", "no" }, nil, function()
    seen = true
    F.shot(tag .. "_level_menu")
    local data = menuWindow()
    if not F.check(tag .. ": the level menu's window is live", data ~= nil) then return end
    local font, why = rowFont(data, 0, nameCodes(LONG, longPid), { "normal", "narrow", "narrower" })
    F.check(tag .. ": row 1 shows the twelve-letter name whole, clear of Lv100", font ~= nil, why)
    F.L(string.format("  %s: row 1 font %s", tag, tostring(font)))
    font, why = rowFont(data, 1, nameCodes(SHORT, shortPid), { "normal" })
    F.check(tag .. ": row 2 shows the ten-letter name in the normal font, clear of Lv100", font == "normal", why)
    F.press("A", 2)
  end)
  F.check(tag .. ": the level menu came up", seen)
  F.check(tag .. ": control returns", back, where())
  F.check(tag .. ": the first row's Rattata came back", partyCount() == 3 and F.r32(partyAddr(2)) == longPid and F.r32(slot(0)) == shortPid,
    string.format("party=%d last=%08X dc0=%08X", partyCount(), F.r32(partyAddr(partyCount() - 1)), F.r32(slot(0))))
  F.check(tag .. ": no crash screen", not F.crashScreen())
  for o = 0, 2 * DAYCARE_MON_SIZE - 4, 4 do F.w32(slot(0) + o, 0) end
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  for _, d in ipairs(DCS) do
    if ONLY == "" or ONLY == d.tag then run(d) end
  end
  F.check("no crash screen", not F.crashScreen())
  F.L("  frames " .. emu.framecount())
  F.finish()
end)

-- Day Care edges no suite played: a Pokemon holding Mail handed over and taken back, and Route 117's
-- refusals while the PC holds Pokemon.
--
-- Mail (cases DayCareMailPc for Route 117, DayCareMailRoute34, DayCareMailRoute5): a Rattata holds Orange
-- Mail, its letter in mailbox slot 0 the way GiveMailToMonByItemId leaves it. It goes in through
-- each Day Care's own picker (the party menu at all three since #1265). The letter must move into the Day Care's mail record byte for byte, the mailbox slot
-- must free and the Rattata must hold nothing. Taken back with a paid withdrawal, it must hold the
-- Orange Mail again, linked to a mailbox slot holding the same letter, and the Day Care's mail
-- record must clear. A second Mail holder stays in the party throughout and keeps its own letter.
--
-- Refusals (case DayCareRefusalPc): Route 117's lady picks from the party menu, whose R Boxes puts
-- the PC's Pokemon on offer. Her first check counts only the party: with one Pokemon in the party
-- and one in a box she says "you have just one", as pokeemerald-expansion's script does. Her second
-- check counts the PC as well, so with two healthy party Pokemon and the boxed one the picker opens;
-- the boxed Pokemon, withdrawn through R Boxes and stored, must be taken, emptying its box slot and
-- leaving the party as it was. Then with the second party Pokemon fainted and the PC empty, the
-- healthy one must be refused ("what will you battle with?").
--
-- Every scenario checks for a crash screen, control, a walkable field, party checksums and money.
-- Setup (party, Mail, box, money, warps) is by script; every talk, answer and pick is real input.
--
-- Each case is its own file so it fits the runner's frame budget: this file plays the Route 117 Mail
-- case, and DayCareMailRoute34.lua, DayCareMailRoute5.lua and DayCareRefusalPc.lua run this driver
-- for theirs. The runner's case name (PW_CASE_NAME, or --case-name) picks the case.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/DayCareMailPc.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "DayCareMailPc"
local F = require("lib").new(S, CASE)


local HUB_GROUP = 100
local MON = S.Pokemon.size
local CONTEXT_SHUTDOWN = 2

local SPECIES_RATTATA, SPECIES_PIKACHU, SPECIES_PICHU, SPECIES_SLUGMA = 19, 25, 172, 218
local MOVE_GROWL, MOVE_THUNDER_SHOCK, MOVE_FAKE_OUT, MOVE_ELECTRO_BALL = 45, 84, 252, 486
local MOVE_TACKLE = 33
local MON_MALE, MON_FEMALE = 0x00, 0xFE
local FLAG_PENDING_DAYCARE_EGG = 0x86
local FLAG_SYS_POKEMON_GET, FLAG_SYS_B_DASH = 0x948, 0x9A8

local DAYCARE_MON = 140
local DAYCARE_STEPS = 136
local OFFSPRING = 2 * DAYCARE_MON
local MAX_EGG_STEPS, MAX_HATCH_STEPS = 3000, 1700
local PICHU_CYCLES = 10

-- ---- RAM ------------------------------------------------------------------------------------
-- R Boxes from a party picker (#1265): R opens the boxes, the cursor is steered to box 1 slot 1 by
-- reading it, A, Down, Down and A withdraw that Pokemon, B returns to the picker, and the picker's
-- cursor is steered to party slot `target`. Reading the cursors keeps a press eaten by a fade from
-- shifting the pick.
local function withdrawThroughBoxes(target, shotTag)
  F.press("R", 2)
  for _ = 1, 600 do F.idle(1); if F.taskLive(S.Task_PokeStorageMain) then break end end
  F.idle(60)
  for _ = 1, 10 do
    local area, pos = F.r8(S.sCursorArea), F.rs8(S.sCursorPosition)
    if area == 0 and pos == 0 then break end
    F.press((area ~= 0 or pos < 0) and "Right" or "Left", 2); F.idle(30)
  end
  F.press("A", 2); F.idle(40)
  F.press("Down", 2); F.idle(24); F.press("Down", 2); F.idle(24)
  F.shot(shotTag .. "_box_withdraw")
  F.press("A", 2); F.idle(120)
  for _ = 1, 4 do
    if F.taskLive(S.Task_HandleChooseMonInput) then break end
    F.press("B", 2)
    for _ = 1, 400 do F.idle(1); if F.taskLive(S.Task_HandleChooseMonInput) then F.idle(60); break end end
  end
  for _ = 1, 8 do
    local at = F.rs8(S.gPartyMenu + 9)
    if at == target then break end
    F.press(at < target and "Down" or "Up", 2); F.idle(30)
  end
  F.shot(shotTag .. "_picker_withdrawn")
end

local function key32() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) end
local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ key32()) end
local function flag(id, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + (id // 8), 1 << (id % 8)
  if on == nil then return (F.r8(a) & m) ~= 0 end
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function partyCount() return F.r8(S.gPartiesCount) end
local function slot(i) return S.gParties + i * MON end
local function daycare() return F.sb1() + S.SaveBlock1.daycare end
local function dcMon(i) return daycare() + i * DAYCARE_MON end
local function route5Mon() return F.sb3() + S.SaveBlock3.route5DayCareMon end
local function offspring() return F.r32(daycare() + OFFSPRING) end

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
local function checksumOk(a)
  local w = words(a)
  local sum = 0
  for i = 0, 11 do sum = sum + (w[i] & 0xFFFF) + (w[i] >> 16) end
  return (sum & 0xFFFF) == F.r16(a + 28)
end
-- A BoxPokemon at a: species, moves, Egg bit, friendship (Egg cycles), met location.
local function boxInfo(a)
  local pid = F.r32(a)
  if pid == 0 and F.r32(a + 4) == 0 then return { species = 0, moves = {}, empty = true } end
  local w, o = words(a)
  local mv = {}
  mv[1] = w[o[1]] & 0x7FF
  mv[2] = (w[o[1]] >> 16) & 0x7FF
  mv[3] = w[o[1] + 1] & 0x7FF
  mv[4] = (w[o[1] + 1] >> 16) & 0x7FF
  return {
    pid = pid,
    species = w[o[0]] & 0x7FF,
    exp = w[o[0] + 1] & 0x1FFFFF,
    friendship = (w[o[0] + 2] >> 8) & 0xFF,
    moves = mv,
    metLocation = (w[o[3]] >> 8) & 0xFF,
    metLevel = (w[o[3]] >> 16) & 0x7F,
    egg = (F.r8(a + 19) & 0x04) ~= 0,
    sum = checksumOk(a),
  }
end
local function knows(info, move)
  for _, m in ipairs(info.moves or {}) do if m == move then return true end end
  return false
end
local function fmt(info, a)
  if info.empty then return "empty" end
  local lv = a and string.format(" lv=%d", F.r8(a + S.Pokemon.level)) or ""
  return string.format("sp=%d%s egg=%s cyc=%d met=0x%02X mv=%d,%d,%d,%d exp=%d sum=%s", info.species, lv,
    tostring(info.egg), info.friendship, info.metLocation, info.moves[1], info.moves[2], info.moves[3],
    info.moves[4], info.exp, info.sum and "ok" or "BAD")
end
local function partyDump(tag)
  for i = 0, partyCount() - 1 do F.L(string.format("  %s party[%d] %s", tag, i, fmt(boxInfo(slot(i)), slot(i)))) end
end
local function partyValid()
  for i = 0, partyCount() - 1 do if not boxInfo(slot(i)).sum then return false end end
  return true
end
local function findInParty(pred)
  for i = 0, partyCount() - 1 do local m = boxInfo(slot(i)); if pred(m) then return i, m end end
  return nil
end

local function findTask(fn)
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & ~1) == (fn & ~1) then return a end
  end
  return nil
end
local function scriptLive()
  local p = F.r32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr)
  return F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_SHUTDOWN and p >= 0x08000000 and p < 0x0A000000
end
local function fieldFree() return F.ow() and not scriptLive() and F.r8(S.sLockFieldControls) == 0 end
local function yesNoUp() return findTask(S.Task_HandleYesNoInput) ~= nil end
local function levelMenuUp() return findTask(S.Task_HandleDaycareLevelMenuInput) ~= nil end

-- ---- scripts ----------------------------------------------------------------------------------
local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes, frames)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
  for _ = 1, 300 do F.idle(2); if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then break end end
  F.idle(frames or 6)
end
-- createmon 0, slot, species, level with gender, ability number and four moves.
local function createMon(slotId, species, level, gender, abilityNum, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = slotId
  le16(b, species); le16(b, level)
  local flags = (1 << 4) | (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20)
  if abilityNum then flags = flags | (1 << 3) end
  le32(b, flags)
  if abilityNum then le16(b, abilityNum) end
  le16(b, gender)
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function clearParty()
  for i = 0, 5 do for o = 0, MON - 4, 4 do F.w32(slot(i) + o, 0) end end
  F.w8(S.gPartiesCount, 0)
end
local function dropPartyFrom(n)
  for i = n, 5 do for o = 0, MON - 4, 4 do F.w32(slot(i) + o, 0) end end
  F.w8(S.gPartiesCount, n)
end
-- warp G N 0xFF x y; waitstate
local function warpXY(g, m, x, y, tag)
  for _ = 1, 3 do
    runScript({ 0x39, g, m, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 }, 2)
    for _ = 1, 600 do
      F.idle(2)
      local px, py = F.pos()
      if F.ow() and F.grp() == g and F.mapn() == m and px == x and py == y and fieldFree() then F.idle(30); return true end
    end
  end
  F.shot(tag .. "_warpfail")
  return false
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end

-- gStringVar4 as text.
local CH = {}
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
CH[0x00] = " "; CH[0xAB] = "!"; CH[0xAC] = "?"; CH[0xAD] = "."; CH[0xAE] = "-"; CH[0xB0] = "..."
CH[0xB4] = "'"; CH[0xB8] = ","; CH[0x1B] = "e"; CH[0xF0] = ":"; CH[0xB7] = "$"
CH[0xFE] = " "; CH[0xFA] = " "; CH[0xFB] = " "
local function text(base)
  base = base or S.gStringVar4
  local s, i = {}, 0
  while i < 400 do
    local c = F.r8(base + i)
    if c == 0xFF then break end
    if c == 0xFC then
      local k = F.r8(base + i + 1)
      i = i + ((k == 0x04) and 4 or (k == 0x0B or k == 0x10) and 3 or (k == 0x07 or k == 0x09 or k == 0x0A or k == 0x0F or k >= 0x15) and 1 or 2)
    else
      s[#s + 1] = CH[c] or "?"
    end
    i = i + 1
  end
  return (table.concat(s):gsub("%s+", " "))
end

-- ---- driving a conversation -------------------------------------------------------------------
-- Advance the script with A, answering each Yes/No from o.answers in order ("yes"/"no"; missing is
-- B), level-menu rows by number, and handing the party picker to o.picker. Every distinct
-- gStringVar4 is collected in o.said. Returns whether control came back.
local function converse(o)
  local answers = o.answers or {}
  local used, calm, last = 0, 0, nil
  o.said = o.said or {}
  o.prompts = o.prompts or {}
  F.w8(S.gStringVar4, 0xFF)
  local function note()
    local s = text()
    if s ~= last then last = s; if #s > 0 then o.said[#o.said + 1] = s end end
  end
  for f = 1, o.budget or 6000 do
    note()
    if F.reportCrash(o.tag or "converse") then return false end
    if not F.ow() and o.picker then
      o.prompts[#o.prompts + 1] = "picker"
      o.picker()
      calm = 0
    elseif yesNoUp() then
      F.idle(10)
      used = used + 1
      if o.onPrompt then o.onPrompt(used) end
      local a = answers[used]
      o.prompts[#o.prompts + 1] = "yesno:" .. tostring(a)
      if a == "yes" then
        for _ = 1, 4 do if F.mcur() == 0 then break end F.press("Up", 2); F.idle(8) end
        F.press("A", 2)
      else
        F.press("B", 2)
      end
      for _ = 1, 120 do F.idle(1); if not yesNoUp() then break end end
      F.idle(20)
      calm = 0
    elseif levelMenuUp() then
      F.idle(12)
      used = used + 1
      if o.onPrompt then o.onPrompt(used) end
      local row = answers[used]
      o.prompts[#o.prompts + 1] = "levels:" .. tostring(row)
      if type(row) == "number" then
        for _ = 1, row do F.press("Down", 2); F.idle(12) end
        F.press("A", 2)
      else
        F.press("B", 2)
      end
      for _ = 1, 120 do F.idle(1); if not levelMenuUp() then break end end
      F.idle(20)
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
  F.shot((o.tag or "converse"):gsub("%W", "_") .. "_stuck")
  return false
end
local function saidAll(o) return table.concat(o.said or {}, " | ") end
local function saidHas(o, s) return saidAll(o):upper():find(s:upper(), 1, true) ~= nil end

-- The picker: wait for the screen, then choose the lead with A and confirm with A. The chosen
-- Pokemon is always party slot 0 (the order puts the next one to hand over in front).
local function makePicker(tag)
  return function()
    for _ = 1, 240 do F.idle(1); if not F.ow() then break end end
    F.idle(150)
    F.shot(tag .. "_picker")
    -- Every picker is the party menu with the cursor on the lead.
    F.press("A", 2); F.idle(50)
    F.shot(tag .. "_picker_menu")
    F.press("A", 2)
    for _ = 1, 600 do F.idle(2); if F.ow() then break end end
    F.idle(30)
  end
end

local function talk(o)
  F.press("A", 2)
  return converse(o)
end

-- Run and count real steps, back and forth along a row, until done() or the budget runs out.
local function pace(a, b, y, done, budget, tag)
  local steps = 0
  local x, py = F.pos()
  if py ~= y then
    if not F.leg(x, y) then F.L(string.format("  %s pace: could not reach row %d from %s", tag, y, where())) end
  end
  local dir = "Right"
  for _ = 1, budget do
    if done() then return steps, true end
    local x0, y0 = F.pos()
    local target = (dir == "Right") and b or a
    if (dir == "Right" and x0 >= b) or (dir == "Left" and x0 <= a) then
      dir = (dir == "Right") and "Left" or "Right"
    end
    local moved = false
    for _ = 1, 40 do
      joypad.set({ [dir] = true, B = true }); emu.frameadvance()
      local x1, y1 = F.pos()
      if x1 ~= x0 or y1 ~= y0 then moved = true; break end
      if not F.ow() then break end
    end
    if moved then steps = steps + 1 end
    if not F.ow() or scriptLive() then
      -- a hatch scene or other script took over; let the caller deal with it
      F.L(string.format("  %s pace: stopped after %d steps at %s (ow=%s script=%s)", tag, steps, where(), tostring(F.ow()), tostring(scriptLive())))
      return steps, done()
    end
    if not moved then
      dir = (dir == "Right") and "Left" or "Right"
      if F.reportCrash(tag) then return steps, false end
    end
  end
  return steps, done()
end

-- ---- checks shared by scenarios ----------------------------------------------------------------
local function walkable(tag)
  local x0, y0 = F.pos()
  local ok = F.step("Right") or F.step("Left") or F.step("Up") or F.step("Down")
  F.check(tag .. ": the field is walkable afterwards", ok and fieldFree(), where())
  return ok
end

-- ---- regions ------------------------------------------------------------------------------------
-- inside: the Day Care room (group, num), the tile in front of the lady and the way to face her, a
-- pacing row; outside: the map with the Day-Care Man, the tile to talk to him from before and after
-- an Egg, and the facing; exit: the arrival tile on the outside map after leaving the room.
local REGIONS = {
  route117 = {
    tag = "route117", place = "ROUTE 117", inside = { 22, 0 }, lady = { 2, 3, "Up" }, paceRow = { 1, 9, 4 },
    outside = { 0, 32 }, manId = 3, man = { 47, 5, "Up" }, eggMan = { 47, 6 }, eggTalk = { 47, 7, "Up" },
    mapsec = 32,
  },
  fourisland = {
    tag = "fourisland", place = "FOUR ISLAND", inside = { 67, 0 }, lady = { 2, 3, "Up" }, paceRow = { 1, 11, 6 },
    outside = { 37, 15 }, manId = 1, man = { 16, 14, "Up" }, eggMan = { 16, 14 }, eggTalk = { 16, 15, "Up" },
    mapsec = 146,
  },
  route34 = {
    tag = "route34", place = "ROUTE 34", inside = { 81, 5 }, lady = { 3, 7, "Down" }, paceRow = { 1, 13, 3 },
    outside = { 80, 2 }, manId = 12, man = { 30, 34, "Right" }, eggMan = { 30, 34 }, eggTalk = { 29, 34, "Right" },
    mapsec = 224,
  },
}

local function objAt(localId)
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) == 1 and F.r8(o + S.ObjectEvent.localId) == localId then
      return F.rs16(o + 0x10) - 7, F.rs16(o + 0x12) - 7
    end
  end
  return nil
end


local function goInside(r, tag)
  if not warpXY(r.inside[1], r.inside[2], r.lady[1], r.lady[2], tag .. "_inside") then return false end
  F.face(r.lady[3]); F.idle(10)
  return true
end
local function goOutside(r, talkTile, tag)
  if not warpXY(r.outside[1], r.outside[2], talkTile[1], talkTile[2], tag .. "_outside") then return false end
  F.face(talkTile[3]); F.idle(10)
  return true
end

-- ---- Mail -------------------------------------------------------------------------------------------
local SPECIES_ZUBAT, SPECIES_GEODUDE = 41, 74
local ITEM_ORANGE_MAIL, ITEM_HARBOR_MAIL = 199, 200
local MAIL_SIZE, MON_MAIL, MAIL_NONE = 36, 85, 0xFF
local MAIL_COUNT = 16
local DC_MAIL = 80   -- DaycareMon: BoxPokemon (80) then DaycareMail, whose Mail comes first

local function mailAt(i) return F.sb1() + S.SaveBlock1.mail + i * MAIL_SIZE end
local function bytes(base, size)
  local t = {}
  for i = 0, size - 1 do t[#t + 1] = string.char(F.r8(base + i)) end
  return table.concat(t)
end
local function putBytes(base, value) for i = 1, #value do F.w8(base + i - 1, value:byte(i)) end end
local function letter(seed, species, item)
  local w = {}
  for i = 0, 8 do w[#w + 1] = string.char((seed + i) & 255, (seed >> 8) & 255) end
  return table.concat(w) .. "PLAYER\255\255\0\0\0\0" .. string.char(species & 255, species >> 8, item & 255, item >> 8, 0, 0)
end
local function writeWords(a, w)
  local key = F.r32(a) ~ F.r32(a + 4)
  local sum = 0
  for i = 0, 11 do
    sum = (sum + (w[i] & 0xFFFF) + (w[i] >> 16)) & 0xFFFF
    F.w32(a + 32 + i * 4, w[i] ~ key)
  end
  F.w16(a + 28, sum)
end
local function heldItem(a) local w, o = words(a); return (w[o[0]] >> 16) & 0x3FF end
local function setHeldItem(a, item)
  local w, o = words(a)
  w[o[0]] = (w[o[0]] & ~(0x3FF << 16)) | (item << 16)
  writeWords(a, w)
end
local function giveMail(i, mailSlot, item, text)
  putBytes(mailAt(mailSlot), text)
  setHeldItem(slot(i), item)
  F.w8(slot(i) + MON_MAIL, mailSlot)
end
local function clearMailbox() for i = 0, MAIL_COUNT - 1 do for b = 0, MAIL_SIZE - 1, 4 do F.w32(mailAt(i) + b, 0) end end end
local function mailItem(i) return F.r16(mailAt(i) + 32) end
local function usedMailSlots()
  local t = {}
  for i = 0, MAIL_COUNT - 1 do if mailItem(i) ~= 0 then t[#t + 1] = i end end
  return table.concat(t, ",")
end

local DC = {
  route117 = { region = REGIONS.route117, dc = function() return dcMon(0) end, picker = function(tag) return makePicker(tag) end },
  route34 = { region = REGIONS.route34, dc = function() return dcMon(0) end, picker = function(tag) return makePicker(tag) end },
  route5 = { region = { tag = "route5", inside = { 51, 0 }, lady = { 4, 5, "Up" } }, dc = route5Mon, picker = function(tag) return makePicker(tag) end, single = true },
}

local function mailCase(name)
  local d = DC[name]
  local r, tag = d.region, name .. "_mail"
  clearParty(); clearMailbox()
  createMon(0, SPECIES_RATTATA, 5, MON_MALE, nil, { MOVE_TACKLE })
  createMon(1, SPECIES_ZUBAT, 12, MON_MALE, nil, { MOVE_TACKLE })
  createMon(2, SPECIES_GEODUDE, 13, MON_MALE, nil, { MOVE_TACKLE })
  local textA = letter(0x2468, SPECIES_RATTATA, ITEM_ORANGE_MAIL)
  local textB = letter(0x1357, SPECIES_ZUBAT, ITEM_HARBOR_MAIL)
  giveMail(0, 0, ITEM_ORANGE_MAIL, textA)
  giveMail(1, 1, ITEM_HARBOR_MAIL, textB)
  local pid, zubatPid = F.r32(slot(0)), F.r32(slot(1))
  F.check(tag .. ": setup: two Mail holders that decrypt", partyValid() and heldItem(slot(0)) == ITEM_ORANGE_MAIL
    and heldItem(slot(1)) == ITEM_HARBOR_MAIL, usedMailSlots())
  setMoney(100000)

  if not warpXY(r.inside[1], r.inside[2], r.lady[1], r.lady[2], tag .. "_inside") then return end
  F.face(r.lady[3]); F.idle(10)
  local dep = { tag = tag .. " deposit", answers = d.single and { "yes" } or { "yes", "no" }, picker = d.picker(tag .. "_dep") }
  local back = talk(dep)
  F.L("  " .. tag .. " deposit said: " .. saidAll(dep))
  local dc = d.dc()
  local zi = findInParty(function(m) return m.pid == zubatPid end)
  F.L(string.format("  %s after deposit: dc=%08X mailItem=%d mailbox=[%s] party=%d", tag, F.r32(dc), F.r16(dc + DC_MAIL + 32), usedMailSlots(), partyCount()))
  F.check(tag .. ": the Rattata is in the Day Care", back and F.r32(dc) == pid and partyCount() == 2, string.format("dc=%08X party=%d", F.r32(dc), partyCount()))
  F.check(tag .. ": its letter moved into the Day Care's mail record byte for byte", bytes(dc + DC_MAIL, MAIL_SIZE) == textA)
  F.check(tag .. ": mailbox slot 0 is free and slot 1 still holds the Zubat's letter",
    mailItem(0) == 0 and bytes(mailAt(1), MAIL_SIZE) == textB, "mailbox=[" .. usedMailSlots() .. "]")
  F.check(tag .. ": the Rattata in care holds no item", heldItem(dc) == 0, "held=" .. heldItem(dc))
  F.check(tag .. ": the Zubat still holds its Mail, linked to slot 1", zi ~= nil and heldItem(slot(zi)) == ITEM_HARBOR_MAIL
    and F.r8(slot(zi) + MON_MAIL) == 1)
  F.check(tag .. ": control after the deposit", fieldFree(), where())

  local steps = pace(r.paceRow and r.paceRow[1] or 1, r.paceRow and r.paceRow[2] or 10, r.paceRow and r.paceRow[3] or 6, function() return false end, 120, tag)
  if not warpXY(r.inside[1], r.inside[2], r.lady[1], r.lady[2], tag .. "_back") then return end
  F.face(r.lady[3]); F.idle(10)
  -- Two-slot ladies ask "raise one more?" (no), then "take it back?" (yes) and the fee (yes).
  local wd = { tag = tag .. " withdraw", answers = d.single and { "yes" } or { "no", "yes", "yes" } }
  local before = F.money()
  back = talk(wd)
  -- The trip back can relocate the save block. Look up the active
  -- Day Care again before checking that the paid withdrawal cleared it.
  dc = d.dc()
  F.shot(tag .. "_withdrawn")
  F.L("  " .. tag .. " withdraw said: " .. saidAll(wd) .. string.format(" paid=%d after %d steps", before - F.money(), steps))
  local ri, rm = findInParty(function(m) return m.pid == pid end)
  zi = findInParty(function(m) return m.pid == zubatPid end)
  local idx = ri and F.r8(slot(ri) + MON_MAIL) or MAIL_NONE
  F.L(string.format("  %s after withdraw: rattata slot=%s held=%s mailIdx=%d mailbox=[%s] dcMail=%d", tag, tostring(ri),
    ri and heldItem(slot(ri)) or -1, idx, usedMailSlots(), F.r16(dc + DC_MAIL + 32)))
  F.check(tag .. ": the Rattata came back for a fee", back and ri ~= nil and before > F.money(), saidAll(wd))
  F.check(tag .. ": it holds the Orange Mail again", ri ~= nil and heldItem(slot(ri)) == ITEM_ORANGE_MAIL)
  F.check(tag .. ": its mail index names a party mailbox slot holding the same letter",
    idx < 6 and bytes(mailAt(idx), MAIL_SIZE) == textA, "index=" .. idx .. " mailbox=[" .. usedMailSlots() .. "]")
  F.check(tag .. ": the Zubat's letter is untouched and still its own", zi ~= nil and F.r8(slot(zi) + MON_MAIL) == 1
    and bytes(mailAt(1), MAIL_SIZE) == textB and idx ~= 1)
  F.check(tag .. ": the Day Care's mail record and slot are clear", F.r16(dc + DC_MAIL + 32) == 0 and F.r32(dc) == 0)
  F.check(tag .. ": exactly two letters remain", usedMailSlots() == (idx < 1 and "0,1" or ("1," .. idx)), usedMailSlots())
  F.check(tag .. ": every party Pokemon decrypts", partyValid())
  F.check(tag .. ": control after the withdrawal", fieldFree(), where())
  walkable(tag)
end

-- ---- Route 117 refusals with Pokemon in the PC ---------------------------------------------------
local function storageBase() return F.r32(S.gPokemonStoragePtr) end
local function boxSlot(i) return storageBase() + 4 + i * 80 end
local function boxPid(i) return F.r32(boxSlot(i)) end

local function refusalCase()
  local r, tag = REGIONS.route117, "refusal"
  clearParty()
  createMon(0, SPECIES_PIKACHU, 10, MON_FEMALE, nil, { MOVE_THUNDER_SHOCK })
  F.w8(storageBase(), 0)
  for o = 0, 76, 4 do F.w32(boxSlot(0) + o, F.r32(slot(0) + o)) end
  local boxedPid = boxPid(0)
  clearParty()
  createMon(0, SPECIES_RATTATA, 5, MON_MALE, nil, { MOVE_TACKLE })
  local rPid = F.r32(slot(0))
  setMoney(5000)
  F.check(tag .. ": setup: one party Pokemon and a boxed Pikachu", partyCount() == 1 and boxInfo(boxSlot(0)).sum
    and boxInfo(boxSlot(0)).species == SPECIES_PIKACHU, fmt(boxInfo(boxSlot(0))))

  if not goInside(r, tag) then return end
  local one = { tag = tag .. " one", answers = { "yes" } }
  local back = talk(one)
  F.L("  " .. tag .. " one said: " .. saidAll(one))
  F.check(tag .. ": one party Pokemon: she says you have just one", back and saidHas(one, "just one"), saidAll(one))
  F.check(tag .. ": nothing moved", F.r32(dcMon(0)) == 0 and boxPid(0) == boxedPid and partyCount() == 1 and F.r32(slot(0)) == rPid)

  -- Two healthy party Pokemon: her second check counts the PC too (three alive), so the picker
  -- opens; R Boxes, Withdraw and B bring the boxed Pikachu in as party slot 2, Store hands it
  -- over, and the party is left as it was.
  createMon(1, SPECIES_SLUGMA, 20, MON_MALE, 1, { MOVE_TACKLE })
  local sPid = F.r32(slot(1))
  local function boxPicker()
    for _ = 1, 240 do F.idle(1); if not F.ow() then break end end
    F.idle(150)
    F.shot(tag .. "_box_picker")
    withdrawThroughBoxes(2, tag)
    F.press("A", 2); F.idle(50)
    F.shot(tag .. "_box_picker_menu")
    F.press("A", 2)
    for _ = 1, 600 do F.idle(2); if F.ow() then break end end
    F.idle(30)
    if not F.ow() then for _ = 1, 6 do F.press("B", 2); F.idle(40) end end
  end
  F.face(r.lady[3])
  local boxed = { tag = tag .. " boxed", answers = { "yes", "no" }, picker = boxPicker }
  back = talk(boxed)
  F.L("  " .. tag .. " boxed said: " .. saidAll(boxed))
  F.check(tag .. ": the boxed Pikachu is taken into care", back and F.r32(dcMon(0)) == boxedPid and saidHas(boxed, "raise your PIKACHU"),
    string.format("dc0=%08X | %s", F.r32(dcMon(0)), saidAll(boxed)))
  F.check(tag .. ": its box slot is empty and the party is as it was", boxPid(0) == 0 and partyCount() == 2
    and F.r32(slot(0)) == rPid and F.r32(slot(1)) == sPid, string.format("box=%08X party=%d", boxPid(0), partyCount()))

  -- The Slugma faints and the PC is empty: the healthy Rattata is the last one able to battle.
  F.w16(slot(1) + S.Pokemon.hp, 0)
  F.face(r.lady[3])
  local lead = { tag = tag .. " lead", answers = { "yes", "yes" }, picker = makePicker(tag .. "_lead") }
  back = talk(lead)
  F.L("  " .. tag .. " lead said: " .. saidAll(lead))
  F.check(tag .. ": the last healthy Pokemon is refused", back and saidHas(lead, "battle with"), saidAll(lead))
  F.check(tag .. ": nothing else moved", F.r32(dcMon(0)) == boxedPid and F.r32(dcMon(1)) == 0 and partyCount() == 2)
  F.check(tag .. ": the Day Care Pikachu decrypts", boxInfo(dcMon(0)).sum)
  F.check(tag .. ": money untouched", F.money() == 5000, "money=" .. F.money())
  F.check(tag .. ": control afterwards", fieldFree(), where())
  walkable(tag)
end

-- ---- main ---------------------------------------------------------------------------------------
if not F.boot(HUB_GROUP) then F.finish() return end
flag(FLAG_SYS_POKEMON_GET, true)
flag(FLAG_SYS_B_DASH, true)
instantText()
local c = CASE:lower()
local ran = false
if c == "daycaremailpc" then c = "daycaremailroute117" end
for _, name in ipairs({ "route117", "route34", "route5" }) do
  if c:find("mail" .. name, 1, true) then F.L("== mail " .. name); mailCase(name); ran = true end
end
if c:find("refusal", 1, true) then F.L("== refusal"); refusalCase(); ran = true end
F.check("a scenario ran", ran, CASE)
F.L(string.format("  frames used: %d", emu.framecount()))
F.finish()

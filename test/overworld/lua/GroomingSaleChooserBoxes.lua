-- Issue #1265, completed: the last service NPCs on the plain party menu open the services' party
-- chooser with R Boxes (`special ChoosePartyMonForService`, `PARTY_MENU_TYPE_SERVICE`), as the
-- relearners, deleters, Name Raters, tutors and Day Cares do since #1265 and the in-game traders
-- since #1318: the Goldenrod Underground haircut brothers (older by day, younger by night), DAISY's
-- grooming in Pallet Town, and the Lake of Rage fisherman who buys Magikarp. Each acts on a party
-- slot, so a boxed Pokemon is withdrawn first and served from the party slot it lands in.
--
-- With real input at each service: its chooser must be the party menu with the service's type and
-- action, its cue the Route 34 Day Care's pixel for pixel; R opens the boxes, Withdraw brings box 1
-- slot 0 to party slot 1, B returns to the same chooser with the cue redrawn, and the withdrawn
-- Pokemon is picked and served: the brothers and DAISY raise its friendship (and the brothers take
-- 500 or 300 and set their daily flag), the fisherman buys it for 2,000 and it leaves the save.
-- Party slot 0 and the other boxed Pokemon must be unchanged byte for byte, box 1 slot 0 empty, and
-- every party and box checksum valid.
--
-- Branches: an Egg refused (older brother, DAISY), a fainted Pokemon groomed (older brother), a
-- one-Pokemon party groomed (DAISY) and refused by the fisherman before his chooser, B out of the
-- boxes then B at the chooser (younger brother), a full party whose Withdraw is refused (DAISY), a
-- boxed Pokemon that is not a Magikarp withdrawn and refused by the fisherman (it stays in the
-- party, unchanged), and a party Magikarp holding Orange Mail sold, its letter leaving the save.
--
-- Setup is debug only (party, boxes, Mail, flags, vars, region, clock, warps). Text is Instant.
-- `PW_GCB_ONLY=<substring>` runs matching scenarios only.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/GroomingSaleChooserBoxes.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "GroomingSaleChooserBoxes")

local ONLY = os.getenv("PW_GCB_ONLY")
local CONTEXT_SHUTDOWN = 2
local PARTY_SIZE, MON, BOXMON = 6, S.Pokemon.size, S.BoxPokemon.size
local BOXES, PER_BOX = 14, 30
local SPECIES_MAGIKARP, SPECIES_WOBBUFFET, SPECIES_PIKACHU = 129, 202, 25
local REGION_KANTO, REGION_JOHTO = 1, 2
local TYPE_SERVICE, ACT_CHOOSE_AND_CLOSE = 14, 11
local ITEM_ORANGE_MAIL, MAIL_SIZE, MAIL_COUNT, MON_MAIL = 199, 36, 16, 85
local LEVEL = 23
local FLAG_SYS_GAME_CLEAR = 0x94C
local FLAG_DAILY_HAIRCUT1, FLAG_DAILY_HAIRCUT2 = 0x60C2, 0x60C3
local VAR_MASSAGE_COOLDOWN, VAR_RIVALS_HOUSE_SCENE = 0xA000, 0xA031
local VAR_MAHOGANY_TOWN_STATE, VAR_LAKE_OF_RAGE_FISHERMAN = 0xA091, 0xA0B0
local LOCALID_DAISY = 1
local MAGIKARP_PRICE = 2000
local WALLET = 10000

-- ---- memory ---------------------------------------------------------------------------------
local function slot(i) return S.gParties + i * MON end
local function storage() return F.r32(S.gPokemonStoragePtr) end
local function boxAddr(i) return storage() + 4 + i * BOXMON end
local function partyCount() return F.r8(S.gPartiesCount) end
local function mailAt(i) return F.sb1() + S.SaveBlock1.mail + i * MAIL_SIZE end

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
local function writeWords(a, w)
  local key = F.r32(a) ~ F.r32(a + 4)
  local sum = 0
  for i = 0, 11 do
    sum = (sum + (w[i] & 0xFFFF) + (w[i] >> 16)) & 0xFFFF
    F.w32(a + 32 + i * 4, w[i] ~ key)
  end
  F.w16(a + 28, sum)
end
local function checksumOk(a)
  local w = words(a)
  local sum = 0
  for i = 0, 11 do sum = sum + (w[i] & 0xFFFF) + (w[i] >> 16) end
  return (sum & 0xFFFF) == F.r16(a + 28)
end
local function present(a) return (F.r8(a + 19) & 0x02) ~= 0 end
local function info(a)
  local w, o = words(a)
  return {
    present = present(a), egg = (F.r8(a + 19) & 0x04) ~= 0, pid = F.r32(a),
    species = w[o[0]] & 0x7FF, heldItem = (w[o[0]] >> 16) & 0x3FF,
    metLocation = (w[o[3]] >> 8) & 0xFF,
    level = F.r8(a + S.Pokemon.level), hp = F.r16(a + S.Pokemon.hp), maxHP = F.r16(a + S.Pokemon.maxHP),
    mail = F.r8(a + MON_MAIL), sum = checksumOk(a),
  }
end
local function describe(m)
  return string.format("%08X sp=%d egg=%s lv=%d hp=%d/%d met=0x%02X item=%d mail=%d sum=%s", m.pid, m.species,
    tostring(m.egg), m.level, m.hp, m.maxHP, m.metLocation, m.heldItem, m.mail, m.sum and "ok" or "BAD")
end
local function blob(a, n)
  local t = {}
  for o = 0, n - 4, 4 do t[#t + 1] = string.format("%08X", F.r32(a + o)) end
  return table.concat(t)
end

-- Every personality the player owns, party and all 14 boxes.
local function census()
  local c, n = {}, 0
  for i = 0, PARTY_SIZE - 1 do
    if present(slot(i)) then c[F.r32(slot(i))] = true; n = n + 1 end
  end
  for i = 0, BOXES * PER_BOX - 1 do
    if present(boxAddr(i)) then c[F.r32(boxAddr(i))] = true; n = n + 1 end
  end
  return c, n
end
-- Every occupied party slot and box slot must decrypt with a valid checksum.
local function allChecksums()
  local bad = {}
  for i = 0, partyCount() - 1 do if not checksumOk(slot(i)) then bad[#bad + 1] = "party" .. i end end
  for i = 0, BOXES * PER_BOX - 1 do
    if present(boxAddr(i)) and not checksumOk(boxAddr(i)) then bad[#bad + 1] = "box" .. i end
  end
  return table.concat(bad, ",")
end

-- Gen 3 text to ASCII, enough for the services' lines.
local CH = {}
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
CH[0x00] = " "; CH[0xAB] = "!"; CH[0xAC] = "?"; CH[0xAD] = "."; CH[0xAE] = "-"; CH[0xB4] = "'"; CH[0xB8] = ","
CH[0x1B] = "e"; CH[0xFE] = " "; CH[0xFA] = " "; CH[0xFB] = " "
local function decode(base, max)
  local s, i = {}, 0
  while i < (max or 400) do
    local c = F.r8(base + i)
    if c == 0xFF then break end
    if c == 0xFC then
      local k = F.r8(base + i + 1)
      i = i + ((k == 0x04) and 4 or (k == 0x0B or k == 0x10) and 3
        or (k == 0x07 or k == 0x09 or k == 0x0A or k == 0x0F or k >= 0x15) and 1 or 2)
    else
      s[#s + 1] = CH[c] or "?"
    end
    i = i + 1
  end
  return (table.concat(s):gsub("%s+", " "))
end

-- ---- setup scripts --------------------------------------------------------------------------
local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function scriptLive()
  local p = F.r32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr)
  return F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_SHUTDOWN and p >= 0x08000000 and p < 0x0A000000
end
local function fieldFree() return F.ow() and not scriptLive() and F.r8(S.sLockFieldControls) == 0 end
local function runScript(bytes, frames)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
  for _ = 1, 400 do F.idle(2); if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then break end end
  F.idle(frames or 6)
end
local function createMon(slotId, species)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = slotId
  le16(b, species); le16(b, LEVEL)
  le32(b, 0)
  b[#b + 1] = 0x02
  runScript(b)
end
local function giveEgg(species) runScript({ 0x7A, species & 0xFF, species >> 8, 0x02 }); F.idle(20) end
local function clearParty()
  for i = 0, PARTY_SIZE - 1 do for o = 0, MON - 4, 4 do F.w32(slot(i) + o, 0) end end
  F.w8(S.gPartiesCount, 0)
end
local function clearBoxes()
  F.w8(storage(), 0)   -- the current box is box 1
  for i = 0, BOXES * PER_BOX - 1 do for o = 0, BOXMON - 4, 4 do F.w32(boxAddr(i) + o, 0) end end
end
-- Party slots built with createmon, in order; `boxed` of them moved to box 1 slots 0, 1, ...
local function build(partyList, boxList)
  clearParty(); clearBoxes()
  for i = 0, MAIL_COUNT - 1 do for o = 0, MAIL_SIZE - 4, 4 do F.w32(mailAt(i) + o, 0) end end
  local all = {}
  for _, sp in ipairs(partyList) do all[#all + 1] = sp end
  for _, sp in ipairs(boxList or {}) do all[#all + 1] = sp end
  for i, sp in ipairs(all) do createMon(i - 1, sp) end
  for k = 1, #(boxList or {}) do
    local src = slot(#partyList + k - 1)
    for o = 0, BOXMON - 4, 4 do F.w32(boxAddr(k - 1) + o, F.r32(src + o)) end
    for o = 0, MON - 4, 4 do F.w32(src + o, 0) end
  end
  F.w8(S.gPartiesCount, #partyList)
  F.idle(10)
  local ok = partyCount() == #partyList
  for i = 0, #partyList - 1 do ok = ok and present(slot(i)) and checksumOk(slot(i)) end
  for k = 1, #(boxList or {}) do ok = ok and present(boxAddr(k - 1)) and checksumOk(boxAddr(k - 1)) end
  return ok
end
local function flagAddr(id)
  if id >= 0x6000 then return F.sb3() + S.SaveBlock3.johtoFlags + ((id - 0x6000) // 8) end
  return F.sb1() + S.SaveBlock1.flags + (id // 8)
end
local function flagSet(id, on)
  local a, m = flagAddr(id), 1 << (id % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function flagGet(id) return (F.r8(flagAddr(id)) & (1 << (id % 8))) ~= 0 end
local function setRegion(r)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, r)
  F.w32(S.gCurrentRegion, r)
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function warpXY(g, m, x, y, tag)
  for _ = 1, 3 do
    runScript({ 0x39, g, m, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 }, 2)
    for _ = 1, 700 do
      F.idle(2)
      local px, py = F.pos()
      if F.ow() and F.grp() == g and F.mapn() == m and px == x and py == y and fieldFree() then
        F.idle(30); instantText(); return true
      end
    end
  end
  F.shot(tag .. "_warpfail")
  return false
end

-- ---- the chooser --------------------------------------------------------------------------------
local function findTask(fn)
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & ~1) == (fn & ~1) then return a end
  end
  return nil
end
local function yesNoUp() return findTask(S.Task_HandleYesNoInput) ~= nil end
local function pickerUp() return findTask(S.Task_HandleChooseMonInput) ~= nil end
local function storageUp() return findTask(S.Task_PokeStorageMain) ~= nil end
local function pickerType() return F.r8(S.gPartyMenu + 8) & 0xF end
local function pickerSlot() return F.rs8(S.gPartyMenu + 9) end
local function pickerAction() return F.r8(S.gPartyMenu + 11) end
local function pickerText() return string.format("type=%d action=%d slot=%d", pickerType(), pickerAction(), pickerSlot()) end
local function tap(b, n) F.press(b, 2); F.idle(n or 40) end

-- The party menu's button cue window (bg 1 at (16,18), 14x2 tiles, base block 0x1F0), as
-- ServiceChooserBoxes reads it.
local function promptPixels()
  for i = 0, 31 do
    local w = S.gWindows + i * S.Window.stride
    if F.r8(w) == 1 and F.r8(w + 1) == 16 and F.r8(w + 2) == 18 and F.r8(w + 3) == 14 and F.r8(w + 4) == 2
      and F.r16(w + 6) == 0x1F0 then
      local data = F.r32(w + 8)
      if data == 0 then return nil, 0 end
      local t, ink = {}, 0
      for o = 0, 14 * 2 * 32 - 4, 4 do
        local v = F.r32(data + o)
        t[#t + 1] = string.format("%08X", v)
        if v ~= 0 then ink = ink + 1 end
      end
      return table.concat(t), ink
    end
  end
  return nil, 0
end
local REF_CUE

local function steerParty(target)
  for _ = 1, 8 do
    if pickerSlot() == target then return true end
    tap(pickerSlot() < target and "Down" or "Up", 30)
  end
  return pickerSlot() == target
end
local function steerBox(target)
  for _ = 1, 10 do
    local area, pos = F.r8(S.sCursorArea), F.rs8(S.sCursorPosition)
    if area == 0 and pos == target then return true end
    tap((area ~= 0 or pos < target) and "Right" or "Left", 30)
  end
  return F.r8(S.sCursorArea) == 0 and F.rs8(S.sCursorPosition) == target
end
local function leaveBoxes()
  for _ = 1, 4 do
    if pickerUp() then return true end
    F.press("B", 2)
    for _ = 1, 400 do F.idle(1); if pickerUp() then F.idle(60); return true end end
  end
  return pickerUp()
end
-- Off a chooser this suite did not expect: B until the field is back.
local function escapeToField()
  for _ = 1, 40 do
    if F.ow() then return end
    F.press("B", 2); F.idle(30)
  end
end


-- ---- save state ------------------------------------------------------------------------------------
local function friendship(a) local w, o = words(a); return (w[o[0] + 2] >> 8) & 0xFF end
local function varAddr(id) return F.sb3() + S.SaveBlock3.regionVars + (id - 0xA000) * 2 end
local function var(id, value) if value ~= nil then F.w16(varAddr(id), value) end return F.r16(varAddr(id)) end
local function key32() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) end
local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ key32()) end
local function money() return F.money() end
-- The clock the Johto day/night hide flags read on each map load (MoneySinkEdges' setClock).
local function setClock(hour)
  local off = F.sb2() + S.SaveBlock2.localTimeOffset
  local h, m = F.rs8(S.gLocalTime + S.Time.hours), F.rs8(S.gLocalTime + S.Time.minutes)
  local delta = ((h * 60 + m) - hour * 60) % (24 * 60)
  local newMin = F.rs8(off + S.Time.minutes) + delta % 60
  local carry = 0
  if newMin >= 60 then newMin, carry = newMin - 60, 1 end
  F.w8(off + S.Time.minutes, newMin)
  F.w8(off + S.Time.hours, (F.rs8(off + S.Time.hours) + delta // 60 + carry) % 24)
  F.w8(S.sHoursOverride, 0)
end

-- ---- one visit ---------------------------------------------------------------------------------
-- The full-screen detour. `plan.mode`:
--   "party"  pick party slot plan.slot
--   "box"    R, withdraw box 1 slot 0, B back, pick the withdrawn Pokemon (the last party slot)
--   "bback"  R, B back, then B at the chooser
--   "full"   R, try to withdraw box 1 slot 0 with a full party, B back, then B at the chooser
local function chooser(tag, plan, res)
  return function()
    for _ = 1, 900 do if pickerUp() or storageUp() then break end; F.idle(1) end
    F.idle(60)
    local isParty = pickerUp() and not storageUp()
    res.chooser = isParty
    F.check(tag .. ": the service opens the party menu", isParty,
      string.format("picker=%s storage=%s", tostring(pickerUp()), tostring(storageUp())))
    F.shot(tag .. "_chooser")
    if not isParty then escapeToField(); return end
    F.check(tag .. ": it is the services' chooser (SERVICE, choose and close)",
      pickerType() == TYPE_SERVICE and pickerAction() == ACT_CHOOSE_AND_CLOSE, pickerText())
    local cue, ink = promptPixels()
    F.check(tag .. ": the R Boxes cue, pixel for pixel as the Day Care draws it", cue ~= nil and cue == REF_CUE, "ink=" .. ink)
    if plan.mode == "party" then
      F.check(tag .. ": the cursor reaches party slot " .. plan.slot, steerParty(plan.slot), pickerText())
      tap("A", 50)
      return
    end
    tap("R", 30)
    for _ = 1, 600 do F.idle(1); if storageUp() then break end end
    F.idle(60)
    F.check(tag .. ": R opens the boxes", storageUp(), pickerText())
    if not storageUp() then
      -- The plain party menu ignores R: leave it as a player would, with B.
      tap("B", 60); escapeToField(); return
    end
    F.shot(tag .. "_boxes")
    if plan.mode == "box" or plan.mode == "full" then
      steerBox(0); tap("A", 40); tap("Down", 24); tap("Down", 24)
      F.shot(tag .. "_withdraw")
      tap("A", 120)
      if plan.mode == "full" then F.shot(tag .. "_full_refused") end
    end
    local back = leaveBoxes()
    F.check(tag .. ": B leaves the boxes back to the same chooser",
      back and pickerType() == TYPE_SERVICE and pickerAction() == ACT_CHOOSE_AND_CLOSE, pickerText())
    if not back then escapeToField(); return end
    local cue2 = promptPixels()
    F.check(tag .. ": the cue is drawn again after the boxes", cue2 ~= nil and cue2 == REF_CUE, "")
    F.shot(tag .. "_chooser_back")
    res.backCount = partyCount()
    if plan.mode == "box" then
      steerParty(partyCount() - 1)
      tap("A", 50)
    else
      tap("B", 60)
    end
  end
end

-- Page the conversation with A, answer each Yes/No box with Yes (B after `yeses` of them), run the
-- chooser once, until the field is free. Returns every message printed and whether the field came
-- back.
local function converse(tag, screen, yeses, budget)
  local said, last, calm, usedScreen, answered = {}, nil, 0, false, 0
  local function note()
    local s = decode(S.gStringVar4, 400)
    if s ~= last then last = s; if #s > 0 then said[#said + 1] = s; F.L("  " .. tag .. " | " .. s) end end
  end
  for f = 1, budget or 9000 do
    note()
    if F.reportCrash(tag) then return said, false end
    if not F.ow() and not usedScreen then
      usedScreen = true
      screen()
      calm = 0
    elseif yesNoUp() then
      F.idle(10)
      if answered < yeses then
        answered = answered + 1
        for _ = 1, 4 do if F.mcur() == 0 then break end F.press("Up", 2); F.idle(8) end
        F.press("A", 2)
      else
        F.press("B", 2)
      end
      for _ = 1, 160 do F.idle(1); if not yesNoUp() then break end end
      F.idle(20)
      calm = 0
    elseif fieldFree() then
      calm = calm + 1
      if calm >= 40 then return said, true end
      F.idle(1)
    else
      calm = 0
      if f % 16 == 0 then F.press("A", 2) else F.idle(1) end
    end
  end
  F.shot(tag .. "_stuck")
  return said, false
end

local function objectAt(localId)
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) ~= 0 and F.r8(b + S.ObjectEvent.localId) == localId then
      return F.rs16(b + S.ObjectEvent.x) - 7, F.rs16(b + S.ObjectEvent.y) - 7
    end
  end
end
-- Press A at the NPC in front until a script takes the field.
local function startTalk()
  F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2)
  for _ = 1, 90 do F.idle(1); if not fieldFree() then return true end end
  return false
end
-- DAISY wanders: walk beside her live position and talk once next to her.
local function talkToDaisy()
  local sides = { { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 0 } }
  for attempt = 1, 16 do
    local ox, oy = objectAt(LOCALID_DAISY)
    if not ox then return false end
    local side = sides[(attempt - 1) % 4 + 1]
    F.leg(ox + side[1], oy + side[2])
    local px, py = F.pos()
    ox, oy = objectAt(LOCALID_DAISY)
    local dx, dy = ox - px, oy - py
    if math.abs(dx) + math.abs(dy) == 1 then
      F.face(dx == 1 and "Right" or dx == -1 and "Left" or dy == 1 and "Down" or "Up")
      if startTalk() then return true end
    end
  end
  return false
end

-- A service: where it is, how to talk to it, how many Yes/No boxes to accept.
local SERVICES = {
  older = { name = "the older haircut brother", region = REGION_JOHTO, grp = 84, num = 27, x = 4, y = 20, face = "Right",
            hour = 12, yeses = 1, price = 500, flag = FLAG_DAILY_HAIRCUT1 },
  younger = { name = "the younger haircut brother", region = REGION_JOHTO, grp = 84, num = 27, x = 4, y = 16, face = "Right",
              hour = 22, yeses = 1, price = 300, flag = FLAG_DAILY_HAIRCUT2 },
  daisy = { name = "DAISY", region = REGION_KANTO, grp = 38, num = 2, x = 4, y = 7, yeses = 1, daisy = true },
  fisher = { name = "the Lake of Rage fisherman", region = REGION_JOHTO, grp = 92, num = 8, x = 5, y = 5, face = "Up", yeses = 2 },
}
-- The service's own state, reset before each visit.
local function ready(s)
  setRegion(s.region)
  setMoney(WALLET)
  if s.flag then flagSet(s.flag, false) end
  if s.daisy then
    flagSet(FLAG_SYS_GAME_CLEAR, true)
    var(VAR_RIVALS_HOUSE_SCENE, 2)
    var(VAR_MASSAGE_COOLDOWN, 500)
  end
  if s == SERVICES.fisher then
    var(VAR_MAHOGANY_TOWN_STATE, 14)
    var(VAR_LAKE_OF_RAGE_FISHERMAN, 2)
  end
end
-- Johto's day/night hide flags are set on each map load from the clock, so the tunnel is entered
-- after the clock is set, from another map.
local function visit(s, tag, plan, res)
  if s.hour then
    if F.grp() == s.grp and F.mapn() == s.num then warpXY(81, 5, 3, 7, tag .. "_out") end
    setClock(s.hour)
  end
  if not F.check(tag .. ": reach " .. s.name, warpXY(s.grp, s.num, s.x, s.y, tag), where()) then return nil end
  local talking
  if s.daisy then
    talking = talkToDaisy()
  else
    F.face(s.face); F.idle(10)
    talking = startTalk() or startTalk()
  end
  F.check(tag .. ": " .. s.name .. " answers A", talking, where())
  if not talking then return nil end
  local said, ok = converse(tag, chooser(tag, plan, res), s.yeses)
  F.check(tag .. ": control returns", ok, where())
  F.check(tag .. ": no crash screen", not F.crashScreen())
  F.shot(tag .. "_after")
  return table.concat(said, " | ")
end
local function has(s, w) return s:upper():find(w:upper(), 1, true) ~= nil end
local function wanted(tag) return (not ONLY) or tag:find(ONLY, 1, true) ~= nil end

local function unchanged(before)
  local same = partyCount() == #before.party
  for i, b in ipairs(before.party) do same = same and blob(slot(i - 1), MON) == b end
  for i, b in ipairs(before.box) do same = same and blob(boxAddr(i - 1), BOXMON) == b end
  return same
end
local function snapshot(nParty, nBox)
  local t = { party = {}, box = {} }
  for i = 0, nParty - 1 do t.party[#t.party + 1] = blob(slot(i), MON) end
  for i = 0, (nBox or 0) - 1 do t.box[#t.box + 1] = blob(boxAddr(i), BOXMON) end
  return t
end

-- ---- every service, a boxed Pokemon served -------------------------------------------------------------
-- Box 1 holds the Pokemon to serve in slot 0 and a Wobbuffet in slot 1. The party is a Wobbuffet,
-- or for the fisherman, who will not open his chooser for a party of one, a Wobbuffet and a Pikachu.
local function fromBox(key)
  local s, tag = SERVICES[key], key .. "_from_box"
  if not wanted(tag) then return end
  ready(s)
  local fisher = key == "fisher"
  local served = fisher and SPECIES_MAGIKARP or SPECIES_PIKACHU
  local party = fisher and { SPECIES_WOBBUFFET, SPECIES_PIKACHU } or { SPECIES_WOBBUFFET }
  local n0 = #party
  if not F.check(tag .. ": setup (" .. n0 .. " in the party, the Pokemon to serve and a Wobbuffet in box 1)",
    build(party, { served, SPECIES_WOBBUFFET })) then return end
  local pid, love = F.r32(boxAddr(0)), friendship(boxAddr(0))
  local before = snapshot(n0)
  local b1 = blob(boxAddr(1), BOXMON)
  local res = {}
  local said = visit(s, tag, { mode = "box" }, res)
  if not said then return end
  F.check(tag .. ": the withdrawn Pokemon came back as party slot " .. n0, res.backCount == n0 + 1, tostring(res.backCount))
  local same = true
  for i, b in ipairs(before.party) do same = same and blob(slot(i - 1), MON) == b end
  F.check(tag .. ": the party's other Pokemon are untouched", same, describe(info(slot(0))))
  F.check(tag .. ": box 1 slot 0 stays empty, the boxed Wobbuffet is untouched",
    not present(boxAddr(0)) and blob(boxAddr(1), BOXMON) == b1, describe(info(boxAddr(0))))
  local bad = allChecksums()
  F.check(tag .. ": every party and box checksum is valid", bad == "", bad)
  local c, n = census()
  if fisher then
    F.check(tag .. ": the Magikarp is sold and leaves the save", c[pid] == nil and n == n0 + 1 and partyCount() == n0,
      string.format("owned=%d party=%d", n, partyCount()))
    F.check(tag .. ": he pays 2,000", money() == WALLET + MAGIKARP_PRICE, tostring(money()))
  else
    local m = info(slot(n0))
    F.L("  " .. tag .. " slot " .. n0 .. ": " .. describe(m) .. " friendship " .. love .. " -> " .. friendship(slot(n0)))
    F.check(tag .. ": the withdrawn Pokemon is the one served: it is still owned and its friendship rose",
      m.pid == pid and n == n0 + 2 and partyCount() == n0 + 1 and friendship(slot(n0)) > love, describe(m))
    if s.price then
      F.check(tag .. ": the haircut costs " .. s.price .. " and sets the day's flag",
        money() == WALLET - s.price and flagGet(s.flag), string.format("money=%d flag=%s", money(), tostring(flagGet(s.flag))))
    else
      F.check(tag .. ": DAISY's brush goes back to drying", var(VAR_MASSAGE_COOLDOWN) == 0, tostring(var(VAR_MASSAGE_COOLDOWN)))
    end
  end
end

-- ---- branches ---------------------------------------------------------------------------------------
local function eggRefused(key, refusal)
  local s, tag = SERVICES[key], key .. "_egg"
  if not wanted(tag) then return end
  ready(s)
  build({ SPECIES_WOBBUFFET })
  giveEgg(SPECIES_PIKACHU)
  if not F.check(tag .. ": setup (an Egg in party slot 1)", partyCount() == 2 and info(slot(1)).egg, describe(info(slot(1)))) then return end
  local before = snapshot(2)
  local said = visit(s, tag, { mode = "party", slot = 1 }, {})
  if said then
    F.check(tag .. ": the Egg is refused (\"" .. refusal .. "\")", has(said, refusal), said)
    F.check(tag .. ": nothing changes", unchanged(before) and money() == WALLET
      and (not s.flag or not flagGet(s.flag)) and (not s.daisy or var(VAR_MASSAGE_COOLDOWN) == 500), "")
  end
end

local function faintedGroomed(key)
  local s, tag = SERVICES[key], key .. "_fainted"
  if not wanted(tag) then return end
  ready(s)
  build({ SPECIES_WOBBUFFET, SPECIES_PIKACHU })
  F.w16(slot(1) + S.Pokemon.hp, 0)
  local love, p0 = friendship(slot(1)), blob(slot(0), MON)
  if visit(s, tag, { mode = "party", slot = 1 }, {}) then
    F.check(tag .. ": a fainted Pokemon is groomed like any other", friendship(slot(1)) > love and info(slot(1)).hp == 0
      and info(slot(1)).sum and money() == WALLET - s.price, string.format("friendship %d -> %d", love, friendship(slot(1))))
    F.check(tag .. ": party slot 0 is untouched", blob(slot(0), MON) == p0, "")
  end
end

local function oneMonGroomed(key)
  local s, tag = SERVICES[key], key .. "_one_mon"
  if not wanted(tag) then return end
  ready(s)
  build({ SPECIES_PIKACHU })
  local love = friendship(slot(0))
  if visit(s, tag, { mode = "party", slot = 0 }, {}) then
    F.check(tag .. ": the only Pokemon is groomed", partyCount() == 1 and friendship(slot(0)) > love and info(slot(0)).sum,
      string.format("friendship %d -> %d", love, friendship(slot(0))))
  end
end

local function bOutOfBoxes(key, refusal)
  local s, tag = SERVICES[key], key .. "_b_out_of_boxes"
  if not wanted(tag) then return end
  ready(s)
  build({ SPECIES_WOBBUFFET }, { SPECIES_PIKACHU })
  local before = snapshot(1, 1)
  local res = {}
  local said = visit(s, tag, { mode = "bback" }, res)
  if said then
    F.check(tag .. ": B in the boxes and B at the chooser decline (\"" .. refusal .. "\")", has(said, refusal), said)
    F.check(tag .. ": nothing moves, nothing is paid", unchanged(before) and res.backCount == 1 and money() == WALLET
      and (not s.flag or not flagGet(s.flag)), "")
  end
end

local function fullParty(key, refusal)
  local s, tag = SERVICES[key], key .. "_full_party"
  if not wanted(tag) then return end
  ready(s)
  build({ SPECIES_WOBBUFFET, SPECIES_WOBBUFFET, SPECIES_WOBBUFFET, SPECIES_WOBBUFFET, SPECIES_WOBBUFFET, SPECIES_WOBBUFFET },
    { SPECIES_PIKACHU })
  local before = snapshot(PARTY_SIZE, 1)
  local res = {}
  local said = visit(s, tag, { mode = "full" }, res)
  if said then
    F.check(tag .. ": with a full party the withdraw is refused and nothing moves", unchanged(before) and res.backCount == PARTY_SIZE, "")
    F.check(tag .. ": B at the chooser declines (\"" .. refusal .. "\")", has(said, refusal), said)
  end
end

-- The fisherman refuses a party of one before his chooser opens, as he did before.
local function fisherOneMon()
  local s, tag = SERVICES.fisher, "fisher_one_mon"
  if not wanted(tag) then return end
  ready(s)
  build({ SPECIES_MAGIKARP }, { SPECIES_MAGIKARP })
  local before = snapshot(1, 1)
  local res = {}
  local said = visit(s, tag, { mode = "party", slot = 0 }, res)
  if said then
    F.check(tag .. ": a party of one is refused before any chooser", res.chooser == nil and has(said, "last"), said)
    F.check(tag .. ": nothing moves, nothing is paid", unchanged(before) and money() == WALLET, "")
  end
end

-- A boxed Wobbuffet withdrawn and offered: not a Magikarp. It stays in the party, unchanged.
local function fisherWrongSpecies()
  local s, tag = SERVICES.fisher, "fisher_wrong_species"
  if not wanted(tag) then return end
  ready(s)
  build({ SPECIES_MAGIKARP, SPECIES_PIKACHU }, { SPECIES_WOBBUFFET })
  local before = snapshot(2)
  local b0, pid = blob(boxAddr(0), BOXMON), F.r32(boxAddr(0))
  local res = {}
  local said = visit(s, tag, { mode = "box" }, res)
  if said then
    F.check(tag .. ": the Wobbuffet is refused (\"That's not a MAGIKARP!\")", has(said, "not a MAGIKARP"), said)
    F.check(tag .. ": the party stays, the Wobbuffet stays in party slot 2 as it was boxed, nothing paid",
      blob(slot(0), MON) == before.party[1] and blob(slot(1), MON) == before.party[2] and partyCount() == 3
      and F.r32(slot(2)) == pid and blob(slot(2), BOXMON) == b0 and money() == WALLET, describe(info(slot(2))))
    local bad = allChecksums()
    F.check(tag .. ": every party and box checksum is valid", bad == "", bad)
  end
end

-- A party Magikarp holding Orange Mail is sold: its letter leaves the save with it.
local function letter(seed)
  local t = {}
  for i = 0, 8 do t[#t + 1] = (seed + i) & 0xFF; t[#t + 1] = (seed >> 8) & 0xFF end
  for _, b in ipairs({ 0xCA, 0xC6, 0xBB, 0xD3, 0xBF, 0xCC, 0xFF, 0xFF, 1, 2, 3, 4 }) do t[#t + 1] = b end
  for _, b in ipairs({ SPECIES_MAGIKARP, 0, ITEM_ORANGE_MAIL & 0xFF, ITEM_ORANGE_MAIL >> 8, 0, 0 }) do t[#t + 1] = b end
  return t
end
local function fisherMail()
  local s, tag = SERVICES.fisher, "fisher_mail"
  if not wanted(tag) then return end
  ready(s)
  build({ SPECIES_WOBBUFFET, SPECIES_MAGIKARP })
  for i, b in ipairs(letter(0x4321)) do F.w8(mailAt(0) + i - 1, b) end
  local w, o = words(slot(1))
  w[o[0]] = (w[o[0]] & ~(0x3FF << 16)) | (ITEM_ORANGE_MAIL << 16)
  writeWords(slot(1), w)
  F.w8(slot(1) + MON_MAIL, 0)
  local given, p0 = blob(mailAt(0), MAIL_SIZE), blob(slot(0), MON)
  if not F.check(tag .. ": setup (the Magikarp in slot 1 holds Orange Mail)", info(slot(1)).heldItem == ITEM_ORANGE_MAIL
    and checksumOk(slot(1)), describe(info(slot(1)))) then return end
  if visit(s, tag, { mode = "party", slot = 1 }, {}) then
    F.check(tag .. ": the Magikarp is sold", partyCount() == 1 and blob(slot(0), MON) == p0 and money() == WALLET + MAGIKARP_PRICE,
      string.format("party=%d money=%d", partyCount(), money()))
    local left = {}
    for i = 0, MAIL_COUNT - 1 do if blob(mailAt(i), MAIL_SIZE) == given then left[#left + 1] = i end end
    F.check(tag .. ": its letter left the save", #left == 0, table.concat(left, ","))
  end
end

-- The reference cue: the Route 34 Day Care's party picker, which has had R Boxes all along.
local function referenceCue()
  setRegion(REGION_JOHTO)
  -- The Johto Day Care refuses a deposit that would leave one Pokemon, so three.
  build({ SPECIES_MAGIKARP, SPECIES_WOBBUFFET, SPECIES_MAGIKARP })
  if not F.check("reference: stand before the Route 34 Day Care counter", warpXY(81, 5, 3, 7, "reference"), where()) then return false end
  F.face("Down")
  F.press("A", 2)
  for _ = 1, 3000 do
    if pickerUp() then break end
    if yesNoUp() then F.idle(10); F.press("A", 2); F.idle(30) elseif F.ow() then F.press("A", 2); F.idle(16) else F.idle(1) end
  end
  F.idle(120)
  local ink
  REF_CUE, ink = promptPixels()
  F.shot("reference_cue")
  F.check("reference: the Route 34 Day Care draws its R Boxes cue", pickerUp() and REF_CUE ~= nil and ink > 20, "ink=" .. ink)
  for _ = 1, 300 do if fieldFree() then break end F.press("B", 2); F.idle(20) end
  return REF_CUE ~= nil
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  instantText()
  if not referenceCue() then F.finish(); return end

  fromBox("fisher")
  fisherWrongSpecies()
  fisherOneMon()
  fisherMail()
  fromBox("daisy")
  eggRefused("daisy", "can't groom an EGG")
  oneMonGroomed("daisy")
  fullParty("daisy", "we'll just have tea")
  fromBox("older")
  eggRefused("older", "That's a shame")
  faintedGroomed("older")
  fromBox("younger")
  bOutOfBoxes("younger", "How disappointing")

  F.check("no crash", not F.crashScreen())
  F.L("frames used: " .. emu.framecount())
  F.finish()
end)

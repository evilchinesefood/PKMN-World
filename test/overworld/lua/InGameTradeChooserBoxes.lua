-- Issue #1318, the owner's choice B: every in-game trader in the three regions opens the party
-- menu with R Boxes, the chooser the service NPCs use since #1265 (`PARTY_MENU_TYPE_SERVICE`,
-- `special ChoosePartyMonForService`). Hoenn's and Johto's traders used to open the storage picker
-- (`chooseboxmon SELECT_PC_MON_TRADE` in the `ingame_trade` macro) and Kanto's the party menu with no
-- way to the boxes (`special ChoosePartyMon` in `EventScript_ChooseMonForInGameTrade`).
--
-- A Pokemon in the boxes is traded the way the services serve one: R opens the boxes, Withdraw
-- brings it to the party, B returns to the same chooser, and the trade then runs on that party
-- slot. The received Pokemon lands in the slot the given one was withdrawn to.
--
-- All 17 traders (the build has 17 trade scripts: 4 Hoenn, 9 Kanto, 4 Johto), each with real input:
-- the chooser is the party menu, its type and action are the service's, the cue equals the Route 34
-- Day Care's pixel for pixel, R opens the boxes, the wanted species is withdrawn from box 1 and
-- traded. Party slot 0 and the other boxed Pokemon are compared byte for byte, every slot's
-- checksum is read, and the census must show one Pokemon out and one in.
--
-- The four Mail trades (Fortree, Pacifidlog, the Frontier, Cerulean) must bring their Mail into the
-- party.
--
-- Then, on both script shapes (Rustboro for the macro, Route 2 for Kanto's wrapper; Fortree and
-- Cerulean for the Mail): a middle party slot, a fainted Pokemon, a one-Pokemon party, the wrong
-- species, an Egg of the wanted species, B out of the boxes then B at the chooser, a full party
-- whose withdraw is refused, and Mail on the given Pokemon (its letter must leave the save).
--
-- Setup is debug only (party, boxes, flags, Mail, region, warps). Text is Instant.
-- `PW_TCB_ONLY=<substring>` runs matching scenarios only.

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "InGameTradeChooserBoxes")

local ONLY = os.getenv("PW_TCB_ONLY")
local CONTEXT_SHUTDOWN = 2
local PARTY_SIZE, MON, BOXMON = 6, S.Pokemon.size, S.BoxPokemon.size
local BOXES, PER_BOX = 14, 30
local METLOC_IN_GAME_TRADE = 0xFE
local SPECIES_MAGIKARP, SPECIES_WOBBUFFET = 129, 202
local REGION_KANTO, REGION_JOHTO, REGION_HOENN = 1, 2, 3
local TYPE_SERVICE, ACT_CHOOSE_AND_CLOSE = 14, 11
local ITEM_ORANGE_MAIL, MAIL_SIZE, MAIL_COUNT, MON_MAIL = 199, 36, 16, 85
local LEVEL = 23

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

-- Gen 3 text to ASCII, enough for the traders' lines.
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
-- Off a chooser this suite did not expect (the old storage picker): B until the field is back.
local function escapeToField()
  for _ = 1, 40 do
    if F.ow() then return end
    F.press("B", 2); F.idle(30)
  end
end

-- The full-screen detour of one trade. `plan.mode`:
--   "party"  pick party slot plan.slot
--   "box"    R, withdraw box 1 slot 0, B back, pick the withdrawn Pokemon (the last party slot)
--   "bback"  R, B back, then B at the chooser
--   "full"   R, try to withdraw box 1 slot 0 with a full party, B back, then B at the chooser
-- `res` gets the chooser's verdict and the party count on the way back from the boxes.
local function chooser(tag, plan, res)
  return function()
    for _ = 1, 900 do if pickerUp() or storageUp() then break end; F.idle(1) end
    F.idle(60)
    local isParty = pickerUp() and not storageUp()
    res.party = isParty
    F.check(tag .. ": the trader opens the party menu, not the storage boxes", isParty,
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
    if not storageUp() then tap("B", 60); escapeToField(); return end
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

-- Talk to the trader, YES to the offer, run the chooser, and page every line until the field is
-- free again. Returns every message printed, or nil if the trader was not reached.
local function converse(tag, screen, budget)
  local said, last, calm, usedScreen, answered = {}, nil, 0, false, false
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
      if not answered then
        answered = true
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
local function faceNeighbour(tag)
  for _ = 1, 300 do
    local px, py = F.pos()
    for i = 0, 15 do
      local b = S.gObjectEvents + i * S.ObjectEvent.stride
      if (F.r8(b) & 1) == 1 and F.r8(b + S.ObjectEvent.localId) ~= 254 then
        local ox, oy = F.rs16(b + S.ObjectEvent.x) - 7, F.rs16(b + S.ObjectEvent.y) - 7
        if ox == px and oy == py - 1 then F.face("Up"); return true end
        if ox == px and oy == py + 1 then F.face("Down"); return true end
        if ox == px - 1 and oy == py then F.face("Left"); return true end
        if ox == px + 1 and oy == py then F.face("Right"); return true end
      end
    end
    F.idle(4)
  end
  F.L("  " .. tag .. ": nobody came to stand next to the player")
  F.face("Up")
  return false
end
local function visit(t, tag, plan, res)
  if not F.check(tag .. ": reach the trader", warpXY(t.grp, t.num, t.x, t.y, tag), where()) then return nil end
  faceNeighbour(tag)
  F.idle(10)
  F.w8(S.gStringVar4, 0xFF)
  local talking = false
  for _ = 1, 6 do
    F.press("A", 2)
    for _ = 1, 90 do F.idle(1); if not fieldFree() then talking = true; break end end
    if talking then break end
    faceNeighbour(tag)
  end
  F.check(tag .. ": the trader answers A", talking, where())
  local said, ok = converse(tag, chooser(tag, plan, res))
  F.check(tag .. ": control returns", ok, where())
  F.check(tag .. ": no crash screen", not F.crashScreen())
  F.shot(tag .. "_after")
  return table.concat(said, " | ")
end
local function has(s, w) return s:upper():find(w:upper(), 1, true) ~= nil end

-- ---- the traders ------------------------------------------------------------------------------
-- grp/num from data/maps/map_groups.json, x,y the tile below the trader (IngameTradeRegionsStress's
-- table), then the trade's own flag and its `sIngameTrades` species.
local TRADES = {
  { tag = "rustboro",      region = REGION_HOENN, grp = 11, num = 10, x = 6,  y = 5,  flag = 0x099,  want = 280, give = 273, askOf = "RALTS" },
  { tag = "fortree",       region = REGION_HOENN, grp = 12, num = 0,  x = 1,  y = 4,  flag = 0x09B,  want = 313, give = 311, askOf = "VOLBEAT", item = 203 },
  { tag = "pacifidlog",    region = REGION_HOENN, grp = 7,  num = 4,  x = 4,  y = 3,  flag = 0x09A,  want = 371, give = 116, askOf = "BAGON", item = 204 },
  { tag = "frontier",      region = REGION_HOENN, grp = 26, num = 48, x = 2,  y = 5,  flag = 0x09C,  want = 300, give = 52,  askOf = "SKITTY", item = 210 },
  { tag = "route2",        region = REGION_KANTO, grp = 49, num = 1,  x = 7,  y = 3,  flag = 0xC88,  want = 63,  give = 122, askOf = "ABRA" },
  { tag = "cerulean",      region = REGION_KANTO, grp = 41, num = 2,  x = 2,  y = 3,  flag = 0xC8A,  want = 61,  give = 124, askOf = "POLIWHIRL", item = 209 },
  { tag = "underground",   region = REGION_KANTO, grp = 35, num = 30, x = 5,  y = 7,  flag = 0xC8B,  want = 32,  give = 29,  askOf = "NIDORAN" },
  { tag = "vermilion",     region = REGION_KANTO, grp = 43, num = 4,  x = 4,  y = 5,  flag = 0xC8D,  want = 21,  give = 83,  askOf = "SPEAROW" },
  { tag = "route11",       region = REGION_KANTO, grp = 56, num = 1,  x = 7,  y = 4,  flag = 0xC91,  want = 33,  give = 30,  askOf = "NIDORINO" },
  { tag = "route18",       region = REGION_KANTO, grp = 60, num = 1,  x = 5,  y = 4,  flag = 0xC97,  want = 55,  give = 108, askOf = "GOLDUCK" },
  { tag = "cinnabar_clifton", region = REGION_KANTO, grp = 46, num = 2, x = 4, y = 7, flag = 0xCB4,  want = 26,  give = 101, askOf = "RAICHU" },
  { tag = "cinnabar_norma", region = REGION_KANTO, grp = 46, num = 2, x = 10, y = 6,  flag = 0xCB5,  want = 48,  give = 114, askOf = "VENONAT" },
  { tag = "cinnabar_garett", region = REGION_KANTO, grp = 46, num = 4, x = 11, y = 9, flag = 0xCB6,  want = 77,  give = 86,  askOf = "PONYTA" },
  { tag = "goldenrod",     region = REGION_JOHTO, grp = 84, num = 9,  x = 13, y = 11, flag = 0x60C9, want = 96,  give = 66,  askOf = "DROWZEE" },
  { tag = "olivine",       region = REGION_JOHTO, grp = 88, num = 2,  x = 4,  y = 5,  flag = 0x613F, want = 98,  give = 100, askOf = "KRABBY" },
  { tag = "violet",        region = REGION_JOHTO, grp = 78, num = 1,  x = 7,  y = 6,  flag = 0x6030, want = 69,  give = 95,  askOf = "BELLSPROUT" },
  { tag = "blackthorn",    region = REGION_JOHTO, grp = 94, num = 2,  x = 2,  y = 5,  flag = 0x61B1, want = 85,  give = 122, askOf = "DODRIO" },
}
local function wanted(tag) return (not ONLY) or tag:find(ONLY, 1, true) ~= nil end

-- Every trader: the wanted species waits in box 1 slot 0 beside a boxed Wobbuffet; the party is
-- one Magikarp. It is withdrawn through R Boxes and traded.
local function boxTrade(t)
  local tag = t.tag .. "_from_box"
  setRegion(t.region)
  flagSet(t.flag, false)
  if not F.check(tag .. ": setup (Magikarp in the party, the " .. t.askOf .. " and a Wobbuffet in box 1)",
    build({ SPECIES_MAGIKARP }, { t.want, SPECIES_WOBBUFFET })) then return end
  local givenPid, p0, b1 = F.r32(boxAddr(0)), blob(slot(0), MON), blob(boxAddr(1), BOXMON)
  local res = {}
  local said = visit(t, tag, { mode = "box" }, res)
  if not said then return end
  F.check(tag .. ": the withdrawn Pokemon came back as party slot 1", res.backCount == 2, tostring(res.backCount))
  local m = info(slot(1))
  F.L("  " .. tag .. " slot 1: " .. describe(m))
  F.check(tag .. ": the traded Pokemon lands in party slot 1, where the given one was",
    m.present and m.species == t.give and m.level == LEVEL and m.metLocation == METLOC_IN_GAME_TRADE, describe(m))
  if t.item then
    -- The trader's Mail rides on the Pokemon received, in the party.
    F.check(tag .. ": it holds the trader's Mail, its letter in the party mailbox", m.heldItem == t.item and m.mail < 6
      and F.r16(mailAt(m.mail) + 32) == t.item, describe(m))
  end
  F.check(tag .. ": party slot 0 is untouched", blob(slot(0), MON) == p0, describe(info(slot(0))))
  F.check(tag .. ": box 1 slot 0 stays empty, the boxed Wobbuffet is untouched",
    not present(boxAddr(0)) and blob(boxAddr(1), BOXMON) == b1, describe(info(boxAddr(0))))
  local c, n = census()
  F.check(tag .. ": the given Pokemon is gone, one in and one out", c[givenPid] == nil and n == 3 and partyCount() == 2,
    string.format("owned=%d party=%d", n, partyCount()))
  local bad = allChecksums()
  F.check(tag .. ": every party and box checksum is valid", bad == "", bad)
  F.check(tag .. ": the trade's own flag is set", flagGet(t.flag), string.format("flag 0x%X", t.flag))
end

-- The branches, on one trader of each script shape.
local function edges(t, shape)
  setRegion(t.region)

  if wanted(shape .. "_middle_slot") then
    local tag = shape .. "_middle_slot"
    flagSet(t.flag, false)
    build({ SPECIES_MAGIKARP, t.want, SPECIES_WOBBUFFET })
    local p0, p2 = blob(slot(0), MON), blob(slot(2), MON)
    if visit(t, tag, { mode = "party", slot = 1 }, {}) then
      local m = info(slot(1))
      F.check(tag .. ": the traded Pokemon lands in party slot 1", m.species == t.give and m.sum and partyCount() == 3, describe(m))
      F.check(tag .. ": party slots 0 and 2 are untouched", blob(slot(0), MON) == p0 and blob(slot(2), MON) == p2, "")
    end
  end

  if wanted(shape .. "_fainted") then
    local tag = shape .. "_fainted"
    flagSet(t.flag, false)
    build({ t.want, SPECIES_MAGIKARP })
    F.w16(slot(0) + S.Pokemon.hp, 0)
    local p1 = blob(slot(1), MON)
    if visit(t, tag, { mode = "party", slot = 0 }, {}) then
      local m = info(slot(0))
      F.check(tag .. ": a fainted " .. t.askOf .. " is traded like any other",
        m.species == t.give and m.sum and flagGet(t.flag), describe(m))
      F.check(tag .. ": the Pokemon received arrives healthy", m.hp > 0 and m.hp == m.maxHP, describe(m))
      F.check(tag .. ": party slot 1 is untouched", blob(slot(1), MON) == p1, "")
    end
  end

  if wanted(shape .. "_one_mon") then
    local tag = shape .. "_one_mon"
    flagSet(t.flag, false)
    build({ t.want })
    if visit(t, tag, { mode = "party", slot = 0 }, {}) then
      local m = info(slot(0))
      F.check(tag .. ": the only Pokemon is traded, the party stays one",
        partyCount() == 1 and m.species == t.give and m.sum and flagGet(t.flag), describe(m))
    end
  end

  if wanted(shape .. "_wrong_species") then
    local tag = shape .. "_wrong_species"
    flagSet(t.flag, false)
    build({ SPECIES_MAGIKARP })
    local p0 = blob(slot(0), MON)
    local said = visit(t, tag, { mode = "party", slot = 0 }, {})
    if said then
      F.check(tag .. ": the refusal names the " .. t.askOf .. " wanted", has(said, t.askOf), said)
      F.check(tag .. ": the Magikarp stays, nothing traded", blob(slot(0), MON) == p0 and partyCount() == 1
        and not flagGet(t.flag), describe(info(slot(0))))
    end
  end

  if wanted(shape .. "_egg") then
    local tag = shape .. "_egg"
    flagSet(t.flag, false)
    build({ SPECIES_MAGIKARP })
    giveEgg(t.want)
    if F.check(tag .. ": setup (an Egg of the wanted species in party slot 1)", partyCount() == 2 and info(slot(1)).egg
      and info(slot(1)).species == t.want, describe(info(slot(1)))) then
      local p0, p1 = blob(slot(0), MON), blob(slot(1), MON)
      local said = visit(t, tag, { mode = "party", slot = 1 }, {})
      if said then
        F.check(tag .. ": an Egg is refused, the refusal names the " .. t.askOf, has(said, t.askOf), said)
        F.check(tag .. ": the Egg and the Magikarp stay, nothing traded", blob(slot(0), MON) == p0
          and blob(slot(1), MON) == p1 and not flagGet(t.flag), describe(info(slot(1))))
      end
    end
  end

  if wanted(shape .. "_b_out_of_boxes") then
    local tag = shape .. "_b_out_of_boxes"
    flagSet(t.flag, false)
    build({ t.want }, { SPECIES_MAGIKARP })
    local p0, b0 = blob(slot(0), MON), blob(boxAddr(0), BOXMON)
    local res = {}
    if visit(t, tag, { mode = "bback" }, res) then
      F.check(tag .. ": B in the boxes and B at the chooser change nothing",
        blob(slot(0), MON) == p0 and blob(boxAddr(0), BOXMON) == b0 and partyCount() == 1 and res.backCount == 1, "")
      F.check(tag .. ": the trade did not happen", not flagGet(t.flag), "")
    end
  end

  if wanted(shape .. "_full_party") then
    local tag = shape .. "_full_party"
    flagSet(t.flag, false)
    build({ SPECIES_MAGIKARP, SPECIES_MAGIKARP, SPECIES_MAGIKARP, SPECIES_MAGIKARP, SPECIES_MAGIKARP, SPECIES_WOBBUFFET },
      { t.want })
    local before = {}
    for i = 0, PARTY_SIZE - 1 do before[i] = blob(slot(i), MON) end
    local b0 = blob(boxAddr(0), BOXMON)
    local res = {}
    if visit(t, tag, { mode = "full" }, res) then
      local same = blob(boxAddr(0), BOXMON) == b0 and partyCount() == PARTY_SIZE
      for i = 0, PARTY_SIZE - 1 do same = same and blob(slot(i), MON) == before[i] end
      F.check(tag .. ": with a full party the withdraw is refused and nothing moves", same and res.backCount == PARTY_SIZE, "")
      F.check(tag .. ": the trade did not happen", not flagGet(t.flag), "")
    end
  end
end

-- Mail on the Pokemon handed over: its letter leaves the save with it, and the trader's own
-- Mail arrives on the Pokemon received.
-- struct Mail: words[9], playerName[8], trainerId[4], species at 0x1E, itemId at 0x20, 36 bytes.
local function letter(seed, species)
  local t = {}
  for i = 0, 8 do t[#t + 1] = (seed + i) & 0xFF; t[#t + 1] = (seed >> 8) & 0xFF end
  for _, b in ipairs({ 0xCA, 0xC6, 0xBB, 0xD3, 0xBF, 0xCC, 0xFF, 0xFF, 1, 2, 3, 4 }) do t[#t + 1] = b end
  for _, b in ipairs({ species & 0xFF, species >> 8, ITEM_ORANGE_MAIL & 0xFF, ITEM_ORANGE_MAIL >> 8, 0, 0 }) do t[#t + 1] = b end
  return t
end
local function mailEdge(t, shape)
  local tag = shape .. "_mail_given"
  if not wanted(tag) then return end
  setRegion(t.region)
  flagSet(t.flag, false)
  build({ t.want, SPECIES_MAGIKARP })
  for i, b in ipairs(letter(0x1234, t.want)) do F.w8(mailAt(0) + i - 1, b) end
  local w, o = words(slot(0))
  w[o[0]] = (w[o[0]] & ~(0x3FF << 16)) | (ITEM_ORANGE_MAIL << 16)
  writeWords(slot(0), w)
  F.w8(slot(0) + MON_MAIL, 0)
  local given = blob(mailAt(0), MAIL_SIZE)
  if not F.check(tag .. ": setup (the " .. t.askOf .. " holds Orange Mail, letter in mailbox slot 0)",
    info(slot(0)).heldItem == ITEM_ORANGE_MAIL and info(slot(0)).mail == 0 and checksumOk(slot(0)), describe(info(slot(0)))) then return end
  local p1 = blob(slot(1), MON)
  if visit(t, tag, { mode = "party", slot = 0 }, {}) then
    local m = info(slot(0))
    F.L("  " .. tag .. " slot 0: " .. describe(m))
    F.check(tag .. ": the trader's Pokemon arrives holding its own Mail", m.species == t.give and m.heldItem == t.item
      and m.mail < 6 and F.r16(mailAt(m.mail) + 32) == t.item, describe(m))
    local left = {}
    for i = 0, MAIL_COUNT - 1 do if blob(mailAt(i), MAIL_SIZE) == given then left[#left + 1] = i end end
    F.check(tag .. ": the given Orange Mail's letter left the save", #left == 0, table.concat(left, ","))
    F.check(tag .. ": party slot 1 is untouched", blob(slot(1), MON) == p1, "")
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

  for _, t in ipairs(TRADES) do
    if wanted(t.tag .. "_from_box") then boxTrade(t) end
  end
  edges(TRADES[1], "hoenn")
  edges(TRADES[5], "kanto")
  mailEdge(TRADES[2], "hoenn")
  mailEdge(TRADES[6], "kanto")

  F.check("no crash", not F.crashScreen())
  F.L("frames used: " .. emu.framecount())
  F.finish()
end)

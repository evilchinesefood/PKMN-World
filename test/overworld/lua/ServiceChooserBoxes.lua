-- Issue #1265, the owner's choice C: every service NPC that asks for a Pokemon opens the party menu
-- with the Day Care's R Boxes cue, keeping ABLE / NOT ABLE where the service has it. Played in all
-- three regions: the Move Relearners, Move Deleters, Name Raters, a field tutor per region, the
-- Battle Frontier tutor and the Day Cares.
--
-- In every chooser, with real input: it is the party menu (Hoenn used to open the storage boxes),
-- its menu type and action are the service's own, the cue's pixels equal the Route 34 Day Care's,
-- L changes nothing (a Switch turned a tutor's or relearner's chooser into the Start menu's party
-- menu), R opens the boxes, Withdraw brings a boxed Mew to the party, B returns to the same chooser
-- with the cue redrawn, and the withdrawn Mew, now party slot 4, is served: the move learned, the
-- move deleted, the name changed or the Mew stored, with every other Pokemon untouched and exactly
-- one fee taken. Also: a tutor refuses the Egg in place; a relearner cancelled after a trip to the
-- boxes takes no fee; Kanto's Fuchsia deleter with a full party cannot withdraw and backs out
-- cleanly; Johto's Goldenrod rater with empty boxes renames a party Pokemon after the trip.
--
-- Setup is debug only (party, the boxed Mew, fee items, Battle Points, warps). Text is Instant.
-- `PW_SCB_ONLY=<hoenn|kanto|johto>` runs one region.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "ServiceChooserBoxes"
local F = require("lib").new(S, CASE)

local ONLY = os.getenv("PW_SCB_ONLY") or ""
local MON, BOXMON, PARTY_SIZE = S.Pokemon.size, S.BoxPokemon.size, 6
local REGION_KANTO, REGION_JOHTO, REGION_HOENN = 1, 2, 3
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local SPECIES_MEW = 151
local MOVE = { POUND = 1, MEGA_PUNCH = 5, HEADBUTT = 29, SEISMIC_TOSS = 69, PSYCHIC = 94, METRONOME = 118,
  SOFTBOILED = 135, FURY_CUTTER = 210 }
local ITEM_BIG_MUSHROOM, ITEM_HEART_SCALE = 138, 152
-- offsetof(struct SaveBlock2, frontier.battlePoints), as FrontierTutorPayment.lua reads it.
local SB2_BATTLE_POINTS = 3768
local DAYCARE_MON = 140
-- Party menu types and actions (include/party_menu.h, include/constants/party_menu.h).
local TYPE_FIELD, TYPE_DAYCARE, TYPE_RELEARNER, TYPE_SERVICE = 0, 6, 7, 14
local ACT_CHOOSE_MON, ACT_SWITCH, ACT_CHOOSE_AND_CLOSE, ACT_MOVE_TUTOR = 0, 8, 11, 12
local RELEARN_LEVEL_UP = 0 -- MOVE_RELEARNER_LEVEL_UP_MOVES

-- ---- memory -------------------------------------------------------------------------------------
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function partyCount() return F.r8(S.gPartiesCount) end
local function slotAddr(i) return S.gParties + i * MON end
local function storage() return F.r32(S.gPokemonStoragePtr) end
local function boxAddr(i) return storage() + 4 + (i or 0) * BOXMON end
local function dcMon(i) return F.sb1() + S.SaveBlock1.daycare + i * DAYCARE_MON end
local function order(p)
  local o = {}
  for i = 0, 3 do o[i] = F.r8(S.sSubstructOffsets + i * 24 + p % 24) * 3 end
  return o
end
local function decode(a)
  local pers, otid = F.r32(a), F.r32(a + 4)
  local key = pers ~ otid
  local w, sum = {}, 0
  for i = 0, 11 do w[i] = F.r32(a + 32 + i * 4) ~ key; sum = sum + (w[i] & 0xFFFF) + (w[i] >> 16) end
  local o = order(pers)
  local s0, s1, s3 = o[0], o[1], o[3]
  local nick = {}
  for i = 0, 9 do nick[#nick + 1] = F.r8(a + 8 + i) end
  nick[11] = (w[s0 + 1] >> 21) & 0xFF
  nick[12] = (w[s0 + 2] >> 22) & 0xFF
  return {
    pers = pers, otid = otid, species = w[s0] & 0x7FF, ppBonuses = w[s0 + 2] & 0xFF,
    moves = { w[s1] & 0x7FF, (w[s1] >> 16) & 0x7FF, w[s1 + 1] & 0x7FF, (w[s1 + 1] >> 16) & 0x7FF },
    pp = { w[s1 + 2] & 0x7F, (w[s1 + 2] >> 8) & 0x7F, (w[s1 + 2] >> 16) & 0x7F, (w[s1 + 2] >> 24) & 0x7F },
    egg = ((w[s3 + 1] >> 30) & 1) == 1, checksumOk = (sum & 0xFFFF) == F.r16(a + 28),
    nick = nick, words = w, o = o,
  }
end
local function encode(a, m)
  local key = F.r32(a) ~ F.r32(a + 4)
  local sum = 0
  for i = 0, 11 do
    local v = m.words[i] & 0xFFFFFFFF
    sum = sum + (v & 0xFFFF) + (v >> 16)
    F.w32(a + 32 + i * 4, v ~ key)
  end
  F.w16(a + 28, sum & 0xFFFF)
end
local function setMovesAt(a, moves, pp, bonuses)
  local m = decode(a)
  local s0, s1, w = m.o[0], m.o[1], m.words
  w[s1] = (w[s1] & 0xF800F800) | moves[1] | (moves[2] << 16)
  w[s1 + 1] = (w[s1 + 1] & 0xF800F800) | moves[3] | (moves[4] << 16)
  w[s1 + 2] = (w[s1 + 2] & 0x80808080) | pp[1] | (pp[2] << 8) | (pp[3] << 16) | (pp[4] << 24)
  w[s0 + 2] = (w[s0 + 2] & 0xFFFFFF00) | bonuses
  encode(a, m)
end
local function setEgg(a)
  local m = decode(a)
  m.words[m.o[3] + 1] = m.words[m.o[3] + 1] | (1 << 30)
  encode(a, m)
  F.w8(a + 19, F.r8(a + 19) | 4)
end
local function setNickname(a, b)
  local m = decode(a)
  for k = 0, 9 do F.w8(a + 8 + k, b[k + 1] or 0xFF) end
  local s0 = m.o[0]
  m.words[s0 + 1] = (m.words[s0 + 1] & ~(0xFF << 21)) | ((b[11] or 0xFF) << 21)
  m.words[s0 + 2] = (m.words[s0 + 2] & ~(0xFF << 22)) | ((b[12] or 0xFF) << 22)
  encode(a, m)
end
local function nickText(m)
  local out = {}
  for k = 1, 12 do
    local c = m.nick[k]
    if c == 0xFF then break end
    out[#out + 1] = (c >= 0xBB and c <= 0xD4) and string.char(65 + c - 0xBB) or ((c >= 0xD5 and c <= 0xEE) and string.char(97 + c - 0xD5) or "~")
  end
  return table.concat(out)
end
local function describeAt(a)
  local m = decode(a)
  return string.format("%08X sp=%d egg=%s moves=%d,%d,%d,%d pp=%d,%d,%d,%d bon=%02X nick=%s sum=%s", m.pers, m.species,
    tostring(m.egg), m.moves[1], m.moves[2], m.moves[3], m.moves[4], m.pp[1], m.pp[2], m.pp[3], m.pp[4], m.ppBonuses,
    nickText(m), m.checksumOk and "ok" or "BAD")
end
local function readText(addr)
  local out = {}
  for i = 0, 399 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c >= 0xA1 and c <= 0xAA then out[#out + 1] = string.char(48 + c - 0xA1)
    elseif c == 0x00 or c == 0xFE or c == 0xFA or c == 0xFB then out[#out + 1] = " "
    elseif c == 0xAB then out[#out + 1] = "!"
    elseif c == 0xAC then out[#out + 1] = "?"
    elseif c == 0xAD then out[#out + 1] = "."
    elseif c == 0xB4 then out[#out + 1] = "'"
    else out[#out + 1] = "~" end
  end
  return table.concat(out)
end

-- Every party slot, box 1's first slot and the Day Care's first record, compared by bytes.
local function blob(a, n)
  local t = {}
  for o = 0, n - 4, 4 do t[#t + 1] = string.format("%08X", F.r32(a + o)) end
  return table.concat(t)
end
local function snapshot()
  local t = { count = partyCount(), box = blob(boxAddr(0), BOXMON), dc = blob(dcMon(0), BOXMON) }
  for i = 0, PARTY_SIZE - 1 do t[i] = blob(slotAddr(i), MON) end
  return t
end
-- "" when equal, else what changed. `except` names party slots allowed to change.
local function changes(a, b, except)
  local d = {}
  except = except or {}
  if a.count ~= b.count then d[#d + 1] = string.format("count %d -> %d", a.count, b.count) end
  for i = 0, PARTY_SIZE - 1 do
    if not except[i] and a[i] ~= b[i] then d[#d + 1] = "party" .. i end
  end
  if not except.box and a.box ~= b.box then d[#d + 1] = "box" end
  if not except.dc and a.dc ~= b.dc then d[#d + 1] = "daycare" end
  return table.concat(d, ", ")
end

-- ---- state --------------------------------------------------------------------------------------
local function setRegion(r)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, r)
  F.w32(S.gCurrentRegion, r)
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function scriptLive() return F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_SHUTDOWN end
local function hasControl() return F.ow() and F.r8(S.sLockFieldControls) == 0 and not scriptLive() end
local function findTask(fn)
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & ~1) == (fn & ~1) then return a end
  end
  return nil
end
local function pickerUp() return findTask(S.Task_HandleChooseMonInput) ~= nil end
local function storageUp() return findTask(S.Task_PokeStorageMain) ~= nil end
local function yesNoUp() return findTask(S.Task_HandleYesNoInput) ~= nil end
local function summaryLive() return findTask(S.Task_HandleReplaceMoveInput) ~= nil end
local function pickerType() return F.r8(S.gPartyMenu + 8) & 0xF end
local function pickerSlot() return F.rs8(S.gPartyMenu + 9) end
local function pickerAction() return F.r8(S.gPartyMenu + 11) end
local function pickerText() return string.format("type=%d action=%d slot=%d", pickerType(), pickerAction(), pickerSlot()) end
local function tap(b, n) F.press(b, 2); F.idle(n or 40) end

-- The party menu's button cue window (PARTY_LABEL_WINDOW_PROMPT: bg 1 at (16,18), 14x2 tiles,
-- base block 0x1F0). Returns its pixel bytes as one string and how many words carry ink.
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

-- ---- injected scripts (setup only) --------------------------------------------------------------
local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 300 do F.idle(1); if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then break end end
end
local function createmon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function additem(id, n) local b = { 0x44 }; le16(b, id); le16(b, n); b[#b + 1] = 0x02; runScript(b) end
local function itemQty(id)
  local key, n = F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF, 0
  for p = 0, 4 do
    local ptr = F.r32(S.gBagPockets + p * S.BagPocket.stride)
    local cap = F.pocketCap(p)
    if ptr >= 0x02000000 and ptr < 0x02040000 and cap > 0 and cap < 200 then
      for s = 0, cap - 1 do
        if F.r16(ptr + s * 4) == id then n = n + (F.r16(ptr + s * 4 + 2) ~ key) end
      end
    end
  end
  return n
end
local function warp(g, n, x, y)
  for _ = 1, 30 do
    if hasControl() then break end
    F.press("B", 2); F.idle(20)
  end
  local b = { 0x39, g, n, 0xFF }
  le16(b, x); le16(b, y)
  b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 600 do
    F.idle(4)
    local px, py = F.pos()
    if F.grp() == g and F.mapn() == n and px == x and py == y and hasControl() then F.idle(30); instantText(); return true end
  end
  return false
end

-- Party: Mew A (slot 0), Mew B (1), a one-move Mew (2), an Egg (3). The boxed Mew is its own
-- Pokemon (a fifth Mew taken out of the party), kept as bytes and written to box 1 slot 1 before
-- each service.
local MEW_NAME = { 0xC7, 0xBF, 0xD1, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF }
local TEMPLATE, BOXPID = {}, 0
local function resetParty()
  for i = 4, PARTY_SIZE - 1 do for o = 0, MON - 4, 4 do F.w32(slotAddr(i) + o, 0) end end
  F.w8(S.gPartiesCount, 4)
  setMovesAt(slotAddr(0), { MOVE.PSYCHIC, MOVE.POUND, MOVE.MEGA_PUNCH, MOVE.METRONOME }, { 16, 35, 20, 10 }, 0x03)
  setMovesAt(slotAddr(1), { MOVE.PSYCHIC, MOVE.POUND, MOVE.MEGA_PUNCH, MOVE.METRONOME }, { 16, 35, 20, 10 }, 0x03)
  setMovesAt(slotAddr(2), { MOVE.POUND, 0, 0, 0 }, { 35, 0, 0, 0 }, 0)
end
local function resetBox(withMew)
  F.w8(storage(), 0)
  for i = 0, 29 do for o = 0, BOXMON - 4, 4 do F.w32(boxAddr(i) + o, 0) end end
  if withMew then for o = 0, BOXMON - 4, 4 do F.w32(boxAddr(0) + o, TEMPLATE[o]) end end
end
local function setup()
  for i = 0, PARTY_SIZE - 1 do for o = 0, MON - 4, 4 do F.w32(slotAddr(i) + o, 0) end end
  F.w8(S.gPartiesCount, 0)
  for _ = 1, 5 do createmon(SPECIES_MEW, 50, { MOVE.PSYCHIC, MOVE.POUND, MOVE.MEGA_PUNCH, MOVE.METRONOME }) end
  if partyCount() ~= 5 then return false end
  setEgg(slotAddr(3))
  setMovesAt(slotAddr(4), { MOVE.PSYCHIC, MOVE.POUND, MOVE.MEGA_PUNCH, MOVE.METRONOME }, { 16, 35, 20, 10 }, 0x03)
  setNickname(slotAddr(4), MEW_NAME)
  for o = 0, BOXMON - 4, 4 do TEMPLATE[o] = F.r32(slotAddr(4) + o) end
  BOXPID = TEMPLATE[0]
  resetParty()
  resetBox(true)
  return decode(boxAddr(0)).checksumOk and decode(slotAddr(3)).egg
end

-- ---- the chooser --------------------------------------------------------------------------------
local REF_CUE
local seenRelearnState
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
-- Out of the boxes: B (and B on any prompt) until the party menu is back.
local function leaveBoxes()
  for _ = 1, 4 do
    if pickerUp() then return true end
    F.press("B", 2)
    for _ = 1, 400 do F.idle(1); if pickerUp() then F.idle(60); return true end end
  end
  return pickerUp()
end
local function partyPids()
  local t = {}
  for i = 0, partyCount() - 1 do t[#t + 1] = string.format("%08X", F.r32(slotAddr(i))) end
  return table.concat(t, ",")
end

-- The checks every service chooser shares, then `after`: "withdraw" brings the boxed Mew in and
-- picks it, "cancel" goes to the boxes and back and then cancels, "full" tries to withdraw with a
-- full party and cancels, "empty" visits empty boxes and picks party slot 0. Returns the party
-- slot it picked, or nil.
local function chooser(tag, svc, after)
  F.idle(60)
  local isParty = pickerUp() and not storageUp()
  F.check(tag .. ": the chooser is the party menu, not the storage boxes", isParty,
    string.format("picker=%s storage=%s", tostring(pickerUp()), tostring(storageUp())))
  F.shot(tag .. "_chooser")
  if not isParty then return nil end
  local ty, act = pickerType(), pickerAction()
  F.check(tag .. ": the service's own party menu (" .. svc.what .. ")", ty == svc.ty and act == svc.act, pickerText())
  local cue, ink = promptPixels()
  F.check(tag .. ": the R Boxes cue, pixel for pixel as the Day Care draws it", cue ~= nil and cue == REF_CUE, "ink=" .. ink)

  if svc.egg then
    steerParty(3)
    tap("A", 60)
    F.check(tag .. ": A on the Egg is refused in place", pickerUp() and pickerAction() == act and pickerSlot() == 3, pickerText())
    steerParty(0)
  end

  local pids = partyPids()
  tap("L", 40)
  local lAct = pickerAction()
  F.check(tag .. ": L changes nothing (no Switch from a service's chooser)", pickerUp() and lAct == act and partyPids() == pids,
    pickerText())
  if lAct == ACT_SWITCH then tap("B", 40) end

  if after == "full" then
    local before = snapshot()
    tap("R", 30)
    for _ = 1, 600 do F.idle(1); if storageUp() then break end end
    F.idle(60)
    F.check(tag .. ": R opens the boxes with a full party", storageUp(), pickerText())
    if storageUp() then
      steerBox(0); tap("A", 40); tap("Down", 24); tap("Down", 24)
      F.shot(tag .. "_full_withdraw")
      tap("A", 120)
      F.shot(tag .. "_full_refused")
      F.check(tag .. ": B leaves the boxes back to the chooser", leaveBoxes() and pickerType() == ty and pickerAction() == act, pickerText())
    end
    local c = changes(before, snapshot())
    F.check(tag .. ": with a full party nothing moved", c == "", c)
    tap("B", 60)
    return nil
  end

  tap("R", 30)
  for _ = 1, 600 do F.idle(1); if storageUp() then break end end
  F.idle(60)
  F.check(tag .. ": R opens the boxes", storageUp(), string.format("cb2=%08X %s", F.cb2(), pickerText()))
  if not storageUp() then return nil end
  F.shot(tag .. "_boxes")
  if after == "withdraw" and svc.relearner then
    -- The boxed Mew's summary first: its moves page's R turns the relearner category to the next one
    -- (Mew has tutor moves), as a player browsing it would. The relearner must still teach level-up
    -- moves for its fee.
    steerBox(0); tap("A", 40); tap("Down", 24); tap("A", 90)
    local turned = false
    for _ = 1, 4 do
      tap("Right", 40); tap("R", 40)
      if F.r8(S.gMoveRelearnerState) ~= RELEARN_LEVEL_UP then turned = true; break end
    end
    F.shot(tag .. "_summary_category")
    F.check(tag .. ": in the boxes the summary's R turned the relearner category", turned, "state=" .. F.r8(S.gMoveRelearnerState))
    for _ = 1, 4 do if storageUp() then break end; tap("B", 90) end
    F.check(tag .. ": B from the summary returns to the boxes", storageUp(), "")
  end
  if after == "withdraw" then
    steerBox(0); tap("A", 40); tap("Down", 24); tap("Down", 24)
    F.shot(tag .. "_withdraw")
    tap("A", 120)
  elseif after == "empty" then
    steerBox(0); tap("A", 40)
    F.check(tag .. ": A on an empty box slot opens nothing", storageUp() and findTask(S.Task_OnSelectedMon) == nil, "")
  end
  local back = leaveBoxes()
  F.check(tag .. ": B from the boxes returns to the same party menu", back and pickerType() == ty and pickerAction() == act, pickerText())
  if not back then return nil end
  cue = promptPixels()
  F.check(tag .. ": the cue is drawn again after the boxes", cue ~= nil and cue == REF_CUE, "")
  F.shot(tag .. "_chooser_back")
  local target = 0
  if after == "withdraw" then
    F.check(tag .. ": the boxed Mew came back as party slot 4, the box slot is empty",
      partyCount() == 5 and F.r32(slotAddr(4)) == BOXPID and F.r32(boxAddr(0)) == 0,
      string.format("count=%d slot4=%08X box=%08X", partyCount(), F.r32(slotAddr(4)), F.r32(boxAddr(0))))
    target = 4
  elseif after == "cancel" then
    tap("B", 60)
    return nil
  end
  steerParty(target)
  tap("A", 50)
  if svc.store then
    F.shot(tag .. "_store_menu")
    tap("A", 60)
  end
  return target
end

-- Talk to the NPC in front and play the flow. `steps` in order:
--   { yes = true|false }    the next Yes/No box
--   { chooser = "withdraw"|"cancel"|"full"|"empty" }   the party chooser (see chooser())
--   { relearn = keys }      keys on the Move Relearner screen
--   { move = n }            pick move n on the forget-move or move list summary
--   { name = keys }         keys on the naming screen, then START and A
-- Text on the field is paged with A (B when the next step is a NO). Returns the events seen and
-- every message the field printed.
local function talk(tag, face, steps, svc)
  F.face(face)
  F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2)
  local si, seen, texts, last = 1, {}, {}, ""
  local function note()
    local t = readText(S.gStringVar4)
    if t ~= last and t ~= "" then texts[#texts + 1] = t; last = t end
  end
  local function take(kind)
    local s = steps[si]
    if s and s[kind] ~= nil then si = si + 1; seen[#seen + 1] = kind; return s end
    seen[#seen + 1] = kind .. "?"
    return nil
  end
  local function pageKey()
    local s = steps[si]
    if s and s.yes == false then return "B" end
    return "A"
  end
  -- `page`: after the chooser, text off the field (the relearner, the tutor's party menu) is paged too.
  local wasUp, started, calm, page, chooserDone, moveDone, nameDone, relearnDone = false, false, 0, false, false, false, false, false
  for i = 1, 9000 do
    if F.reportCrash(tag) then seen[#seen + 1] = "crash"; break end
    local ow = F.ow()
    if ow then chooserDone, moveDone, nameDone, relearnDone = false, false, false, false end
    local up = yesNoUp()
    if not started and (scriptLive() or F.r8(S.sLockFieldControls) ~= 0) then started = true end
    if up and not wasUp then
      note()
      local s = take("yes")
      F.idle(4)
      F.press((s and s.yes) and "A" or "B", 2)
    elseif not moveDone and summaryLive() then
      moveDone = true
      local s = take("move")
      F.idle(30)
      F.shot(string.format("%s_%d_moves", tag, #seen))
      local k = {}
      if s then for _ = 1, s.move do k[#k + 1] = "Down" end; k[#k + 1] = "A" else k = { "B" } end
      for _, key in ipairs(k) do tap(key, 30) end
    elseif not relearnDone and F.cb2() == S.CB2_MoveRelearnerMain then
      relearnDone = true
      local s = take("relearn")
      F.idle(60)
      seenRelearnState = F.r8(S.gMoveRelearnerState)
      F.shot(string.format("%s_%d_relearner", tag, #seen))
      for _, key in ipairs(s and s.relearn or { "B" }) do tap(key, 40) end
      page = true
    elseif not nameDone and F.cb2() == S.CB2_NamingScreen then
      nameDone = true
      local s = take("name")
      F.idle(90)
      for _, key in ipairs(s and s.name or { "B" }) do
        if type(key) == "number" then F.idle(key) else tap(key, 20) end
      end
      F.shot(string.format("%s_%d_named", tag, #seen))
      if s then tap("Start", 30); tap("A", 30) end
    elseif not chooserDone and not ow and (pickerUp() or storageUp()) then
      chooserDone = true
      local s = take("chooser")
      if s then
        chooser(tag, svc, s.chooser)
        page = true
      else
        tap("B", 40); tap("B", 40)
      end
    elseif started and hasControl() then
      calm = calm + 1
      if calm > 20 then break end
      F.idle(1)
    elseif not up and i % 25 == 0 and (ow or (page and not pickerUp() and not storageUp() and not summaryLive()
        and F.cb2() ~= S.CB2_NamingScreen)) then
      calm = 0
      note()
      F.press(pageKey(), 2)
    else
      calm = 0
      F.idle(1)
    end
    wasUp = up
  end
  if not hasControl() then
    F.shot(tag .. "_stuck")
    for _ = 1, 300 do if hasControl() then break end F.press("B", 2); F.idle(20) end
  end
  note()
  local s, said = table.concat(seen, ","), table.concat(texts, " | ")
  F.L(string.format("  %s events=%s steps=%d/%d control=%s", tag, s, si - 1, #steps, tostring(hasControl())))
  F.L("    said: " .. said)
  return s, said
end

-- ---- the services -------------------------------------------------------------------------------
local RELEARNER = { what = "relearner, ABLE marks", ty = TYPE_RELEARNER, act = ACT_CHOOSE_AND_CLOSE, relearner = true }
local DELETER = { what = "plain chooser", ty = TYPE_SERVICE, act = ACT_CHOOSE_AND_CLOSE }
local TUTOR = { what = "tutor, ABLE marks", ty = TYPE_FIELD, act = ACT_MOVE_TUTOR, egg = true }
local DAYCARE = { what = "Day Care, Store / Summary / Cancel", ty = TYPE_DAYCARE, act = ACT_CHOOSE_MON, store = true }

local function served(tag, before, mustChange)
  local after = snapshot()
  local c = changes(before, after, { [4] = true, box = true, dc = true })
  F.check(tag .. ": party slots 0 to 3 untouched", c == "count 4 -> 5" or c == "", c)
  local m = decode(slotAddr(4))
  F.check(tag .. ": slot 4 is the boxed Mew, intact", m.pers == BOXPID and m.checksumOk and m.species == SPECIES_MEW, describeAt(slotAddr(4)))
  return m
end

local function relearnerSection(tag, place, fee)
  if not F.check(tag .. ": stand before the Move Relearner", warp(place[1], place[2], place[3], place[4]), where()) then return end
  additem(fee, 2)
  resetParty(); resetBox(true)
  -- Cancel after a trip to the boxes: no fee, nothing moved.
  local fee0, before = itemQty(fee), snapshot()
  local ev, said = talk(tag .. "_cancel", place[5], { { yes = true }, { chooser = "cancel" } }, RELEARNER)
  local c = changes(before, snapshot())
  F.check(tag .. ": cancelled after the boxes, nothing moved", c == "", c)
  F.check(tag .. ": and no fee was taken", itemQty(fee) == fee0, fee0 .. " -> " .. itemQty(fee))
  F.check(tag .. ": control returns after the cancel", hasControl(), where())
  -- Withdraw the boxed Mew and teach it.
  resetParty(); resetBox(true)
  fee0, before, seenRelearnState = itemQty(fee), snapshot(), nil
  ev, said = talk(tag, place[5], { { yes = true }, { chooser = "withdraw" }, { relearn = { "A" } }, { move = 0 } }, RELEARNER)
  F.check(tag .. ": offer, chooser, relearner and move list came up", ev == "yes,chooser,relearn,move", ev .. " / " .. said)
  F.check(tag .. ": the relearner opened on level-up moves after the summary", seenRelearnState == RELEARN_LEVEL_UP,
    "state=" .. tostring(seenRelearnState))
  local m = served(tag, before)
  F.check(tag .. ": the withdrawn Mew learned a move over Psychic", m.moves[1] ~= MOVE.PSYCHIC and m.moves[1] ~= 0
    and m.moves[2] == MOVE.POUND and m.moves[3] == MOVE.MEGA_PUNCH and m.moves[4] == MOVE.METRONOME, describeAt(slotAddr(4)))
  F.check(tag .. ": exactly one fee was taken", itemQty(fee) == fee0 - 1, fee0 .. " -> " .. itemQty(fee))
  F.check(tag .. ": control returns", hasControl(), where())
end

local function deleterSection(tag, place, edge)
  if not F.check(tag .. ": stand before the Move Deleter", warp(place[1], place[2], place[3], place[4]), where()) then return end
  if edge == "full" then
    -- A full party: two more Mew, then the boxes cannot give the boxed Mew.
    resetParty(); resetBox(true)
    for i = 4, 5 do for o = 0, MON - 4, 4 do F.w32(slotAddr(i) + o, F.r32(slotAddr(i - 4) + o)) end end
    F.w8(S.gPartiesCount, 6)
    local before = snapshot()
    local ev, said = talk(tag .. "_full", place[5], { { yes = true }, { chooser = "full" } }, DELETER)
    local c = changes(before, snapshot())
    F.check(tag .. ": a full party backs out with nothing changed", c == "", c)
    F.check(tag .. ": control returns after the full-party try", hasControl(), where())
  end
  resetParty(); resetBox(true)
  local before = snapshot()
  local ev, said = talk(tag, place[5], { { yes = true }, { chooser = "withdraw" }, { move = 1 }, { yes = true } }, DELETER)
  F.check(tag .. ": offer, chooser, move list and confirmation came up", ev == "yes,chooser,move,yes"
    and said:find("forgotten Pound") ~= nil, ev .. " / " .. said)
  local m = served(tag, before)
  F.check(tag .. ": the withdrawn Mew forgot Pound, the rest moved up", m.moves[1] == MOVE.PSYCHIC and m.moves[2] == MOVE.MEGA_PUNCH
    and m.moves[3] == MOVE.METRONOME and m.moves[4] == 0, describeAt(slotAddr(4)))
  F.check(tag .. ": control returns", hasControl(), where())
end

-- The keyboard drops to lower case after the first letter, so three A presses spell Aaa.
local TYPE_AAA = { "A", 60, "A", "A" }
local function raterSection(tag, place, edge)
  if not F.check(tag .. ": stand before the Name Rater", warp(place[1], place[2], place[3], place[4]), where()) then return end
  if edge == "empty" then
    -- Empty boxes: the trip changes nothing, then party slot 0 is renamed.
    resetParty(); resetBox(false)
    setNickname(slotAddr(0), MEW_NAME)
    local before = snapshot()
    local ev, said = talk(tag .. "_empty", place[5], { { yes = true }, { chooser = "empty" }, { yes = true }, { name = TYPE_AAA } }, DELETER)
    F.check(tag .. ": with empty boxes the rater still renames party slot 0", ev == "yes,chooser,yes,name"
      and nickText(decode(slotAddr(0))) == "Aaa", ev .. " / " .. describeAt(slotAddr(0)))
    local c = changes(before, snapshot(), { [0] = true })
    F.check(tag .. ": nothing else changed", c == "", c)
    setNickname(slotAddr(0), MEW_NAME)
  end
  resetParty(); resetBox(true)
  local before = snapshot()
  local ev, said = talk(tag, place[5], { { yes = true }, { chooser = "withdraw" }, { yes = true }, { name = TYPE_AAA } }, DELETER)
  F.check(tag .. ": offer, chooser, rename question and keyboard came up", ev == "yes,chooser,yes,name", ev .. " / " .. said)
  local m = served(tag, before)
  F.check(tag .. ": the withdrawn Mew is now called Aaa", nickText(m) == "Aaa", describeAt(slotAddr(4)))
  F.check(tag .. ": control returns", hasControl(), where())
end

local function tutorSection(tag, place, move)
  if not F.check(tag .. ": stand before the tutor", warp(place[1], place[2], place[3], place[4]), where()) then return end
  resetParty(); resetBox(true)
  local before = snapshot()
  local ev, said = talk(tag, place[5], { { yes = true }, { chooser = "withdraw" }, { move = 0 } }, TUTOR)
  F.check(tag .. ": offer, chooser and move list came up", ev == "yes,chooser,move", ev .. " / " .. said)
  local m = served(tag, before)
  F.check(tag .. ": the withdrawn Mew learned the move over Psychic", m.moves[1] == move and m.moves[2] == MOVE.POUND
    and m.moves[3] == MOVE.MEGA_PUNCH and m.moves[4] == MOVE.METRONOME, describeAt(slotAddr(4)))
  F.check(tag .. ": control returns", hasControl(), where())
end

local function dayCareSection(tag, place)
  if not F.check(tag .. ": stand before the Day Care counter", warp(place[1], place[2], place[3], place[4]), where()) then return end
  resetParty(); resetBox(true)
  for o = 0, DAYCARE_MON - 4, 4 do F.w32(dcMon(0) + o, 0); F.w32(dcMon(1) + o, 0) end
  local before = snapshot()
  local ev, said = talk(tag, place[5], { { yes = true }, { chooser = "withdraw" }, { yes = false } }, DAYCARE)
  F.check(tag .. ": offer, chooser and raise-one-more question came up", ev == "yes,chooser,yes", ev .. " / " .. said)
  -- Slots 4 and 5 are emptied, not byte for byte as before (ZeroMonData writes the mail field).
  local after = snapshot()
  local c = changes(before, after, { [4] = true, [5] = true, box = true, dc = true })
  F.check(tag .. ": the party is back to its four, untouched", c == "" and F.r32(slotAddr(4)) == 0, c)
  F.check(tag .. ": the withdrawn Mew is in the Day Care", F.r32(dcMon(0)) == BOXPID and F.r32(boxAddr(0)) == 0,
    string.format("dc=%08X box=%08X", F.r32(dcMon(0)), F.r32(boxAddr(0))))
  for o = 0, DAYCARE_MON - 4, 4 do F.w32(dcMon(0) + o, 0) end
  F.check(tag .. ": control returns", hasControl(), where())
end

-- The reference cue: the Route 34 Day Care's party picker, which has had R Boxes all along.
local function referenceCue()
  setRegion(REGION_JOHTO)
  if not F.check("reference: stand before the Route 34 Day Care counter", warp(81, 5, 3, 7), where()) then return false end
  resetParty(); resetBox(true)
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
  for _ = 1, 300 do if hasControl() then break end F.press("B", 2); F.idle(20) end
  return REF_CUE ~= nil
end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  instantText()
  if not F.check("setup: four Mew, an Egg and a boxed Mew", setup(), describeAt(boxAddr(0))) then F.finish(); return end
  if not referenceCue() then F.finish(); return end

  if ONLY == "" or ONLY == "hoenn" then
    setRegion(REGION_HOENN)
    relearnerSection("hoenn_relearner", { 5, 5, 4, 5, "Up" }, ITEM_HEART_SCALE)
    deleterSection("hoenn_deleter", { 13, 11, 4, 5, "Up" })
    raterSection("hoenn_rater", { 9, 5, 7, 6, "Up" })
    tutorSection("hoenn_tutor", { 6, 4, 9, 6, "Right" }, MOVE.FURY_CUTTER)
    -- The Battle Frontier's left tutor: the debug menu's Max Battle Points, the scroll list's
    -- first row (Soft-Boiled, 16 BP) and YES to the price.
    F.dbg(); F.sel(3); F.sel(7); F.idle(60); F.bOut(4)
    local bp0 = F.r16(F.sb2() + SB2_BATTLE_POINTS)
    tutorSection("hoenn_frontier_tutor", { 26, 49, 2, 6, "Up" }, MOVE.SOFTBOILED)
    local bp1 = F.r16(F.sb2() + SB2_BATTLE_POINTS)
    F.check("hoenn_frontier_tutor: 16 Battle Points taken once", bp0 > 16 and bp1 == bp0 - 16, bp0 .. " -> " .. bp1)
    dayCareSection("hoenn_daycare", { 22, 0, 2, 3, "Up" })
  end
  if ONLY == "" or ONLY == "kanto" then
    setRegion(REGION_KANTO)
    relearnerSection("kanto_relearner", { 65, 1, 7, 6, "Up" }, ITEM_BIG_MUSHROOM)
    deleterSection("kanto_deleter", { 45, 6, 4, 5, "Up" }, "full")
    raterSection("kanto_rater", { 42, 4, 4, 5, "Up" })
    tutorSection("kanto_tutor", { 40, 0, 25, 7, "Right" }, MOVE.SEISMIC_TOSS)
    dayCareSection("kanto_daycare", { 67, 0, 2, 3, "Up" })
  end
  if ONLY == "" or ONLY == "johto" then
    setRegion(REGION_JOHTO)
    relearnerSection("johto_relearner", { 94, 3, 7, 5, "Up" }, ITEM_HEART_SCALE)
    deleterSection("johto_deleter", { 94, 3, 4, 5, "Up" })
    raterSection("johto_rater", { 84, 14, 4, 5, "Up" }, "empty")
    tutorSection("johto_tutor", { 80, 3, 42, 27, "Up" }, MOVE.HEADBUTT)
    dayCareSection("johto_daycare", { 81, 5, 3, 7, "Down" })
  end

  F.check("no crash", not F.crashScreen())
  F.finish()
end)

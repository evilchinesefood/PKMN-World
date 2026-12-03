-- Bill's Sea Cottage PC (#977): the cell separator cutscene and the archive monitor, played.
--
-- RangeInteractMash reads the cottage PC only in a fresh game's state ("teleporter is displayed").
-- This suite plays the two states #977 drew: the monitor's cell indicator that blinks with each
-- beep of the cell separator, and the Eevee monitor shown while Bill's archive is open. Setup gives
-- one Pokemon and warps into the cottage; every talk, answer, step, door, save and Continue is real
-- input. For each gender: Bill (as a Clefairy) is talked to from the side that gender's case picks,
-- NO is answered first, and he walks into the teleporter. The game is saved there, soft reset and
-- Continued (the "Bill is in the teleporter" flag is a temp flag kept in the save). The PC then runs
-- the cell separator under a seeded mash; the monitor metatile is sampled every frame and must go
-- PC -> indicator A -> (B, A) x 12 -> PC, each indicator shot once drawn. Bill must walk out to the
-- middle of the room, and control must return. A full Key Items pocket must refuse the S.S. Ticket
-- with nothing changed; one free slot takes it. Leaving and re-entering must show the archive
-- monitor; each of the four Eeveelutions is viewed from the list (seen flags set) and B leaves it.
-- A save in the cottage, soft reset and Continue must keep the archive monitor and the list.
-- After each part: no crash screen, control returns, the party and money are unchanged.
--
-- PW_SCS_SEED=<n> reseeds the mash. PW_SCS_ONLY=<male|female> runs one gender.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/SeaCottageCellSeparator.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "SeaCottageCellSeparator")

local SEED = tonumber(os.getenv("PW_SCS_SEED") or "") or 9770
local ONLY = os.getenv("PW_SCS_ONLY")

local HUB_GROUP = 100
local USM_ICO_SAVE = 7
local SENTINEL = 0xFFFF
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local PARTY_SIZE = 6
local COTTAGE = { 62, 0 }
local POCKET_KEY = 4
local ITEM_SS_TICKET = 727

local FLAG_TEMP_BILL_IN_TELEPORTER = 0x2
local FLAG_TEMP_RETURN_AFTER_TICKET = 0x3
local FLAG_HIDE_BILL_CLEFAIRY = 0xA40 + 0x32
local FLAG_HIDE_BILL_HUMAN = 0xA40 + 0x33
local FLAG_HELPED_BILL = 0xA40 + 0x233
local FLAG_GOT_SS_TICKET = 0xA40 + 0x234
local FLAG_GOT_SS_TICKET_DUP = 0xA40 + 0x235
local LOCALID_BILL_HUMAN, LOCALID_BILL_CLEFAIRY, LOCALID_CAMERA = 1, 2, 127

local MT_PC, MT_ARCHIVE, MT_CELL_A, MT_CELL_B = 0x2A5, 0x2B1, 0x280, 0x294
local EEVEELUTIONS = { 133, 136, 135, 134 } -- list order: Eevee, Flareon, Jolteon, Vaporeon

local rng = SEED
local function rand(n) rng = (rng * 1103515245 + 12345) & 0x7FFFFFFF; return (rng >> 8) % n end

local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(b)
  for i, v in ipairs(b) do F.w8(SCRIPT_BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function flagScript(op, flags)
  local b = {}
  for _, f in ipairs(flags) do b[#b + 1] = op; le16(b, f) end
  b[#b + 1] = 0x02
  runScript(b); F.idle(20)
end
local function setFlags(flags) flagScript(0x29, flags) end
local function clearFlags(flags) flagScript(0x2A, flags) end
local function createMon(species, level)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  le16(b, 84); for _ = 2, 4 do le16(b, 0) end
  b[#b + 1] = 0x02
  runScript(b); F.idle(20)
  return F.r8(S.gPartiesCount)
end
local function removeItem(id, qty)
  runScript({ 0x45, id & 0xFF, id >> 8, qty & 0xFF, qty >> 8, 0x02 }); F.idle(10)
end

local function flag(f) return (F.r8(F.sb1() + S.SaveBlock1.flags + f // 8) >> (f % 8)) & 1 == 1 end
local function seen(natDex)
  local n = natDex - 1
  return (F.r8(F.sb1() + S.SaveBlock1.dexSeen + n // 8) >> (n % 8)) & 1 == 1
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function awaitControl(budget)
  for i = 1, budget or 600 do
    if hasControl() then return true end
    if i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return hasControl()
end

local function metatileRaw(x, y)
  local width = F.r32(S.gBackupMapLayout + S.BackupMapLayout.width)
  local map = F.r32(S.gBackupMapLayout + S.BackupMapLayout.map)
  local o = S.BackupMapLayout.mapOffset
  return F.r16(map + ((x + o) + (y + o) * width) * 2)
end
local function metatileAt(x, y) return (metatileRaw(x, y) >> S.Metatiles.idShift) & S.Metatiles.idMask end
local function monitor() return metatileAt(4, 5) end
local function monitorSolid() return (metatileRaw(4, 5) >> 10) & 3 ~= 0 end

local function objByLocal(id)
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) ~= 0 and F.r8(o + 8) == id then return o end
  end
end
local function objPos(id)
  local o = objByLocal(id)
  if not o then return nil end
  return F.rs16(o + 0x10) - 7, F.rs16(o + 0x12) - 7
end

local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride) end
local function bagKey() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function pocketDump(p)
  local ptr, t = pocketPtr(p), {}
  for s = 0, F.pocketCap(p) - 1 do t[#t + 1] = F.r16(ptr + s * 4) .. "x" .. (F.r16(ptr + s * 4 + 2) ~ bagKey()) end
  return table.concat(t, ",")
end
local function partyHash()
  local n = F.r8(S.gPartiesCount)
  local h = n
  for i = 0, n * S.Pokemon.size - 1, 4 do h = (h * 31 + F.r32(S.gParties + i)) & 0xFFFFFFFF end
  return h
end
local function state() return { party = partyHash(), money = F.money() } end
local function sameState(tag, s0)
  local s = state()
  F.check(tag .. ": party unchanged", s.party == s0.party, string.format("%08X vs %08X", s.party, s0.party))
  F.check(tag .. ": money unchanged", s.money == s0.money, s.money .. " vs " .. s0.money)
end

local function warpTo(x, y, tag)
  local b = { 0x39, COTTAGE[1], COTTAGE[2], 0xFF }
  le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 400 do
    F.idle(4)
    if F.reportCrash("warp") then break end
    if F.grp() == COTTAGE[1] and F.mapn() == COTTAGE[2] and F.ow() and hasControl() then
      F.idle(20); return true
    end
  end
  F.check(tag .. ": warped into the cottage", false, string.format("at %d.%d", F.grp(), F.mapn()))
  return false
end

-- Run whatever the player just started to the end, pressing A (or the given key stream).
local function playOut(tag, keyFn, budget)
  local started = false
  for _ = 1, 60 do
    F.idle(1)
    if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_RUNNING or F.r8(S.sLockFieldControls) ~= 0 then started = true; break end
  end
  for i = 1, budget or 6000 do
    if hasControl() then break end
    if keyFn then keyFn(i) elseif i % 12 == 0 then F.press("A", 2) else F.idle(1) end
    if i % 200 == 0 and F.reportCrash(tag) then break end
  end
  F.check(tag .. ": no crash screen", not F.reportCrash(tag))
  F.check(tag .. ": control returns", awaitControl(600))
  return started
end

local function driveSave()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == 1 and "done" or "failed"
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout"
end
local function softResetContinue(tag)
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({}); F.idle(60)
  local ok = F.boot(nil, true)
  F.check(tag .. ": continued to the field", ok)
  if ok then instantText(); F.check(tag .. ": control after Continue", awaitControl(600)) end
  return ok
end

-- Open the archive list at the PC and view one row (1..4) or leave it with B (row nil).
local function waitList()
  for _ = 1, 400 do
    F.idle(4)
    if F.r8(S.sMenu + S.Menu.maxCursorPos) == 4 and F.mcur() == 0 then return true end
    if F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING and hasControl() then return false end
    if F.r8(S.sMenu + S.Menu.maxCursorPos) ~= 4 then F.press("A", 2) end
  end
  return false
end

local function cottageCase(gender)
  local tag = gender == 0 and "male" or "female"
  if ONLY and ONLY ~= tag then return end
  F.L("== " .. tag .. " ==")
  F.w8(F.sb2() + S.SaveBlock2.playerGender, gender)
  -- A fresh cottage: Bill still a Clefairy, no ticket.
  clearFlags({ FLAG_HELPED_BILL, FLAG_GOT_SS_TICKET, FLAG_GOT_SS_TICKET_DUP })
  setFlags({ FLAG_HIDE_BILL_HUMAN })
  removeItem(ITEM_SS_TICKET, 1)
  local talkFrom = gender == 0 and { 9, 6, "Right" } or { 10, 5, "Down" }
  if not warpTo(talkFrom[1], talkFrom[2], tag) then return end
  instantText()
  local s0 = state()
  F.check(tag .. ": the Clefairy is in the cottage", objPos(LOCALID_BILL_CLEFAIRY) ~= nil)
  F.check(tag .. ": Bill is not", objPos(LOCALID_BILL_HUMAN) == nil)
  F.check(tag .. ": the monitor shows the PC", monitor() == MT_PC, string.format("%03X", monitor()))
  F.shot(tag .. "_cottage")

  -- Talk, answer NO first (B on the Yes/No), then let him walk into the teleporter.
  F.face(talkFrom[3]); F.press("A", 2)
  local saidNo = false
  playOut(tag .. " Bill asks for help", function(i)
    if not saidNo and F.r8(S.sMenu + S.Menu.maxCursorPos) == 1 and i > 20 then
      F.press("B", 2); saidNo = true
    elseif i % 12 == 0 then F.press("A", 2) else F.idle(1) end
  end)
  F.check(tag .. ": Bill is in the teleporter", flag(FLAG_TEMP_BILL_IN_TELEPORTER))
  F.check(tag .. ": the Clefairy is gone", objPos(LOCALID_BILL_CLEFAIRY) == nil and flag(FLAG_HIDE_BILL_CLEFAIRY))
  local px, py = F.pos()
  F.check(tag .. ": save with Bill in the teleporter", driveSave() == "done")
  if not softResetContinue(tag .. " teleporter") then return end
  local qx, qy = F.pos()
  F.check(tag .. ": same tile after Continue", qx == px and qy == py, string.format("(%d,%d) vs (%d,%d)", qx, qy, px, py))
  F.check(tag .. ": still in the teleporter after Continue", flag(FLAG_TEMP_BILL_IN_TELEPORTER))
  F.check(tag .. ": no Bill and no Clefairy after Continue", objPos(LOCALID_BILL_CLEFAIRY) == nil and objPos(LOCALID_BILL_HUMAN) == nil)
  sameState(tag .. " teleporter", s0)

  -- Walk to the PC.
  if gender == 1 then F.step("Down") end
  F.check(tag .. ": walked to the PC", F.leg(4, 6), string.format("(%d,%d)", F.pos()))
  F.face("Up")
  local seq, shotA, shotB = { monitor() }, false, false
  local camSeen = false
  F.press("A", 2)
  playOut(tag .. " cell separator", function(i)
    local m = monitor()
    if m ~= seq[#seq] then seq[#seq + 1] = m end
    if objByLocal(LOCALID_CAMERA) then camSeen = true end
    if m == MT_CELL_A and not shotA and #seq == 2 then F.idle(3); F.shot(tag .. "_cell_A"); shotA = true; return end
    if m == MT_CELL_B and not shotB then F.idle(3); F.shot(tag .. "_cell_B"); shotB = true; return end
    local r = rand(16)
    local keys = { "A", "B", "L", "R", "Start", "Select", "Up", "Down", "Left", "Right" }
    if r < #keys then joypad.set({ [keys[r + 1]] = true }) else joypad.set({}) end
    emu.frameadvance()
  end, 9000)
  local names = {}
  for k, v in ipairs(seq) do names[k] = string.format("%03X", v) end
  F.L("  monitor " .. table.concat(names, " "))
  local want = { MT_PC, MT_CELL_A }
  for _ = 1, 12 do want[#want + 1] = MT_CELL_B; want[#want + 1] = MT_CELL_A end
  want[#want + 1] = MT_PC
  local same = #seq == #want
  for k = 1, #want do same = same and seq[k] == want[k] end
  F.check(tag .. ": the monitor blinks A, B x12 and back to the PC", same, table.concat(names, " "))
  F.check(tag .. ": the camera panned", camSeen)
  F.check(tag .. ": the camera object is gone", objByLocal(LOCALID_CAMERA) == nil)
  F.check(tag .. ": the monitor is still solid", monitorSolid())
  F.check(tag .. ": helped Bill", flag(FLAG_HELPED_BILL) and not flag(FLAG_TEMP_BILL_IN_TELEPORTER))
  local bx, by = objPos(LOCALID_BILL_HUMAN)
  F.check(tag .. ": Bill stands in the middle of the room", bx == 7 and by == 6, tostring(bx) .. "," .. tostring(by))
  F.shot(tag .. "_after_separator")
  sameState(tag .. " separator", s0)

  -- Full Key Items pocket: the ticket is refused and nothing changes.
  local ptr, cap = pocketPtr(POCKET_KEY), F.pocketCap(POCKET_KEY)
  local saved = {}
  for s = 0, cap - 1 do saved[s] = { F.r16(ptr + s * 4), F.r16(ptr + s * 4 + 2) } end
  local id = 900
  for s = 0, cap - 1 do
    if saved[s][1] == 0 then
      while id == ITEM_SS_TICKET do id = id + 1 end
      F.w16(ptr + s * 4, id); F.w16(ptr + s * 4 + 2, 1 ~ bagKey()); id = id + 1
    end
  end
  local before = pocketDump(POCKET_KEY)
  F.step("Right"); F.step("Right")
  F.face("Right"); F.press("A", 2)
  playOut(tag .. " ticket refused")
  F.check(tag .. ": no ticket with a full pocket", not flag(FLAG_GOT_SS_TICKET) and F.itemCount(ITEM_SS_TICKET) == 0)
  F.check(tag .. ": the full pocket is unchanged", pocketDump(POCKET_KEY) == before)
  for s = 0, cap - 1 do F.w16(ptr + s * 4, saved[s][1]); F.w16(ptr + s * 4 + 2, saved[s][2]) end
  F.face("Right"); F.press("A", 2)
  playOut(tag .. " ticket given")
  F.check(tag .. ": the ticket with room", flag(FLAG_GOT_SS_TICKET) and F.itemCount(ITEM_SS_TICKET) == 1)
  F.check(tag .. ": the monitor shows the PC until re-entry", monitor() == MT_PC, string.format("%03X", monitor()))

  -- Leave and come back in through the door.
  -- The middle of the exit mat is the arrow warp: stand on it and hold Down.
  F.route({ { 6, 8 }, { 7, 8 }, { 7, 9 } }, tag .. "_mat")
  do local mx, my = F.pos(); F.L(string.format("  on the mat at (%d,%d) map %d.%d", mx, my, F.grp(), F.mapn())) end
  for _ = 1, 120 do
    if F.grp() ~= COTTAGE[1] or F.mapn() ~= COTTAGE[2] then break end
    joypad.set({ Down = true }); emu.frameadvance()
  end
  joypad.set({}); F.idle(60)
  awaitControl(600)
  do local mx, my = F.pos(); F.L(string.format("  after the mat at (%d,%d) map %d.%d", mx, my, F.grp(), F.mapn())) end
  F.shot(tag .. "_outside")
  F.check(tag .. ": left the cottage", F.grp() ~= COTTAGE[1] or F.mapn() ~= COTTAGE[2], string.format("%d.%d", F.grp(), F.mapn()))
  for _ = 1, 200 do
    if F.grp() == COTTAGE[1] and F.mapn() == COTTAGE[2] then break end
    joypad.set({ Up = true }); emu.frameadvance()
  end
  joypad.set({}); F.idle(60)
  awaitControl(600)
  F.idle(30)
  F.check(tag .. ": back in the cottage", F.grp() == COTTAGE[1] and F.mapn() == COTTAGE[2])
  F.check(tag .. ": the archive monitor", monitor() == MT_ARCHIVE and monitorSolid(), string.format("%03X", monitor()))
  F.shot(tag .. "_archive")
  local ex, ey = F.pos()
  F.check(tag .. ": walk to the PC again", F.route({ { ex, 7 }, { 4, 7 }, { 4, 6 } }, tag .. "_pc"))
  for row = 1, 4 do
    F.face("Up")
    F.w8(S.sMenu + S.Menu.maxCursorPos, 0)
    F.press("A", 2)
    local live = waitList()
    F.check(tag .. ": the list opens for row " .. row, live)
    if not live then break end
    F.idle(10)
    for _ = 1, row - 1 do F.press("Down", 2); F.idle(8) end
    F.check(tag .. ": cursor on row " .. row, F.mcur() == row - 1, tostring(F.mcur()))
    F.press("A", 2); F.idle(40)
    if row == 1 then F.shot(tag .. "_eevee") end
    F.press("A", 2)
    -- Back on the list: leave it with B.
    F.w8(S.sMenu + S.Menu.maxCursorPos, 0)
    if waitList() then F.press("B", 2) end
    awaitControl(600)
    F.check(tag .. ": seen " .. EEVEELUTIONS[row], seen(EEVEELUTIONS[row]))
  end
  F.check(tag .. ": the archive monitor after the list", monitor() == MT_ARCHIVE, string.format("%03X", monitor()))
  F.check(tag .. ": save in the archive", driveSave() == "done")
  if not softResetContinue(tag .. " archive") then return end
  F.check(tag .. ": the archive monitor after Continue", monitor() == MT_ARCHIVE and monitorSolid(), string.format("%03X", monitor()))
  F.face("Up")
  F.w8(S.sMenu + S.Menu.maxCursorPos, 0)
  F.press("A", 2)
  F.check(tag .. ": the list opens after Continue", waitList())
  F.press("B", 2)
  F.check(tag .. ": control after the list", awaitControl(600))
  F.check(tag .. ": the field is walkable", F.step("Down"))
  F.shot(tag .. "_end")
  sameState(tag .. " end", s0)
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  instantText()
  F.check("one Pokemon in the party", createMon(25, 10) == 1)
  for _, g in ipairs({ 0, 1 }) do
    local ok, err = pcall(cottageCase, g)
    if not ok then F.check("case " .. g .. " ran without a Lua error", false, tostring(err)) end
  end
  F.finish()
end)

-- The Hall of Fame, Trainer Hill and recorded battle sectors damaged one at a time, then the viewers.
--
-- Sectors 28 to 31 sit outside the two save slots and are checked only by the code that reads them:
-- the Hall of Fame by each sector's signature and checksum, Trainer Hill and the recorded battle by
-- a sentinel word and their own byte sums. A fresh hub game is inducted in Kanto (so the PC offers
-- HALL OF FAME), gets the Frontier Pass and saves; the recorded battle in
-- fixtures/palace_legacy_record.srm (sector 31, independent of the slot) is copied into that flash.
-- Each case damages one sector of the image, swaps it into the cartridge and resets. The boot must
-- load the save with no error window, CONTINUE must reach the field, and then, with real input:
--   * HALL OF FAME at the Viridian PC (Kanto's viewer) and the Cherrygrove PC (Emerald's viewer):
--     an intact Hall of Fame shows its one record and leaves with B; a damaged one must say the data
--     is corrupted and hand back to the PC menu on A;
--   * the Frontier Pass's Battle Record: an intact record must play and quit back to the pass; a
--     damaged one must leave the pass without a record, and A on it must start nothing;
-- and the field must come back with control after each.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/SpecialSectorDamage.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "SpecialSectorDamage")

local HUB_GROUP = 100
local USM_ICO_SAVE, USM_ICO_TRAINER = 7, 5
local SENTINEL = 0xFFFF
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local EMPTY, OK, CORRUPT, ERROR = 0, 1, 2, 0xFF
local STATUS_NAME = { [EMPTY] = "EMPTY", [OK] = "OK", [CORRUPT] = "CORRUPT", [ERROR] = "ERROR" }
local SECTOR, HOF_1, HOF_2, HILL, RECORD = 0x1000, 28, 29, 30, 31
local SPECIAL_SENTINEL = 0xB39D
local SPECIES_MEWTWO, SPECIES_PIDGEY = 150, 16
local HOF_MON_SIZE, HOF_TEAM_SIZE = 24, 24 * 6
local FLAG_SYS_POKEMON_GET, FLAG_SYS_FRONTIER_PASS = 0x948, 0x948 + 0x72
local FRONTIER, PALACE_LOBBY = 26, 22
local CURSOR_AREA_RECORD = 3
local PASS_CURSOR_AREA, PASS_FLAGS = 12, 14
local KANTO_HOF = { 35, 80, 5, 12 }
local VIRIDIAN_PC = { 39, 4, 11, 2 }
local CHERRYGROVE_PC = { 77, 0, 11, 2 }
local OUT = os.getenv("PW_OUT") or "./"
local LIVE = OUT .. "../emulator/Verify1.sav"

local rngState = tonumber(os.getenv("PW_SSD_SEED") or "") or 1931
local function rnd(n)
  rngState = (rngState * 1103515245 + 12345) & 0x7FFFFFFF
  return rngState % n
end
F.L("  seed " .. rngState)

-- ---- flash images ----------------------------------------------------------------------------
local function readFile(p) local f = io.open(p, "rb"); if not f then return nil end local s = f:read("a"); f:close(); return s end
local function writeFile(p, s) local f = assert(io.open(p, "wb")); f:write(s); f:close() end
local function sector(img, n) return img:sub(n * SECTOR + 1, (n + 1) * SECTOR) end
local function withSector(img, n, s) return img:sub(1, n * SECTOR) .. s .. img:sub((n + 1) * SECTOR + 1) end
local function flip(s, off) return s:sub(1, off) .. string.char(s:byte(off + 1) ~ 0xFF) .. s:sub(off + 2) end

-- ---- driving ---------------------------------------------------------------------------------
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
end
local function createMon(species, level)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, 0)
  b[#b + 1] = 0x02
  runScript(b); F.idle(20)
end
local function setFlag(id)
  local a = F.sb1() + S.SaveBlock1.flags + id // 8
  F.w8(a, F.r8(a) | (1 << (id % 8)))
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
-- Control that holds for a second; any running scene is paged with B.
local function settle(budget)
  local held = 0
  for i = 1, budget or 3000 do
    if hasControl() then held = held + 1 else held = 0 end
    if held >= 60 then return true end
    if held == 0 and i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return false
end
local function warpScript(p)
  local b = { 0x39, p[1], p[2], 0xFF }
  le16(b, p[3]); le16(b, p[4]); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 400 do
    F.idle(4)
    if F.reportCrash("warp") then return false end
    if F.grp() == p[1] and F.mapn() == p[2] and F.ow() then return true end
  end
  return false
end
local function findTask(fn)
  for i = 0, S.Task.count - 1 do
    local task = S.gTasks + i * S.Task.stride
    if F.r8(task + S.Task.isActive) ~= 0 and (F.r32(task + S.Task.func) & ~1) == (fn & ~1) then return task end
  end
end
local function cb(addr) return F.cb2() == (addr & ~1) end

local function driveSave()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  local c0 = F.r32(S.gSaveCounter)
  if not settle(600) then return "nocontrol" end
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL and F.r32(S.gSaveCounter) ~= c0 then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == OK and "done" or "failed"
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout"
end

local STOP = {}
for _, k in ipairs({ "CB2_InitCopyrightScreenAfterBootup", "CB2_InitTitleScreen", "CB2_WorldTitleScreen",
    "CB2_InitMainMenu", "CB2_MainMenu" }) do
  if S[k] then STOP[S[k] & ~1] = k end
end
local function induct(room)
  if not warpScript(room) then return false, "no warp" end
  for i = 1, 40000 do
    if i % 10 == 0 and F.reportCrash("induction") then return false, "crash" end
    if STOP[F.cb2()] then
      F.idle(30)
      return F.boot(nil, true) and settle(), "continue"
    end
    if i % 12 == 0 then F.press("A", 2) else F.idle(1) end
  end
  return false, string.format("cb2=%08X", F.cb2())
end

-- Reset into the main menu and read its verdict; any error window is paged with A and noted.
local function toMenu(tag)
  client.reboot_core()
  local menu, errSeen = nil, false
  for frame = 1, 9000 do
    menu = findTask(S.Task_HandleMainMenuInput)
    if menu then break end
    if frame % 300 == 0 and F.noteCrash(tag .. "_menu") then break end
    if findTask(S.Task_WaitForSaveFileErrorWindow) then
      errSeen = true
      joypad.set(frame % 40 < 2 and { A = true } or {})
    elseif not errSeen and frame % 18 < 2 then
      joypad.set({ A = true })
    else
      joypad.set({})
    end
    emu.frameadvance()
  end
  joypad.set({})
  if not menu then F.shot(tag .. "_nomenu"); return nil end
  F.idle(20)
  local v = { status = F.r16(S.gSaveFileStatus), err = errSeen, counter = F.r32(S.gSaveCounter) }
  F.L(string.format("  %s: status=%s window=%s counter=%d", tag, STATUS_NAME[v.status] or tostring(v.status),
    tostring(v.err), v.counter))
  return v
end

-- ---- Hall of Fame viewers --------------------------------------------------------------------
-- Either viewer's input task: data[1] page number 1..3 and data[4] member count 1..6, off the field.
local function viewerInput()
  for i = 0, S.Task.count - 1 do
    local t = S.gTasks + i * S.Task.stride
    if F.r8(t + S.Task.isActive) ~= 0 and F.r16(t + S.Task.data + 2) >= 1 and F.r16(t + S.Task.data + 2) <= 3
       and F.r16(t + S.Task.data + 8) >= 1 and F.r16(t + S.Task.data + 8) <= 6 and not F.ow() then
      return t
    end
  end
end
local function firstRecordSpecies()
  local buf = F.r32(S.gHoFSaveBuffer)
  if buf < 0x02000000 or buf >= 0x02040000 then return nil end
  local team = {}
  for m = 0, 5 do
    local sp = F.r16(buf + m * HOF_MON_SIZE + 8) >> 1
    if sp ~= 0 then team[#team + 1] = sp end
  end
  return table.concat(team, "/")
end
local function backAtPcMenu()
  for _ = 1, 600 do
    F.idle(3)
    if F.reportCrash("pc_menu") then return false end
    if F.ow() and F.taskLive(S.Task_HandleMultichoiceInput) and F.r8(S.sMenu + S.Menu.maxCursorPos) == 3 then return true end
  end
  return false
end

-- Opens HALL OF FAME at a PC. Intact: the viewer's page with the inducted team, left with B.
-- Damaged: no page, a message, and A hands back to the PC menu.
local function hofViewer(tag, pc, intact)
  if not F.check(tag .. ": reached the PC", warpScript(pc) and settle(), string.format("%d.%d", F.grp(), F.mapn())) then return end
  instantText()
  F.face("Up")
  F.press("A", 2)
  local live = false
  for _ = 1, 120 do
    F.idle(10)
    if F.taskLive(S.Task_HandleMultichoiceInput) and F.r8(S.sMenu + S.Menu.maxCursorPos) == 3 then live = true; break end
    F.press("A", 2)
  end
  if not F.check(tag .. ": the PC menu offers HALL OF FAME", live) then F.shot(tag .. "_no_pc_menu"); settle(); return end
  F.idle(20)
  for _ = 1, 8 do
    if F.mcur() == 2 then break end
    F.press("Down", 2); F.idle(12)
  end
  F.press("A", 2)
  local t
  for _ = 1, 300 do
    F.idle(5)
    if F.reportCrash(tag) then return end
    t = viewerInput()
    if t then break end
  end
  F.idle(60)
  F.shot(tag .. "_viewer")
  if intact then
    local team = firstRecordSpecies()
    F.check(tag .. ": the viewer shows the inducted team", t ~= nil and team == SPECIES_MEWTWO .. "/" .. SPECIES_PIDGEY,
      string.format("page=%s team=%s", tostring(t ~= nil), tostring(team)))
    F.press("B", 2)
  else
    F.check(tag .. ": a damaged Hall of Fame opens no record page", t == nil and not F.ow(),
      string.format("page=%s ow=%s cb2=%08X", tostring(t ~= nil), tostring(F.ow()), F.cb2()))
    F.press("A", 2)
  end
  F.check(tag .. ": the viewer hands back to the PC menu", backAtPcMenu(), string.format("cb2=%08X", F.cb2()))
  F.press("B", 2); F.idle(40)
  F.check(tag .. ": control after logging off", settle())
end

-- ---- Frontier Pass Battle Record -------------------------------------------------------------
local function passData() return F.r32(S.sPassData) end
local function openBattleRecord()
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_TRAINER) then return false end
  F.press("A", 2); F.idle(200)
  -- The pass cursor moves 2 px a frame; from where it opens at the Frontier this lands on Battle Record.
  for _ = 1, 60 do joypad.set({ Left = true }); emu.frameadvance() end
  for _ = 1, 25 do joypad.set({ Down = true }); emu.frameadvance() end
  for _ = 1, 6 do joypad.set({ Up = true }); emu.frameadvance() end
  joypad.set({})
  F.idle(20)
  return cb(S.CB2_FrontierPass) and passData() ~= 0 and F.r8(passData() + PASS_CURSOR_AREA) == CURSOR_AREA_RECORD
end
local function inBattle() return cb(S.BattleMainCB2) end

local function battleRecord(tag, intact)
  if not F.check(tag .. ": reached the Frontier", F.warpTo(0, 2, 6, 0, 2, 2, 0, 0, 0, FRONTIER, PALACE_LOBBY, tag) and settle()) then
    return
  end
  if not F.check(tag .. ": the Start menu opens the Frontier Pass on Battle Record", openBattleRecord(),
      string.format("cb2=%08X area=%d", F.cb2(), passData() ~= 0 and F.r8(passData() + PASS_CURSOR_AREA) or -1)) then
    F.shot(tag .. "_no_pass"); settle(); return
  end
  local has = F.r8(passData() + PASS_FLAGS) & 1
  F.shot(tag .. "_pass")
  F.check(tag .. ": the pass " .. (intact and "has" or "has no") .. " Battle Record", (has == 1) == intact, "hasBattleRecord=" .. has)
  F.press("A", 2)
  local battled = false
  for f = 1, 3000 do
    if F.reportCrash(tag) then return end
    if inBattle() then battled = true; break end
    F.idle(1)
  end
  if intact then
    F.check(tag .. ": the record plays", battled, string.format("cb2=%08X", F.cb2()))
    F.idle(240)
    F.shot(tag .. "_playback")
    for _ = 1, 400 do
      if not inBattle() then break end
      joypad.set({ B = true }); emu.frameadvance(); joypad.set({}); F.idle(4)
    end
  else
    F.check(tag .. ": A on a missing record starts nothing", not battled and cb(S.CB2_FrontierPass), string.format("cb2=%08X", F.cb2()))
  end
  local back = false
  for _ = 1, 3000 do
    if F.reportCrash(tag) then return end
    if cb(S.CB2_FrontierPass) and passData() ~= 0 then back = true; break end
    F.idle(1)
  end
  F.check(tag .. ": back on the Frontier Pass", back, string.format("cb2=%08X", F.cb2()))
  F.idle(60)
  F.press("B", 2)
  F.check(tag .. ": the pass closes to the field with control", settle(), string.format("cb2=%08X", F.cb2()))
end

-- ---- cases -----------------------------------------------------------------------------------
F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  instantText()
  createMon(SPECIES_MEWTWO, 70)
  createMon(SPECIES_PIDGEY, 30)
  local inducted, how = induct(KANTO_HOF)
  if not F.check("setup: the Kanto induction and CONTINUE", inducted, how) then F.shot("setup_induction"); F.finish(); return end
  instantText()
  setFlag(FLAG_SYS_POKEMON_GET)
  setFlag(FLAG_SYS_FRONTIER_PASS)
  local st = driveSave()
  if not F.check("setup: the hub game saves", st == "done", st) then F.finish(); return end
  local counter = F.r32(S.gSaveCounter)
  local live = readFile(LIVE)
  local fixture = readFile(here .. "fixtures/palace_legacy_record.srm")
  if not F.check("setup: the flash and the record fixture read", live and fixture and #live >= 32 * SECTOR and #fixture >= 32 * SECTOR) then
    F.finish(); return
  end
  local base = withSector(live, RECORD, sector(fixture, RECORD))
  F.check("setup: the base image has a Hall of Fame and a record",
    string.unpack("<I4", sector(base, HOF_1), 0xFF9) == 0x08012025 and string.unpack("<I4", sector(base, RECORD), 1) == SPECIAL_SENTINEL)

  local hofByte = 4 + rnd(HOF_TEAM_SIZE - 4)
  local cases = {
    { tag = "intact", hof = true, record = true, img = base },
    { tag = "hof1_flip", hof = false, record = true, img = withSector(base, HOF_1, flip(sector(base, HOF_1), hofByte)) },
    { tag = "hof2_flip", hof = false, record = true, img = withSector(base, HOF_2, flip(sector(base, HOF_2), rnd(3968))) },
    { tag = "hof2_erased", hof = false, record = true, img = withSector(base, HOF_2, string.rep("\255", SECTOR)) },
    { tag = "hill_garbage", hof = true, record = true,
      img = withSector(base, HILL, string.pack("<I4", SPECIAL_SENTINEL) .. string.rep("\90", SECTOR - 4)) },
    { tag = "record_flip", hof = true, record = false, img = withSector(base, RECORD, flip(sector(base, RECORD), 4 + rnd(512))) },
    { tag = "record_sentinel", hof = true, record = false, img = withSector(base, RECORD, flip(sector(base, RECORD), 0)) },
  }
  for _, c in ipairs(cases) do
    F.L("== " .. c.tag .. " ==")
    local p = OUT .. c.tag .. ".sav"
    writeFile(p, c.img)
    client.loadsave(p)
    local v = toMenu(c.tag)
    if not F.check(c.tag .. ": the save loads with no error window", v and v.status == OK and not v.err and v.counter == counter,
        v and string.format("status=%s window=%s counter=%d", STATUS_NAME[v.status] or "?", tostring(v.err), v.counter)) then
      break
    end
    if not F.check(c.tag .. ": CONTINUE reaches the field", F.boot(nil, true) and settle()) then break end
    instantText()
    hofViewer(c.tag .. "_kanto_pc", VIRIDIAN_PC, c.hof)
    hofViewer(c.tag .. "_johto_pc", CHERRYGROVE_PC, c.hof)
    battleRecord(c.tag .. "_record", c.record)
  end
  F.finish()
end)

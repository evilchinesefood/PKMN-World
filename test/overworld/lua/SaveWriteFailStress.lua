-- Flash writes that fail, played through the real save paths and the save-failed screen.
--
-- The flash driver programs a sector through the ProgramFlashSector pointer and then verifies it.
-- The suite points that pointer (and, for a sector that cannot even be wiped, ProgramFlashByte) at
-- a small Thumb stub written above the IWRAM .bss end. For the chosen physical sector (or every
-- sector) the stub returns without touching the flash: "will not verify" returns success, so the
-- read-back differs; "will not erase" returns an error. Every other sector tail-calls the driver.
-- A transient fault restores the real pointer as soon as the save-failed screen opens, so the
-- screen's own retry writes normally; a permanent fault stays until the console resets.
--
-- Every save-failed screen is followed by its CB2 and each message that waits for A is shot after
-- its window draws. While it waits, the heap must still be one intact ring of blocks: the screen's
-- text window tiles live in a heap buffer, and one that is too small writes over the next block.
--
-- Five cases.tsv rows; the wrappers SaveWriteFailHofKanto.lua, SaveWriteFailHofHoenn.lua,
-- SaveWriteFailFrontier.lua and SaveWriteFailDamagedNewest.lua set PW_SWF_PART:
--   SaveWriteFailStress    Start-menu saves: a sector that will not verify, will not erase, every
--                          sector dead, a sector that cannot be wiped either, and two transient
--                          faults. The next boot must load the save the fault left behind, and
--                          CONTINUE must land on that save's tile.
--   SaveWriteFailHofKanto  The Kanto induction with a transient fault on the first Hall of Fame
--                          sector, then the Hoenn induction with a permanent one. The screen must
--                          hand back to the induction, which must reach its soft reset.
--   SaveWriteFailHofHoenn  A clean Kanto induction, then the Hoenn induction with a transient fault
--                          on the first Hall of Fame sector: the retry must complete the save and the
--                          sector must keep the Kanto team and the Hoenn one.
--   SaveWriteFailFrontier  The Battle Tower lobby resuming a paused challenge through SAVE_LINK, with
--                          a permanent and then a transient fault (see frontierSaves below).
--   SaveWriteFailDamagedNewest  Start-menu saves over a cart whose newest slot has one damaged byte, so
--                          the save rewrites a slot whose old sectors carry its own counter: the
--                          erase ahead of the save failing alone (the save completes), and the
--                          first, a middle, the last or every sector dead, wipeable or not, in
--                          either slot. The screen must report the failure and the next boot must
--                          load the older save, never the new sectors completed by the old one that
--                          could not be replaced.
--
-- After a permanent fault in a Start-menu save no byte outside the slot being written may have changed,
-- and once the fault is gone the next save must complete and load.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/SaveWriteFailStress.lua <rom>, or a wrapper.

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = PW_SWF_PART or "SaveWriteFailStress"
local F = require("lib").new(S, CASE)

local HUB_GROUP = 100
local USM_ICO_SAVE = 7
local SENTINEL = 0xFFFF
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local EMPTY, OK, CORRUPT, ERROR = 0, 1, 2, 0xFF
local STATUS_NAME = { [EMPTY] = "EMPTY", [OK] = "OK", [CORRUPT] = "CORRUPT", [ERROR] = "ERROR" }
local ALL = -1
local SECTOR, SIG, HOF_1, HOF_TEAM_SIZE = 0x1000, 0x08012025, 28, 144
local SPECIES_MEWTWO = 150
local LIVE = (os.getenv("PW_OUT") or "./") .. "../emulator/Verify1.sav"
local HOENN_HOF = { 16, 11, 7, 16 }
local KANTO_HOF = { 35, 80, 5, 12 }
local MALLOC_MAGIC, BLOCK_HEADER = 0xA3A3, 16

local function cb2() return F.r32(S.gMain + 4) & ~1 end
local function is(fn) return cb2() == fn & ~1 end

-- ---- fault injection -------------------------------------------------------------------------
local stubBase = (S.__bss_end + 15) & ~15
local saved = {}
-- Thumb: cmp r0,#n / beq bad (b bad for every sector) / ldr r2,orig / bx r2 / bad: movs r0,#ret / bx lr
local function install(ptr, slot, sector, ret)
  local at = stubBase + slot * 16
  local orig = saved[ptr] or F.r32(ptr)
  saved[ptr] = orig
  local words = { 0x2800 | (sector == ALL and 0 or sector), sector == ALL and 0xE001 or 0xD001, 0x4A01, 0x4710, 0x2000 | ret, 0x4770 }
  for i, w in ipairs(words) do F.w16(at + (i - 1) * 2, w) end
  F.w32(at + 12, orig)
  F.w32(ptr, at | 1)
end
local function restore()
  for ptr, orig in pairs(saved) do
    if F.r32(ptr) ~= orig then F.w32(ptr, orig) end
  end
  saved = {}
end

-- ---- heap ------------------------------------------------------------------------------------
-- Walk the allocator's ring from gHeap: every header carries the magic, links back to the block
-- before it and lies inside the heap, and the ring closes. Returns ok and a census.
local function heapCheck()
  local free, used, b, prev = 0, 0, S.gHeap, nil
  for _ = 1, 4096 do
    if b < S.gHeap or b >= S.gHeap + 0x40000 then return false, string.format("block %08X outside the heap", b) end
    if F.r16(b + 2) ~= MALLOC_MAGIC then return false, string.format("block %08X magic %04X", b, F.r16(b + 2)) end
    if prev and F.r32(b + 8) ~= prev then return false, string.format("block %08X prev %08X want %08X", b, F.r32(b + 8), prev) end
    local size = F.r32(b + 4) & 0x3FFFF
    if F.r16(b) & 1 == 0 then free = free + size else used = used + 1 end
    prev, b = b, F.r32(b + 12)
    if b == S.gHeap then return true, string.format("free=%d blocks=%d", free, used) end
  end
  return false, "the ring does not close"
end

-- ---- driving ---------------------------------------------------------------------------------
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function awaitControl(budget)
  for i = 1, budget or 600 do
    if hasControl() then return true end
    if i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return hasControl()
end

-- Control that holds for a full second: arrival messages start a few frames after CONTINUE.
-- button pages any scene that is running (A for one that asks a question).
local function settle(budget, button)
  local held = 0
  for i = 1, budget or 3000 do
    if hasControl() then held = held + 1 else held = 0 end
    if held >= 60 then return true end
    if held == 0 and i % 30 == 0 then F.press(button or "B", 2) else F.idle(1) end
  end
  return false
end

local function findTask(fn)
  for i = 0, S.Task.count - 1 do
    local task = S.gTasks + i * S.Task.stride
    if F.r8(task + S.Task.isActive) ~= 0 and (F.r32(task + S.Task.func) & ~1) == (fn & ~1) then return task end
  end
end

-- Open SAVE from the Start menu and confirm. Stops pressing the moment the save-failed screen takes
-- over, so no confirmation press can land on it. Returns "done", "failscreen" or a stall reason.
local function startSave()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  if not awaitControl(300) then return "nocontrol" end
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if is(S.CB2_SaveFailedScreen) then return "failscreen" end
    if F.r16(S.gSaveAttemptStatus) == OK then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return "done"
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout"
end

-- Follow the save-failed screen to its end. onOpen runs once when it opens (a transient fault is
-- lifted there). Each CB2 that waits for A is shot after its text settles, the heap is checked,
-- then A is pressed. Returns the waiting screens in order and the damaged-sector bits at the end.
local function followFailScreen(tag, onOpen)
  local waits = { [S.CB2_GameplayCannotBeContinued & ~1] = "cannot_continue",
    [S.CB2_FadeAndReturnToTitleScreen & ~1] = "return_to_title" }
  local seen, damaged, opened, openFrames = {}, 0, false, 0
  for _ = 1, 6000 do
    local c = cb2()
    if c == S.CB2_SaveFailedScreen & ~1 then
      if not opened then opened = true; if onOpen then onOpen() end end
      openFrames = openFrames + 1
      if openFrames == 15 then F.shot(tag .. "_checking") end
    end
    local w = waits[c]
    if w then
      F.idle(90)
      damaged = F.r32(S.gDamagedSaveSectors)
      seen[#seen + 1] = w
      F.shot(tag .. "_" .. w)
      local ok, detail = heapCheck()
      F.check(tag .. ": the heap is intact on the " .. w .. " screen", ok, detail)
      F.press("A", 2)
      F.idle(4)
      if waits[cb2()] == w then F.L("  " .. tag .. ": A did not leave " .. w); break end
    elseif opened and c ~= S.CB2_SaveFailedScreen & ~1 and c ~= S.CB2_WipeSave & ~1 then
      break
    else
      F.idle(1)
    end
    if F.reportCrash(tag) then break end
  end
  F.L(string.format("  %s: screens=%s damaged=0x%08X then cb2=%08X", tag, table.concat(seen, ","), damaged, cb2()))
  return table.concat(seen, ","), damaged
end

-- Reset into the main menu (power cycle unless keepPower) and read its verdict.
local function toMenu(tag, keepPower)
  if not keepPower then client.reboot_core() end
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
  if not menu then F.shot(tag .. "_nomenu"); F.L("  " .. tag .. ": no main menu"); return nil end
  F.idle(20)
  local v = { status = F.r16(S.gSaveFileStatus), err = errSeen, menuType = F.r16(menu + S.Task.data), counter = F.r32(S.gSaveCounter) }
  F.L(string.format("  %s: status=%s window=%s menu=%d counter=%d", tag, STATUS_NAME[v.status] or tostring(v.status),
    tostring(v.err), v.menuType, v.counter))
  return v
end

local function continueTo(tag, tile)
  local ok = F.boot(nil, true) and awaitControl(1200)
  if F.reportCrash(tag) then ok = false end
  local x, y = F.pos()
  return F.check(tag .. ": CONTINUE lands on " .. string.format("(%d,%d)", tile[1], tile[2]) .. " with control",
    ok and x == tile[1] and y == tile[2], string.format("(%d,%d)", x, y))
end

local function stepAside()
  if not F.step("Down") then if not F.step("Up") then if not F.step("Left") then F.step("Right") end end end
  return { F.pos() }
end

-- ---- what a failed save may touch ------------------------------------------------------------
-- client.loadsave makes the loaded file the one the flash writes through to.
local cart = LIVE
local function image() local f = assert(io.open(cart, "rb")); local s = f:read("a"); f:close(); return s:sub(1, 32 * SECTOR) end
-- A save writes slot counter % 2. Every byte outside that slot must survive a save that fails.
local function onlySlotChanged(tag, before, slot, noneWritten)
  F.idle(200)
  local after, outside, inside = image(), {}, 0
  for n = 0, 31 do
    if before:sub(n * SECTOR + 1, (n + 1) * SECTOR) ~= after:sub(n * SECTOR + 1, (n + 1) * SECTOR) then
      if n // 14 == slot then inside = inside + 1 else outside[#outside + 1] = n end
    end
  end
  F.check(tag .. ": the failed save changes nothing outside its own slot", #outside == 0 and (inside > 0 or noneWritten),
    string.format("%d changed in slot %d, outside: %s", inside, slot, table.concat(outside, ",")))
end

-- ---- Start-menu saves ------------------------------------------------------------------------
-- With the fault gone, the next Start-menu save must complete and load.
local function saveAgain(tag, tile, counter)
  local st = startSave()
  local v = toMenu(tag .. "_again")
  F.check(tag .. ": the next save completes and loads cleanly",
    st == "done" and v and v.status == OK and not v.err and v.counter == counter,
    st .. (v and string.format(" status=%s counter=%d want %d", STATUS_NAME[v.status] or "?", v.counter, counter) or ""))
  return v and continueTo(tag .. "_again", tile)
end

local function startMenuSaves()
  local tile1 = { F.pos() }
  local a = startSave()
  local tile2 = stepAside()
  local b = startSave()
  F.check("the hub game saves twice", a == "done" and b == "done" and F.r32(S.gSaveCounter) == 2,
    a .. "," .. b .. " from " .. tile1[1] .. "," .. tile1[2])
  -- id is the logical sector whose physical home in the slot being written fails. SaveBlock2 (id 0)
  -- holds the play time, so its new bytes always differ from what the flash holds, and a write that
  -- "will not verify" is seen as one. The unwipeable case runs first, while the slot still holds the
  -- older save, because a sector already wiped to zero passes the wipe check.
  local cases = {
    { tag = "normal_unwipeable", id = 0, ret = 0, unwipeable = true },
    { tag = "normal_verify_permanent", id = 0, ret = 0 },
    { tag = "normal_erase_permanent", id = 9, ret = 1 },
    { tag = "normal_all_permanent", id = ALL, ret = 1 },
    { tag = "normal_verify_transient", id = 0, ret = 0, transient = true },
    { tag = "normal_erase_transient", id = 13, ret = 1, transient = true },
  }
  local tileSaved, counter = tile2, 2
  for _, c in ipairs(cases) do
    local tileTry = stepAside()
    local sector = c.id == ALL and ALL or ((counter + 1) % 2) * 14 + (c.id + F.r16(S.gLastWrittenSector) + 1) % 14
    F.L(string.format("  %s: sector %s ret %d from counter %d", c.tag, sector == ALL and "all" or tostring(sector), c.ret, counter))
    F.idle(200)
    local before = image()
    install(S.ProgramFlashSector, 0, sector, c.ret)
    if c.unwipeable then install(S.ProgramFlashByte, 1, sector, 0) end
    local st = startSave()
    if not F.check(c.tag .. ": the save opens the save-failed screen", st == "failscreen", st) then restore(); break end
    local seen, damaged = followFailScreen(c.tag, c.transient and restore or nil)
    restore()
    local want = c.unwipeable and "cannot_continue,return_to_title" or "return_to_title"
    F.check(c.tag .. ": the screen waits on " .. want, seen == want, seen)
    F.check(c.tag .. ": " .. (c.transient and "no" or "a") .. " damaged sector at the end", (damaged ~= 0) == not c.transient,
      string.format("0x%08X", damaged))
    local v = toMenu(c.tag .. "_reboot", true)
    if c.transient then
      F.check(c.tag .. ": the retried save loads cleanly", v and v.status == OK and not v.err and v.counter == counter + 1,
        v and string.format("status=%s counter=%d", STATUS_NAME[v.status] or "?", v.counter))
      tileSaved, counter = tileTry, counter + 1
    else
      onlySlotChanged(c.tag, before, (counter + 1) % 2)
      F.check(c.tag .. ": the save before the fault loads", v and (v.status == OK or v.status == ERROR) and v.counter == counter,
        v and string.format("status=%s counter=%d", STATUS_NAME[v.status] or "?", v.counter))
    end
    if not v or not continueTo(c.tag, tileSaved) then break end
    if not c.transient then
      tileSaved, counter = stepAside(), counter + 1
      if not saveAgain(c.tag, tileSaved, counter) then break end
    end
  end
end

-- ---- Start-menu saves over a damaged newest slot -----------------------------------------------
local function damagedNewest()
  local OUT = os.getenv("PW_OUT") or "./"
  local tiles, shots = {}, {}
  for n = 1, 3 do
    if n > 1 then stepAside() end
    tiles[n] = { F.pos() }
    local st = startSave()
    F.idle(200)
    if not F.check("save " .. n .. " of the hub game", st == "done" and F.r32(S.gSaveCounter) == n, st) then return end
    shots[n] = image()
  end
  -- The cart whose newest save is number n (2 fills sectors 0 to 13, 3 fills 14 to 27), with one bad
  -- byte in id 5, and where each id sits in that slot.
  local function damaged(n)
    local first, base, home = 14 * (n % 2), shots[n], {}
    for k = first, first + 13 do home[string.unpack("<I2", base, k * SECTOR + 0xFF5)] = k end
    local at = home[5] * SECTOR + 101
    return base:sub(1, at - 1) .. string.char(base:byte(at) ~ 0xFF) .. base:sub(at + 1), home
  end
  -- id: the logical sector that is dead; at: the physical one, counted from the slot's first; neither:
  -- every sector of the slot.
  local cases = {
    { tag = "early_erase_fails", n = 2, id = 13, eraseOnly = true },
    { tag = "last_dead", n = 2, id = 13 },
    { tag = "last_unwipeable", n = 2, id = 13, unwipeable = true },
    { tag = "middle_dead", n = 2, id = 7 },
    { tag = "middle_unwipeable", n = 2, id = 7, unwipeable = true },
    { tag = "first_unwipeable", n = 2, id = 0, unwipeable = true },
    { tag = "slot0_low_unwipeable", n = 2, at = 0, unwipeable = true },
    { tag = "slot0_high_unwipeable", n = 2, at = 13, unwipeable = true },
    { tag = "slot0_all_dead", n = 2 },
    { tag = "slot0_all_unwipeable", n = 2, unwipeable = true },
    { tag = "slot1_low_unwipeable", n = 3, at = 0, unwipeable = true },
    { tag = "slot1_high_unwipeable", n = 3, at = 13, unwipeable = true },
    { tag = "slot1_all_dead", n = 3 },
    { tag = "slot1_all_unwipeable", n = 3, unwipeable = true },
  }
  for _, c in ipairs(cases) do
    local base, home = damaged(c.n)
    local slot, tileOld = c.n % 2, tiles[c.n - 1]
    local whole = not c.id and not c.at
    local sector = whole and ALL or c.id and home[c.id] or 14 * slot + c.at
    local bits = whole and 0x3FFF << (14 * slot) or 1 << sector
    local p = OUT .. c.tag .. ".sav"
    local f = assert(io.open(p, "wb")); f:write(base); f:close()
    client.loadsave(p)
    cart = p
    local v = toMenu(c.tag .. "_start")
    if not F.check(c.tag .. ": the boot falls back to the older save", v and v.status == ERROR and v.counter == c.n - 1) then return end
    if not continueTo(c.tag .. "_start", tileOld) then return end
    local tileTry = stepAside()
    F.idle(200)
    local before = image()
    -- With the whole slot dead the erase stays real, so one aimed at the good slot would show.
    if not whole then install(S.EraseFlashSector, 2, sector, 1) end
    if not c.eraseOnly then install(S.ProgramFlashSector, 0, sector, 1) end
    if c.unwipeable then install(S.ProgramFlashByte, 1, sector, 0) end
    local st = startSave()
    if c.eraseOnly then
      restore()
      F.check(c.tag .. ": the save completes", st == "done", st)
      v = toMenu(c.tag .. "_reboot")
      F.check(c.tag .. ": the new save loads cleanly", v and v.status == OK and not v.err and v.counter == c.n,
        v and string.format("status=%s counter=%d", STATUS_NAME[v.status] or "?", v.counter))
      if not v or not continueTo(c.tag, tileTry) then return end
    else
      if not F.check(c.tag .. ": the save opens the save-failed screen", st == "failscreen", st) then restore(); return end
      local seen, reported = followFailScreen(c.tag)
      restore()
      local want = c.unwipeable and "cannot_continue,return_to_title" or "return_to_title"
      F.check(c.tag .. ": the screen reports the damaged memory", seen == want and reported == bits,
        string.format("%s 0x%08X want 0x%08X", seen, reported, bits))
      onlySlotChanged(c.tag, before, slot, whole and c.unwipeable)
      v = toMenu(c.tag .. "_reboot")
      -- A slot whose every sector is wiped reads as empty, so the older save then loads without a warning.
      F.check(c.tag .. ": the boot loads the older save", v and v.counter == c.n - 1
        and ((v.status == ERROR and v.err) or (whole and v.status == OK and not v.err)),
        v and string.format("status=%s window=%s counter=%d", STATUS_NAME[v.status] or "?", tostring(v.err), v.counter))
      if v and v.counter ~= c.n - 1 then F.shot(c.tag .. "_mix") end
      if v and continueTo(c.tag, tileOld) then saveAgain(c.tag, stepAside(), c.n) end
    end
  end
end

-- ---- Hall of Fame ----------------------------------------------------------------------------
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
local function readFile(p) local f = io.open(p, "rb"); if not f then return nil end local s = f:read("a"); f:close(); return s end
local function cksum(s, size)
  local t = 0
  for i = 0, size // 4 - 1 do t = (t + string.unpack("<I4", s, i * 4 + 1)) & 0xFFFFFFFF end
  return ((t >> 16) + t) & 0xFFFF
end
-- The first Hall of Fame sector as the game's loader sees it: the signature, the checksum it keeps
-- in the id field, and the species of each recorded team's first member.
local function hofSector()
  local img = readFile(LIVE)
  if not img or #img < (HOF_1 + 1) * SECTOR then return "no file", {} end
  local s = img:sub(HOF_1 * SECTOR + 1, (HOF_1 + 1) * SECTOR)
  local ck, _, sig = string.unpack("<I2I2I4", s, 0xFF5)
  if sig ~= SIG then return "no signature", {} end
  if ck ~= cksum(s, 3968) then return "bad checksum", {} end
  local teams = {}
  for t = 0, 3968 // HOF_TEAM_SIZE - 1 do
    local sp = string.unpack("<I2", s, t * HOF_TEAM_SIZE + 8 + 1) >> 1
    if sp == 0 then break end
    teams[#teams + 1] = sp
  end
  return "ok", teams
end
local STOP = {}
for _, k in ipairs({ "CB2_InitCopyrightScreenAfterBootup", "CB2_InitTitleScreen", "CB2_InitMainMenu", "CB2_MainMenu" }) do
  if S[k] then STOP[S[k] & ~1] = k end
end
local function pressUntil(pred, budget)
  for i = 1, budget do
    if pred() then return true end
    if i % 10 == 0 and F.reportCrash("hof") then return false end
    joypad.set(i % 12 == 0 and { A = true } or {})
    emu.frameadvance()
  end
  joypad.set({})
  return pred()
end

-- Warp into a Hall of Fame room and let its own script induct the party, pressing A. With a fault,
-- the induction's save must open the save-failed screen, the screen must hand back to the
-- induction, and the induction must end in its soft reset. keep is the team count the first Hall
-- of Fame sector must hold afterwards (nil: not checked).
local function hofCase(tag, room, fault, keep)
  local before = select(2, hofSector())
  F.L(string.format("  %s: %d team(s) recorded before", tag, #before))
  if fault then install(S.ProgramFlashSector, 0, fault.sector, fault.ret) end
  if not warpScript(room) then
    restore(); F.shot(tag .. "_nowarp")
    F.check(tag .. ": reached the Hall of Fame", false, string.format("grp=%d map=%d cb2=%08X", F.grp(), F.mapn(), cb2()))
    return false
  end
  local reached = pressUntil(function() return is(S.CB2_SaveFailedScreen) or STOP[cb2()] ~= nil end, 40000)
  if fault then
    if not F.check(tag .. ": the induction's save opens the save-failed screen", reached and is(S.CB2_SaveFailedScreen),
        string.format("cb2=%08X", cb2())) then restore(); return false end
    local seen, damaged = followFailScreen(tag, fault.transient and restore or nil)
    restore()
    if fault.transient then
      F.check(tag .. ": the retry completes the save", seen == "return_to_title" and damaged == 0,
        string.format("%s damaged=0x%08X", seen, damaged))
    else
      F.check(tag .. ": the screen reports the damaged memory", seen == "return_to_title" and damaged ~= 0,
        string.format("%s damaged=0x%08X", seen, damaged))
    end
    reached = pressUntil(function() return STOP[cb2()] ~= nil end, 40000)
  end
  local ok, detail = heapCheck()
  F.check(tag .. ": the induction ends in the soft reset", reached and STOP[cb2()] ~= nil,
    string.format("cb2=%08X heap %s %s", cb2(), ok and "intact" or "broken", detail))
  if not reached then F.shot(tag .. "_stuck") end
  F.idle(30)
  -- After a Hoenn induction CONTINUE opens in Birch's lab with the National Dex upgrade scene,
  -- which ends on a Johto starter choice, so it is paged with A.
  if not F.check(tag .. ": CONTINUE after the induction", F.boot(nil, true) and settle(12000, "A")) then
    local x, y = F.pos()
    F.shot(tag .. "_continue")
    F.L(string.format("  %s: after CONTINUE grp=%d map=%d (%d,%d) ow=%s lock=%d script=%d cb2=%08X", tag, F.grp(), F.mapn(),
      x, y, tostring(F.ow()), F.r8(S.sLockFieldControls), F.r8(S.sGlobalScriptContextStatus), cb2()))
  end
  local st, teams = hofSector()
  F.L(string.format("  %s: Hall of Fame sector %s, %d team(s)", tag, st, #teams))
  if keep then
    F.check(tag .. ": the first Hall of Fame sector holds " .. keep .. " team(s)", st == "ok" and #teams == keep
      and teams[#teams] == SPECIES_MEWTWO, string.format("%s teams=%d", st, #teams))
  end
  return reached
end

-- ---- Battle Frontier SAVE_LINK ---------------------------------------------------------------
-- The Battle Tower lobby resumes a paused challenge by saving through SaveGameFrontier, the
-- SAVE_LINK path every Frontier facility uses (a real link save needs a link). A party of three
-- saves by hand, a paused Lv. 50 singles challenge is seeded in RAM, and the warp into the lobby
-- plays ResumeChallenge, whose save fails. The screen has no game to hand back to, so it must say
-- the save completed but the game cannot continue and soft reset; the next boot must load the
-- retried save (transient) or the hand save before it (permanent), and CONTINUE must reach the field.
local FRONTIER_GROUP, TOWER_LOBBY, LOCALID_SINGLES = 26, 5, 1
local SB2_CHALLENGE_STATUS, SB2_CHALLENGE_FLAGS, SB2_SELECTED_MONS, SB2_CUR_BATTLE_NUM = 0xCA8, 0xCA9, 0xCAA, 0xCB2
local CHALLENGE_STATUS_PAUSED = 2
local VARS_START, VAR_FRONTIER_BATTLE_MODE, VAR_FRONTIER_FACILITY = 0x4000, 0x40CE, 0x40CF
local FLAG_SYS_GAME_CLEAR, FLAG_HOENN_CHAMPION = 0x94C, 0xA4A
local function setFlag(id)
  local a = F.sb1() + S.SaveBlock1.flags + id // 8
  F.w8(a, F.r8(a) | (1 << (id % 8)))
end
local function setVarRaw(id, v) F.w16(F.sb1() + S.SaveBlock1.vars + (id - VARS_START) * 2, v) end
local function seedPausedTower()
  setFlag(FLAG_SYS_GAME_CLEAR)
  setFlag(FLAG_HOENN_CHAMPION)
  F.w8(F.sb2() + SB2_CHALLENGE_STATUS, CHALLENGE_STATUS_PAUSED)
  F.w8(F.sb2() + SB2_CHALLENGE_FLAGS, (F.r8(F.sb2() + SB2_CHALLENGE_FLAGS) & 0xFC) | (1 << 2))
  for i = 0, 2 do F.w16(F.sb2() + SB2_SELECTED_MONS + i * 2, i + 1) end
  F.w16(F.sb2() + SB2_CUR_BATTLE_NUM, 1)
  setVarRaw(VAR_FRONTIER_BATTLE_MODE, 0)
  setVarRaw(VAR_FRONTIER_FACILITY, 0)
end

local function frontierCase(tag, ret, transient)
  local c0 = F.r32(S.gSaveCounter)
  local home = { F.pos() }
  seedPausedTower()
  local sector = ((c0 + 1) % 2) * 14 + (F.r16(S.gLastWrittenSector) + 1) % 14
  F.L(string.format("  %s: sector %d ret %d from counter %d", tag, sector, ret, c0))
  install(S.ProgramFlashSector, 0, sector, ret)
  local b = { 0x39, FRONTIER_GROUP, TOWER_LOBBY, 0xFF }
  le16(b, 12); le16(b, 9); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  local reached = false
  for i = 1, 6000 do
    F.w16(S.gSpecialVar_LastTalked, LOCALID_SINGLES)
    if is(S.CB2_SaveFailedScreen) then reached = true; break end
    if F.reportCrash(tag) then break end
    if i % 30 == 0 and F.grp() == FRONTIER_GROUP then F.press("A", 2) else F.idle(1) end
  end
  if not F.check(tag .. ": ResumeChallenge's save opens the save-failed screen", reached,
      string.format("grp=%d map=%d status=%d cb2=%08X", F.grp(), F.mapn(), F.r8(F.sb2() + SB2_CHALLENGE_STATUS), cb2())) then
    restore(); F.shot(tag .. "_noscreen"); return false
  end
  local seen, damaged = followFailScreen(tag, transient and restore or nil)
  restore()
  F.check(tag .. ": the screen waits on return_to_title", seen == "return_to_title", seen)
  F.check(tag .. ": " .. (transient and "no" or "a") .. " damaged sector at the end", (damaged ~= 0) == not transient,
    string.format("0x%08X", damaged))
  local back = pressUntil(function() return STOP[cb2()] ~= nil end, 3000)
  F.check(tag .. ": the screen soft resets", back, string.format("cb2=%08X", cb2()))
  local v = toMenu(tag .. "_reboot", true)
  local want = transient and c0 + 1 or c0
  -- A permanent fault leaves the new slot with a wiped sector, so the boot may say the previous
  -- save is loaded, as SaveWriteFailStress's own permanent cases allow.
  F.check(tag .. ": the boot loads the " .. (transient and "retried save" or "hand save"),
    v and v.counter == want and (transient and v.status == OK and not v.err or not transient and (v.status == OK or v.status == ERROR)),
    v and string.format("status=%s window=%s counter=%d want %d", STATUS_NAME[v.status] or "?", tostring(v.err), v.counter, want))
  local cont = F.boot(nil, true) and settle(6000, "A")
  local x, y = F.pos()
  F.check(tag .. ": CONTINUE reaches the field with control", cont,
    string.format("grp=%d map=%d (%d,%d) status=%d", F.grp(), F.mapn(), x, y, F.r8(F.sb2() + SB2_CHALLENGE_STATUS)))
  if not transient then
    F.check(tag .. ": CONTINUE lands on the hand save's tile", F.grp() == HUB_GROUP and x == home[1] and y == home[2],
      string.format("%d (%d,%d) want (%d,%d)", F.grp(), x, y, home[1], home[2]))
  end
  return cont
end

local function frontierSaves()
  createMon(SPECIES_MEWTWO, 70); createMon(16, 30); createMon(19, 30)
  local st = startSave()
  F.check("setup: three Pokemon saved by hand", st == "done" and F.r8(S.gPartiesCount) == 3,
    st .. " count=" .. F.r8(S.gPartiesCount))
  if st ~= "done" then return end
  if frontierCase("frontier_permanent", 1, false) then
    frontierCase("frontier_transient", 0, true)
  end
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.L(string.format("  %s: stub at 0x%08X, ProgramFlashSector=0x%08X", CASE, stubBase, F.r32(S.ProgramFlashSector)))
  if CASE == "SaveWriteFailHofKanto" or CASE == "SaveWriteFailHofHoenn" then
    createMon(SPECIES_MEWTWO, 70)
    F.check("setup: a party for the Hall of Fame", F.r8(S.gPartiesCount) >= 1, "count=" .. F.r8(S.gPartiesCount))
    if CASE == "SaveWriteFailHofKanto" then
      if hofCase("hof_kanto_transient", KANTO_HOF, { sector = HOF_1, ret = 0, transient = true }, 1) then
        hofCase("hof_hoenn_permanent", HOENN_HOF, { sector = HOF_1, ret = 1 }, nil)
      end
    else
      if hofCase("hof_kanto_clean", KANTO_HOF, nil, 1) then
        hofCase("hof_hoenn_transient", HOENN_HOF, { sector = HOF_1, ret = 0, transient = true }, 2)
      end
    end
  elseif CASE == "SaveWriteFailFrontier" then
    frontierSaves()
  elseif CASE == "SaveWriteFailDamagedNewest" then
    damagedNewest()
  else
    startMenuSaves()
  end
  F.finish()
end)

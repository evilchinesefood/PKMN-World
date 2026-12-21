-- Bad-sector saves at boot, played through the main menu.
--
-- A fresh game saves twice in the hub (counter 1 on one tile, counter 2 on the next) and its own
-- flash bytes are the base for every image. Each image is swapped into the cartridge, the console
-- resets, and the main menu's verdict is read: the load status, the error window, the menu rows and
-- the save counter. Images:
--   * one flipped byte in the checksummed data of each of the 14 sectors of the newest slot (the
--     previous save loads), then of the same sector in both slots (erased);
--   * one flipped byte in each sector's SaveBlock3 chunk, which no sector checksum covers (the
--     region banks' own checksum must warn; the 8 bytes ahead of the banks are unguarded);
--   * one flipped byte in each footer field: the id, the checksum, the signature, and the counter of
--     the slot's last and of an earlier physical sector;
--   * the two slots interleaved (odd sectors swapped between them), and the slots exchanged whole;
--   * truncated files (empty, 32 KiB, 64 KiB, both slots only, one byte short);
--   * (BadSectorBootOlderSlot) one flipped byte in each sector of the older slot, where the newest save
--     must still load, and files of nothing but 0x00 or 0xFF, which are empty carts;
--   * the newest slot damaged over a backup one format below the layout floor, and a newest slot one
--     format newer and damaged over an intact backup.
-- Every surviving save must CONTINUE onto its own tile, take a step, save again from the Start menu
-- and boot cleanly with the next counter.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/BadSectorBootStress.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "BadSectorBootStress")

local PART = os.getenv("PW_BSB_PART") or "newest"
local HUB_GROUP = 100
local USM_ICO_SAVE = 7
local SENTINEL = 0xFFFF
local CONTEXT_SHUTDOWN = 2
local SECTOR, SIG, PER_SLOT = 0x1000, 0x08012025, 14
local DATA_SIZE, SB3_CHUNK = 3968, 116
local OFF_ID, OFF_CK, OFF_SIG, OFF_CTR = 0xFF4, 0xFF6, 0xFF8, 0xFFC
local REGION_OFFSET = 8 -- offsetof(struct SaveBlock3, region), pinned by a STATIC_ASSERT in load_save.c
local EMPTY, OK, CORRUPT, ERROR = 0, 1, 2, 0xFF
local NONE, TOO_OLD, TOO_NEW = 0, 1, 2
local HAS_NO_SAVED_GAME, HAS_SAVED_GAME = 0, 1
local OUT = os.getenv("PW_OUT") or "./"
local LIVE = OUT .. "../emulator/Verify1.sav"
local STATUS_NAME = { [EMPTY] = "EMPTY", [OK] = "OK", [CORRUPT] = "CORRUPT", [ERROR] = "ERROR" }

local rngState = tonumber(os.getenv("PW_BSB_SEED") or "") or 1919
local function rnd(n)
  rngState = (rngState * 1103515245 + 12345) & 0x7FFFFFFF
  return rngState % n
end
F.L("  seed " .. rngState)

-- ---- flash images ----------------------------------------------------------------------------
local function readFile(p) local f = io.open(p, "rb"); if not f then return nil end local s = f:read("a"); f:close(); return s end
local function writeFile(p, s) local f = assert(io.open(p, "wb")); f:write(s); f:close() end
local function split(img) local t = {} for i = 0, 31 do t[i] = img:sub(i * SECTOR + 1, (i + 1) * SECTOR) end return t end
local function join(t) local p = {} for i = 0, 31 do p[#p + 1] = t[i] end return table.concat(p) end
local function foot(s) return string.unpack("<I2I2I4I4", s, OFF_ID + 1) end
local function setFoot(s, id, ck, sig, ctr) return s:sub(1, OFF_ID) .. string.pack("<I2I2I4I4", id, ck, sig, ctr) end
local function flip(s, off) return s:sub(1, off) .. string.char(s:byte(off + 1) ~ 0xFF) .. s:sub(off + 2) end
local function poke(s, off, bytes) return s:sub(1, off) .. bytes .. s:sub(off + #bytes + 1) end
local function cksum(s, size)
  local t = 0
  for i = 0, size // 4 - 1 do t = (t + string.unpack("<I4", s, i * 4 + 1)) & 0xFFFFFFFF end
  return ((t >> 16) + t) & 0xFFFF
end

local sizes, sb3Size = {}, 0
local function phys(t, slot, id)
  for i = 0, PER_SLOT - 1 do
    if foot(t[slot * PER_SLOT + i]) == id then return slot * PER_SLOT + i end
  end
end
local function chunkBytes(id) return math.max(0, math.min((id + 1) * SB3_CHUNK, sb3Size) - id * SB3_CHUNK) end
local function describe(tag, img)
  if #img < 28 * SECTOR then F.L(string.format("  [%s] %d bytes", tag, #img)); return end
  local t, rows = split(img), {}
  for n = 0, 27 do
    local id, ck, sig, ctr = foot(t[n])
    if sig == SIG then
      local good = id < PER_SLOT and cksum(t[n], sizes[id]) == ck
      rows[#rows + 1] = string.format("%d:%d/%d%s", n, id, ctr, good and "" or "!")
    else
      rows[#rows + 1] = n .. ":-"
    end
  end
  F.L("  [" .. tag .. "] " .. table.concat(rows, " "))
end
local function edit(img, fn) local t = split(img); fn(t); return join(t) end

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

local function driveSave()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  local c0 = F.r32(S.gSaveCounter)
  if not awaitControl(300) then return "nocontrol" end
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

local function findTask(fn)
  for i = 0, S.Task.count - 1 do
    local task = S.gTasks + i * S.Task.stride
    if F.r8(task + S.Task.isActive) ~= 0 and (F.r32(task + S.Task.func) & ~1) == (fn & ~1) then return task end
  end
end

-- Reset into the main menu. With page = true every page of an error window is held for a
-- screenshot and turned with A; otherwise the window is mashed with A, B, Start and Select, which
-- stops the moment it closes so no press can land on the menu rows.
local MASH = { "A", "B", "Start", "Select" }
local function toMenu(tag, page)
  client.reboot_core()
  local menu, errSeen, pages, wait = nil, false, 0, 0
  for frame = 1, 9000 do
    menu = findTask(S.Task_HandleMainMenuInput)
    if menu then break end
    if frame % 300 == 0 and F.noteCrash(tag .. "_menu") then break end
    if findTask(S.Task_WaitForSaveFileErrorWindow) then
      errSeen = true
      if page then
        wait = wait + 1
        if wait == 170 then
          pages = pages + 1
          F.shot(tag .. "_page" .. pages)
          joypad.set({ A = true })
          wait = 0
        else
          joypad.set({})
        end
      else
        joypad.set(rnd(3) == 0 and { [MASH[rnd(#MASH) + 1]] = true } or {})
      end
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
  if not findTask(S.Task_HandleMainMenuInput) then F.L("  " .. tag .. ": a press left the menu"); return nil end
  local v = { status = F.r16(S.gSaveFileStatus), refusal = F.r8(S.gSaveVersionRefusal), err = errSeen,
    region = F.r8(S.gRegionSaveCorrupt), menuType = F.r16(menu + S.Task.data), counter = F.r32(S.gSaveCounter),
    pages = pages }
  F.L(string.format("  %s: status=%s refusal=%d window=%s region=%d menu=%d counter=%d", tag,
    STATUS_NAME[v.status] or tostring(v.status), v.refusal, tostring(v.err), v.region, v.menuType, v.counter))
  if page then F.shot(tag .. "_menu") end
  return v
end

local function loadImage(tag, img)
  local p = OUT .. tag .. ".sav"
  writeFile(p, img)
  describe(tag, img)
  return client.loadsave(p), p
end

local function continueGame(tag)
  local ok = F.boot(nil, true) and awaitControl(1200)
  if F.reportCrash(tag) then return false end
  return ok
end

-- CONTINUE onto the expected tile, step, save from the Start menu, reboot: the next boot must be
-- clean with the next counter, and CONTINUE must land on the stepped tile.
local function playAndSaveAgain(tag, v, tile)
  if not continueGame(tag .. "_continue") then F.check(tag .. ": CONTINUE reaches the field", false); return end
  local x, y = F.pos()
  F.check(tag .. ": CONTINUE lands on the saved tile with control", x == tile[1] and y == tile[2],
    string.format("(%d,%d) want (%d,%d)", x, y, tile[1], tile[2]))
  if not F.step("Down") then F.step("Up") end
  local stepped = { F.pos() }
  local st = driveSave(); F.idle(120)
  F.check(tag .. ": the save after CONTINUE lands", st == "done" and F.r32(S.gSaveCounter) == v.counter + 1,
    st .. " counter=" .. F.r32(S.gSaveCounter))
  local w = toMenu(tag .. "_resaved", false)
  F.check(tag .. ": the next boot is clean with the next counter",
    w ~= nil and w.status == OK and not w.err and w.region == 0 and w.menuType == HAS_SAVED_GAME and w.counter == v.counter + 1,
    w and string.format("status=%02X window=%s region=%d counter=%d", w.status, tostring(w.err), w.region, w.counter))
  if w and continueGame(tag .. "_continue2") then
    local x2, y2 = F.pos()
    F.check(tag .. ": the resaved game CONTINUEs on the stepped tile", x2 == stepped[1] and y2 == stepped[2],
      string.format("(%d,%d) want (%d,%d)", x2, y2, stepped[1], stepped[2]))
  end
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  for i = 0, PER_SLOT - 1 do sizes[i] = F.r16(S.gRamSaveSectorLocations + i * 8 + 4) end
  sb3Size = S.gSaveblock3_size
  F.L("  slot chunk sizes " .. table.concat(sizes, ",", 0, PER_SLOT - 1) .. " sb3=" .. sb3Size)
  local tileOld = { F.pos() }
  local s1 = driveSave()
  if not F.step("Right") then F.step("Left") end
  local tileNew = { F.pos() }
  local s2 = driveSave()
  F.idle(300)
  F.check("the hub game saves twice", s1 == "done" and s2 == "done" and F.r32(S.gSaveCounter) == 2,
    s1 .. "," .. s2 .. " counter=" .. F.r32(S.gSaveCounter))
  local base = readFile(LIVE)
  if not F.check("the cartridge's flash file is readable", base ~= nil and #base >= 0x20000) then F.finish(); return end
  base = base:sub(1, 0x20000)
  describe("base", base)
  local t0 = split(base)
  local lastPhys = PER_SLOT - 1 -- slot 0's last physical sector
  F.check("counter 2 sits in slot 0 and counter 1 in slot 1",
    select(4, foot(t0[phys(t0, 0, 0)])) == 2 and select(4, foot(t0[phys(t0, 1, 0)])) == 1)

  local cases = {}
  local function add(tag, img, want) cases[#cases + 1] = { tag = tag, img = img, want = want } end
  local backup = { status = ERROR, counter = 1, menu = HAS_SAVED_GAME, window = true, tile = tileOld }
  local erased = { status = CORRUPT, counter = 0, menu = HAS_NO_SAVED_GAME, window = true }
  local intact = { status = OK, counter = 2, menu = HAS_SAVED_GAME, window = false, tile = tileNew }

  if PART == "older" then
    for id = 0, PER_SLOT - 1 do
      local off = rnd(sizes[id])
      add(string.format("older_s%02d_%d", id, off), edit(base, function(t) local n = phys(t, 1, id); t[n] = flip(t[n], off) end),
        { status = ERROR, counter = 2, menu = HAS_SAVED_GAME, window = true, tile = tileNew })
    end
    local empty = { status = EMPTY, counter = 0, menu = HAS_NO_SAVED_GAME, window = false }
    add("all_00", string.rep("\0", 0x20000), empty)
    add("all_ff", string.rep("\255", 0x20000), empty)
  else
  for id = 0, PER_SLOT - 1 do
    local off = rnd(sizes[id])
    add(string.format("data_s%02d_%d", id, off), edit(base, function(t) local n = phys(t, 0, id); t[n] = flip(t[n], off) end), backup)
  end
  for id = 0, PER_SLOT - 1 do
    local off = rnd(sizes[id])
    add(string.format("both_s%02d_%d", id, off), edit(base, function(t)
      for slot = 0, 1 do local n = phys(t, slot, id); t[n] = flip(t[n], off) end end), erased)
  end
  for id = 0, PER_SLOT - 1 do
    local bytes = chunkBytes(id)
    if bytes > 0 then
      local r = id == 0 and rnd(REGION_OFFSET) or rnd(bytes)
      local sb3off = id * SB3_CHUNK + r
      local want = { status = OK, counter = 2, menu = HAS_SAVED_GAME, window = sb3off >= REGION_OFFSET,
        region = sb3off >= REGION_OFFSET and 1 or 0, tile = tileNew }
      add(string.format("sb3_s%02d_%d", id, sb3off), edit(base, function(t) local n = phys(t, 0, id); t[n] = flip(t[n], DATA_SIZE + r) end), want)
    end
  end
  add("foot_id", edit(base, function(t) local n = phys(t, 0, 4); t[n] = flip(t[n], OFF_ID) end), backup)
  add("foot_checksum", edit(base, function(t) local n = phys(t, 0, 6); t[n] = flip(t[n], OFF_CK + 1) end), backup)
  add("foot_signature", edit(base, function(t) local n = phys(t, 0, 8); t[n] = flip(t[n], OFF_SIG + 3) end), backup)
  add("foot_counter_last", edit(base, function(t) t[lastPhys] = flip(t[lastPhys], OFF_CTR) end), backup)
  add("foot_counter_early", edit(base, function(t) t[2] = flip(t[2], OFF_CTR) end), backup)
  add("interleaved", edit(base, function(t)
    for i = 1, PER_SLOT - 1, 2 do t[i], t[PER_SLOT + i] = t[PER_SLOT + i], t[i] end end), erased)
  -- The older slot's sector 7 put where the newest slot keeps its own sector 7: every id is still
  -- present with a good checksum and the last physical sector still says counter 2.
  add("interleaved_same_id", edit(base, function(t) t[phys(t, 0, 7)] = t[phys(t, 1, 7)] end), backup)
  -- The newest slot damaged and the backup's region banks damaged: the backup loads, region flagged.
  add("newest_damaged_backup_region", edit(base, function(t)
    local n = phys(t, 0, 1); t[n] = flip(t[n], 12)
    n = phys(t, 1, 5); t[n] = flip(t[n], DATA_SIZE + 30)
  end), { status = ERROR, counter = 1, menu = HAS_SAVED_GAME, window = true, region = 1, tile = tileOld })
  add("slots_exchanged", edit(base, function(t)
    for i = 0, PER_SLOT - 1 do t[i], t[PER_SLOT + i] = t[PER_SLOT + i], t[i] end end), erased)
  add("truncated_0", "", { status = EMPTY, counter = 0, menu = HAS_NO_SAVED_GAME, window = false })
  add("truncated_32k", base:sub(1, 0x8000), nil)
  add("truncated_64k", base:sub(1, 0x10000), nil)
  add("truncated_slots_only", base:sub(1, 28 * SECTOR), intact)
  add("truncated_one_short", base:sub(1, 0x20000 - 1), intact)

  local v13 = readFile(here .. "fixtures/v13.srm"):sub(1, 0x20000)
  add("newest_damaged_backup_v13", edit(base, function(t)
    local s = split(v13)
    for i = 0, PER_SLOT - 1 do local id, ck, sig = foot(s[PER_SLOT + i]); t[PER_SLOT + i] = setFoot(s[PER_SLOT + i], id, ck, sig, 1) end
    local n = phys(t, 0, 2); t[n] = flip(t[n], 40)
  end), { status = EMPTY, refusal = TOO_OLD, counter = 1, menu = HAS_NO_SAVED_GAME, window = true })
  add("newest_newer_damaged", edit(base, function(t)
    local n = phys(t, 0, 0); local s = poke(t[n], 0x91, string.char(S.SAVE_FORMAT_VERSION + 1))
    local id, _, sig, ctr = foot(s); t[n] = setFoot(s, id, cksum(s, sizes[0]), sig, ctr)
    n = phys(t, 0, 9); t[n] = flip(t[n], 100)
  end), backup)
  end

  local resave = { older_s00 = true, older_s07 = true, older_s13 = true, data_s00 = true, data_s05 = true, data_s13 = true, sb3_s03 = true, foot_counter_early = true,
    interleaved_same_id = true, truncated_slots_only = true, truncated_one_short = true, newest_newer_damaged = true,
    newest_damaged_backup_region = true }
  local pageAt = { older_s00 = true, data_s00 = true, sb3_s04 = true, both_s07 = true, newest_damaged_backup_v13 = true,
    newest_damaged_backup_region = true, truncated_64k = true }

  for _, c in ipairs(cases) do
    local key = c.tag:match("^(%w+_s%d%d)") or c.tag
    loadImage(c.tag, c.img)
    local v = toMenu(c.tag, pageAt[key] or false)
    if not F.check(c.tag .. ": the main menu opens", v ~= nil) then break end
    local w = c.want
    if w then
      local good = v.status == w.status and v.refusal == (w.refusal or NONE) and v.err == w.window
        and v.menuType == w.menu and v.counter == w.counter and (w.region == nil or v.region == w.region)
      F.check(string.format("%s: %s, window=%s, %d rows", c.tag, STATUS_NAME[w.status], tostring(w.window), w.menu + 2), good,
        string.format("status=%s refusal=%d window=%s region=%d menu=%d counter=%d",
          STATUS_NAME[v.status] or tostring(v.status), v.refusal, tostring(v.err), v.region, v.menuType, v.counter))
      if w.tile and resave[key] then playAndSaveAgain(c.tag, v, w.tile) end
    else
      -- No fixed verdict: the emulator decides what a short file reads as. The game must still give
      -- a coherent menu: CONTINUE only with a loaded save, and a playable one when it offers it.
      F.check(c.tag .. ": a coherent verdict", (v.menuType == HAS_SAVED_GAME) == (v.status == OK or v.status == ERROR),
        string.format("status=%s menu=%d", STATUS_NAME[v.status] or tostring(v.status), v.menuType))
      if v.menuType == HAS_SAVED_GAME then
        playAndSaveAgain(c.tag, v, v.counter == 2 and tileNew or tileOld)
      end
    end
  end
  F.finish()
end)

-- Many saves in a row, then the save counter's wrap, checked in the cartridge's own flash.
--
-- A fresh hub game saves 34 times from the Start menu, each save with its own marks. After each one
-- the flash must show the new counter in all 14 sectors of the slot its parity names, ids rotated one
-- place further than the save before, every checksum good, the other slot byte for byte as it was,
-- and the saved-game statistic one higher. Every eighth save the core resets and CONTINUE must load
-- that save with its marks. Then the footers of the two slots are given the counters 0xFFFFFFFD and
-- 0xFFFFFFFE (a footer's counter is outside its checksum) and four real saves carry the counter over
-- 0xFFFFFFFF to 2, with a boot after each that must load the newest; and with the wrapped save (0)
-- damaged, the boot must fall back to 0xFFFFFFFF and the next save must take the counter to 0 again.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/SaveSlotRotation.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "SaveSlotRotation")

local HUB_GROUP, USM_ICO_SAVE, SENTINEL, CONTEXT_SHUTDOWN = 100, 7, 0xFFFF, 2
local OK, ERROR = 1, 0xFF
local SECTOR, PER_SLOT, SIG = 0x1000, 14, 0x08012025
local SAVES = 34
local OUT = os.getenv("PW_OUT") or "./"
local LIVE = OUT .. "../emulator/Verify1.sav"
local JOHTO_FLAG_BYTE = S.SaveBlock3.johtoFlags + 127

local function readFile(p) local f = io.open(p, "rb"); if not f then return nil end local s = f:read("a"); f:close(); return s end
local function writeFile(p, s) local f = assert(io.open(p, "wb")); f:write(s); f:close() end
local function footer(img, n) return string.unpack("<I2I2I4I4", img, n * SECTOR + 0xFF5) end
local function slotBytes(img, slot) return img:sub(slot * PER_SLOT * SECTOR + 1, (slot + 1) * PER_SLOT * SECTOR) end
local function cksum(img, n, size)
  local t = 0
  for i = 0, size // 4 - 1 do t = (t + string.unpack("<I4", img, n * SECTOR + i * 4 + 1)) & 0xFFFFFFFF end
  return ((t >> 16) + t) & 0xFFFF
end
local function withCounter(img, slot, counter)
  local parts = { img:sub(1, slot * PER_SLOT * SECTOR) }
  for i = 0, PER_SLOT - 1 do
    local at = (slot * PER_SLOT + i) * SECTOR
    parts[#parts + 1] = img:sub(at + 1, at + SECTOR - 4) .. string.pack("<I4", counter)
  end
  parts[#parts + 1] = img:sub((slot + 1) * PER_SLOT * SECTOR + 1)
  return table.concat(parts)
end
-- One generation: every sector valid with this counter. Returns the physical place of id 0, or nil and why.
local function slotPlace(img, slot, counter)
  local seen, place = 0, nil
  for i = 0, PER_SLOT - 1 do
    local id, ck, sig, ctr = footer(img, slot * PER_SLOT + i)
    if sig ~= SIG or id >= PER_SLOT then return nil, "sector " .. i .. " has no footer" end
    if ctr ~= counter then return nil, string.format("sector %d counter %08X", i, ctr) end
    if ck ~= cksum(img, slot * PER_SLOT + i, F.r16(S.gRamSaveSectorLocations + id * 8 + 4)) then return nil, "sector " .. i .. " checksum" end
    seen = seen | (1 << id)
    if id == 0 then place = i end
  end
  if seen ~= (1 << PER_SLOT) - 1 then return nil, "missing ids" end
  return place
end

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
  if not awaitControl(300) then return "nocontrol" end
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == OK and "done" or "failed"
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout"
end
local function mark(v)
  F.w8(F.sb2() + 6, 0xA1 + v % 10)
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, 0x5A00 + v)
  F.w8(F.sb3() + JOHTO_FLAG_BYTE, v)
end
local function marks()
  return string.format("%02X %04X %02X", F.r8(F.sb2() + 6), F.r16(F.sb1() + S.SaveBlock1.registeredItem), F.r8(F.sb3() + JOHTO_FLAG_BYTE))
end
local function saveStat() return (F.r32(F.sb1() + S.SaveBlock1.gameStats) ~ F.r32(F.sb2() + S.SaveBlock2.encryptionKey)) & 0xFFFFFFFF end
local function reload(tag, want, status, counter)
  client.reboot_core()
  local ok = F.boot(nil, true) and awaitControl(1200)
  local got, st, ctr = marks(), F.r8(S.gSaveFileStatus), F.r32(S.gSaveCounter)
  F.check(tag .. ": CONTINUE loads the newest whole save", ok and got == want and st == status and ctr == counter,
    string.format("marks %s want %s status=%02X counter=%08X", got, want, st, ctr))
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  local path, place, prev, stat0 = LIVE, nil, nil, saveStat()
  local function saveAndCheck(tag, v, counter)
    mark(v)
    local want = marks()
    local st = driveSave(); F.idle(90)
    local img = readFile(path)
    local slot = counter % 2
    local p, why = slotPlace(img, slot, counter)
    F.check(tag .. string.format(": counter %08X fills slot %d", counter, slot),
      st == "done" and p ~= nil and F.r32(S.gSaveCounter) == counter, st .. " " .. (why or ""))
    F.check(tag .. ": the ids turn one place", place == nil or p == (place + 1) % PER_SLOT, tostring(place) .. "->" .. tostring(p))
    F.check(tag .. ": the other slot is untouched", prev == nil or slotBytes(img, 1 - slot) == slotBytes(prev, 1 - slot))
    place, prev = p, img
    return want
  end
  for n = 1, SAVES do
    local want = saveAndCheck("save " .. n, n, n)
    F.check("save " .. n .. ": the save statistic counts it", saveStat() == stat0 + n, saveStat())
    if n % 8 == 0 or n == SAVES then reload("save " .. n, want, OK, n) end
  end

  -- Save 34 is in slot 0 and save 33 in slot 1.
  local base = withCounter(withCounter(prev:sub(1, 32 * SECTOR), 0, 0xFFFFFFFE), 1, 0xFFFFFFFD)
  path = OUT .. "wrap.sav"
  writeFile(path, base); client.loadsave(path)
  prev = base
  reload("counter FFFFFFFE", marks(), OK, 0xFFFFFFFE)
  local v, atZero = 100, nil
  for _, counter in ipairs({ 0xFFFFFFFF, 0, 1, 2 }) do
    v = v + 1
    local want = saveAndCheck(string.format("wrap %08X", counter), v, counter)
    if counter == 0xFFFFFFFF then atZero = { want = want } end
    if counter == 0 then atZero.img = prev:sub(1, 32 * SECTOR) end
    reload(string.format("wrap %08X", counter), want, OK, counter)
  end

  local at = 3 * SECTOR + 1
  local hurt = atZero.img:sub(1, at - 1) .. string.char(atZero.img:byte(at) ~ 0xFF) .. atZero.img:sub(at + 1)
  path = OUT .. "wrap_damaged.sav"
  writeFile(path, hurt); client.loadsave(path)
  reload("wrapped save damaged", atZero.want, ERROR, 0xFFFFFFFF)
  prev, place = hurt, nil
  local want = saveAndCheck("after the damaged wrap", 120, 0)
  reload("after the damaged wrap", want, OK, 0)
  F.finish()
end)

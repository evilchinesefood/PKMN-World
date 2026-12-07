-- A save made before the met location's ninth bit (save format 15), continued on this ROM (#1120).
--
-- Format 16 stores a met location in nine bits: the substruct 3 byte and bit 3 of the box header's
-- flags byte (+19). That bit was blockBoxRS before, which no build ever set, so a format 15
-- Pokemon must read back exactly as it was stored, including MAPSEC_SPECIAL_AREA for the late
-- Johto sections the u8 could not hold and METLOC_SPECIAL_EGG's stored code 0xFD. Only the version
-- moves, so an older ROM refuses the save once this one writes it.
--
-- Fixture fixtures/v15_metloc_special_area.srm was made on the master ROM 201bcc3061 with that
-- tree's runner: a new game, Lapras given in Ecruteak, a wild Geodude caught on Route 46 with a
-- Master Ball from a real battle, a Togepi Egg from giveegg, three createmon Rattata on Route 46, a
-- wild Teddiursa caught in Dark Cave with the party full and sent to BOX 1, saved from the Start
-- wheel in Ecruteak. The roster and the two digests below are what that ROM logged at the save.
--
-- Oracle: the save continues in Ecruteak with the version moved past 15; every party and box
-- Pokemon has the personality, stored met location and checksum the master ROM saved, and the party
-- and box digests match; the Route 46 Geodude's memo still says SPECIAL AREA and the Egg is still
-- METLOC_SPECIAL_EGG. The old Egg hatched on the Ice Path records ICE PATH. A save from the Start
-- wheel writes the new version and the PC sectors byte for byte as the fixture held them, and a
-- reset continues that save with everything in place.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/MetLocationOldSave.lua <rom>
--   test/overworld/lua/fixtures/v15_metloc_special_area.srm

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "MetLocationOldSave")

local FIXTURE = here .. "fixtures/v15_metloc_special_area.srm"
local FIXTURE_VERSION = 15
local LIVE = (os.getenv("PW_OUT") or "./") .. "../emulator/Verify1.sav"
local MON = S.Pokemon.size
local BOX_MON, PER_BOX, BOXES = S.BoxPokemon.size, 30, 14
local USM_ICO_PARTY, USM_ICO_SAVE = 1, 7
local SENTINEL = 0xFFFF
local SECTOR, SIG, PER_SLOT, DATA = 0x1000, 0x08012025, 14, 3968
local ID_SB2, ID_PK_START, ID_PK_END = 0, 5, 13
local STEP_COUNTER = 2 * 140 + 4
local MAPSEC_SPECIAL_AREA, MAPSEC_ICE_PATH = 0xC0, 0xFE
local METLOC_SPECIAL_EGG = 0x1FD
local SPECIES_TOGEPI = 175
local ECRUTEAK = { 85, 0 }

-- What the master ROM saved (MetLocFixtureGen, recorded in MANIFEST.md).
local PARTY = {
  [0] = { pid = 0x8050489F, sp = 131, stored = 0x0E5 },
  { pid = 0xB43F63DE, sp = 74, stored = 0x0C0 },
  { pid = 0x182EAAB1, sp = 175, stored = 0x0FD, egg = true },
  { pid = 0xC7DA3D20, sp = 19, stored = 0x0C0 },
  { pid = 0x60E295BF, sp = 19, stored = 0x0C0 },
  { pid = 0x49FFCF35, sp = 19, stored = 0x0C0 },
}
local BOX = { box = 0, slot = 0, pid = 0x3049DC23, sp = 216, stored = 0x0C0 }
local PARTY_DIGEST, BOX_DIGEST = 0x5E004022, 0x6309F8DD

local function slot(i) return S.gParties + i * MON end
local function count() return F.r8(S.gPartiesCount) end
local function storage() return F.r32(S.gPokemonStoragePtr) end
local function boxSlot(box, s) return storage() + 4 + (box * PER_BOX + s) * BOX_MON end

local function words(a)
  local key = F.r32(a) ~ F.r32(a + 4)
  local w, o = {}, {}
  for i = 0, 11 do w[i] = F.r32(a + 32 + i * 4) ~ key end
  for i = 0, 3 do o[i] = F.r8(S.sSubstructOffsets + i * 24 + F.r32(a) % 24) * 3 end
  return w, o
end
local function info(a)
  local w, o = words(a)
  local sum = 0
  for i = 0, 11 do sum = sum + (w[i] & 0xFFFF) + (w[i] >> 16) end
  local misc = w[o[3]]
  local stored = ((misc >> 8) & 0xFF) | (((F.r8(a + 19) >> 3) & 1) << 8)
  return {
    pid = F.r32(a), species = w[o[0]] & 0x7FF, stored = stored,
    metLocation = ((stored & 0xFF) >= 0xFD) and (stored ~ 0x100) or stored,
    metLevel = (misc >> 16) & 0x7F, egg = (F.r8(a + 19) & 0x04) ~= 0, sum = (sum & 0xFFFF) == F.r16(a + 28),
  }
end
local function describe(a)
  local m = info(a)
  return string.format("pid=%08X sp=%d egg=%s met=0x%03X (stored 0x%03X) metLv=%d sum=%s", m.pid, m.species,
    tostring(m.egg), m.metLocation, m.stored, m.metLevel, m.sum and "ok" or "BAD")
end
local function digest(base, n, size)
  local h = 0x811C9DC5
  for i = 0, n - 1 do
    for off = 0, size - 4, 4 do h = ((h ~ F.r32(base + i * size + off)) * 16777619) & 0xFFFFFFFF end
  end
  return h
end
local function version() return F.r8(F.sb2() + S.SaveBlock2.saveVersion) end

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= 0
end
local function untilControl(tag, key, budget)
  for i = 1, budget or 3000 do
    if i > 60 and hasControl() then F.idle(20); if hasControl() then return true end end
    if i % 60 == 0 and F.reportCrash(tag) then return false end
    if i % 14 == 0 then F.press(key or "B", 2) else F.idle(1) end
  end
  F.shot(tag .. "_stuck")
  return false
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function d3(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function warp(g, m, w, tag)
  local gh, gt, go = d3(g)
  local mh, mt, mo = d3(m)
  local wh, wt, wo = d3(w)
  return F.warpTo(gh, gt, go, mh, mt, mo, wh, wt, wo, g, m, tag)
end

-- Gen 3 text to ASCII, enough for the summary memo.
local function decode(addr, max)
  local s, i = {}, 0
  while i < (max or 200) do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c >= 0xBB and c <= 0xD4 then s[#s + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then s[#s + 1] = string.char(97 + c - 0xD5)
    elseif c >= 0xA1 and c <= 0xAA then s[#s + 1] = string.char(48 + c - 0xA1)
    elseif c == 0xAD then s[#s + 1] = "."
    elseif c == 0xB4 then s[#s + 1] = "'"
    elseif c == 0xF0 then s[#s + 1] = ":"
    elseif c == 0xFE then s[#s + 1] = "/"
    elseif c == 0xFC then i = i + ((F.r8(addr + i + 1) == 0x04) and 4 or 2)
    elseif c ~= 0xF9 then s[#s + 1] = " " end
    i = i + 1
  end
  return table.concat(s)
end

-- Start menu party, slot `i`, Summary, then right to the memo page (gStringVar3 while it is up).
local function summaryMemo(tag, i)
  local memo = ""
  F.w8(S.gStringVar3, 0xFF)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_PARTY) then return "noicon" end
  F.press("A", 2)
  for _ = 1, 200 do F.idle(3); if F.cb2() == (S.CB2_UpdatePartyMenu & ~1) then break end end
  F.idle(60)
  for _ = 1, i do F.press("Down", 2); F.idle(14) end
  F.press("A", 2); F.idle(40)
  F.press("A", 2)
  for _ = 1, 200 do F.idle(3); if F.cb2() ~= (S.CB2_UpdatePartyMenu & ~1) and not F.ow() then break end end
  F.idle(120)
  for _ = 1, 6 do
    local t = decode(S.gStringVar3, 160)
    if t:find("atched", 1, true) or t:find("et ", 1, true) or t:find("trade", 1, true) then memo = t; break end
    F.press("Right", 2); F.idle(70)
  end
  F.shot(tag .. "_memo")
  for _ = 1, 30 do
    if F.ow() then break end
    F.press("B", 2); F.idle(30)
  end
  untilControl(tag .. "_summary_out", "B", 600)
  return memo
end

-- The Egg's hatch counter (friendship byte of substruct 0) to 0 and the Day Care step counter one
-- short, so the next real step hatches it.
local function readyToHatch(i)
  local a = slot(i)
  local w, o = words(a)
  local key = F.r32(a) ~ F.r32(a + 4)
  local idx = o[0] + 2
  local old, new = w[idx], w[idx] & ~0xFF00
  F.w32(a + 32 + idx * 4, new ~ key)
  local d = (new & 0xFFFF) + (new >> 16) - (old & 0xFFFF) - (old >> 16)
  F.w16(a + 28, (F.r16(a + 28) + d) & 0xFFFF)
  F.w32(F.sb1() + S.SaveBlock1.daycare + STEP_COUNTER, 255)
end
local function driveHatch(tag, i)
  local sawScene = false
  for f = 1, 4000 do
    if not F.ow() then sawScene = true end
    if sawScene and f > 60 and hasControl() and not info(slot(i)).egg then
      F.idle(20)
      if hasControl() then return true end
    end
    if f % 60 == 0 and F.reportCrash(tag) then return false end
    if f % 14 == 0 then F.press("B", 2) else F.idle(1) end
  end
  F.shot(tag .. "_stuck")
  return false
end

local function driveSave()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  untilControl("presave", "B", 300)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for f = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == 1 and "done" or "failed"
    end
    if f % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout"
end

-- Flash images: the newest intact slot's sectors by logical id.
local function readFile(p) local f = io.open(p, "rb"); if not f then return nil end local s = f:read("a"); f:close(); return s end
local function newestSlot(img)
  local best, bestCounter
  for slotIndex = 0, 1 do
    local sectors, counter = {}, nil
    for n = slotIndex * PER_SLOT, slotIndex * PER_SLOT + PER_SLOT - 1 do
      local s = img:sub(n * SECTOR + 1, (n + 1) * SECTOR)
      local id, _, sig, ctr = string.unpack("<I2I2I4I4", s, 0xFF5)
      if sig == SIG and id < PER_SLOT then sectors[id] = s; counter = ctr end
    end
    if counter and (not bestCounter or counter > bestCounter) then best, bestCounter = sectors, counter end
  end
  return best, bestCounter
end

local function roster(tag)
  for i = 0, 5 do
    local want, m = PARTY[i], info(slot(i))
    F.check(string.format("%s: party %d is the saved %d, stored met 0x%03X", tag, i, want.sp, want.stored),
      i < count() and m.pid == want.pid and m.species == want.sp and m.stored == want.stored and m.sum,
      describe(slot(i)))
  end
  local m = info(boxSlot(BOX.box, BOX.slot))
  F.check(string.format("%s: BOX 1 holds the saved %d, stored met 0x%03X", tag, BOX.sp, BOX.stored),
    m.pid == BOX.pid and m.species == BOX.sp and m.stored == BOX.stored and m.sum, describe(boxSlot(BOX.box, BOX.slot)))
end

F.run(function()
  -- No step before the digests: a step can tick the Egg's counter or friendship.
  if not F.boot(nil, true) then F.check("the format 15 save continues", false); F.finish(); return end
  F.check("the format 15 save continues in Ecruteak with six in the party",
    F.grp() == ECRUTEAK[1] and F.mapn() == ECRUTEAK[2] and count() == 6,
    string.format("grp=%d map=%d count=%d", F.grp(), F.mapn(), count()))
  F.check(string.format("Continue moves the save from version %d to the current %d", FIXTURE_VERSION,
    S.SAVE_FORMAT_VERSION), version() == S.SAVE_FORMAT_VERSION and version() > FIXTURE_VERSION, "version " .. version())

  local pd, bd = digest(S.gParties, count(), MON), digest(storage() + 4, BOXES * PER_BOX, BOX_MON)
  F.L(string.format("  digests party=%08X boxes=%08X", pd, bd))
  F.check("every party byte is what the master ROM saved", pd == PARTY_DIGEST, string.format("%08X", pd))
  F.check("every PC box byte is what the master ROM saved", bd == BOX_DIGEST, string.format("%08X", bd))
  roster("after Continue")
  F.check("the Route 46 Geodude still reads MAPSEC_SPECIAL_AREA", info(slot(1)).metLocation == MAPSEC_SPECIAL_AREA,
    describe(slot(1)))
  F.check("the Egg still reads METLOC_SPECIAL_EGG", info(slot(2)).metLocation == METLOC_SPECIAL_EGG, describe(slot(2)))
  F.check("the Dark Cave Teddiursa in BOX 1 still reads MAPSEC_SPECIAL_AREA",
    info(boxSlot(BOX.box, BOX.slot)).metLocation == MAPSEC_SPECIAL_AREA, describe(boxSlot(BOX.box, BOX.slot)))

  instantText()
  local memo = summaryMemo("geodude", 1)
  F.L("  Geodude memo: " .. memo)
  F.check("the Route 46 Geodude's memo still says it was met in the SPECIAL AREA",
    memo:find("Met when it was", 1, true) ~= nil and memo:upper():find("SPECIAL AREA", 1, true) ~= nil, memo)

  -- The old Egg hatched on a section past the old u8 records that section.
  if F.check("warp to the Ice Path", warp(94, 7, 1, "icepath")) then
    readyToHatch(2)
    local stepped = false
    for _, dir in ipairs({ "Left", "Up", "Down" }) do
      if F.step(dir) then stepped = F.grp() == 94 and F.mapn() == 7; break end
    end
    local back = driveHatch("hatch", 2)
    local m = info(slot(2))
    F.L("  hatched: " .. describe(slot(2)))
    F.check("the old Egg hatched from a real step on the Ice Path", stepped and back and m.species == SPECIES_TOGEPI
      and not m.egg and m.sum, describe(slot(2)))
    F.check("the hatchling records ICE PATH, met level 0", m.metLocation == MAPSEC_ICE_PATH and m.metLevel == 0,
      describe(slot(2)))
    local hatchMemo = summaryMemo("hatched", 2)
    F.L("  hatchling memo: " .. hatchMemo)
    F.check("the hatchling's memo says it hatched at the ICE PATH",
      hatchMemo:find("Hatched from an egg", 1, true) ~= nil and hatchMemo:upper():find("ICE PATH", 1, true) ~= nil, hatchMemo)
  end

  F.check("back to Ecruteak to save", warp(ECRUTEAK[1], ECRUTEAK[2], 11, "ecruteak"))
  local saved = driveSave()
  F.check("saved from the Start wheel", saved == "done", saved)
  F.idle(60)
  local live, fixture = readFile(LIVE), readFile(FIXTURE)
  local new, newCounter = newestSlot(live or "")
  local old = newestSlot(fixture or "")
  if F.check("both flash images have an intact slot", new ~= nil and old ~= nil) then
    local v = new[ID_SB2]:byte(S.SaveBlock2.saveVersion + 1)
    F.check(string.format("the new save is written as version %d, past %d", S.SAVE_FORMAT_VERSION, FIXTURE_VERSION),
      v == S.SAVE_FORMAT_VERSION and v > FIXTURE_VERSION, string.format("version %d counter %d", v, newCounter))
    local same = true
    for id = ID_PK_START, ID_PK_END do
      if new[id]:sub(1, DATA) ~= old[id]:sub(1, DATA) then same = false; F.L("  PC sector " .. id .. " differs") end
    end
    F.check("the PC sectors are written back byte for byte as the master ROM saved them", same)
  end

  local framesBeforeReset = emu.framecount()
  client.reboot_core()
  if F.check("a reset continues the new save", F.boot(nil, true) and F.grp() == ECRUTEAK[1] and F.mapn() == ECRUTEAK[2]) then
    F.check("it is still the current version", version() == S.SAVE_FORMAT_VERSION, "version " .. version())
    PARTY[2] = { pid = PARTY[2].pid, sp = SPECIES_TOGEPI, stored = 0x1FE }
    roster("after the reset")
  end
  F.check("no crash screen", not F.crashScreen())
  F.L("frames " .. (framesBeforeReset + emu.framecount()))
  F.finish()
end)

-- A v14 save's first write on the v15 ROM, cut at every sampled frame of the flash write.
--
-- Save format v15 (#872) reuses four spare bits of every stored Pokémon record for the assigned
-- title: the two top bits of the old 14-bit hpLost, unused_13 and unused_1E. A v14 file is
-- migrated in RAM on Continue (MigrateV14RibbonTitles) and only reaches the cart with the next
-- save. Until that save lands whole, the cart still holds v14 data, so a power cut in it must
-- leave a file that loads as the v14 save again (and migrates again) or as the finished v15 save,
-- never a mixture, and the records must read the same either way.
--
-- fixtures/v14.srm is a real save from the parent ROM (see MANIFEST.md): six in the party, copies
-- of party 0, 3 and 5 in the first, a middle and the last box slot, and the four reused bits
-- dirtied on party 1 and on the middle boxed record, which also carries 37 HP lost. Each trial
-- loads that image, Continues, checks the migrated records, steps aside, saves from the Start
-- menu, cuts the power `off` frames into the write, boots and Continues. Every sixth trial saves
-- once more after the recovery and loads that save.
--
-- PW_V14_STEP=<n> samples every n-th frame offset (default 5); PW_V14_FROM / PW_V14_TO bound them.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/SaveV14FirstWrite.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "SaveV14FirstWrite")

local USM_ICO_SAVE = 7
local SENTINEL = 0xFFFF
local CONTEXT_SHUTDOWN = 2
local SAVE_STATUS_OK, SAVE_STATUS_ERROR = 1, 0xFF
local BOX = S.BoxPokemon.size
local OUT = os.getenv("PW_OUT") or "./"
local STEP = tonumber(os.getenv("PW_V14_STEP") or "") or 5
local FROM = tonumber(os.getenv("PW_V14_FROM") or "") or 0
local TO = tonumber(os.getenv("PW_V14_TO") or "")
local HP_LOST = 37

local function readFile(p) local f = io.open(p, "rb"); if not f then return nil end local s = f:read("a"); f:close(); return s end
local function writeFile(p, s) local f = assert(io.open(p, "wb")); f:write(s); f:close() end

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

-- ---- the stored records --------------------------------------------------------------------------
local function party(i) return S.gParties + i * S.Pokemon.size end
local function box(b, s) return F.r32(S.gPokemonStoragePtr) + 4 + (b * 30 + s) * BOX end
-- v15 header: byte 0x13 bit 7 is assignedTitleBit3; the word at 0x1E is hpLost:12,
-- assignedTitleLow:2, shinyModifier:1, assignedTitleBit2:1 (include/pokemon.h).
local function title(a)
  local w = F.r16(a + 0x1E)
  return ((w >> 12) & 3) | (((w >> 15) & 1) << 2) | (((F.r8(a + 0x13) >> 7) & 1) << 3)
end
local function hpLost(a) return F.r16(a + 0x1E) & 0x0FFF end
-- The record with the title bits and hpLost masked out.
local function body(a)
  local t = {}
  for k = 0, BOX - 1 do
    local v = F.r8(a + k)
    if k == 0x13 then v = v & 0x7F elseif k == 0x1E then v = 0 elseif k == 0x1F then v = v & 0x40 end
    t[#t + 1] = string.char(v)
  end
  return table.concat(t)
end
local RECORDS = {
  { "party 0", function() return party(0) end }, { "party 1", function() return party(1) end },
  { "party 2", function() return party(2) end }, { "party 3", function() return party(3) end },
  { "party 4", function() return party(4) end }, { "party 5", function() return party(5) end },
  { "box 1 slot 1", function() return box(0, 0) end, 1 },
  { "box 7 slot 18", function() return box(6, 17) end, 4, HP_LOST },
  { "box 14 slot 30", function() return box(13, 29) end, 6 },
}
local baseline

local function records()
  local out = {}
  for i, r in ipairs(RECORDS) do out[i] = body(r[2]()) end
  return out
end

-- Every stored record reads as the v14 save held it, with no title and the HP it had lost.
local function checkRecords(tag)
  local bad = {}
  local now = records()
  for i, r in ipairs(RECORDS) do
    local a = r[2]()
    if F.r32(a) == 0 then bad[#bad + 1] = r[1] .. " is empty" end
    if title(a) ~= 0 then bad[#bad + 1] = r[1] .. " title " .. title(a) end
    if hpLost(a) ~= (r[4] or 0) then bad[#bad + 1] = r[1] .. " hpLost " .. hpLost(a) end
    if r[3] and now[i] ~= now[r[3]] then bad[#bad + 1] = r[1] .. " differs from its party twin" end
    if baseline and now[i] ~= baseline[i] then bad[#bad + 1] = r[1] .. " changed" end
  end
  local n = F.r8(S.gPartiesCount)
  if n ~= 6 then bad[#bad + 1] = "party count " .. n end
  F.check(tag .. ": the records are whole, untitled and keep their lost HP", #bad == 0, table.concat(bad, "; "))
  local ver = F.r8(F.sb2() + S.SaveBlock2.saveVersion)
  F.check(tag .. ": the loaded save is at the current format", ver == S.SAVE_FORMAT_VERSION, "version " .. ver)
  return #bad == 0
end

-- Save from the Start menu; hook(frame) runs on each frame of the flash write and returns true to stop.
local function driveSave(hook)
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  local c0 = F.r32(S.gSaveCounter)
  if not awaitControl(300) then return "nocontrol", 0 end
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon", 0 end
  local writing = 0
  for i = 1, 3000 do
    local started = F.r32(S.gSaveCounter) ~= c0
    local done = F.r16(S.gSaveAttemptStatus) ~= SENTINEL
    if started and not done then
      if hook and hook(writing) then return "cut", writing end
      writing = writing + 1
    end
    if done then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == SAVE_STATUS_OK and "done" or "failed", writing
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout", writing
end

local function reboot(tag)
  client.reboot_core()
  F.idle(60)
  local ok = F.boot(nil, true)
  F.idle(30)
  if F.reportCrash(tag) then return false end
  return ok and awaitControl(600)
end

-- The loaded file becomes the cart the game writes to, so every trial gets its own copy.
local image, copies = nil, 0
local function loadV14(tag)
  copies = copies + 1
  local p = string.format("%sv14_%03d.sav", OUT, copies)
  writeFile(p, image)
  client.loadsave(p)
  return reboot(tag)
end

local function stepAside()
  local x0 = F.pos()
  if not F.step("Right") then F.step("Left") end
  local x1 = F.pos()
  return x0 ~= x1
end

F.run(function()
  local img = readFile(here .. "fixtures/v14.srm")
  F.check("the v14 fixture is a 128K flash image", img ~= nil and #img >= 0x20000, img and tostring(#img) or "missing")
  if not img then F.finish(); return end
  image = img:sub(1, 0x20000)

  if not loadV14("first load") then F.check("the v14 save continues", false); F.finish(); return end
  F.check("the v14 save loads with a clean status", F.r16(S.gSaveFileStatus) == SAVE_STATUS_OK,
    string.format("status=%02X", F.r16(S.gSaveFileStatus)))
  F.w16(F.sb2() + S.SaveBlock2.optionsU16, (F.r16(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | 3)
  checkRecords("first load")
  baseline = records()
  local tileOld = { F.pos() }
  F.shot("v14_continued")

  -- One whole first save measures the write and must load as itself.
  F.check("a step aside marks the new save", stepAside())
  local tileNew = { F.pos() }
  local status, span = driveSave()
  F.check("the first v15 save lands", status == "done" and span > 0, status .. " span=" .. span)
  F.L(string.format("  the flash write spans %d frames; old tile (%d,%d) new tile (%d,%d)", span, tileOld[1], tileOld[2], tileNew[1], tileNew[2]))
  if reboot("whole save") then
    local x, y = F.pos()
    F.check("the whole first save loads clean on its own tile",
      x == tileNew[1] and y == tileNew[2] and F.r16(S.gSaveFileStatus) == SAVE_STATUS_OK,
      string.format("(%d,%d) status=%02X", x, y, F.r16(S.gSaveFileStatus)))
    checkRecords("whole save")
  else
    F.check("the whole first save continues", false)
  end

  local last = TO or (span + 1)
  local offsets = {}
  for off = FROM, last, STEP do offsets[#offsets + 1] = off end
  if offsets[#offsets] ~= last then offsets[#offsets + 1] = last end
  local tally = { old = 0, new = 0, mixed = 0 }
  for n, off in ipairs(offsets) do
    local tag = string.format("cut at frame %d", off)
    if not loadV14(tag .. " load") then F.check(tag .. ": the v14 save continues", false); break end
    F.w16(F.sb2() + S.SaveBlock2.optionsU16, (F.r16(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | 3)
    stepAside()
    status = driveSave(function(frame)
      if frame >= off then client.reboot_core(); return true end
      return false
    end)
    if not reboot(tag) then F.check(tag .. ": continued to the field", false); F.shot("cut_" .. off .. "_stuck"); break end
    local x, y = F.pos()
    local loaded = F.r16(S.gSaveFileStatus)
    local which = (x == tileOld[1] and y == tileOld[2]) and "old" or ((x == tileNew[1] and y == tileNew[2]) and "new" or "mixed")
    tally[which] = tally[which] + 1
    F.L(string.format("  %s (%s) -> %s status=%02X tile=(%d,%d)", tag, status, which, loaded, x, y))
    F.check(tag .. ": one save came back", which ~= "mixed", string.format("tile=(%d,%d)", x, y))
    if which == "new" then
      F.check(tag .. ": the new save loads clean", loaded == SAVE_STATUS_OK, string.format("status=%02X", loaded))
    else
      F.check(tag .. ": the v14 save loads as OK or as the previous save", loaded == SAVE_STATUS_OK or loaded == SAVE_STATUS_ERROR,
        string.format("status=%02X", loaded))
    end
    checkRecords(tag)
    if n % 6 == 1 then
      stepAside()
      local sx, sy = F.pos()
      status = driveSave()
      F.check(tag .. ": a save after the recovery lands", status == "done", status)
      if not reboot(tag .. " recovered") then F.check(tag .. ": continued after the recovery save", false); break end
      x, y = F.pos()
      F.check(tag .. ": the recovery save loads clean on its own tile",
        x == sx and y == sy and F.r16(S.gSaveFileStatus) == SAVE_STATUS_OK,
        string.format("(%d,%d) want (%d,%d) status=%02X", x, y, sx, sy, F.r16(S.gSaveFileStatus)))
      checkRecords(tag .. " recovered")
    end
  end
  F.L(string.format("  trials=%d old=%d new=%d mixed=%d", #offsets, tally.old, tally.new, tally.mixed))
  F.check("an early cut keeps the v14 save", tally.old > 0)
  F.check("a cut after the write keeps the v15 save", tally.new > 0)
  F.finish()
end)

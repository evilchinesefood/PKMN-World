-- The Kanto VS Seeker used outside Kanto and in Kanto places FireRed refuses it.
--
-- The seeker is a Kanto mechanic: Johto and Hoenn keep Match Call, which counts its steps in the
-- low byte of trainerRematchStepCounter while the seeker's charge has the high byte. Used through
-- SELECT on a Johto or Hoenn route (with trainers on screen, charged and uncharged) it must only say
-- there is nobody in range and give control back, leaving the step counter, the charging flag and
-- every rematch offer untouched; the
-- route's trainers must not turn to face the player. Indoors in Kanto it must give OAK's "not
-- the time" line. A seeded mash (PW_SEED) runs over each use.
--
-- Setup gives the seeker and a Pokemon and warps beside each route's trainers; the uses are real
-- SELECT presses.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/VsSeekerRegions.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "VsSeekerRegions")

local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local PARTY_SIZE = 6
local ITEM_VS_SEEKER = 714
local SPECIES_RATTATA = 19
local MASH = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }

local seed = tonumber(os.getenv("PW_SEED") or "") or 7
local function rand(n)
  seed = (seed * 1103515245 + 12345) % 2147483648
  return (seed >> 16) % n + 1
end

local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, v in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function createMon(species, level)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, level)
  le32(b, 0)
  for _ = 1, 4 do le16(b, 0) end
  b[#b + 1] = 0x02
  runScript(b); F.idle(20)
end
local function addItem(id, qty) runScript({ 0x44, id & 0xFF, id >> 8, qty & 0xFF, qty >> 8, 0x02 }); F.idle(10) end

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function awaitControl(n, key)
  local steady = 0
  for i = 1, n do
    if hasControl() then steady = steady + 1 else steady = 0 end
    if steady >= 20 then return true end
    if key and steady == 0 and i % 25 == 0 then F.press(key, 2) else emu.frameadvance() end
    if i % 120 == 0 and F.reportCrash("await") then return false end
  end
  return false
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end

local CH = { [0x00] = " ", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xB0] = "...", [0xB8] = ",", [0xB4] = "'",
             [0xF0] = ":", [0xFE] = " ", [0xFA] = " ", [0xFB] = " " }
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
local function text()
  local t = {}
  for i = 0, 300 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF then break end
    t[#t + 1] = CH[c] or "#"
  end
  return (table.concat(t):gsub("%s+", " "))
end

local function counter() return F.r16(F.sb1() + S.SaveBlock1.trainerRematchStepCounter) end
local function setCounter(v) F.w16(F.sb1() + S.SaveBlock1.trainerRematchStepCounter, v) end
local function rematchBytes()
  local t = {}
  for i = 0, 99 do t[#t + 1] = string.format("%02X", F.r8(F.sb1() + S.SaveBlock1.trainerRematches + i)) end
  return table.concat(t)
end
local function flagBytes()
  local t = {}
  for i = 0, 0x103F // 8 do t[#t + 1] = string.char(F.r8(F.sb1() + S.SaveBlock1.flags + i)) end
  return table.concat(t)
end
-- Movement type and facing of every live object but the player and follower. An active seeker
-- rewrites trainers' movement types; fixed-facing objects must also keep their facing.
local function facings()
  local t = {}
  local player = F.r8(S.gPlayerAvatar + 5)
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if i ~= player and (F.r8(o) & 1) ~= 0 and F.r8(o + S.ObjectEvent.localId) ~= 0xFE then
      local mt = F.r8(o + 6)
      local dir = (mt >= 0x7 and mt <= 0xA) and (F.r8(o + S.ObjectEvent.facing) & 0xF) or "-"
      t[#t + 1] = string.format("%d:%d/%s", F.r8(o + S.ObjectEvent.localId), mt, dir)
    end
  end
  return table.concat(t, " ")
end

local function warp(g, n, x, y)
  runScript({ 0x39, g, n, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
  for _ = 1, 600 do
    F.idle(4)
    local px, py = F.pos()
    if F.grp() == g and F.mapn() == n and px == x and py == y and F.ow() then
      awaitControl(1500, "B")
      F.idle(30)
      return hasControl()
    end
  end
  return false
end

local function use(tag, mash)
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_VS_SEEKER)
  local lines = {}
  F.press("Select", 2)
  local seen = ""
  for f = 1, 900 do
    local t = text()
    if t ~= seen then seen = t; lines[#lines + 1] = t end
    if f > 60 and hasControl() then break end
    if mash then
      if f % 6 < 2 then joypad.set({ [MASH[rand(#MASH)]] = true }) else joypad.set({}) end
    else
      if f % 40 == 39 then joypad.set({ A = true }) else joypad.set({}) end
    end
    emu.frameadvance()
    if f == 50 then F.shot(tag) end
  end
  joypad.set({})
  local ctl = awaitControl(1200, "B")
  return ctl, table.concat(lines, " | ")
end

-- A refusal: nobody in range, control back, nothing changed.
local function refuses(tag, g, n, x, y, mash, charge)
  if not F.check(tag .. ": warp", warp(g, n, x, y), where()) then return end
  if charge then setCounter(charge) end
  local c0, r0, f0, face0 = counter(), rematchBytes(), flagBytes(), facings()
  local ctl, lines = use(tag, mash)
  F.L("  " .. tag .. " text: " .. lines)
  F.check(tag .. ": control returns, no crash", ctl and not F.reportCrash(tag), where())
  if not mash then
    F.check(tag .. ": says nobody is in range", lines:find("no Trainers within range") ~= nil, lines)
  end
  F.check(tag .. ": step counter untouched", counter() == c0, string.format("0x%04X -> 0x%04X", c0, counter()))
  F.check(tag .. ": rematch offers untouched", rematchBytes() == r0, "")
  F.check(tag .. ": flags untouched", flagBytes() == f0, "")
  F.check(tag .. ": no trainer turned", facings() == face0, face0 .. " -> " .. facings())
  F.check(tag .. ": the field is walkable", F.step("Down") or F.step("Up") or F.step("Left") or F.step("Right"), where())
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  createMon(SPECIES_RATTATA, 50)
  addItem(ITEM_VS_SEEKER, 1)
  F.check("setup: the seeker is in the bag", F.itemCount(ITEM_VS_SEEKER) == 1, tostring(F.itemCount(ITEM_VS_SEEKER)))

  -- Johto Route 30 and Hoenn Route 102 with trainers on screen: uncharged, charged (high byte 100)
  -- and at Match Call's full count (low byte 255), plain and mashed.
  refuses("johto Route 30", 75, 3, 25, 27, false, 0x0000)
  refuses("johto Route 30 charged", 75, 3, 24, 26, false, 0x6400)
  refuses("johto Route 30 mash", 75, 3, 25, 27, true, 0x00FF)
  refuses("hoenn Route 102", 0, 17, 28, 13, false, 0x6400)
  refuses("hoenn Route 102 full count", 0, 17, 29, 13, false, 0x00FF)
  refuses("hoenn Route 102 mash", 0, 17, 28, 13, true, 0x0010)

  -- Indoors in Kanto: OAK's line, nothing used.
  if F.check("kanto Pewter Gym: warp", warp(40, 2, 6, 12), where()) then
    setCounter(0x6400)
    local c0 = counter()
    local ctl, lines = use("kanto Pewter Gym", false)
    F.L("  kanto Pewter Gym text: " .. lines)
    F.check("kanto Pewter Gym: OAK's not-the-time line", lines:find("OAK") ~= nil and lines:find("time") ~= nil, lines)
    F.check("kanto Pewter Gym: control returns", ctl, where())
    F.check("kanto Pewter Gym: charge untouched", counter() == c0, string.format("0x%04X", counter()))
  end
  F.finish()
end)

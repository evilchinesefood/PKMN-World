-- The Mt. Chimney cable car, which no suite rode. The attendants at the Route 112 and Mt. Chimney
-- stations ask YES/NO, lead the player into the car, run the CableCar scene and warp; the far
-- station's ON_FRAME table walks the player out while VAR_CABLE_CAR_STATION_STATE is set.
--
-- Setup gives one Pokemon (so a follower walks behind the player) and warps into the Route 112
-- station. Everything after that is real input: NO, then YES both ways with seeded mashes
-- (PW_SEED) from the YES through the scene and the exit walk, a ride at Instant text, and a save
-- in the station followed by a soft reset in the middle of the scene and Continue. Each ride must
-- reach the other station with the player walked out of the car, the station state cleared,
-- control back, the follower beside the player, and the station exit working. After the reset
-- the player must stand where the save was, with the state still clear, and ride again.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/CableCarRides.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "CableCarRides")

local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local PARTY_SIZE = 6
local SPECIES_PONYTA = 77
local OBJ_EVENT_ID_FOLLOWER = 0xFE
local USM_ICO_SAVE = 7
local SENTINEL = 0xFFFF
local G = 19
local LOWER, UPPER = 0, 1 -- Route112_CableCarStation, MtChimney_CableCarStation
local NAME = { [LOWER] = "Route 112 station", [UPPER] = "Mt. Chimney station" }
local VAR_CABLE_CAR_STATION_STATE = 0x40A3
local GAME_STAT_RODE_CABLE_CAR = 48

local seed = tonumber(os.getenv("PW_SEED") or "") or 1
local function rand(n)
  seed = (seed * 1103515245 + 12345) % 2147483648
  return (seed >> 16) % n + 1
end
local MASH_KEYS = { "A", "B", "Up", "Down", "Left", "Right", "Start", "Select", "L", "R" }

local SCRIPT_BUF = S.gStringVar4 + 900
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

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function awaitControl(n)
  local steady = 0
  for i = 1, n do
    if hasControl() then steady = steady + 1 else steady = 0 end
    if steady >= 20 then return true end
    emu.frameadvance()
    if i % 120 == 0 and F.reportCrash("await") then return false end
  end
  return false
end
local function var(v) return F.r16(F.sb1() + S.SaveBlock1.vars + (v - 0x4000) * 2) end
local function stat(id)
  return F.r32(F.sb1() + S.SaveBlock1.gameStats + id * 4) ~ F.r32(F.sb2() + S.SaveBlock2.encryptionKey)
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function follower()
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) ~= 0 and F.r8(o + S.ObjectEvent.localId) == OBJ_EVENT_ID_FOLLOWER then
      return { hidden = ((F.r8(o + 1) >> 5) & 1) == 1, x = F.rs16(o + 0x10) - 7, y = F.rs16(o + 0x12) - 7 }
    end
  end
end

local function warp(n, x, y)
  runScript({ 0x39, G, n, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
  for _ = 1, 600 do
    F.idle(4)
    local px, py = F.pos()
    if F.grp() == G and F.mapn() == n and px == x and py == y and hasControl() then F.idle(20); return true end
  end
  return false
end

-- Stand below the attendant (6,6) and talk (from wherever the player stands in the station). Returns true once the YES/NO box is up.
local function askAttendant(tag)
  if not F.leg(6, 7) then F.check(tag .. ": reaches the attendant", false, where()); return false end
  F.face("Up")
  F.w8(S.sMenu + S.Menu.cursorPos, 0)
  F.w8(S.sMenu + S.Menu.maxCursorPos, 0)
  F.press("A", 2)
  for i = 1, 600 do
    if F.r8(S.sMenu + S.Menu.maxCursorPos) == 1 then F.idle(6); return true end
    if i % 40 == 0 then F.press("A", 2); joypad.set({}) end
    emu.frameadvance()
  end
  F.check(tag .. ": the attendant asks YES/NO", false, where())
  return false
end

local function landed(tag, dest, rides0)
  local x, y = F.pos()
  F.check(tag .. ": arrives at the " .. NAME[dest], F.grp() == G and F.mapn() == dest, where())
  F.check(tag .. ": walked out of the car to (6,7)", x == 6 and y == 7, where())
  F.check(tag .. ": station state cleared", var(VAR_CABLE_CAR_STATION_STATE) == 0, tostring(var(VAR_CABLE_CAR_STATION_STATE)))
  F.check(tag .. ": one ride counted", stat(GAME_STAT_RODE_CABLE_CAR) == rides0 + 1,
    string.format("%d -> %d", rides0, stat(GAME_STAT_RODE_CABLE_CAR)))
  F.shot(tag .. "_arrived")
  -- the follower comes back out with the player's first step
  F.check(tag .. ": a step away from the car lands", F.step("Down"), where())
  x, y = F.pos()
  F.idle(20)
  local fo = follower()
  F.check(tag .. ": follower out beside the player", fo ~= nil and not fo.hidden
    and math.abs(fo.x - x) + math.abs(fo.y - y) <= 1, fo and string.format("(%d,%d) hidden=%s", fo.x, fo.y, tostring(fo.hidden)) or "none")
  F.shot(tag .. "_arrived")
end

-- YES and ride. mash presses seeded keys from the YES to the end of the exit walk.
local function ride(tag, from, mash)
  local dest = from == LOWER and UPPER or LOWER
  local rides0 = stat(GAME_STAT_RODE_CABLE_CAR)
  if not askAttendant(tag) then return false end
  F.press("A", 2)
  local left, steady, crashed, shot = false, 0, false, false
  for i = 1, 6000 do
    if not F.ow() then left = true end
    if left and not shot and i % 200 == 0 then F.shot(tag .. "_scene"); shot = true end
    local onDest = F.grp() == G and F.mapn() == dest
    if onDest and hasControl() then steady = steady + 1 else steady = 0 end
    if steady >= 30 then break end
    if mash and not hasControl() and i % 3 == 0 then
      joypad.set({ [MASH_KEYS[rand(#MASH_KEYS)]] = true })
    elseif not mash and i % 45 == 0 and F.ow() and not onDest then
      joypad.set({ A = true }) -- page "Please step this way."
    else
      joypad.set({})
    end
    emu.frameadvance()
    if i % 60 == 0 and F.reportCrash(tag) then crashed = true; break end
  end
  joypad.set({})
  F.check(tag .. ": the cable car scene ran", left, "")
  F.check(tag .. ": control returns, no crash", steady >= 30 and not crashed, where())
  landed(tag, dest, rides0)
  return F.mapn() == dest
end

-- Leave by the station door and come back in, proving the exit works after the ride.
local function exitAndReturn(tag, n)
  if not F.leg(6, 10) then F.check(tag .. ": walks to the station door", false, where()); return false end
  for _ = 1, 120 do
    if F.mapn() ~= n or F.grp() ~= G then break end
    joypad.set({ Down = true }); emu.frameadvance()
  end
  joypad.set({})
  local out = F.grp() ~= G and awaitControl(900)
  F.check(tag .. ": the station door leads outside", out, where())
  F.shot(tag .. "_outside")
  local back = warp(n, 6, 8)
  F.check(tag .. ": back in the station", back, where())
  return out and back
end

local function saveNow()
  for try = 1, 3 do
    awaitControl(1800)
    F.w16(S.gSaveAttemptStatus, SENTINEL)
    F.press("Start", 2); F.idle(60)
    if F.selectStartIcon(USM_ICO_SAVE) then
      for i = 1, 3000 do
        if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
          F.idle(30)
          for _ = 1, 6 do F.press("B", 2); F.idle(20) end
          if F.r16(S.gSaveAttemptStatus) == 1 then return true end
          break
        end
        if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
        emu.frameadvance()
      end
    end
    F.L("  save attempt " .. try .. " failed")
    for _ = 1, 6 do F.press("B", 2); F.idle(20) end
  end
  return false
end

local function softReset()
  local before = F.cb2()
  for held = 1, 600 do
    joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance()
    if held >= 10 and F.cb2() ~= before then break end
  end
  joypad.set({})
end

local function setInstant(on)
  -- Options text speed: low bits of SaveBlock2.optionsU16; 3 is Instant on this build.
  local a = F.sb2() + S.SaveBlock2.optionsU16
  local v = F.r16(a)
  F.w16(a, on and ((v & ~7) | 3) or ((v & ~7) | 1))
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  createMon(SPECIES_PONYTA, 30)
  F.check("one Pokemon in the party", F.r8(S.gPartiesCount) >= 1, tostring(F.r8(S.gPartiesCount)))
  if not F.check("warp into the Route 112 station", warp(LOWER, 6, 8), where()) then F.finish(); return end

  -- NO: nothing happens
  local rides0 = stat(GAME_STAT_RODE_CABLE_CAR)
  if askAttendant("decline") then
    F.press("B", 2)
    for _ = 1, 8 do F.idle(30); F.press("B", 2) end
    F.check("decline: control returns", awaitControl(900), where())
    local x, y = F.pos()
    F.check("decline: still in the Route 112 station at (6,7)", F.mapn() == LOWER and x == 6 and y == 7, where())
    F.check("decline: no ride counted, state clear", stat(GAME_STAT_RODE_CABLE_CAR) == rides0
      and var(VAR_CABLE_CAR_STATION_STATE) == 0, "")
  end

  if ride("up", LOWER, false) then
    exitAndReturn("up exit", UPPER)
    if ride("down mash", UPPER, true) then
      exitAndReturn("down exit", LOWER)
      if ride("up mash", LOWER, true) then
        warp(UPPER, 6, 8)
        setInstant(true)
        ride("down instant", UPPER, false)
        setInstant(false)
      end
    end
  end

  -- save in the Route 112 station, ride, reset in the middle of the scene, Continue
  if F.mapn() ~= LOWER then warp(LOWER, 6, 8) end
  F.leg(6, 7)
  if F.check("reset: save in the station", saveNow(), where()) then
    local sx, sy = F.pos()
    local saved = stat(GAME_STAT_RODE_CABLE_CAR)
    if askAttendant("reset") then
      F.press("A", 2)
      local inScene = false
      for i = 1, 3000 do
        if not F.ow() then inScene = true; break end
        if i % 45 == 0 then F.press("A", 2) else F.idle(1) end
      end
      F.check("reset: the scene started", inScene, "")
      F.idle(60 + rand(400))
      F.shot("reset_mid_scene")
      softReset()
      F.idle(60)
      local booted = F.boot(nil, true)
      F.check("reset: Continue reaches the field", booted)
      if booted then
        F.check("reset: no crash screen", not F.reportCrash("reset"), "")
        local x, y = F.pos()
        F.check("reset: resumes where it saved", F.grp() == G and F.mapn() == LOWER and x == sx and y == sy, where())
        F.check("reset: station state clear, ride count from the save", var(VAR_CABLE_CAR_STATION_STATE) == 0
          and stat(GAME_STAT_RODE_CABLE_CAR) == saved,
          string.format("state %d rides %d", var(VAR_CABLE_CAR_STATION_STATE), stat(GAME_STAT_RODE_CABLE_CAR)))
        F.check("reset: control returns", awaitControl(2400), where())
        F.shot("reset_continued")
        if F.step("Down") then F.step("Up") end
        ride("after reset", LOWER, false)
      end
    end
  end
  F.finish()
end)

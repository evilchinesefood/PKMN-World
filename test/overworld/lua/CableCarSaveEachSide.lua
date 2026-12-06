-- The Mt. Chimney cable car with a save and a soft reset on each side (stress pass 19, lane
-- trickhouse2). CableCarRides saves only in the Route 112 station and resets mid-scene.
--
-- Upper side: save in the Mt. Chimney station, soft reset, Continue. Ride down with an autosave due
--   and soft reset while the Route 112 station's ON_FRAME script walks the player out of the car
--   (state 2, before control). No save may be written on the way, and Continue must stand the
--   player back where the save was upstairs, the state clear, the ride count from the save and the
--   attendant ready to talk.
-- Lower side: ride down again and save the moment control returns beside the car, soft reset,
--   Continue: still beside the car, the state clear, the attendant answering, and a ride back up.
--   The station door then leads out to Mt. Chimney and back.
--
-- Debug setup only reaches scenes: one Pokemon (a follower walks behind) and a warp script into the
-- Mt. Chimney station. Every talk, YES, mash, save and reset is real input. PW_CABLE_SEED seeds the
-- mash.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/CableCarSaveEachSide.lua pokemonworld.gba
--        --out _pwtest/cablecar --timeout 1800

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "CableCarSaveEachSide"
local F = require("lib").new(S, CASE)

local SEED = tonumber(os.getenv("PW_CABLE_SEED") or "") or 19112

local HUB_GROUP = 100
local LOWER, UPPER = { g = 19, m = 0 }, { g = 19, m = 1 }   -- Route 112 and Mt. Chimney stations
local MT_CHIMNEY = { g = 24, m = 12 } -- its station doors are (17,36) and (18,36)
local NAME = { [0] = "Route 112 station", [1] = "Mt. Chimney station" }
local FLAG_SYS_POKEMON_GET = 0x948
local VAR_CABLE_CAR_STATION_STATE = 0x40A3
local GAME_STAT_RODE_CABLE_CAR = 48
local SPECIES_PONYTA = 77

local W = require("livewalk").new(S, F, SEED)
local varGet, mapIs, where, hasControl, awaitControl = W.varGet, W.mapIs, W.where, W.hasControl, W.awaitControl
local go, walkable, warpScript, driveSave, softReset = W.go, W.walkable, W.warpScript, W.driveSave, W.softReset

-- QoL #7 autosave, made due by rewinding its interval stamp (AutosaveStress does the same) rather
-- than idling ten emulated minutes. gSaveCounter counts every save written.
local AUTOSAVE_BIT, AUTOSAVE_INTERVAL = 13, 60 * 600
local function autosaveOn()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, F.r16(a) | (1 << AUTOSAVE_BIT))
end
local function autosaveDue() F.w32(S.sLastAutosaveFrame, (F.r32(S.gMain + 0x20) - AUTOSAVE_INTERVAL - 10) & 0xFFFFFFFF) end
local function saves() return F.r32(S.gSaveCounter) end

local function at(t, x, y) local px, py = F.pos(); return mapIs(t) and px == x and py == y end
local function stat(id) return F.r32(F.sb1() + S.SaveBlock1.gameStats + id * 4) ~ F.r32(F.sb2() + S.SaveBlock2.encryptionKey) end
local function rides() return stat(GAME_STAT_RODE_CABLE_CAR) end
local function carState() return varGet(VAR_CABLE_CAR_STATION_STATE) end
local function stateText() return string.format("%s state=%d rides=%d", where(), carState(), rides()) end

-- Talk to the attendant (6,6) from (6,7), answer YES and press on until `stop()` (or the far
-- station gives control back). mash presses seeded A/B from the YES.
local function ride(tag, from, mash, stop)
  local dest = mapIs(LOWER) and UPPER or LOWER
  if not go(6, 7, tag .. "_walk") then F.check(tag .. ": reaches the attendant", false, where()); return false end
  F.face("Up")
  W.clearMenu()
  F.press("A", 2)
  local answered, left, hit, calm = false, false, false, 0
  for i = 1, 6000 do
    if not F.ow() then left = true end
    if not answered and W.menuMax() == 1 then
      F.idle(6)
      for _ = 1, 4 do if F.mcur() == 0 then break end; F.press("Up", 2); F.idle(8) end
      F.press("A", 2); answered = true
    elseif answered and stop and stop(dest) then hit = true; break
    elseif mapIs(dest) and hasControl() then
      calm = calm + 1
      if calm >= 30 then break end
    else
      calm = 0
      if mash and answered then
        if i % 3 == 0 then F.press(W.rand(2) == 0 and "A" or "B", 1 + W.rand(2)) end
      elseif i % 40 == 0 then F.press("A", 2) end
    end
    joypad.set({}); emu.frameadvance()
    if i % 60 == 0 and F.reportCrash(tag) then break end
  end
  F.check(tag .. ": YES and the scene ran", answered and left, stateText())
  return dest, hit
end
local function arrived(tag, dest, rides0)
  F.shot(tag .. "_arrived")
  F.check(tag .. ": at the " .. NAME[dest.m] .. " beside the car (6,7)", at(dest, 6, 7) and hasControl(), stateText())
  F.check(tag .. ": state clear, one ride counted", carState() == 0 and rides() == rides0 + 1, stateText())
end
local function resetContinue(tag)
  softReset(); F.idle(60)
  local booted = F.boot(nil, true)
  F.check(tag .. ": Continue reaches the field", booted)
  if not booted then return false end
  F.idle(30)
  F.check(tag .. ": no crash after Continue", not F.reportCrash(tag))
  F.shot(tag:gsub(" ", "_") .. "_continued")
  return true
end
-- The attendant still asks YES/NO; answer NO.
local function attendantAnswers(tag)
  local p = W.talk(6, 7, "Up", tag:gsub(" ", "_"), "no")
  F.check(tag .. ": the attendant asks and NO is taken", #p >= 2 and awaitControl(300) and carState() == 0, table.concat(p, " // "))
end

local function upperSide()
  F.check("upper: beside the attendant", go(6, 8, "upper_spot"), where())
  local rides0 = rides()
  autosaveOn()
  F.check("upper: saved with autosave on", driveSave(), stateText())
  if not resetContinue("upper reset") then return false end
  F.check("upper reset: Continue in the Mt. Chimney station at (6,8)", at(UPPER, 6, 8), stateText())
  F.check("upper reset: control and walkable", awaitControl(600) and walkable("upper_reset"))

  autosaveDue()
  local saves0 = saves()
  local dest, hit = ride("walkout", UPPER, true, function(d) return mapIs(d) and F.ow() and carState() ~= 0 end)
  F.shot("walkout_before_reset")
  F.check("walkout: reached the Route 112 station during the walk out", hit and mapIs(LOWER), stateText())
  F.check("walkout: no save written on the way, with an autosave due", saves() == saves0,
    string.format("saves %d -> %d", saves0, saves()))
  if not resetContinue("walkout reset") then return false end
  F.check("walkout reset: back where the save was upstairs", at(UPPER, 6, 8), stateText())
  F.check("walkout reset: state clear, ride count from the save", carState() == 0 and rides() == rides0, stateText())
  F.check("walkout reset: control and walkable", awaitControl(600) and walkable("walkout_reset"))
  attendantAnswers("walkout reset")
  return true
end

local function lowerSide()
  local rides0 = rides()
  local dest = ride("down", UPPER, false)
  if dest ~= LOWER then return false end
  arrived("down", LOWER, rides0)
  F.check("lower: saved beside the car", driveSave(), stateText())
  if not resetContinue("lower reset") then return false end
  F.check("lower reset: Continue beside the car at (6,7)", at(LOWER, 6, 7), stateText())
  F.check("lower reset: state clear, ride count kept", carState() == 0 and rides() == rides0 + 1, stateText())
  F.check("lower reset: control and walkable", awaitControl(600) and walkable("lower_reset"))
  attendantAnswers("lower reset")
  rides0 = rides()
  dest = ride("up", LOWER, true)
  if dest ~= UPPER then return false end
  arrived("up", UPPER, rides0)
  autosaveDue()
  local saves0 = saves()
  local out = go(6, 10, "upper_door") and W.through(6, 11, MT_CHIMNEY, "upper_out", "Down")
  F.check("up: the station door leads out to Mt. Chimney", out, where())
  for _ = 1, 60 do if saves() ~= saves0 then break end; F.idle(10) end
  F.check("up: control, the due autosave fires after the door", saves() == saves0 + 1,
    string.format("saves %d -> %d", saves0, saves()))
  awaitControl(600)
  if out then
    F.check("up: Mt. Chimney is walkable", walkable("mt_chimney"))
    F.check("up: back into the station", W.through(17, 36, UPPER, "upper_in", "Up"), where())
  end
  return true
end

F.run(function()
  F.L(string.format("case=%s seed=%d", CASE, SEED))
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
  F.w8(F.sb2() + S.SaveBlock2.introDoneBits, 7)
  W.flagSet(FLAG_SYS_POKEMON_GET, true)
  W.createMon(SPECIES_PONYTA, 30, {})
  F.check("setup: one Pokemon", F.r8(S.gPartiesCount) == 1, "party=" .. F.r8(S.gPartiesCount))
  if not F.check("setup: in the Mt. Chimney station", warpScript(UPPER, 6, 8), where()) then F.finish(); return end
  if upperSide() then lowerSide() end
  F.L("frames used: " .. emu.framecount())
  F.finish()
end)

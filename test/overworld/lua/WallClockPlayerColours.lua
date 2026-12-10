-- The bedroom wall clock in Kanto and Johto takes the player's colours: blue for the boy, pink for the
-- girl, when it is set and when it is looked at again. Hoenn chooses the colours by whose house the
-- clock hangs in (VAR_0x8004, set by each house's clock script), and the player always lives in
-- their own house there. Kanto and Johto have one bedroom for either player, and their clock scripts
-- never set VAR_0x8004, so the clock took whatever that scratch variable last held: 893 from the Hub
-- Pass gift on the first crossing, which reads as "not MALE", so a boy set a pink clock. Johto's
-- bedroom clock borrowed Brendan's script for a later look, so a girl set a pink clock and then saw
-- a blue one.
--
-- Played by real input, one new game per case: pick the gender, take the region's gate in the hub,
-- walk to the bedroom clock (Kanto: talk to it; Johto: the stairs trigger walks you there; Hoenn:
-- talk to it), set it, then talk to it again. The palette the clock screen loaded is compared with
-- the two clock palettes in the ROM. Hoenn's boy in Brendan's house is the control.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/WallClockPlayerColours.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "WallClockPlayerColours")

local HUB_GROUP = 100
local REGIONS = { "Kanto", "Johto", "Hoenn" }
local GATE_X = { 11, 16, 21 }

local function locked() return F.r8(S.sLockFieldControls) ~= 0 end
local function softReset()
  for _ = 1, 10 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
end

-- Which palette the clock screen loaded into BG palette 0.
local function clockColour()
  local male, female = true, true
  for i = 1, 15 do
    local c = F.r16(S.gPlttBufferUnfaded + i * 2)
    if c ~= F.r16(S.gWallClockMale_Pal + i * 2) then male = false end
    if c ~= F.r16(S.gWallClockFemale_Pal + i * 2) then female = false end
  end
  return male and "blue" or (female and "pink" or "neither")
end

-- Advance frames for `n`, returning the clock colour if the clock screen showed meanwhile.
local function watch(n, colour)
  for _ = 1, n do
    emu.frameadvance()
    if not colour and F.cb2() == S.CB2_WallClock then
      F.idle(4)
      colour = clockColour()
    end
  end
  return colour
end

-- From the title, start a new game as the chosen gender and stop at the hub with control.
local function newGame(girl)
  F.idle(300)
  local f = 0
  while f < 20000 and not F.taskLive(S.Task_OakSpeech_HandleGenderInput) do
    local p = f % 30
    if p < 3 then joypad.set({ A = true }) elseif p >= 15 and p < 17 then joypad.set({ Start = true }) else joypad.set({}) end
    emu.frameadvance(); f = f + 1
    if f % 600 == 0 and F.noteCrash("newgame") then return false end
  end
  if not F.taskLive(S.Task_OakSpeech_HandleGenderInput) then return false end
  F.idle(20)
  if girl then F.press("Down", 2); F.idle(20) end
  F.press("A", 2); F.idle(30)
  return F.boot(HUB_GROUP)
end

local function playCase(region, girl)
  local tag = string.format("%s %s", REGIONS[region], girl and "girl" or "boy")
  local want = girl and "pink" or "blue"
  if not F.check(tag .. ": new game reaches the hub", newGame(girl)) then return end
  F.check(tag .. ": gender saved", F.r8(F.sb2() + S.SaveBlock2.playerGender) == (girl and 1 or 0))

  local gx = GATE_X[region]
  if not F.check(tag .. ": walks to the gate", F.route({ { gx, 4 }, { gx, 3 } }, tag .. "_gate")) then return end
  F.face("Up")
  F.press("A", 2)
  local arrived = false
  for _ = 1, 300 do
    F.idle(40)
    if F.grp() ~= HUB_GROUP and F.ow() and not locked() and F.ensureFree() then arrived = true; break end
    if F.noteCrash(tag .. "_cross") then break end
    F.press("A", 2)
  end
  if not F.check(tag .. ": arrives in the bedroom", arrived,
      string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), F.pos())) then return end

  -- To the clock. Johto's stairs trigger takes over at (9,3) and walks the player under the clock.
  local pts
  if region == 1 then pts = { { 5, 6 }, { 5, 2 }, { 6, 2 } }
  elseif region == 2 then pts = { { 2, 6 }, { 2, 4 }, { 9, 4 }, { 9, 3 } }
  else pts = { { 5, 2 } } end
  local walked = F.route(pts, tag .. "_clock")
  if region ~= 2 then
    if not F.check(tag .. ": walks to the clock", walked) then return end
    F.face("Up")
    F.press("A", 2)
  end

  -- Set it: A through the lines and the hands, Up then A picks Yes at "Is this the correct time?".
  local setColour
  for i = 1, 60 do
    setColour = watch(40, setColour)
    if i > 3 and F.ow() and not locked() then break end
    F.press("Up", 2); F.idle(6); F.press("A", 2)
  end
  F.shot(tag:gsub(" ", "_") .. "_after_set")
  F.check(tag .. ": the clock is set", setColour ~= nil and F.ow() and not locked())
  F.check(tag .. ": the clock being set is " .. want, setColour == want, tostring(setColour))

  -- Look at it again.
  if region == 2 then F.leg(10, 2) end
  F.face("Up")
  F.press("A", 2)
  local viewColour = watch(240)
  F.shot(tag:gsub(" ", "_") .. "_view")
  F.check(tag .. ": the clock looked at again is " .. want, viewColour == want, tostring(viewColour))
  F.check(tag .. ": control comes back", F.dismiss(20))
end

F.run(function()
  client.speedmode(F.speed)
  local cases = { { 1, false }, { 1, true }, { 2, false }, { 2, true }, { 3, false } }
  for i, c in ipairs(cases) do
    if i > 1 then softReset() end
    playCase(c[1], c[2])
  end
  F.finish()
end)

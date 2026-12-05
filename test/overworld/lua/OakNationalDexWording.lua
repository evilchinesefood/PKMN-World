-- Prof. Oak's National Dex upgrade speech must be a grammatical English sentence.
--
-- The Olivine Port scene is inherited from pokemonHnS, which dropped the article out of
-- "you will make an honest attempt on our behalf". pokecrystal has no such line, so this is
-- not retail wording that the project chose to keep: it is a typo this tree inherited and
-- ships, on the one-off scene that hands the player the NATIONAL POKéDEX.
--
-- Drive: set the Johto story var the map's ON_TRANSITION gate reads (VAR_NEWBARKTOWN_LABSTATE,
-- a SaveBlock3 region var), clear FLAG_HIDE_OLIVINE_PORT_OAK (a SaveBlock3 Johto flag), warp into
-- OLIVINE_CITY_PORT_INSIDE, walk up to Oak and talk. The oracle is gStringVar4, read every frame
-- while the scene pages, so every line the player actually sees is captured.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "OakNationalDexWording")

local HUB_GROUP = 100
local PORT_G, PORT_M = 88, 8                           -- MAP_OLIVINE_CITY_PORT_INSIDE
local ENTRY_X, ENTRY_Y = 8, 10                         -- the tile warp 0 drops the player on
local OAK_X, OAK_Y = 8, 16
local CONTEXT_SHUTDOWN = 2

-- include/constants/region_vars.h: VAR_JOHTO_BASE = 0xA080, VAR_NEWBARKTOWN_LABSTATE = +0x01,
-- stored in gSaveblock3.region.regionVars[id - REGION_VARS_START (0xA000)].
local VAR_LABSTATE_INDEX = 0xA081 - 0xA000
local LABSTATE_OAK_SHOWN = 11                          -- the ON_TRANSITION gate is `lt 11`
-- include/constants/johto_flags.h: FLAG_JOHTO_BASE = 0x6000, OLIVINE_PORT_OAK = +0x0F,
-- stored in gSaveblock3.region.johtoFlags[(id - 0x6000) / 8].
local FLAG_OAK_HIDDEN = 0x0F

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end

local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end

local function setRegionVar(index, value)
  F.w16(F.sb3() + S.SaveBlock3.regionVars + index * 2, value)
end

local function clearJohtoFlag(bit)
  local a = F.sb3() + S.SaveBlock3.johtoFlags + bit // 8
  F.w8(a, F.r8(a) & ~(1 << (bit % 8)))
end

local function decode(addr, max)
  local out = {}
  for i = 0, (max or 400) - 1 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c == 0x00 then out[#out + 1] = " "
    elseif c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c >= 0xA1 and c <= 0xAA then out[#out + 1] = string.char(48 + c - 0xA1)
    elseif c == 0xAB then out[#out + 1] = "!"
    elseif c == 0xAC then out[#out + 1] = "?"
    elseif c == 0xAD then out[#out + 1] = "."
    elseif c == 0xAE then out[#out + 1] = "-"
    elseif c == 0xB8 then out[#out + 1] = ","
    elseif c == 0xB4 then out[#out + 1] = "'"
    elseif c == 0xFE or c == 0xFA or c == 0xFB then out[#out + 1] = " "
    else out[#out + 1] = "?" end
  end
  return table.concat(out)
end

-- Page the scene with A, keeping every distinct gStringVar4 the game expands.
local function record(tag, frames, seen)
  seen = seen or {}
  for i = 1, frames do
    if i % 8 == 0 and F.reportCrash(tag) then break end
    local t = decode(S.gStringVar4)
    if t ~= "" and not seen[t] then
      seen[t] = true; seen[#seen + 1] = t; F.L("  " .. tag .. ": " .. t)
    end
    joypad.set((i % 14 < 2) and { A = true } or {})
    emu.frameadvance()
  end
  joypad.set({})
  return seen
end

local function sawLine(seen, needle)
  for _, t in ipairs(seen) do if t:find(needle, 1, true) then return t end end
  return nil
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot into the hub", false); F.finish(); return end
  F.ensureFree()
  instantText()

  -- Oak only exists on the map once the Elm S.S. Ticket scene has run; before that the map's
  -- ON_TRANSITION re-hides him on every entry, so the var has to be set BEFORE the warp.
  setRegionVar(VAR_LABSTATE_INDEX, LABSTATE_OAK_SHOWN)
  clearJohtoFlag(FLAG_OAK_HIDDEN)

  if not F.check("warp into Olivine Port",
      F.warpTo(0, 8, 8, 0, 0, 8, 0, 0, 0, PORT_G, PORT_M, "olivine_port")) then
    F.finish(); return
  end
  clearJohtoFlag(FLAG_OAK_HIDDEN)   -- ON_TRANSITION ran on the way in; make sure he stayed
  F.ensureFree()

  local x, y = F.pos()
  F.L(string.format("  arrived at (%d,%d), walking to Oak at (%d,%d)", x, y, OAK_X, OAK_Y))
  F.check("entry warp puts the player in the corridor north of Oak",
    x == ENTRY_X and y == ENTRY_Y, string.format("(%d,%d)", x, y))

  -- Walk down the one-tile corridor and stop on the tile north of Oak, facing him.
  local reached = F.route({ { OAK_X, OAK_Y - 1 } }, "to_oak")
  F.check("walked up to Oak", reached, string.format("at (%d,%d)", select(1, F.pos()), select(2, F.pos())))
  if not reached then F.shot("no_oak"); F.finish(); return end
  F.face("Down")

  F.press("A", 3)
  local seen = record("oak", 1400)
  F.shot("oak_scene")

  -- The scene really ran: the upgrade line and the sign-off both have to be in the transcript.
  F.check("the National Dex upgrade scene played",
    sawLine(seen, "was upgraded") ~= nil, tostring(#seen) .. " distinct lines")
  F.check("Oak signs off to the RADIO TOWER",
    sawLine(seen, "radio show") ~= nil or sawLine(seen, "RADIO TOWER") ~= nil)

  -- The defect: a dropped article. Assert the sentence the player reads, not the source.
  local line = sawLine(seen, "honest attempt")
  F.check("Oak's closing line is on screen", line ~= nil)
  if line then
    F.check("Oak's closing line reads 'make an honest attempt'",
      line:find("make an honest attempt", 1, true) ~= nil, line)
    F.check("no line in the scene drops the article before 'honest attempt'",
      sawLine(seen, "make honest attempt") == nil, tostring(line))
  end

  for _ = 1, 40 do if hasControl() then break end F.press("B", 2); F.idle(20) end
  F.finish()
end)

-- The Saffron Fighting Dojo's two Hitmon balls, played through their own scripts.
--
-- PR #240 ("Let greedy players take both Dojo Hitmons and Mt. Moon fossils") moved each ball off
-- the shared FLAG_GOT_HITMON_FROM_DOJO gate and on to its own hide flag, so that taking one no
-- longer locks the other, and rewrote the refusal line to "You already took this one."
-- `ValidateGreedyGifts.py` pins that each ball reads its own hide flag, and no suite had ever
-- driven the room. Neither ball script sets its hide flag; what sets it is the engine, inside
-- `removeobject VAR_LAST_TALKED` (`RemoveObjectEventByLocalIdAndMap` calls
-- `FlagSet(GetObjectEventFlagIdByObjectEventId(...))`, `src/event_object_movement.c:1716`). That
-- is one load-bearing engine side effect holding up the whole QoL change, in a room whose
-- `AlreadyGotHitmon` branch nothing can reach while it works, so a map-event or engine change
-- that broke it would be silent. This suite plays it: both balls once each, then two re-entries.
--
-- Each ball is approached from the tile below it, (5,4) for Hitmonlee and (7,4) for Hitmonchan,
-- and never from (6,3) or (6,4): both ball scripts run
-- `applymovement LOCALID_KARATE_MASTER, Common_Movement_WalkInPlaceFasterUp`, which turns the
-- Karate Master at (6,5) from FACE_DOWN to facing up, and his trainer sight of 2 then covers his
-- own column at (6,4) and (6,3). Standing there to take the first gift gets the player challenged
-- the moment the gift ends -- real behaviour for a player who has not beaten him yet, and not what
-- this suite is measuring. The columns either side of him are out of his sight, and a map reload
-- puts him back to FACE_DOWN. Scenarios:
--   take_hitmonlee          at (5,4) face Up, A, YES, no nickname -> one HITMONLEE arrives
--   take_hitmonchan         leave and come back at (7,4): the emptied ball is gone, and the other
--                           one still answers (#240's QoL) -> one HITMONCHAN arrives
--   reentry_1 / reentry_2   leave to Saffron City (40,13) and come back, then press A at each
--                           ball's tile again: neither ball may be standing there and neither may
--                           hand over a second Hitmon
-- The oracle is a census of HITMONLEE and HITMONCHAN across the party and all 14 PC boxes: one
-- each, however many times the room is re-entered. Setup is a coordinate warp only; every A, the
-- YES at "You want the hard-kicking HITMONLEE?" and the nickname answer are real input.
--
-- Discrimination was not measured against a tamper build. The check that would go red is the
-- census: drop `removeobject VAR_LAST_TALKED` from the two receive branches and nothing writes
-- the hide flag, so every re-entry re-offers both balls and the census climbs 1 -> 2 -> 3.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/DojoHitmonBallsStayTaken.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "DojoHitmonBallsStayTaken")

local CONTEXT_SHUTDOWN = 2
local SPECIES_HITMONLEE, SPECIES_HITMONCHAN = 106, 107
local BOXES, PER_BOX = 14, 30
-- MAP_SAFFRON_CITY_DOJO = (2 | (48 << 8)); MAP_SAFFRON_CITY = (10 | (37 << 8))
local AT_LEE, AT_CHAN = { 48, 2, 5, 4 }, { 48, 2, 7, 4 }
local OUTSIDE = { 37, 10, 40, 13 }    -- the tile below the Dojo door
local LEE_BALL, CHAN_BALL = { 5, 3 }, { 7, 3 }
local BUF = S.gStringVar4 + 900

-- ---- harness ------------------------------------------------------------------------------------
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function runScript(bytes)
  for i, v in ipairs(bytes) do F.w8(BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
end
local function warp(at, tag)
  local g, n, x, y = at[1], at[2], at[3], at[4]
  runScript({ 0x39, g, n, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
  for _ = 1, 600 do
    F.idle(4)
    local px, py = F.pos()
    if F.grp() == g and F.mapn() == n and px == x and py == y and hasControl() then F.idle(30); return true end
  end
  local px, py = F.pos()
  F.L(string.format("  WARP %s failed: at %d/%d (%d,%d)", tag or "", F.grp(), F.mapn(), px, py))
  return false
end

-- ---- state --------------------------------------------------------------------------------------
local function partyCount() return F.r8(S.gPartiesCount) end
local function order(p)
  local o = {}
  for i = 0, 3 do o[i] = F.r8(S.sSubstructOffsets + i * 24 + p % 24) * 3 end
  return o
end
local function monSpecies(a)
  local key = F.r32(a) ~ F.r32(a + 4)
  return (F.r32(a + 32 + order(F.r32(a))[0] * 4) ~ key) & 0x7FF
end
-- Every Hitmon the player owns, party and PC boxes alike, so a gift sent to a box still counts.
local function census()
  local lee, chan = 0, 0
  for i = 0, partyCount() - 1 do
    local sp = monSpecies(S.gParties + i * S.Pokemon.size)
    if sp == SPECIES_HITMONLEE then lee = lee + 1 elseif sp == SPECIES_HITMONCHAN then chan = chan + 1 end
  end
  local storage = F.r32(S.gPokemonStoragePtr)
  for i = 0, BOXES * PER_BOX - 1 do
    local sp = monSpecies(storage + 4 + i * S.BoxPokemon.size)
    if sp == SPECIES_HITMONLEE then lee = lee + 1 elseif sp == SPECIES_HITMONCHAN then chan = chan + 1 end
  end
  return lee, chan
end
local function ballAt(t)
  for _, o in ipairs(F.objdump()) do if o.x == t[1] and o.y == t[2] then return true end end
  return false
end

local CH = {}
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
CH[0x00] = " "; CH[0xAB] = "!"; CH[0xAC] = "?"; CH[0xAD] = "."; CH[0xB4] = "'"; CH[0xB8] = ","; CH[0x1B] = "E"
local function shownText()
  local s = {}
  for i = 0, 239 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF then break end
    s[#s + 1] = CH[c] or " "
  end
  return table.concat(s)
end

-- Face the ball and press A. Every A is real input; the nickname question is answered NO so the
-- naming screen never runs, and "You want ... ?" takes the default YES.
local function pressBall(tag, dir)
  F.face(dir)
  F.w8(S.gStringVar4, 0xFF)
  local said, last = {}, nil
  for i = 1, 1400 do
    local s = shownText()
    if s ~= last then last = s; if #s > 0 then said[#said + 1] = s; F.L("  " .. tag .. ": " .. s) end end
    if i > 40 and hasControl() then break end
    local btn = nil
    if i == 2 then btn = "A"
    elseif i % 22 == 0 then btn = shownText():lower():find("nickname") and "B" or "A" end
    joypad.set(btn and { [btn] = true } or {})
    emu.frameadvance()
  end
  if F.reportCrash(tag) then return said end
  F.shot(tag)
  F.check(tag .. ": control returns", hasControl(), "")
  return said
end
local function saidAny(said, pattern)
  for _, s in ipairs(said) do if s:lower():find(pattern:lower(), 1, true) then return true end end
  return false
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  if not F.check("reach the Dojo", warp(AT_LEE, "dojo")) then F.finish(); return end

  local lee0, chan0 = census()
  F.check("no Hitmon to start with", lee0 == 0 and chan0 == 0, string.format("lee=%d chan=%d", lee0, chan0))
  F.check("take_hitmonlee: the ball is on its tile", ballAt(LEE_BALL), "")

  local said = pressBall("take_hitmonlee", "Up")
  F.check("take_hitmonlee: the Karate Master offers HITMONLEE", saidAny(said, "HITMONLEE"), table.concat(said, " | "))
  local lee, chan = census()
  F.check("take_hitmonlee: exactly one HITMONLEE arrives", lee == 1 and chan == 0, string.format("lee=%d chan=%d", lee, chan))
  F.check("take_hitmonlee: its ball is gone", not ballAt(LEE_BALL), "")

  -- #240's own QoL: the other ball must still answer, and the emptied one must already be gone on
  -- the next entry rather than only for the rest of this visit.
  if not F.check("take_hitmonchan: step outside", warp(OUTSIDE, "chan_out")) then F.finish(); return end
  if not F.check("take_hitmonchan: walk back in", warp(AT_CHAN, "chan_in")) then F.finish(); return end
  F.shot("room_after_hitmonlee")
  F.check("take_hitmonchan: the emptied HITMONLEE ball did not come back", not ballAt(LEE_BALL), "")
  F.check("take_hitmonchan: the other ball is still on its tile", ballAt(CHAN_BALL), "")

  said = pressBall("take_hitmonchan", "Up")
  F.check("take_hitmonchan: the other ball still answers", saidAny(said, "HITMONCHAN"), table.concat(said, " | "))
  lee, chan = census()
  F.check("take_hitmonchan: exactly one HITMONCHAN arrives", lee == 1 and chan == 1, string.format("lee=%d chan=%d", lee, chan))
  F.check("take_hitmonchan: its ball is gone", not ballAt(CHAN_BALL), "")

  -- Leave the room and come back. Neither emptied ball may be standing there again, and neither
  -- may hand over a second Hitmon however many times the room is re-entered.
  for visit = 1, 2 do
    local tag = "reentry_" .. visit
    if not F.check(tag .. ": step outside", warp(OUTSIDE, tag .. "_out")) then break end
    if not F.check(tag .. ": walk back in", warp(AT_LEE, tag .. "_in")) then break end
    F.shot(tag .. "_room")
    F.check(tag .. ": the HITMONLEE ball is still gone", not ballAt(LEE_BALL), "")
    F.check(tag .. ": the HITMONCHAN ball is still gone", not ballAt(CHAN_BALL), "")

    said = pressBall(tag .. "_lee", "Up")
    F.check(tag .. ": HITMONLEE is not offered again", not saidAny(said, "You want the hard"), table.concat(said, " | "))
    if not F.check(tag .. ": cross to the other ball", warp(AT_CHAN, tag .. "_chan")) then break end
    said = pressBall(tag .. "_chan", "Up")
    F.check(tag .. ": HITMONCHAN is not offered again", not saidAny(said, "You want the piston"), table.concat(said, " | "))

    lee, chan = census()
    F.check(tag .. ": still one Hitmon each", lee == 1 and chan == 1, string.format("lee=%d chan=%d", lee, chan))
  end

  -- ensureFree probes Left and Right. At (7,4) Left is (6,4), the Karate Master's column, but he
  -- is back to FACE_DOWN after this map load and no gift has turned him up, so it is safe; (8,4)
  -- is wall, so the probe uses Left.
  F.check("the field is walkable at the end", F.ensureFree(), "")
  F.finish()
end)

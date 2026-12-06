-- The #1154 class outside the Trick House (stress pass 19, lane trickhouse2): Hoenn rooms whose
-- state is put right by the map the vanilla exit leads to, left by the HUB PASS instead. Each must
-- keep its state while away, converge on the next visit through its only door, and take the player
-- back in visible and walkable.
--
-- trainerhill: the Trainer Hill lobby after the receptionist starts a challenge (save, YES, a mode;
--   VAR_TRAINER_HILL_IS_ACTIVE 1), which only Route 111's ON_TRANSITION clears. The HUB PASS must be
--   refused there (InTrainerHillChallenge counts the lobby); out by the door and back in, the var is
--   0, the counter trigger asks again and NO pushes the player back.
-- museum: the Oceanic Museum's fee paid (VAR_SLATEPORT_MUSEUM_1F_STATE 1), which Slateport's
--   ON_TRANSITION clears. HUB PASS out, back in from Slateport: the fee is asked and paid again,
--   once, and the stairs lead on to 2F.
-- institute: the Weather Institute after Shelly and the Castform gift (VAR_WEATHER_INSTITUTE_STATE 1),
--   which Route 119's ON_TRANSITION moves to 2 with the workers downstairs. HUB PASS out of 2F, back
--   in from Route 119: state 2, the workers on 1F and not 2F, and 2F clear of Team Aqua.
--
-- Indoor rooms refuse the Sky Charm and Teleport (outdoor map types only, as Fly in vanilla), so the
-- HUB PASS is the way out these rooms gained. Debug setup only reaches scenes: party, items, money,
-- story flags and vars as the story leaves them, and warp scripts to each door. Every walk, talk,
-- choice, fee and HUB PASS is real input.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/HubPassStoryRooms.lua pokemonworld.gba
--        --out _pwtest/storyrooms --timeout 1800

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "HubPassStoryRooms"
local F = require("lib").new(S, CASE)

local SEED = tonumber(os.getenv("PW_STORY_SEED") or "") or 19113

local HUB_GROUP = 100
local ROUTE111, HILL = { g = 0, m = 26 }, { g = 26, m = 60 }
local SLATEPORT, MUSEUM1, MUSEUM2 = { g = 0, m = 1 }, { g = 9, m = 7 }, { g = 9, m = 8 }
local ROUTE119, INST1, INST2 = { g = 0, m = 34 }, { g = 32, m = 0 }, { g = 32, m = 1 }

local FLAG_SYS_POKEMON_GET, FLAG_HOENN_CHAMPION = 0x948, 0xA4A
local FLAG_RECEIVED_CASTFORM = 0x97
local FLAG_HIDE_ROUTE_119_TEAM_AQUA, FLAG_HIDE_1F_WORKERS, FLAG_HIDE_2F_WORKERS = 0x37A, 0x37C, 0x37D
local FLAG_HIDE_2F_AQUA_GRUNT_M = 0x3E0
local VAR_REPEL_STEP_COUNT = 0x4021
local VAR_TRAINER_HILL_IS_ACTIVE, VAR_SLATEPORT_MUSEUM_1F_STATE, VAR_WEATHER_INSTITUTE_STATE = 0x40D6, 0x40AA, 0x40B3
local ITEM_HUB_RETURN = 893
local SPECIES_SWAMPERT, MOVE_SURF = 260, 57
local OBJ_PLAYER = 0xFF

local W = require("livewalk").new(S, F, SEED)
local flagGet, flagSet, varGet, varSet, mapIs, where = W.flagGet, W.flagSet, W.varGet, W.varSet, W.mapIs, W.where
local hasControl, awaitControl, go, through, walkable, warpScript = W.hasControl, W.awaitControl, W.go, W.through, W.walkable, W.warpScript

local function money() return F.money() end
local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ F.r32(F.sb2() + S.SaveBlock2.encryptionKey)) end
local function playerVisible()
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) ~= 0 and F.r8(o + S.ObjectEvent.localId) == OBJ_PLAYER then
      return (F.r8(o + S.ObjectEvent.flags1) & 0x20) == 0
    end
  end
  return false
end
local function settled(tag) return hasControl() and playerVisible() and walkable(tag) end

-- A YES/NO box found by moving its cursor (item messages run no script); A pages text ahead of it.
local function yesNo(want, tag)
  for _ = 1, 24 do
    if F.reportCrash("yesno_" .. tag) then return false end
    local c0 = F.mcur()
    F.press("Down", 2); F.idle(12)
    local live = F.mcur() ~= c0
    if not live then c0 = F.mcur(); F.press("Up", 2); F.idle(12); live = F.mcur() ~= c0 end
    if live then
      for _ = 1, 6 do
        if F.mcur() == want then F.press("A", 2); F.idle(60); return true end
        F.press(F.mcur() > want and "Up" or "Down", 2); F.idle(12)
      end
      return false
    end
    F.press("A", 2); F.idle(35)
  end
  return false
end
local function hubPass(tag)
  awaitControl(300)
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_HUB_RETURN)
  F.press("Select", 2); F.idle(60)
  local asked = yesNo(0, tag)
  for i = 1, 600 do
    if F.ow() and F.grp() == HUB_GROUP then break end
    if i % 10 == 0 then F.press("B", 2) else F.idle(4) end
  end
  local ok = F.grp() == HUB_GROUP and awaitControl(900)
  F.shot(tag .. "_hub")
  return asked and ok
end

-- Page a scripted conversation, answering each menu with picks[n] (default row 0), until done()
-- holds with control. Returns the text pages.
local function converse(tag, picks, done)
  local pages, last, n = {}, "", 0
  W.clearMenu()
  for i = 1, 4000 do
    local t = W.decode(S.gStringVar4)
    if t ~= "" and t ~= last then pages[#pages + 1] = t; last = t end
    if W.menuMax() >= 1 then
      n = n + 1
      local want = picks[n] or 0
      F.idle(8)
      for _ = 1, 6 do if F.mcur() == want then break end; F.press(F.mcur() < want and "Down" or "Up", 2); F.idle(8) end
      F.shot(tag .. "_menu" .. n)
      F.press("A", 2)
      W.clearMenu()
    elseif hasControl() and i > 30 and done() then break
    elseif i % 20 == 0 then F.press("A", 2) end
    joypad.set({}); emu.frameadvance()
    if i % 60 == 0 and F.reportCrash(tag) then break end
  end
  F.L("  " .. tag .. ": " .. table.concat(pages, " // "))
  return pages
end

local function enter(outside, x, y, room, tag)
  if not warpScript(outside, x, y + 1) then F.check(tag .. ": outside the door", false, where()); return false end
  local ok = through(x, y, room, tag .. "_in", "Up")
  F.check(tag .. ": walked in through the door", ok, where())
  return ok
end

-- ---- Trainer Hill --------------------------------------------------------------------------------
local function trainerHill()
  flagSet(FLAG_HOENN_CHAMPION, true)
  if not enter(ROUTE111, 31, 113, HILL, "hill") then return end
  F.check("hill: walked to the counter", go(9, 6, "hill_counter"), where())
  local p = converse("hill_start", {}, function() return varGet(VAR_TRAINER_HILL_IS_ACTIVE) == 1 end)
  F.check("hill: the receptionist started a challenge", varGet(VAR_TRAINER_HILL_IS_ACTIVE) == 1 and W.said(p, "Get set"),
    "active=" .. varGet(VAR_TRAINER_HILL_IS_ACTIVE) .. " " .. table.concat(p, " // "))
  F.check("hill: control and walkable in the lobby", settled("hill_live"))
  -- InTrainerHillChallenge counts the lobby (TRAINER_HILL_ENTRANCE) while a challenge is live
  hubPass("hill")
  for _ = 1, 8 do if hasControl() then break end; F.press("B", 2); F.idle(30) end
  F.check("hill: the HUB PASS is refused in the live lobby", mapIs(HILL) and varGet(VAR_TRAINER_HILL_IS_ACTIVE) == 1
    and settled("hill_refused"), where())
  local out = go(9, 15, "hill_door") and through(9, 16, ROUTE111, "hill_out", "Down")
  F.check("hill: the lobby door leads out to Route 111", out, where())
  if not out then return end
  local ok = through(31, 113, HILL, "hill back_in", "Up")
  F.check("hill back: walked back in", ok, where())
  if not ok then return end
  F.check("hill back: Route 111 ended the challenge", varGet(VAR_TRAINER_HILL_IS_ACTIVE) == 0, "active=" .. varGet(VAR_TRAINER_HILL_IS_ACTIVE))
  F.check("hill back: walked to the counter", go(9, 6, "hill_counter2"), where())
  local q = converse("hill_again", { 1 }, function() return true end)
  F.check("hill back: the counter asks again and NO pushes the player back", W.said(q, "Please do visit us again")
    and varGet(VAR_TRAINER_HILL_IS_ACTIVE) == 0, table.concat(q, " // "))
  local x, y = F.pos()
  F.check("hill back: below the counter, shown and walkable", mapIs(HILL) and y > 6 and settled("hill_back"), where())
end

-- ---- Oceanic Museum ------------------------------------------------------------------------------
local function payFee(tag)
  F.check(tag .. ": walked to the fee counter", go(9, 7, tag .. "_counter"), where())
  local m0 = money()
  local p = converse(tag .. "_fee", {}, function() return true end)
  F.check(tag .. ": the fee is asked and paid once", W.said(p, "Would you like to enter") and money() == m0 - 50
    and varGet(VAR_SLATEPORT_MUSEUM_1F_STATE) == 1, string.format("money %d -> %d state=%d :: %s", m0, money(),
    varGet(VAR_SLATEPORT_MUSEUM_1F_STATE), table.concat(p, " // ")))
end
local function museum()
  setMoney(5000)
  if not enter(SLATEPORT, 30, 26, MUSEUM1, "museum") then return end
  payFee("museum")
  F.check("museum: the HUB PASS leaves with the fee paid", hubPass("museum"), where())
  F.check("museum: state kept while away", varGet(VAR_SLATEPORT_MUSEUM_1F_STATE) == 1)
  if not enter(SLATEPORT, 30, 26, MUSEUM1, "museum back") then return end
  F.check("museum back: Slateport cleared the fee", varGet(VAR_SLATEPORT_MUSEUM_1F_STATE) == 0)
  payFee("museum back")
  F.check("museum back: the stairs lead to 2F", through(6, 1, MUSEUM2, "museum_2f"), where())
  F.check("museum back: 2F shown and walkable", settled("museum_2f"))
end

-- ---- Weather Institute ---------------------------------------------------------------------------
local function institute()
  -- as Route119_WeatherInstitute_2F_EventScript_ShellyDefeated and the Castform gift leave it
  varSet(VAR_WEATHER_INSTITUTE_STATE, 1)
  flagSet(FLAG_HIDE_ROUTE_119_TEAM_AQUA, true)
  flagSet(FLAG_HIDE_2F_AQUA_GRUNT_M, true)
  flagSet(FLAG_HIDE_2F_WORKERS, false)
  flagSet(FLAG_HIDE_1F_WORKERS, true)
  flagSet(FLAG_RECEIVED_CASTFORM, true)
  if not warpScript(INST2, 17, 3) then F.check("institute: on 2F", false, where()); return end
  F.check("institute: 2F shown and walkable", settled("inst_2f"))
  F.check("institute: the HUB PASS leaves 2F", hubPass("institute"), where())
  F.check("institute: state 1 kept while away", varGet(VAR_WEATHER_INSTITUTE_STATE) == 1)
  if not enter(ROUTE119, 6, 32, INST1, "institute back") then return end
  F.check("institute back: Route 119 moved the story on (state 2)", varGet(VAR_WEATHER_INSTITUTE_STATE) == 2,
    "state=" .. varGet(VAR_WEATHER_INSTITUTE_STATE))
  F.check("institute back: the workers are on 1F, not 2F", not flagGet(FLAG_HIDE_1F_WORKERS) and flagGet(FLAG_HIDE_2F_WORKERS))
  F.check("institute back: walked over to the first worker's desk", go(6, 6, "inst_worker"), where())
  local objs = W.objTiles()
  F.check("institute back: a 1F worker stands at (5,4)", objs["5,4"] ~= nil)
  F.check("institute back: the stairs lead to 2F", through(17, 1, INST2, "inst_up"), where())
  objs = W.objTiles()
  F.check("institute back: 2F has no Team Aqua", objs["4,6"] == nil and objs["15,6"] == nil and objs["10,8"] == nil)
  F.check("institute back: 2F shown and walkable", settled("inst_back"))
end

F.run(function()
  F.L(string.format("case=%s seed=%d", CASE, SEED))
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
  F.w8(F.sb2() + S.SaveBlock2.introDoneBits, 7)
  flagSet(FLAG_SYS_POKEMON_GET, true)
  W.createMon(SPECIES_SWAMPERT, 70, { MOVE_SURF })
  W.addItem(ITEM_HUB_RETURN, 1)
  varSet(VAR_REPEL_STEP_COUNT, 999)
  F.check("setup: one Pokemon", F.r8(S.gPartiesCount) == 1, "party=" .. F.r8(S.gPartiesCount))
  if CASE == "HubPassStoryRooms" or CASE == "trainerhill" then trainerHill() end
  if CASE == "HubPassStoryRooms" or CASE == "museum" then museum() end
  if CASE == "HubPassStoryRooms" or CASE == "institute" then institute() end
  F.L("frames used: " .. emu.framecount())
  F.finish()
end)

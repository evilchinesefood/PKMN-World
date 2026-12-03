-- The roamer arrival cue (#947, #1007): a "?" above the player and the roamer's cry when a map
-- load leaves a roamer on the player's route.
--
-- Entei and Raikou are released by the Burned Tower special. Nothing pins them: the player walks
-- back and forth across the Route 30 / Route 31 seam, then in and out of the Route 30 house, and
-- the beasts move by the game's own rules on every load. Every frame is sampled. A load that
-- leaves an active roamer on the player's route must queue that roamer's cue, and the frame the
-- cue is consumed a "?" must rise and the cry must start; every other load (the house interior
-- included) must queue none, and nothing may queue a cue between loads. Wild Pokemon walking the
-- route raise "?" marks of their own, so the "?" is only counted on the frame the cue plays.
-- The last part saves next to Petalburg City (map 0/0, where an unset roamer map used to point),
-- continues three times and walks in: no cue may be left queued by the reload or fire in the city.
--
-- PW_CUE_CROSSINGS / PW_CUE_DOORS cap the two loops (defaults 400 and 120).
-- Run: test/overworld/mgba-run.sh test/overworld/lua/RoamerArrivalCue.lua pokemonworld.gba

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "RoamerArrivalCue")

local ROUTE30, ROUTE31, HOUSE = { 75, 3 }, { 75, 4 }, { 98, 6 }
local ROUTE102, PETALBURG = { 0, 17 }, { 0, 0 }
local SPECIES_JOLTEON, MOVE_NUZZLE = 135, 609
local ROAMER_COUNT, ROAMER_SIZE = 2, 28
local MAP_TYPE_ROUTE, MAP_TYPE_OCEAN_ROUTE = 3, 6
local MAPHEADER_MAP_TYPE = 0x18
local SPRITE_CALLBACK = 0x1C
local ANIM_QUESTION = 1
local CONTEXT_RUNNING = 0
local PARTY_SIZE = 6
local USM_ICO_SAVE = 7
local SENTINEL = 0xFFFF
local VARS_START, VAR_REPEL_STEP_COUNT = 0x4000, 0x4021
local MAX_CROSSINGS = tonumber(os.getenv("PW_CUE_CROSSINGS") or "400")
local MAX_DOORS = tonumber(os.getenv("PW_CUE_DOORS") or "120")

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function mapIs(m) return F.grp() == m[1] and F.mapn() == m[2] end

local function roamer(i)
  local a = F.sb1() + S.SaveBlock1.roamer + i * ROAMER_SIZE
  return { species = F.r16(a + 8), active = F.r8(a + 19) ~= 0 }
end
local function roamerMap(i) return F.r8(S.sRoamerLocation + i * 2), F.r8(S.sRoamerLocation + i * 2 + 1) end

local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  F.idle(20)
end
local function giveMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, level)
  le32(b, (1 << 3) | (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  le16(b, 0)
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end

-- ---- the per-frame sampler --------------------------------------------------------------------
local frame, lastG, lastM = 0, -1, -1
local loads, current = {}, nil
local stats = { loads = 0, expected = 0, raised = 0 }

local function questionIcons()
  local n = 0
  for i = 0, S.Sprite.count - 1 do
    local sp = S.gSprites + i * S.Sprite.stride
    if (F.r16(sp + S.Sprite.inUse) & 1) == 1
       and (F.r32(sp + SPRITE_CALLBACK) & ~1) == (S.SpriteCB_TrainerIcons & ~1)
       and F.r8(sp + S.Sprite.animNum) == ANIM_QUESTION then
      n = n + 1
    end
  end
  return n
end
local function cryPlaying()
  local p = F.r32(S.gMPlay_PokemonCry)
  if p < 0x02000000 or p >= 0x04000000 then return false end
  local status = F.r32(p + 4)
  return (status & 0xFFFF) ~= 0 and (status & 0x80000000) == 0
end
-- What the player should be told: an active roamer whose current map is this route.
local function expectedCue(g, m)
  local mapType = F.r8(S.gMapHeader + MAPHEADER_MAP_TYPE)
  if mapType ~= MAP_TYPE_ROUTE and mapType ~= MAP_TYPE_OCEAN_ROUTE then return nil end
  for i = 0, ROAMER_COUNT - 1 do
    local r = roamer(i)
    local rg, rm = roamerMap(i)
    if r.active and rg == g and rm == m then return r.species end
  end
end

local phase = "setup"
-- Wild Pokemon walking the route raise "?" and "!" of their own, so a bare icon proves nothing. The
-- cue is the frame the queued species is consumed: the "?" and the cry must start right there.
local function closeLoad()
  local c = current
  if not c or c.phase == "setup" or not c.judged then return end
  stats.loads = stats.loads + 1
  local tag = string.format("%s load %d into %d/%d", c.phase, stats.loads, c.g, c.m)
  local where = string.format("roamers at %d/%d and %d/%d", c.r0g, c.r0m, c.r1g, c.r1m)
  F.check(tag .. ": the cue is queued exactly when a roamer is on this route", c.queued == (c.expect or 0),
    string.format("queued=%d expect=%s %s", c.queued, tostring(c.expect), where))
  if c.queued ~= 0 then
    stats.expected = stats.expected + 1
    F.L(string.format("  %s: roamer %d here, played=%s latency=%s icon=%s cry=%s", tag, c.queued,
      tostring(c.played), tostring(c.playFrame and (c.playFrame - c.frame)), tostring(c.icon), tostring(c.cry)))
    if c.playFrame then
      stats.raised = stats.raised + 1
      F.check(tag .. ": a ? rises with the cue", c.icon == true)
      F.check(tag .. ": the cry plays with the ?", c.cry == true)
      F.check(tag .. ": the cue plays on the route it reports", c.playG == c.g and c.playM == c.m,
        string.format("%s/%s", tostring(c.playG), tostring(c.playM)))
    else
      stats.unplayed = (stats.unplayed or 0) + 1
      F.L("    left before the player had control; frames on map " .. (frame - c.frame))
    end
  end
end

-- The save block's map id changes a few frames before the load that moves the roamers and queues
-- the cue, so the roamers are read once that load has had time to run.
local LOAD_WINDOW = 12
local lastCount, lastQueued = 0, 0
local function sample()
  frame = frame + 1
  if F.sb1() < 0x02000000 then return end
  local g, m = F.grp(), F.mapn()
  local queued = F.r16(S.sRoamerArrivalCueSpecies)
  if g ~= lastG or m ~= lastM then
    closeLoad()
    current = { phase = phase, frame = frame, g = g, m = m, queued = 0, r0g = -1, r0m = -1, r1g = -1, r1m = -1 }
    -- A cue still waiting from the load before cannot be told from this load's; skip judging it.
    if queued ~= 0 and queued == lastQueued then current.phase = "setup" end
    lastG, lastM = g, m
  end
  local c = current
  if c then
    if queued ~= 0 and queued ~= lastQueued then
      if c.queued ~= 0 or frame - c.frame > LOAD_WINDOW then
        F.check(string.format("%s: nothing queues a cue between map loads (frame %d, %d after the load)", c.phase,
          frame, frame - c.frame), false, "species " .. queued)
      end
      c.queued, c.queueFrame = queued, frame
    elseif queued == 0 and lastQueued ~= 0 and not c.playFrame then
      c.played, c.playFrame, c.playG, c.playM = lastQueued, frame, g, m
    end
    -- Judge the roamers the frame the cue is queued, or at the end of the window when none is.
    if not c.judged and (c.queueFrame == frame or frame - c.frame == LOAD_WINDOW) then
      c.judged = true
      c.expect = expectedCue(g, m)
      c.r0g, c.r0m = roamerMap(0)
      c.r1g, c.r1m = roamerMap(1)
    end
  end
  local count = questionIcons()
  if c and c.playFrame then
    local dt = frame - c.playFrame
    if dt <= 2 and count > lastCount then c.icon = true end
    if dt <= 8 and cryPlaying() then c.cry = true end
  end
  lastCount, lastQueued = count, queued
end
local function adv(keys) joypad.set(keys or {}); emu.frameadvance(); sample() end
local function wait(n) for _ = 1, n do adv() end end

-- Run from whatever wild Pokemon the walk met, then carry on.
local function settle(budget)
  for i = 1, budget or 3000 do
    if hasControl() then return true end
    if not F.ow() then adv({ B = true, A = (i % 40) < 3 or nil })
    elseif i % 30 == 0 then adv({ B = true })
    else adv() end
    if i % 600 == 0 and F.reportCrash("settle") then return false end
  end
  return hasControl()
end

-- Hold a direction until `done()` or the budget runs out; battles and scripts are settled on the way.
local function hold(dir, done, budget)
  for _ = 1, budget or 600 do
    if done() then wait(4); return true end
    if not hasControl() then
      if not settle() then return false end
    else
      adv({ [dir] = true })
    end
  end
  return done()
end

local function scriptWarp(map, x, y)
  local b = { 0x39, map[1], map[2], 0xFF }; le16(b, x); le16(b, y)
  b[#b + 1] = 0x27; b[#b + 1] = 0x02
  for i, v in ipairs(b) do F.w8(SCRIPT_BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 900 do
    adv()
    if mapIs(map) and hasControl() then wait(30); return true end
  end
  return false
end

local function driveSave()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == 1 and "done" or "failed"
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout"
end
local function softReset()
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  giveMon(SPECIES_JOLTEON, 100, { MOVE_NUZZLE })
  F.check("setup: a level 100 Jolteon leads", F.r8(S.gPartiesCount) == 1)
  F.w16(F.sb1() + S.SaveBlock1.vars + (VAR_REPEL_STEP_COUNT - VARS_START) * 2, 250)

  -- The Burned Tower release, as its script calls it.
  local b = { 0x23 }; le32(b, S.InitJohtoBeastRoamers | 1); b[#b + 1] = 0x02
  runScript(b)
  local r0, r1 = roamer(0), roamer(1)
  F.check("setup: Entei and Raikou roam", r0.active and r1.active and r0.species ~= r1.species,
    string.format("%d/%s %d/%s", r0.species, tostring(r0.active), r1.species, tostring(r1.active)))

  F.check("setup: on Route 30 below the Route 31 seam", scriptWarp(ROUTE30, 23, 2), where())
  F.shot("route30_start")

  -- ---- walking across the seam --------------------------------------------------------------
  phase = "walk"
  local crossings = 0
  for i = 1, MAX_CROSSINGS do
    local up = hold("Up", function() local _, y = F.pos(); return mapIs(ROUTE31) and y <= 20 end)
    local down = hold("Down", function() local _, y = F.pos(); return mapIs(ROUTE30) and y >= 2 end)
    if not (up and down) then
      F.check("walk " .. i .. ": the seam stays walkable", false, where())
      F.shot("walk_stuck")
      break
    end
    crossings = crossings + 2
    if F.reportCrash("walk" .. i) then break end
    if stats.expected >= 6 and i >= 60 then break end
  end
  wait(120)
  F.L(string.format("  walk: %d crossings, %d loads judged, %d with a roamer, %d ? raised", crossings, stats.loads,
    stats.expected, stats.raised))
  F.check("walk: the beasts reached the player's route at least three times", stats.expected >= 3,
    "expected=" .. stats.expected)
  F.shot("after_walk")
  local walkExpected = stats.expected

  -- ---- in and out of the Route 30 house -----------------------------------------------------
  phase = "door"
  F.check("door: below the Route 30 house door", scriptWarp(ROUTE30, 26, 40), where())
  local doors = 0
  for i = 1, MAX_DOORS do
    local into = hold("Up", function() return mapIs(HOUSE) and hasControl() end, 900)
    local out = hold("Down", function() return mapIs(ROUTE30) and hasControl() end, 900)
    if not (into and out) then
      F.check("door " .. i .. ": the house door keeps working", false, where())
      F.shot("door_stuck")
      break
    end
    doors = doors + 1
    if F.reportCrash("door" .. i) then break end
    if stats.expected - walkExpected >= 3 and i >= 30 then break end
  end
  wait(240)
  F.L(string.format("  door: %d round trips, %d loads with a roamer on Route 30", doors, stats.expected - walkExpected))
  F.check("door: a beast was on Route 30 for at least one exit", stats.expected - walkExpected >= 1,
    "expected=" .. (stats.expected - walkExpected))
  F.shot("after_doors")

  -- ---- Continue beside Petalburg City (map 0/0) ---------------------------------------------
  phase = "setup"
  F.check("continue: on Route 102 beside Petalburg City", scriptWarp(ROUTE102, 2, 9), where())
  local saved = driveSave()
  F.check("continue: saved on Route 102", saved == "done", saved)
  -- Continue moves every roamer to a fresh location set; whatever they read, Petalburg is no roamer map.
  for attempt = 1, 3 do
    softReset()
    F.idle(60)
    lastG, lastM, current = -1, -1, nil
    local booted = F.boot(nil, true)
    if not (booted and mapIs(ROUTE102)) then
      F.check("continue " .. attempt .. ": back on Route 102", false, where())
      break
    end
    for _ = 1, 600 do if hasControl() then break end F.idle(1) end
    local g0, m0 = roamerMap(0)
    local g1, m1 = roamerMap(1)
    F.L(string.format("  continue %d: roamer maps %d/%d and %d/%d, queued %d", attempt, g0, m0, g1, m1,
      F.r16(S.sRoamerArrivalCueSpecies)))
    F.check("continue " .. attempt .. ": no cue is left queued by the reload", F.r16(S.sRoamerArrivalCueSpecies) == 0)
    phase = "continue"
    lastG, lastM, lastQueued = F.grp(), F.mapn(), 0
    local before = stats.raised
    local walked = hold("Left", function() local x = F.pos(); return mapIs(PETALBURG) and x <= 27 end, 900)
    wait(120)
    closeLoad(); current = nil
    phase = "setup"
    F.check("continue " .. attempt .. ": walked into Petalburg City", walked, where())
    F.check("continue " .. attempt .. ": no cue in Petalburg City", stats.raised == before, "raised=" .. (stats.raised - before))
  end
  F.shot("petalburg_after_continue")

  F.check("no crash screen", not F.reportCrash("end"))
  F.check("the field is walkable at the end", settle(600) and (F.step("Up") or F.step("Down") or F.step("Left") or F.step("Right")),
    where())
  F.finish()
end)

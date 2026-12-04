-- Soft reset at odd moments inside a transition, then Continue.
--
-- Every case saves from the Start menu on a free field, starts one transition with real input
-- (a World Transit hub crossing, an Escape Rope, Dig, Teleport, a door warp, a stair warp, a
-- battle start, a battle end, a whiteout), and presses A+B+Start+Select a seeded number of
-- frames into it. Continue must then load the save it made: same map, tile, party, PC, money,
-- region and whiteout point, with control back and the field walkable. Nothing the interrupted
-- transition had already written to RAM may survive, and the transition must still work when it
-- is run again without a reset.
--
-- Two endgame cases follow the Hall of Fame instead: Johto's and Kanto's induction mashed to the
-- title, continued, and then saved at the post-league respawn and soft reset again. The second
-- Continue must land on the same tile with the champion's flags and league state intact.
--
-- PW_RESET_ONLY=<text> runs only matching cases. PW_RESET_SEED=<n> reseeds the reset moments.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/ResetTransitStress.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "ResetTransitStress")

local HUB_GROUP = 100
local USM_ICO_PARTY, USM_ICO_BAG, USM_ICO_SAVE = 1, 2, 7
local SENTINEL = 0xFFFF
local CONTEXT_RUNNING = 0
local PARTY_SIZE = 6
local ROW_PARTY_MENU, ROW_SET = 2, 9
local SPECIES_ABRA = 63
local MOVE_TELEPORT, MOVE_DIG = 100, 91
local ITEM_ESCAPE_ROPE = 120
local REGION_VARS_START = 0xA000
local VAR_LEAGUE_STATE = 0xA080 + 0x3B
local VAR_ROUTE27_STATE = 0xA080 + 0x39
local ONLY = os.getenv("PW_RESET_ONLY")
local SEED = tonumber(os.getenv("PW_RESET_SEED") or "") or 141414

local rngState = SEED
local function rnd(n)
  rngState = (rngState * 1103515245 + 12345) & 0x7FFFFFFF
  return rngState % n
end

local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function warp(g, m, w, tag)
  local gh, gt, go = d(g)
  local mh, mt, mo = d(m)
  local wh, wt, wo = d(w)
  return F.warpTo(gh, gt, go, mh, mt, mo, wh, wt, wo, g, m, tag)
end

local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b); F.idle(20)
  return F.r8(S.gPartiesCount)
end
local function addItem(id, qty)
  runScript({ 0x44, id & 0xFF, id >> 8, qty & 0xFF, qty >> 8, 0x02 }); F.idle(10)
end

-- SYSTEM_FLAGS is 0x948: POKEMON_GET then POKEDEX_GET. The Start wheel hides the POKeMON icon
-- without the first, and the debug Set Party does not set it.
local function flag(n)
  local a = F.sb1() + S.SaveBlock1.flags + n // 8
  F.w8(a, F.r8(a) | (1 << (n % 8)))
end

local function tapDown(n) for _ = 1, n do F.press("Down", 3); F.idle(16) end end
local function setParty()
  F.dbg(); F.idle(60)
  tapDown(ROW_PARTY_MENU); F.press("A", 3); F.idle(60)
  tapDown(ROW_SET); F.press("A", 3); F.idle(180)
  for _ = 1, 6 do F.press("B", 3); F.idle(20) end
end

-- Move the newest party member to the lead so a field move opens on it.
local function leadLast()
  local n = F.r8(S.gPartiesCount)
  if n < 2 then return end
  local size = S.Pokemon.size
  local last = {}
  for i = 0, size - 1 do last[i] = F.r8(S.gParties + (n - 1) * size + i) end
  for slot = n - 1, 1, -1 do
    for i = 0, size - 1 do
      F.w8(S.gParties + slot * size + i, F.r8(S.gParties + (slot - 1) * size + i))
    end
  end
  for i = 0, size - 1 do F.w8(S.gParties + i, last[i]) end
end

local function regionVarSet(id, v)
  F.w16(F.sb3() + S.SaveBlock3.regionVars + (id - REGION_VARS_START) * 2, v)
end
local function regionVarGet(id)
  return F.r16(F.sb3() + S.SaveBlock3.regionVars + (id - REGION_VARS_START) * 2)
end

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0
    and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function awaitControl(budget)
  local calm = 0
  for i = 1, budget or 1200 do
    calm = hasControl() and calm + 1 or 0
    if calm >= 20 then return true end
    if calm == 0 and i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return hasControl()
end

local function partyHash()
  local n = F.r8(S.gPartiesCount)
  local h = n
  for i = 0, n * S.Pokemon.size - 1, 4 do h = (h * 31 + F.r32(S.gParties + i)) & 0xFFFFFFFF end
  return h
end
local function heal()
  local a = F.sb1() + S.SaveBlock1.lastHealLocation
  return string.format("%d/%d(%d,%d)", F.r8(a), F.r8(a + 1), F.rs16(a + 4), F.rs16(a + 6))
end
local function snapshot()
  local x, y = F.pos()
  return { grp = F.grp(), map = F.mapn(), x = x, y = y, party = partyHash(), n = F.r8(S.gPartiesCount),
           money = F.money(), heal = heal(),
           region = F.r8(F.sb2() + S.SaveBlock2.currentRegion) }
end
local function fmt(s)
  return string.format("%d/%d (%d,%d) party=%08X n=%d money=%d region=%d heal=%s",
    s.grp, s.map, s.x, s.y, s.party, s.n, s.money, s.region, s.heal)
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

-- A scene can take control a few frames after the field first looks idle, which the post-league
-- arrival scripts do, so wait for a calm field and retry instead of reporting a save failure that
-- is only this suite being early.
local function saveNow()
  local why = "nostart"
  for try = 1, 3 do
    awaitControl(1800)
    why = driveSave()
    if why == "done" then return "done" end
    F.L(string.format("  save attempt %d: %s", try, why))
    for _ = 1, 6 do F.press("B", 2); F.idle(20) end
  end
  return why
end

-- The chord is read by the field, the menus and the battle alike, but a save in progress disables
-- it, so hold it until the game actually leaves whatever it was doing.
local function softReset()
  local before = F.cb2()
  for held = 1, 600 do
    joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance()
    if held >= 10 and F.cb2() ~= before then break end
  end
  joypad.set({})
end

local function continueAndCheck(tag, before, probeDir)
  F.idle(60)
  local booted = F.boot(nil, true)
  F.check(tag .. ": Continue reaches the field", booted)
  if not booted then return false end
  F.idle(40)
  if F.reportCrash(tag) then F.check(tag .. ": no crash screen", false); return false end
  local after = snapshot()
  F.L("  before " .. fmt(before))
  F.L("  after  " .. fmt(after))
  F.check(tag .. ": same map and tile", after.grp == before.grp and after.map == before.map
    and after.x == before.x and after.y == before.y, fmt(after))
  F.check(tag .. ": same party", after.party == before.party and after.n == before.n,
    string.format("%08X/%d vs %08X/%d", after.party, after.n, before.party, before.n))
  F.check(tag .. ": same money", after.money == before.money, after.money .. " vs " .. before.money)
  F.check(tag .. ": same region", after.region == before.region, after.region .. " vs " .. before.region)
  F.check(tag .. ": same whiteout point", after.heal == before.heal, after.heal .. " vs " .. before.heal)
  local ctl = awaitControl(2400)
  F.check(tag .. ": control returns", ctl, string.format("lock=%d status=%d cb2=%08X",
    F.r8(S.sLockFieldControls), F.r8(S.sGlobalScriptContextStatus), F.cb2()))
  F.shot(tag .. "_continued")
  if probeDir then
    local moved = F.step(probeDir) or F.step("Up") or F.step("Down") or F.step("Left") or F.step("Right")
    F.check(tag .. ": the field is walkable", moved, fmt(snapshot()))
  end
  return true
end

-- The graphical Start wheel's saved icon order, for a log line when an icon is missing.
local function wheel()
  if not S.sUsmState or S.sUsmState == 0 then return "no sUsmState" end
  local p = F.r32(S.sUsmState)
  if p < 0x02000000 or p >= 0x02040000 then return "wheel not built" end
  local count = F.r8(p + 23)
  local t = {}
  for i = 0, math.min(count, 12) - 1 do t[#t + 1] = F.r8(p + 11 + i) end
  return string.format("count=%d icons=[%s]", count, table.concat(t, ","))
end

-- Open the Start wheel and select one icon, retrying once from a closed menu.
local function openStartIcon(icon, tag)
  for try = 1, 3 do
    F.press("Start", 2); F.idle(70)
    if F.selectStartIcon(icon) then return true end
    F.L(string.format("  %s: icon %d not selected on try %d (%s, cb2=%08X)", tag, icon, try, wheel(), F.cb2()))
    for _ = 1, 4 do F.press("B", 2); F.idle(20) end
  end
  return false
end

-- A seeded single-button mash that never forms the soft-reset chord, so the reset below is the
-- only one the run makes.
local MASH = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }
local function mashFrames(n)
  local f = 0
  while f < n do
    local hold = 2 + rnd(4)
    local btn = MASH[rnd(#MASH) + 1]
    for _ = 1, hold do joypad.set({ [btn] = true }); emu.frameadvance() end
    local gap = rnd(4)
    for _ = 1, gap do joypad.set({}); emu.frameadvance() end
    f = f + hold + gap
  end
  joypad.set({})
end

-- Run `arm` to start a transition, mash through it for `at` frames, then reset.
-- The reset must land while the transition owns the game: the field must not be free, or the
-- player must already be somewhere else. A reset on a free field proves nothing.
local function resetAfter(tag, at, arm, quiet)
  local before = snapshot()
  F.check(tag .. ": saved before the transition", saveNow() == "done")
  before = snapshot()
  if arm and arm() == false then F.check(tag .. ": the transition started", false); return nil end
  if quiet then
    for _ = 1, at do joypad.set({}); emu.frameadvance() end
  else
    mashFrames(at)
  end
  local free = hasControl() and F.grp() == before.grp and F.mapn() == before.map
  local x, y = F.pos()
  F.L(string.format("  %s: reset %d frames in, cb2=%08X at %d/%d (%d,%d) lock=%d script=%d",
    tag, at, F.cb2(), F.grp(), F.mapn(), x, y, F.r8(S.sLockFieldControls), F.r8(S.sGlobalScriptContextStatus)))
  F.check(tag .. ": the reset lands inside the transition", not free,
    string.format("cb2=%08X at %d/%d lock=%d", F.cb2(), F.grp(), F.mapn(), F.r8(S.sLockFieldControls)))
  F.shot(tag .. "_before_reset")
  softReset()
  return before
end

-- A mash can leave a screen open or a scene running; the next case's debug warp would then be
-- typed into whatever is on top. Back out to a walkable field between cases.
local function recover()
  for _ = 1, 20 do
    if hasControl() and (F.step("Down") or F.step("Up") or F.step("Left") or F.step("Right")) then return true end
    for _ = 1, 4 do F.press("B", 2); F.idle(20) end
  end
  return hasControl()
end

-- A debug battle, lost on purpose. WhiteoutEveryCenter and JohtoWhiteoutHeal own the whiteout
-- itself; this lane wants the save and the reset that follow one, because the respawn is reached
-- by a path no warp takes.
local ROW_BATTLE = 10
local B_OUTCOME_LOST = 2
local function whiteOut(tag)
  F.dbg(); F.idle(60)
  tapDown(ROW_PARTY_MENU); F.press("A", 3); F.idle(60)
  tapDown(ROW_BATTLE); F.press("A", 3); F.idle(30)
  local left = false
  for _ = 1, 800 do F.idle(8); if not F.ow() then left = true; break end end
  if not left then F.shot(tag .. "_no_battle"); return false, "the debug battle never started" end
  for _ = 1, 400 do if F.battlers() > 0 then break end F.idle(4) end
  for t = 1, 4000 do
    F.w8(S.gBattleOutcome, B_OUTCOME_LOST)
    for i = 0, 5 do
      local b = S.gParties + i * S.Pokemon.size
      if F.r16(b + S.Pokemon.maxHP) ~= 0 then F.w16(b + S.Pokemon.hp, 0) end
    end
    for i = 0, math.min(F.battlers(), 4) - 1 do
      F.w16(S.gBattleMons + i * S.BattlePokemon.size + S.BattlePokemon.hp, 0)
    end
    F.press("A", t % 3 == 0 and 2 or 1); F.idle(1)
    if t % 60 == 0 and F.reportCrash(tag) then return false, "crash" end
    if F.ow() then return true end
  end
  return false, "the whiteout never reached the field"
end

local function johtoFlag(offset, on)
  local a = F.sb3() + S.SaveBlock3.johtoFlags + offset // 8
  local bit = 1 << (offset % 8)
  F.w8(a, on and (F.r8(a) | bit) or (F.r8(a) & (~bit & 255)))
end

local function case(tag, body)
  if ONLY and not tag:find(ONLY, 1, true) then return end
  F.L("== " .. tag .. " ==")
  local ok, err = pcall(body)
  if not ok then F.check(tag .. ": ran without a Lua error", false, tostring(err)) end
  if not recover() then F.L("  " .. tag .. ": the field was not free after the case") end
end

-- One hub attendant: talk, answer YES to boarding, and return once the warp has begun.
-- Attendant object ids on RegionHub, with the tile to stand on and the way to face.
local ATTENDANTS = {
  kanto = { x = 11, y = 2, face = "Up" },
  johto = { x = 16, y = 2, face = "Up" },
  hoenn = { x = 21, y = 2, face = "Up" },
}

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.idle(40)
  setParty()
  flag(0x948); flag(0x949)
  F.check("Set Party published a party", F.r8(S.gPartiesCount) ~= 0)
  addItem(ITEM_ESCAPE_ROPE, 5)

  -- Escape Rope from the Bag in Granite Cave, cut mid-fade.
  case("escape rope", function()
    if not warp(24, 7, 0, "granite_cave") then F.check("warp to Granite Cave", false); return end
    F.idle(60); awaitControl(600)
    local before = resetAfter("escape_rope", 8 + rnd(40), function()
      if not openStartIcon(USM_ICO_BAG, "escape_rope") then return false end
      F.idle(30); F.press("A", 2); F.idle(30); F.press("A", 2)
      return true
    end)
    if before then continueAndCheck("escape_rope", before, "Down") end
  end)

  -- Dig from the party menu in the same cave, cut while the escape warp runs.
  case("dig", function()
    if not warp(24, 7, 0, "granite_cave_dig") then F.check("warp to Granite Cave", false); return end
    createMon(SPECIES_ABRA, 50, { MOVE_TELEPORT, MOVE_DIG })
    leadLast()
    F.idle(40); awaitControl(600)
    local before = resetAfter("dig", 8 + rnd(50), function()
      if not openStartIcon(USM_ICO_PARTY, "dig") then return false end
      F.press("A", 2); F.idle(120); F.press("A", 2); F.idle(60)
      F.press("Down", 2); F.idle(10); F.press("Down", 2); F.idle(10)
      if not (F.cb2() == S.CB2_UpdatePartyMenu and F.mcur() == 2) then
        F.L(string.format("  dig: cursor %d cb2=%08X", F.mcur(), F.cb2())); return false
      end
      F.press("A", 2)
      for _ = 1, 1200 do
        if F.taskLive(S.Task_HandleFieldMoveExitAreaYesNoInput) then break end
        F.idle(1)
      end
      F.idle(10); F.press("A", 2)
      return true
    end)
    if before then continueAndCheck("dig", before, "Down") end
  end)

  -- Teleport outdoors, cut while the player rises.
  case("teleport", function()
    if not warp(0, 0, 0, "petalburg_teleport") then F.check("warp to Petalburg", false); return end
    createMon(SPECIES_ABRA, 50, { MOVE_TELEPORT, MOVE_DIG })
    leadLast()
    F.idle(40); awaitControl(600)
    local before = resetAfter("teleport", 8 + rnd(60), function()
      if not openStartIcon(USM_ICO_PARTY, "teleport") then return false end
      F.press("A", 2); F.idle(120); F.press("A", 2); F.idle(60)
      F.press("Down", 2); F.idle(10); F.press("A", 2); F.idle(20); F.press("A", 2)
      return true
    end)
    if before then continueAndCheck("teleport", before, "Down") end
  end)

  -- A door warp: walk into the Petalburg Pokemon Center and cut the door fade.
  case("door warp", function()
    if not warp(0, 0, 0, "petalburg_door") then F.check("warp to Petalburg", false); return end
    F.idle(60); awaitControl(600)
    -- Stand below the Center door at (20,16) and walk up into it.
    local ok = F.leg(20, 18) and F.leg(20, 17)
    F.L("  door: at " .. string.format("(%d,%d) walked=%s", select(1, F.pos()), select(2, F.pos()), tostring(ok)))
    local before = resetAfter("door_warp", 4 + rnd(30), function()
      -- Press Up until the door's own fade takes the controls, so the reset lands in the warp
      -- and not on the step before it.
      for _ = 1, 120 do
        if not hasControl() then return true end
        F.press("Up", 6)
      end
      return false
    end)
    if before then continueAndCheck("door_warp", before, "Down") end
  end)

  -- A stair warp: Brendan's house, from the floor below the stairs up to 2F.
  case("stair warp", function()
    if not warp(1, 0, 0, "brendans_house") then F.check("warp to Brendan's house", false); return end
    F.idle(60); awaitControl(900)
    local ok = F.leg(8, 3)
    F.L(string.format("  stairs: at (%d,%d) walked=%s", select(1, F.pos()), select(2, F.pos()), tostring(ok)))
    local before = resetAfter("stair_warp", 4 + rnd(40), function()
      for _ = 1, 120 do
        if not hasControl() then return true end
        F.press("Up", 6)
      end
      return false
    end)
    if before then continueAndCheck("stair_warp", before, "Down") end
  end)

  -- A wild battle's opening transition: walk a visible wild Pokemon up on Route 29, then walk
  -- into it and cut the battle transition.
  case("battle start", function()
    if not warp(75, 2, 0, "route29_battle") then F.check("warp to Route 29", false); return end
    F.idle(60); awaitControl(600)
    local walk = { "Left", "Left", "Down", "Down", "Right", "Right", "Up", "Up" }
    local function owe()
      for i = 0, 15 do
        local o = S.gObjectEvents + i * S.ObjectEvent.stride
        if (F.r8(o) & 1) ~= 0 and F.r8(o + 7) == 0xFF then return o end
      end
    end
    -- An overworld encounter wanders and can despawn before the player reaches it, so spawn
    -- another rather than calling the case unplayable on the seeds where that happens.
    local function spawn()
      for i = 1, 160 do
        F.w8(S.sOWESpawnCountdown, 0)
        F.step(walk[(i // 3) % #walk + 1])
        local o = owe()
        if o then return o end
      end
    end
    local found = spawn()
    F.check("battle start: a visible wild Pokemon spawned", found ~= nil)
    if not found then return end
    local before = resetAfter("battle_start", 4 + rnd(70), function()
      local lastx, lasty, stuck = -1, -1, 0
      for i = 1, 120 do
        if not F.ow() or F.cb2() == (S.BattleMainCB2 & ~1) then return true end
        local target = owe() or spawn()
        if not target then return false end
        local px, py = F.pos()
        if px == lastx and py == lasty then stuck = stuck + 1 else stuck = 0 end
        lastx, lasty = px, py
        local tx, ty = F.rs16(target + 0x10) - 7, F.rs16(target + 0x12) - 7
        -- Walking straight at it bumps a wall forever when the encounter sits across one, so
        -- alternate the two directions that close the gap and wander once neither works.
        local dirs = {}
        if tx > px then dirs[#dirs + 1] = "Right" elseif tx < px then dirs[#dirs + 1] = "Left" end
        if ty > py then dirs[#dirs + 1] = "Down" elseif ty < py then dirs[#dirs + 1] = "Up" end
        local dir
        if stuck >= 4 or #dirs == 0 then dir = walk[(i // 2) % #walk + 1]
        else dir = dirs[(stuck % #dirs) + 1] end
        F.press(dir, 16)
        for _ = 1, 40 do
          if not F.ow() or F.cb2() == (S.BattleMainCB2 & ~1) then return true end
          emu.frameadvance()
        end
      end
      local px, py = F.pos()
      local t = owe()
      F.L(string.format("  battle_start: never reached the encounter, player (%d,%d) target %s",
        px, py, t and string.format("(%d,%d)", F.rs16(t + 0x10) - 7, F.rs16(t + 0x12) - 7) or "gone"))
      return false
    end)
    if before then continueAndCheck("battle_start", before, "Down") end
  end)

  -- The hub crossings: each banks the party into the PC, so a reset mid-crossing must leave the
  -- saved party whole and the PC untouched.
  for _, region in ipairs({ "kanto", "johto", "hoenn" }) do
    case("hub crossing to " .. region, function()
      local a = ATTENDANTS[region]
      if not warp(100, 0, 0, "hub_" .. region) then F.check("warp to the hub", false); return end
      F.idle(60); awaitControl(900)
      if not F.leg(a.x, a.y + 1) then
        F.check("walked to the " .. region .. " attendant", false,
          string.format("at (%d,%d)", select(1, F.pos()), select(2, F.pos())))
        return
      end
      F.face(a.face)
      local before = resetAfter("hub_" .. region, 4 + rnd(60), function()
        F.press("A", 2)
        -- Page the offer, then take YES. The box rests on YES for the boarding question.
        for _ = 1, 60 do
          if F.grp() ~= HUB_GROUP then return true end
          if F.taskLive(S.Task_CallYesOrNoCallback) then break end
          F.press("A", 2); F.idle(8)
        end
        F.press("A", 2)
        return true
      end)
      if before then continueAndCheck("hub_" .. region, before, "Down") end
    end)
  end

  -- The endgame: each region's induction played to the title, continued to its respawn, then
  -- saved there and soft reset again. The post-league save must come back whole: the same tile,
  -- the champion's flags, the region's league state and the respawn point.
  local LEAGUES = {
    { tag = "hoenn", grp = 16, map = 11, landGrp = 0, landMap = 9, regionId = 3 },
    { tag = "johto", grp = 99, map = 10, landGrp = 75, landMap = 0, regionId = 2, leagueState = 6 },
    { tag = "kanto", grp = 35, map = 80, landGrp = 37, landMap = 0, regionId = 1 },
  }
  for _, L in ipairs(LEAGUES) do
    case("post-league save in " .. L.tag, function()
      if L.leagueState then regionVarSet(VAR_LEAGUE_STATE, L.leagueState) end
      if not warp(L.grp, L.map, 0, L.tag .. "_hof") then
        F.check(L.tag .. ": warped into the Hall of Fame", false,
          string.format("grp=%d map=%d", F.grp(), F.mapn()))
        return
      end
      -- Ride the ceremony with A alone: the induction ends at the front end on its own.
      local reached = false
      for i = 1, 60000 do
        local c = F.cb2()
        if c == S.MainCB2_Intro or c == S.CB2_InitCopyrightScreenAfterBootup
          or c == S.MainCB2_WorldTitleScreen or c == S.CB2_InitMainMenu or c == S.CB2_MainMenu
          or c == S.CB2_InitTitleScreen then reached = true; break end
        if i % 600 == 0 and F.noteCrash(L.tag .. "_hof" .. i) then break end
        if i % 12 < 2 then joypad.set({ A = true }) else joypad.set({}) end
        emu.frameadvance()
      end
      joypad.set({})
      F.check(L.tag .. ": the induction reaches the front end", reached,
        string.format("cb2=%08X", F.cb2()))
      if not reached then F.shot(L.tag .. "_hof_stuck"); return end
      if not F.boot(nil, true) then F.check(L.tag .. ": Continue after the induction", false); return end
      F.idle(40)
      -- Read the landing before the post-league scene walks the player on (Hoenn's doorstep
      -- scene leads into Birch's lab).
      F.check(L.tag .. ": Continue lands at the post-league respawn",
        F.grp() == L.landGrp and F.mapn() == L.landMap,
        string.format("at %d/%d want %d/%d", F.grp(), F.mapn(), L.landGrp, L.landMap))
      F.check(L.tag .. ": the region is the league's", F.r8(S.gCurrentRegion) == L.regionId,
        "region=" .. F.r8(S.gCurrentRegion))
      awaitControl(8000)
      F.shot(L.tag .. "_respawn")
      F.L(string.format("  %s: after the scene at %d/%d (%d,%d), league state %d, respawn %s",
        L.tag, F.grp(), F.mapn(), select(1, F.pos()), select(2, F.pos()),
        regionVarGet(VAR_LEAGUE_STATE), heal()))
      -- Walk a step off the respawn tile, save there, and reset again.
      local moved = F.step("Down") or F.step("Up") or F.step("Left") or F.step("Right")
      F.check(L.tag .. ": the respawn is walkable", moved)
      local before = snapshot()
      F.check(L.tag .. ": save after the induction", saveNow() == "done")
      before = snapshot()
      softReset()
      continueAndCheck(L.tag .. "_postleague", before, "Up")
      F.check(L.tag .. ": the champion's league state survives the post-league save",
        regionVarGet(VAR_LEAGUE_STATE) ~= 6, "state=" .. regionVarGet(VAR_LEAGUE_STATE))
    end)
  end

  -- The induction saves the game itself. Soft reset at several points of the Hall of Fame screen,
  -- holding the chord through the save (which disables it). Continue must then load either the
  -- save made before the induction or the post-league respawn, never a half-written file.
  -- HofCreditsMash covers the Hoenn ceremony this way; Johto's and Kanto's run through
  -- GameClear and EnterHallOfFame instead, and Kanto's uses the FRLG induction screen.
  local function isHof(c)
    return c == S.CB2_DoHallOfFameScreen or c == S.CB2_DoHallOfFameScreenFrlg
      or c == S.CB2_HallOfFame or c == S.CB2_HofIdle
  end
  local function isFrontEnd(c)
    return c == S.MainCB2_Intro or c == S.CB2_InitCopyrightScreenAfterBootup
      or c == S.MainCB2_WorldTitleScreen or c == S.CB2_InitMainMenu or c == S.CB2_MainMenu
      or c == S.CB2_InitTitleScreen
  end
  for _, L in ipairs({ LEAGUES[2], LEAGUES[3] }) do
    for _, at in ipairs({ 2, 40, 400 }) do
      case(string.format("reset in the %s Hall of Fame +%d", L.tag, at), function()
        local tag = string.format("%s_hofreset%d", L.tag, at)
        -- A real save must already exist, or the interrupted first save leaves only NEW GAME.
        local prev = snapshot()
        F.check(tag .. ": a save exists before the induction", saveNow() == "done")
        prev = snapshot()
        if L.leagueState then regionVarSet(VAR_LEAGUE_STATE, L.leagueState) end
        if not warp(L.grp, L.map, 0, tag) then
          F.check(tag .. ": warped into the Hall of Fame", false,
            string.format("grp=%d map=%d", F.grp(), F.mapn()))
          return
        end
        local started, held, hofFrames = nil, 0, 0
        for i = 1, 60000 do
          local c = F.cb2()
          if isHof(c) then
            started = started or i
            hofFrames = i - started
            if hofFrames >= at then break end
          end
          if isFrontEnd(c) then break end
          if i % 600 == 0 and F.noteCrash(tag .. "_" .. i) then break end
          if i % 12 < 2 then joypad.set({ A = true }) else joypad.set({}) end
          emu.frameadvance()
        end
        joypad.set({})
        F.check(tag .. ": the Hall of Fame screen ran", started ~= nil,
          string.format("cb2=%08X", F.cb2()))
        if not started then return end
        F.shot(tag .. "_before_reset")
        repeat
          joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance()
          held = held + 1
        until held >= 10 and (not isHof(F.cb2()) or held >= 3000)
        joypad.set({})
        F.L(string.format("  %s: the chord held %d frames", tag, held))
        F.check(tag .. ": the soft reset fired", held < 3000, "held " .. held)
        if not F.boot(nil, true) then F.check(tag .. ": Continue reaches the field", false); return end
        F.idle(40)
        if F.reportCrash(tag) then F.check(tag .. ": no crash screen", false); return end
        local x, y = F.pos()
        local at_prev = F.grp() == prev.grp and F.mapn() == prev.map and x == prev.x and y == prev.y
        local at_respawn = F.grp() == L.landGrp and F.mapn() == L.landMap
        F.L(string.format("  %s: Continue landed at %d/%d (%d,%d) n=%d",
          tag, F.grp(), F.mapn(), x, y, F.r8(S.gPartiesCount)))
        F.shot(tag .. "_continued")
        F.check(tag .. ": Continue lands at the previous save or the post-league respawn",
          at_prev or at_respawn,
          string.format("at %d/%d (%d,%d), want %d/%d (%d,%d) or %d/%d",
            F.grp(), F.mapn(), x, y, prev.grp, prev.map, prev.x, prev.y, L.landGrp, L.landMap))
        F.check(tag .. ": the party came back", F.r8(S.gPartiesCount) > 0,
          "n=" .. F.r8(S.gPartiesCount))
        F.check(tag .. ": control returns", awaitControl(8000),
          string.format("lock=%d cb2=%08X", F.r8(S.sLockFieldControls), F.cb2()))
        F.check(tag .. ": the field is walkable",
          F.step("Down") or F.step("Up") or F.step("Left") or F.step("Right"))
      end)
    end
  end

  -- A whiteout hands the field back on a map the player never warped to, with a healed party and
  -- a fresh avatar state. Saving and resetting there must reload exactly that.
  case("whiteout then save and reset", function()
    local tag = "whiteout_reset"
    if not warp(0, 0, 0, tag) then
      F.check(tag .. ": warped to a field", false, string.format("%d/%d", F.grp(), F.mapn()))
      return
    end
    awaitControl(2400)
    F.check(tag .. ": a save exists before the whiteout", saveNow() == "done")
    local healAt = heal()
    local ok, why = whiteOut(tag)
    F.check(tag .. ": the whiteout reached the field", ok, why)
    if not ok then return end
    F.check(tag .. ": control returns after the whiteout", awaitControl(4000),
      string.format("lock=%d cb2=%08X", F.r8(S.sLockFieldControls), F.cb2()))
    F.check(tag .. ": the lead came back alive",
      F.r16(S.gParties + S.Pokemon.hp) > 0, "hp=" .. F.r16(S.gParties + S.Pokemon.hp))
    F.check(tag .. ": the respawn is the remembered whiteout point", heal() == healAt,
      heal() .. " vs " .. healAt)
    F.shot(tag .. "_respawn")
    local moved = F.step("Down") or F.step("Up") or F.step("Left") or F.step("Right")
    F.check(tag .. ": the respawn is walkable", moved, fmt(snapshot()))
    local before = snapshot()
    F.check(tag .. ": saved at the respawn", saveNow() == "done")
    before = snapshot()
    softReset()
    continueAndCheck(tag, before, "Down")
  end)

  -- Sequence break: the only way into Johto's Victory Road is the Reception Gate's coord trigger
  -- at (11,14), which is armed by VAR_ROUTE27_STATE 1 and turns a player without the eight Johto
  -- badges back one tile south. The collision map leaves column 11 as the single path north, and
  -- the same script that arms the trigger spawns the two Black Belts that plug the side exits to
  -- Route 28 and Route 26 North, so the trigger is the whole gate. A save and a reset must not
  -- disarm it: SkyCharmGaps reports no ungated flight route into the league, which makes this
  -- trigger the one thing between a badgeless player and the Elite Four.
  case("the johto league gate holds across a reset", function()
    local tag = "gate_nobadges"
    for i = 0, 7 do johtoFlag(0x3F8 + i, false) end
    regionVarSet(VAR_ROUTE27_STATE, 0)
    if not warp(98, 10, 0, tag) then
      F.check(tag .. ": warped to the Reception Gate", false,
        string.format("%d/%d", F.grp(), F.mapn()))
      return
    end
    awaitControl(2400)
    F.check(tag .. ": arriving arms the gate", regionVarGet(VAR_ROUTE27_STATE) == 1,
      "state=" .. regionVarGet(VAR_ROUTE27_STATE))
    -- Walk north until the trigger turns the player back. y 14 is the trigger tile itself, so
    -- anything north of it means a badgeless player walked into Victory Road.
    local function pushedBack(label)
      local minY = 99
      for _ = 1, 16 do
        if hasControl() then F.step("Up") else F.press("A", 2); F.idle(10) end
        local _, y = F.pos()
        if y < minY then minY = y end
        F.idle(8)
      end
      awaitControl(2400)
      local x, y = F.pos()
      F.L(string.format("  %s %s: stopped at (%d,%d), reached y=%d", tag, label, x, y, minY))
      F.check(string.format("%s: the badge check turns the player back (%s)", tag, label),
        minY >= 14 and y >= 14 and F.grp() == 98 and F.mapn() == 10,
        string.format("at %d/%d (%d,%d), reached y=%d", F.grp(), F.mapn(), x, y, minY))
    end
    pushedBack("first try")
    F.shot(tag .. "_below_gate")
    local before = snapshot()
    F.check(tag .. ": saved below the gate", saveNow() == "done")
    before = snapshot()
    softReset()
    if not continueAndCheck(tag, before, nil) then return end
    F.check(tag .. ": the gate is still armed after Continue", regionVarGet(VAR_ROUTE27_STATE) == 1,
      "state=" .. regionVarGet(VAR_ROUTE27_STATE))
    F.check(tag .. ": the badges are still gone",
      F.r8(F.sb3() + S.SaveBlock3.johtoFlags + 0x3F8 // 8) == 0,
      string.format("badge byte %02X", F.r8(F.sb3() + S.SaveBlock3.johtoFlags + 0x3F8 // 8)))
    pushedBack("after the reset")
  end)

  F.finish()
end)

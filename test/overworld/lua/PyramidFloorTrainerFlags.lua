-- Every trainer on a Battle Pyramid floor must still be fightable after one of them has been
-- beaten.
--
-- Nothing had ever fought two trainers on one Pyramid floor: PyramidRestUsm and
-- PyramidBagRefusalAdvice never fight, and pass 17's KantoChampionPyramidRound fights the first
-- trainer the dark floor happens to give and then retires. This suite walks the maze (see
-- pyramid_floor.lua, which breadth-first searches the live collision grid) to one trainer after
-- another and talks to each with real input.
--
-- The oracle is the floor's own save state, not an implementation detail:
-- MarkPyramidTrainerAsBattled sets bit (localId - 1) of SaveBlock2.frontier.pyramidTrainerFlags for
-- the trainer that was beaten, so a trainer whose own bit is still clear has not been beaten and
-- must battle when the player talks to it. The case that matters is a trainer whose local id is
-- HIGHER than one already beaten, because that is the one a lower-bit mask would swallow.
--
-- PW_REGION picks the campaign the challenge is fought in: kanto (default), johto or hoenn. Hoenn
-- is the control that tells a region bug from ordinary facility behaviour.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/PyramidFloorTrainerFlags.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local SUITE = os.getenv("PW_CASE_NAME") or "PyramidFloorTrainerFlags"
local F = require("lib").new(S, SUITE)
local C = require("frontier_champion")
local R = C.R
local PF = require("pyramid_floor")

local HUB, FRONTIER = 100, 26
local BATTLE_TYPE_TRAINER = 1 << 3       -- include/constants/battle.h
local LOBBY, FLOOR = 25, 26
local CONTEXT_RUNNING = 0
local WANT_FIGHTS = 3                 -- how many trainers to talk to on the one floor

local function cb(addr) return F.cb2() == (addr & ~1) end
local function inBattle() return cb(S.BattleMainCB2) end
local function inPartyMenu() return cb(S.CB2_UpdatePartyMenu) or cb(S.CB2_InitPartyMenu) end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
-- The floor is dark and walled, so a Left/Right step probe is unreliable: read the locks.
local function floorControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end

local function scriptMenuActive()
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    local fn = F.r32(a + S.Task.func) & 0xFFFFFFFE
    if F.r8(a + S.Task.isActive) ~= 0
      and (fn == S.Task_HandleYesNoInput or fn == S.Task_HandleMultichoiceInput or fn == S.Task_CallYesOrNoCallback) then
      return true
    end
  end
  return false
end

local function menu(want, tag)
  for _ = 1, 80 do
    if scriptMenuActive() then
      F.idle(12)
      for _ = 1, 10 do
        local c = F.mcur()
        if c == want then F.press("A", 2); F.idle(40); return true end
        F.press(c > want and "Up" or "Down", 2); F.idle(12)
      end
      return false
    end
    F.press("A", 2); F.idle(25)
  end
  F.L("  menu " .. tag .. ": never opened")
  return false
end

local function choose(n)
  for _ = 1, 300 do
    if inPartyMenu() then break end
    F.press("A", 2); F.idle(20)
  end
  if not inPartyMenu() then return false end
  F.idle(60)
  for i = 1, n do
    F.press("A", 2); F.idle(30)
    F.press("A", 2); F.idle(40)
    if i < n then F.press("Down", 2); F.idle(20) end
  end
  F.press("Start", 2); F.idle(40)
  for _ = 1, 8 do
    if not inPartyMenu() then break end
    F.press("A", 2); F.idle(60)
  end
  return not inPartyMenu()
end

-- Win the battle on screen: the player's battlers held at full HP, the foes at 1, as every other
-- facility suite steers so a long fight cannot stall the run.
local PARTY_MENU_ACTION, PARTY_ACTION_SEND_OUT = 11, 1
local function fightItOut(tag)
  local partyKey, showedSwitch = F.forcedSwitchKeys(), false
  for f = 1, 30000 do
    -- A faint also leaves BattleMainCB2. Wait for the field, and choose
    -- a replacement on the forced-switch screen as on the seven-floor climb.
    if F.ow() then return true end
    if f % 20 == 0 and F.reportCrash(tag) then return false end
    if inBattle() then
      for b = 1, 3, 2 do
        local a = S.gBattleMons + b * S.BattlePokemon.size
        if F.r16(a + S.BattlePokemon.hp) > 1 then F.w16(a + S.BattlePokemon.hp, 1) end
      end
      for b = 0, 2, 2 do
        local a = S.gBattleMons + b * S.BattlePokemon.size
        local mx = F.r16(a + S.BattlePokemon.maxHP)
        if F.r16(a + S.BattlePokemon.hp) > 0 and mx > 0 then F.w16(a + S.BattlePokemon.hp, mx) end
      end
      if f % 20 == 0 then F.press("A", 2) else F.idle(1) end
    elseif inPartyMenu() and f % 20 == 0 then
      if F.r8(S.gPartyMenu + PARTY_MENU_ACTION) == PARTY_ACTION_SEND_OUT then
        if not showedSwitch then F.shot(tag .. "_switch"); showedSwitch = true end
        F.press(partyKey(), 2)
      else F.press("B", 2) end
    else
      F.idle(1)
    end
  end
  return false
end

F.run(function()
  if not F.boot(HUB) then F.check("boot to the hub", false); F.finish(); return end
  if not C.setup(F, S) then F.finish(); return end

  if not F.warpTo(0, 2, 6, 0, 2, 5, 0, 0, 0, FRONTIER, LOBBY, "pyramid_lobby") then
    F.check("warped to the Pyramid lobby", false); F.finish(); return
  end
  if not F.ensureFree() then F.dismiss(10) end
  if not F.check("walked to the Pyramid attendant", F.route({ { 7, 14 }, { 7, 13 } }, "attendant"), where()) then
    F.finish(); return
  end
  F.face("Up"); F.press("A", 2); F.idle(40)
  local took = menu(0, "take_challenge") and menu(0, "level_50")
  F.check("took the Lv. 50 Pyramid challenge as a " .. R.name .. " champion", took)
  local chose = took and choose(3)
  F.check("chose three Pokemon", chose)
  local saved = chose and menu(0, "save_before")
  if not F.check("agreed to save before the challenge", saved) then F.finish(); return end

  local arrived = false
  for i = 1, 8000 do
    if F.grp() == FRONTIER and F.mapn() == FLOOR and i % 60 == 0 and floorControl() then
      F.idle(60); arrived = true; break
    end
    if i % 40 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  if not F.check("reached the first Pyramid floor in control", arrived, where()) then F.finish(); return end

  local P = PF.new(F, S)
  F.shot("on_the_floor")
  local ex, ey = P.exitTile()
  local roster = P.trainers()
  local ids = {}
  for _, t in ipairs(roster) do ids[#ids + 1] = string.format("%d@(%d,%d)", t.localId, t.x, t.y) end
  F.L(string.format("  floor %d is %dx%d, exit at %s, trainer flags %02X, trainers %s",
    P.floor(), P.width(), P.height(), ex and ("(" .. ex .. "," .. ey .. ")") or "none",
    P.battledFlags(), table.concat(ids, " ")))
  F.check("the floor laid an exit tile", ex ~= nil)
  F.check("the floor spawned at least two trainers", #roster >= 2, "n=" .. #roster)
  F.check("no trainer on a fresh floor is marked as battled", P.battledFlags() == 0,
    string.format("flags=%02X", P.battledFlags()))

  -- Talk to one trainer after another, lowest local id first. Lowest first on purpose: it is the
  -- order under which a mask of all the lower bits would mark every later trainer as beaten.
  local attempts, fought, nFought, refused, hints = 0, {}, 0, {}, {}
  local triedHigher, foughtHigher = false, false
  local function markBeaten(id)
    if not fought[id] then fought[id] = true; nFought = nFought + 1 end
  end
  for round = 1, WANT_FIGHTS do
    -- The next trainer whose own bit is clear: it has not been beaten, so it owes the player a
    -- battle. Prefer one above the lowest already beaten, which is the case under test.
    local lowestBeaten
    for id = 1, P.MAX_PYRAMID_TRAINERS do
      if P.isTrainer(id) and P.battled(id) then lowestBeaten = lowestBeaten or id end
    end
    local clear = {}
    for _, t in ipairs(P.trainers()) do
      if not P.battled(t.localId) then clear[#clear + 1] = t end
    end
    local target = clear[1]                       -- P.trainers() is sorted by local id
    if lowestBeaten then
      for _, t in ipairs(clear) do
        if t.localId > lowestBeaten then target = t; break end
      end
    end
    if not target then F.L("  no unbeaten trainer is on the floor any more"); break end
    local id = target.localId
    local higher = lowestBeaten ~= nil and id > lowestBeaten
    local tag = string.format("trainer%d", id)
    F.L(string.format("  round %d: walking to trainer local id %d at (%d,%d)%s",
      round, id, target.x, target.y, higher and ", above beaten id " .. lowestBeaten or ""))

    -- Walk the maze to a tile next to the trainer, replanning every step: the floor's trainers and
    -- its wild Pokemon wander, a trainer only spawns once the player is near it, and a battle can
    -- start on any step.
    local function trainerAt() return P.trainerSpot(id) end
    local adjacent, stuck, wallsBlock, spotted = false, false, false, false
    for step = 1, 400 do
      if F.reportCrash(tag .. "_walk") then break end
      if inBattle() then
        -- ★ A Pyramid floor starts two kinds of battle on its own, and they must not be treated
        -- alike: a trainer that spots the player ends the walk, because that trainer is now beaten,
        -- while the floor's wild Pokemon are not trainers and must not cost a round. The Hoenn
        -- control run of this suite spent all three of its rounds on wild battles, beat one trainer
        -- and reported that the floor had never offered the case under test. The flags cannot tell
        -- them apart either: MarkApproachingPyramidTrainersAsBattled sets the bit when the trainer
        -- walks up, before the battle starts, so it is already set by the time the battle is seen.
        -- gBattleTypeFlags is what knows.
        local isTrainerBattle = (F.r32(S.gBattleTypeFlags) & BATTLE_TYPE_TRAINER) ~= 0
        F.check(tag .. ": the battle the floor started ended", fightItOut(tag .. "_spot"))
        C.awaitControl(F, S, tag .. "_spotback", 6000)
        for id2 = 1, P.MAX_PYRAMID_TRAINERS do
          if P.isTrainer(id2) and P.battled(id2) then markBeaten(id2) end
        end
        if isTrainerBattle then
          F.L(string.format("    a trainer spotted the player on the way (flags %02X)", P.battledFlags()))
          spotted = true
          break
        end
        F.L(string.format("    a wild Pokemon attacked on the way (flags %02X), the walk goes on",
          P.battledFlags()))
      end
      if not floorControl() then
        -- An item ball, a hint or a spotted-trainer script: let it play out with real presses.
        for _ = 1, 150 do
          if inBattle() or floorControl() then break end
          F.press("A", 2); F.idle(8)
        end
      end
      if inBattle() then goto continue end
      local px, py = F.pos()
      local tx, ty = trainerAt()
      if not tx then F.L("    trainer " .. id .. " is neither spawned nor placed"); stuck = true; break end
      if math.abs(px - tx) + math.abs(py - ty) == 1 then adjacent = true; break end
      local function nextTo(x, y) return math.abs(x - tx) + math.abs(y - ty) == 1 end
      local dir = P.firstStep(nextTo, false, not triedHigher)
      if not dir then
        -- A wild Pokemon or another trainer standing in a one-tile corridor blocks the only route
        -- for as long as it stands there, so let the floor's objects wander and plan again.
        for _ = 1, 8 do
          F.idle(30)
          dir = P.firstStep(nextTo, false, not triedHigher)
          if dir then break end
        end
      end
      if not dir then
        -- A corridor can offer no side approach. Still try to reach the trainer.
        dir = P.firstStep(nextTo)
      end
      if not dir then
        wallsBlock = P.firstStep(nextTo, true) == nil
        F.L(string.format("    no path from (%d,%d) to a tile next to (%d,%d); the floor's walls alone %s",
          px, py, tx, ty,
          wallsBlock and "cut it off" or "allow a route, so an object is standing in the way"))
        stuck = true; break
      end
      F.step(dir)
      ::continue::
    end

    if spotted then
      -- The trainer that spotted the player is beaten and counted; the next round reads the flags
      -- again and picks whoever is left.
    elseif not adjacent then
      F.shot(tag .. "_unreachable")
      -- Walking up to one more trainer is a bonus round: the mask is already answered once two
      -- trainers on the floor are beaten and one of them sat above an already beaten local id.
      -- Fail only when the walk gave up before the floor could answer that at all.
      F.check(tag .. ": the player reached the trainers the question needs",
        nFought >= 2 and foughtHigher, where())
      F.L(string.format("    trainer %d was left alone: %s", id,
        wallsBlock and "no route through the floor's walls" or "the walk found no route"))
      break
    else
      local px, py = F.pos()
      local tx, ty = trainerAt()
      local dir = (tx > px and "Right") or (tx < px and "Left") or (ty > py and "Down") or "Up"
      F.face(dir)
      attempts = attempts + 1
      local before = P.battledFlags()
      if higher then
        triedHigher = true
        F.shot(tag .. "_talk")
      end
      F.w8(S.gStringVar4, 0xFF)
      F.press("A", 2)
      -- ★ Both answers print text first -- a battle prints the trainer's intro speech, a refusal
      -- prints the post-battle hint -- and both wait on a button, so a loop that only idles times
      -- out on either and cannot tell them apart. Wait for the trainer's script to take control,
      -- then advance it with real presses until a battle starts or the field comes back for good.
      local engaged = false
      for _ = 1, 150 do
        if inBattle() or not floorControl() then engaged = true; break end
        F.idle(2)
      end
      F.check(tag .. ": talking to the trainer ran its script", engaged, where())
      local started, calm = inBattle(), 0
      for i = 1, 1200 do
        if inBattle() then started = true; break end
        if F.reportCrash(tag .. "_talk") then break end
        if floorControl() then
          calm = calm + 1
          if calm >= 15 then break end
          F.idle(4)
        else
          calm = 0
          if i % 3 == 0 then F.press("A", 2) else F.idle(3) end
        end
      end
      if not started then
        -- The refusal path: EventScript_NoNormalTrainerBattle jumps straight to the post-battle
        -- hint, so the trainer prints a hint and hands the field back without a battle.
        local said = C.decode(F, S.gStringVar4, 200)
        F.shot(tag .. "_no_battle")
        F.L(string.format("    trainer %d did NOT battle; it said %q (flags %02X, field back: %s)",
          id, said, P.battledFlags(), tostring(floorControl())))
        F.check(tag .. ": the trainer that did not battle handed the field back", floorControl(),
          where())
        refused[#refused + 1] = id
        for _ = 1, 60 do
          if floorControl() then break end
          F.press("B", 2); F.idle(20)
        end
      else
        if nFought == 0 then F.shot(tag .. "_battle") end
        F.check(tag .. ": the battle ended", fightItOut(tag .. "_fight"))
        C.awaitControl(F, S, tag .. "_back", 6000)
        hints[#hints + 1] = C.decode(F, S.gStringVar4, 200)
        for _ = 1, 60 do
          if floorControl() then break end
          F.press("B", 2); F.idle(20)
        end
        markBeaten(id)
        if higher then foughtHigher = true end
        F.L(string.format("    trainer %d battled; flags now %02X, hint %q", id, P.battledFlags(),
          hints[#hints] or ""))
      end
      F.check(string.format("%s: a trainer whose own bit was clear battled when talked to", tag), started,
        string.format("local id %d, flags before %02X", id, before))
    end
  end

  F.L(string.format("  %d talk attempts, %d trainers beaten, refused %s, flags %02X", attempts, nFought,
    #refused > 0 and table.concat(refused, ",") or "none", P.battledFlags()))
  F.check("two different trainers were beaten on one floor", nFought >= 2, "beaten=" .. nFought)
  -- Anti-vacuity: without a trainer above an already beaten local id, the checks below would pass
  -- on the broken mask too, so the run has to have talked to one.
  F.check("a trainer above an already beaten local id was talked to at all", triedHigher,
    triedHigher and "" or "the floor offered none, so this run says nothing about the mask")
  F.check("a trainer above an already beaten local id still battled", foughtHigher,
    #refused > 0 and ("refused: " .. table.concat(refused, ",")) or "none refused")
  F.check("no trainer refused a battle with its own bit clear", #refused == 0,
    #refused > 0 and table.concat(refused, ",") or "")

  -- The floor still works afterwards: control, a walkable field and the champion's own state.
  F.check("the floor hands the field back", C.awaitControl(F, S, "end", 6000))
  F.shot("after_fights")
  F.check("still on the Pyramid floor", F.grp() == FRONTIER and F.mapn() == FLOOR, where())
  -- The partner can occupy the only open tile. Try a real step back through
  -- it instead of counting its sprite as a wall.
  local walked = false
  for _, dir in ipairs({ "Up", "Down", "Left", "Right" }) do
    if F.step(dir) then walked = true; break end
  end
  F.check("the floor is still walkable", walked, where())
  F.shot("after_step")
  F.check("the campaign survived the Pyramid floor", C.campaign(F, S) == R.id,
    "currentRegion=" .. C.campaign(F, S))
  F.check("the eight " .. R.name .. " badges survived", C.ownBadges(F, S) == 8,
    "badges=" .. C.ownBadges(F, S))
  F.check("no other region's badge was lit", C.otherBadges(F, S) == 0, "others=" .. C.otherBadges(F, S))
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)

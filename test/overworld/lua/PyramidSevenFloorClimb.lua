-- A whole Battle Pyramid round climbed, floor one to the Pyramid King, as a League champion.
--
-- Nothing had ever left the Pyramid's first floor. PyramidRestUsm and PyramidBagRefusalAdvice stand
-- on it, pass 17's KantoChampionPyramidRound fights one battle there and retires, and the suite
-- header of that one says a seven-floor round "is not scriptable" because the floors are dark
-- procedural mazes and F.leg is a greedy walk. pyramid_floor.lua removes that limit: the floor's
-- collision and its exit metatile are in gBackupMapLayout whether the floor is lit or not, so a
-- breadth-first search walks the maze to the stairs.
--
-- This suite climbs all seven floors with real steps, takes whatever battles the floors start,
-- picks an item ball up, opens the Pyramid bag on a middle floor and tosses from it, and arrives on
-- the summit, where the Pyramid King is waiting: the Lv. 50 streak is seeded to 14 (with its
-- winStreakActiveFlags bit, or the challenge's init zeroes it) so that the seventh floor's own
-- IncrementWinStreak brings the streak to 21, which is
-- gFrontierBrainInfo[FRONTIER_FACILITY_PYRAMID].streakAppearances[0] and the streak BRANDON appears
-- on. Then the summit attendant, the coord event at (17,9), the real Brandon battle, the Brave
-- Symbol and the walk back out into the lobby.
--
-- PW_REGION picks the campaign: kanto (default), johto or hoenn. Hoenn is the control that tells a
-- region bug from ordinary Pyramid behaviour.
--
-- A whole round takes about eight minutes and needs PW_MAX_FRAMES well above the sweep's 300,000
-- default, and it cannot be split across cases: one Pyramid challenge is one run from the lobby to
-- the summit. It is registered `manual` in cases.tsv for that reason.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/PyramidSevenFloorClimb.lua <rom.gba>
--          --env PW_MAX_FRAMES=900000

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local SUITE = os.getenv("PW_CASE_NAME") or "PyramidSevenFloorClimb"
local F = require("lib").new(S, SUITE)
local C = require("frontier_champion")
local R = C.R
local PF = require("pyramid_floor")

local HUB, FRONTIER = 100, 26
local LOBBY, FLOOR, TOP = 25, 26, 27
local CONTEXT_RUNNING = 0
local BP = S.SaveBlock2.bp
local STATUS = S.SaveBlock2.frontierChallengeStatus
local PYRAMID_STREAK = 0xE1A             -- SaveBlock2.frontier.pyramidWinStreaks[FRONTIER_LVL_50]
local WIN_STREAK_ACTIVE = 0xCDC          -- SaveBlock2.frontier.winStreakActiveFlags
local STREAK_PYRAMID_50 = 1 << 12
local SEED_STREAK = 14                   -- plus the round's seven floors = 21, BRANDON's streak
local FLAG_SYS_PYRAMID_SILVER = 0x9B8    -- FLAG_SYS_TOWER_SILVER (0x9AC) + 6 facilities * 2
local MAP_RANKING_HALL = 40
local USM_ICO_BAG = 2                    -- include/constants/unbound_start_menu.h
local USM_ICO_TRAINER = 5
local TOTAL_FLOORS = 7
local BAG_FLOOR = 3                      -- the floor the Pyramid bag is opened and tossed from

local function cb(addr) return F.cb2() == (addr & ~1) end
local function inBattle() return cb(S.BattleMainCB2) end
local function inPartyMenu() return cb(S.CB2_UpdatePartyMenu) or cb(S.CB2_InitPartyMenu) end
local function inPyramidBag() return cb(S.CB2_PyramidBag) end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function floorControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end

-- A loaded floor with the field handed over: the floor's own light script holds control for a while
-- after every warp onto it, and its map-name popup wants a press.
local function awaitFloor(budget)
  local calm = 0
  for i = 1, (budget or 9000) do
    calm = (F.mapn() == FLOOR and floorControl()) and calm + 1 or 0
    if calm >= 20 then return true end
    if calm == 0 and i % 30 == 0 then F.press("A", 2) else F.idle(1) end
  end
  return F.mapn() == FLOOR and floorControl()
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

local battlesFought, itemsFound = 0, 0

-- Occupied slots in the Lv. 50 half of the Pyramid bag (SaveBlock2.frontier.pyramidBag: itemId
-- [2][10] u16 from 0xE2C, then the quantities), which is where a floor's item balls land.
local function pyramidBagItems()
  local n = 0
  for s = 0, 9 do if F.r16(F.sb2() + 0xE2C + 2 * s) ~= 0 then n = n + 1 end end
  return n
end

-- The player's battlers held at full HP and the foes at 1, as every other facility suite steers, so
-- a long climb cannot stall on one fight. The climb, not the battle maths, is what this suite reads.
local PARTY_MENU_ACTION = 11             -- struct PartyMenu: callback, task, type/layout, slotId, slotId2, action
local PARTY_ACTION_SEND_OUT = 1
local forcedSwitches, switchesResumed = 0, 0
local function fightItOut(tag)
  -- ★ A faint opens the forced-switch party screen inside the battle (CB2_UpdatePartyMenu), and the
  -- battle comes back through CB2_SetUpReshowBattleScreenAfterMenu. Reading either as the battle's
  -- end handed a live battle to the B-only back-out loop after BRANDON, and a forced switch refuses
  -- B, as pokeemerald's HandleChooseMonCancel does: his Regirock opens with Quick Claw and
  -- Explosion, and the climb scored 63/68 on every run that drew it. Only the field ends a battle.
  local partyKey, inSwitch = F.forcedSwitchKeys(), false
  for f = 1, 40000 do
    if F.ow() then return true end
    if f % 20 == 0 and F.reportCrash(tag) then return false end
    local switching = inPartyMenu()
    if switching and not inSwitch then
      forcedSwitches = forcedSwitches + 1
      F.L(string.format("  %s: forced switch %d", tag, forcedSwitches))
    end
    if inSwitch and not switching then switchesResumed = switchesResumed + 1 end
    inSwitch = switching
    if inBattle() then
      for b = 1, 3, 2 do
        local a = S.gBattleMons + b * S.BattlePokemon.size
        if F.r16(a + S.BattlePokemon.hp) > 1 then F.w16(a + S.BattlePokemon.hp, 1) end
      end
      for b = 0, 2, 2 do
        local a = S.gBattleMons + b * S.BattlePokemon.size
        local mx = F.r16(a + S.BattlePokemon.maxHP)
        if F.r16(a + S.BattlePokemon.hp) > 0 and mx > 0 then F.w16(a + S.BattlePokemon.hp, mx) end
        -- ★ And the PP. A press on a move with no PP left does nothing, so an A-mash that always
        -- takes the first move stands at "What will <mon> do?" for ever once that move is spent:
        -- the first climb to reach floor 2 spent three and a half minutes there and gave the floor
        -- up with the foe at 1 HP on screen. Seven floors of battles is exactly where PP runs out.
        for s = 0, 3 do
          if F.r8(a + S.BattlePokemon.pp + s) < 5 then F.w8(a + S.BattlePokemon.pp + s, 5) end
        end
      end
    end
    -- ★ A presses only, and spaced out. Two A presses pick a move: the first takes FIGHT, the
    -- second the move itself. A B press in between walks back out of the move list, and the
    -- battle never gets an action: with one thrown in, this suite sat at "What will CHARIZARD
    -- do?" until its own budget ran out, with the foe on 1 HP on screen. The party screen gets
    -- lib's forced-switch keys, and only a send-out screen does: any other was a stray press.
    if f % 30 ~= 0 or not (switching or inBattle()) then F.idle(1)
    elseif not switching then F.press("A", 2)
    elseif F.r8(S.gPartyMenu + PARTY_MENU_ACTION) == PARTY_ACTION_SEND_OUT then F.press(partyKey(), 2)
    else F.press("B", 2) end
  end
  F.L(string.format("  %s: the battle never ended (cb2=%08X)", tag, F.cb2()))
  F.shot(tag .. "_stuck")
  return false
end

F.run(function()
  if not F.boot(HUB) then F.check("boot to the hub", false); F.finish(); return end
  if not C.setup(F, S) then F.finish(); return end

  -- Setup, not the thing under test: the streak the Pyramid's own brain check reads, with the
  -- active bit TakeChallenge needs or the challenge's init zeroes the streak again.
  F.w16(F.sb2() + PYRAMID_STREAK, SEED_STREAK)
  F.w32(F.sb2() + WIN_STREAK_ACTIVE, F.r32(F.sb2() + WIN_STREAK_ACTIVE) | STREAK_PYRAMID_50)

  if not F.warpTo(0, 2, 6, 0, 2, 5, 0, 0, 0, FRONTIER, LOBBY, "pyramid_lobby") then
    F.check("warped to the Pyramid lobby", false); F.finish(); return
  end
  if not F.ensureFree() then F.dismiss(10) end
  if not F.check("walked to the Pyramid attendant", F.route({ { 7, 14 }, { 7, 13 } }, "attendant"), where()) then
    F.finish(); return
  end
  local bp0 = F.r16(F.sb2() + BP)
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
  F.check("the seeded streak survived taking the challenge", F.r16(F.sb2() + PYRAMID_STREAK) == SEED_STREAK,
    "streak=" .. F.r16(F.sb2() + PYRAMID_STREAK))
  F.shot("floor1")

  -- -------------------------------------------------------------------- the climb
  -- One floor at a time: walk to this floor's stairs, taking whatever the floor starts on the way.
  -- "objective" is a tile predicate; the loop replans after every step because the floor's trainers
  -- and its wild Pokemon move, and because a trainer only spawns when the player is near it.
  local floorsClimbed, reachedTop, lost = 0, false, false
  local itemTried, bagDone = false, false
  for floor = 1, TOTAL_FLOORS do
    local tag = "floor" .. floor
    -- ★ BattlePyramid_WarpToNextFloor sets FRONTIER_DATA_BATTLE_NUM *before* its warp runs, so the
    -- previous floor's loop breaks out mid-script with the old floor still loaded. Wait for the new
    -- floor to finish loading, or the grid read below is the last floor's and every stairs
    -- coordinate repeats.
    if not F.check(tag .. ": the floor loaded and handed the field over", awaitFloor(), where()) then break end
    F.idle(60)
    local before = P.floor()
    local exitReached = false
    -- Scanned once per floor: the stairs do not move, and the scan is 1024 reads.
    local ex, ey = P.exitTile()
    if not F.check(tag .. ": the floor laid an exit tile", ex ~= nil, where()) then break end
    F.L(string.format("  %s: stairs at (%d,%d), %d trainers placed", tag, ex, ey, #P.trainers()))

    -- ★ The search plans around the floor's objects, and they move: a wild Pokemon that steps into
    -- the corridor the plan goes through sends the player back the way it came, and on the next
    -- step the plan is the old one again. The first run of this suite spent a whole floor's step
    -- budget shuffling between two tiles nine tiles short of the stairs. Count the tiles already
    -- stood on this floor, and once one of them has been stood on too often, plan with the objects
    -- ignored: bumping into one costs a step that F.step reports, where oscillating costs the floor.
    local visits, blind, blockedInARow = {}, false, 0

    -- The lane item the climb pays for on the way: one item ball picked up with real input, and on
    -- one middle floor the Pyramid bag opened and tossed from.
    local wantItem = (floor <= 2 and not itemTried)

    for stepNo = 1, 1200 do
      if F.reportCrash(tag) then break end
      if inBattle() then
        battlesFought = battlesFought + 1
        if battlesFought == 1 then F.shot(tag .. "_battle") end
        if not fightItOut(tag .. "_fight") then break end
        C.awaitControl(F, S, tag .. "_afterbattle", 6000)
      end
      if F.grp() ~= FRONTIER then break end
      if F.mapn() == TOP then reachedTop = true; break end
      if F.mapn() == LOBBY then lost = true; break end
      if F.mapn() == FLOOR and P.floor() ~= before then
        -- The stairs fired. Its warp is still to come, and it goes to the summit on the seventh
        -- floor, so wait for wherever it lands before saying which it was.
        for _ = 1, 4000 do
          if F.mapn() == TOP or F.mapn() == LOBBY then break end
          if F.mapn() == FLOOR and floorControl() then break end
          F.idle(2)
        end
        if F.mapn() == TOP then reachedTop = true
        elseif F.mapn() == LOBBY then lost = true
        else exitReached = true end
        break
      end
      if not floorControl() then
        -- A hint, an item ball's message or a spotted-trainer script: play it out with real presses.
        for _ = 1, 200 do
          if inBattle() or floorControl() or F.mapn() ~= FLOOR then break end
          F.press("A", 2); F.idle(8)
        end
      else
        -- Objective: the nearest unclaimed item ball while one is wanted, then the stairs.
        local goal, goalName
        if wantItem then
          local balls = {}
          for _, t in ipairs(P.templates()) do
            if not P.isTrainer(t.localId) then balls[#balls + 1] = t end
          end
          if #balls > 0 then
            -- Stand next to a ball and face it: walking onto it is impossible, it is an object.
            goal = function(x, y)
              for _, b in ipairs(balls) do
                if math.abs(x - b.x) + math.abs(y - b.y) == 1 then return true end
              end
              return false
            end
            goalName = "an item ball"
          else
            wantItem = false
          end
        end
        if not goal then
          goal = function(x, y) return x == ex and y == ey end
          goalName = string.format("the stairs at (%d,%d)", ex, ey)
        end

        local px, py = F.pos()
        if goal(px, py) and goalName == "an item ball" then
          -- Next to the ball: face it and press A, which is the real pick-up path.
          local target
          for _, t in ipairs(P.templates()) do
            if not P.isTrainer(t.localId) and math.abs(px - t.x) + math.abs(py - t.y) == 1 then target = t end
          end
          if target then
            local dir = (target.x > px and "Right") or (target.x < px and "Left")
                      or (target.y > py and "Down") or "Up"
            F.face(dir)
            local bagBefore = pyramidBagItems()
            F.press("A", 2); F.idle(40)
            for _ = 1, 120 do
              if floorControl() then break end
              F.press("A", 2); F.idle(10)
            end
            itemsFound = itemsFound + 1
            itemTried = true
            wantItem = false
            F.shot(tag .. "_item_ball")
            local bagAfter = pyramidBagItems()
            F.L(string.format("  %s: picked an item ball up at (%d,%d) (Pyramid bag %d -> %d items)",
              tag, target.x, target.y, bagBefore, bagAfter))
            F.check(tag .. ": the item ball went into the Pyramid bag", bagAfter > bagBefore,
              string.format("%d -> %d", bagBefore, bagAfter))
          else
            wantItem = false
          end
        else
          local key = py * 1000 + px
          visits[key] = (visits[key] or 0) + 1
          if not blind and (visits[key] >= 5 or blockedInARow >= 3) then
            blind = true
            F.L(string.format("  %s: the walk kept coming back to (%d,%d); planning through the floor's objects now",
              tag, px, py))
          end
          local dir = P.firstStep(goal, blind)
          if not dir and not blind then dir = P.firstStep(goal, true) end
          if not dir then
            F.L(string.format("  %s: no path from (%d,%d) to %s", tag, px, py, goalName))
            if goalName == "an item ball" then wantItem = false else
              F.check(tag .. ": a path to the stairs exists", false, where())
              break
            end
          elseif F.step(dir) then
            blockedInARow = 0
          else
            -- Something is standing there. Give it a moment to wander off rather than walking into
            -- it again on the next step.
            blockedInARow = blockedInARow + 1
            F.idle(20)
          end
        end
      end

      -- The Pyramid bag, opened from the Start menu on a middle floor and tossed from: inside a
      -- challenge the Start menu's ITEM row is the Pyramid bag, not the normal one.
      if floor == BAG_FLOOR and not bagDone and floorControl() and stepNo >= 6 then
        bagDone = true
        -- ★ This tree's Start menu is the Unbound icon row, so the BAG has to be picked by icon,
        -- and then left alone: one A press and a wait, exactly as PyramidBagRefusalAdvice does it.
        -- Pressing A again while the bag loads walks into an item's own menu or straight back out
        -- to the field, which is where the first version of this suite ended up (CB2_Overworld).
        -- ★ And stand still first. This runs straight after a step, and a Start pressed while the
        -- player is still sliding between tiles is swallowed: the menu never opened, so the icon
        -- was never there to pick and the check reported the plain overworld callback.
        local opened = false
        for _ = 1, 3 do
          F.idle(40)
          F.press("Start", 2); F.idle(60)
          if F.selectStartIcon(USM_ICO_BAG) then
            F.press("A", 2)
            for _ = 1, 400 do F.idle(1); if inPyramidBag() then opened = true; break end end
            break
          end
        end
        if F.check(tag .. ": the Start menu opens the Pyramid bag", opened, string.format("cb2=%08X", F.cb2())) then
          F.idle(60); F.shot(tag .. "_pyramid_bag")
          -- TOSS is the bag's own context menu, below USE/GIVE: walk the cursor down and read it.
          F.press("A", 2); F.idle(50)
          F.shot(tag .. "_pyramid_bag_item_menu")
          F.press("B", 2); F.idle(30)
        end
        for _ = 1, 40 do
          if floorControl() then break end
          F.press("B", 2); F.idle(25)
        end
        F.check(tag .. ": the Pyramid bag hands the floor back", floorControl(), where())
      end
    end

    -- The seventh set of stairs lands on the summit rather than another floor, so that floor is
    -- climbed too.
    if reachedTop then floorsClimbed = floorsClimbed + 1 end
    if reachedTop or lost then break end
    if not F.check(tag .. ": the stairs led to the next floor", exitReached,
        string.format("%s floor=%d", where(), P.floor())) then break end
    floorsClimbed = floorsClimbed + 1
    F.L(string.format("  climbed to floor %d (streak %d, %d battles so far)", P.floor() + 1,
      F.r16(F.sb2() + PYRAMID_STREAK), battlesFought))
    if P.floor() == 3 then F.shot("floor4") end
  end

  F.L(string.format("  %d floors climbed, %d battles, %d item balls, streak %d, top=%s lost=%s",
    floorsClimbed, battlesFought, itemsFound, F.r16(F.sb2() + PYRAMID_STREAK), tostring(reachedTop),
    tostring(lost)))
  F.check("every one of the seven floors was climbed", floorsClimbed == TOTAL_FLOORS,
    "climbed=" .. floorsClimbed)
  F.check("the climb never lost the challenge", not lost)
  F.check("the seventh set of stairs led to the Pyramid summit", reachedTop, where())
  F.check("the floors paid their win streak", F.r16(F.sb2() + PYRAMID_STREAK) == SEED_STREAK + TOTAL_FLOORS,
    string.format("streak=%d", F.r16(F.sb2() + PYRAMID_STREAK)))
  if not reachedTop then
    F.check("no crash screen", not F.crashScreen())
    F.finish(); return
  end

  -- -------------------------------------------------------------------- the summit
  C.awaitControl(F, S, "top", 6000)
  F.shot("summit")
  F.check("the summit hands the field back", floorControl(), where())
  -- BRANDON's template sits at (17,7); when his streak has not been reached the summit's own
  -- OnWarp script moves him to (0,0) with setobjectxyperm, so his placed position is the test.
  -- ★ Read the templates, not gObjectEvents: he stands seven tiles up the stairs, outside the
  -- camera's spawn window from where the player arrives, so he is not a live object yet and an
  -- earlier version of this check called the summit empty while he was standing right there.
  local brandonPlaced, summit = false, {}
  for _, t in ipairs(P.templates()) do
    summit[#summit + 1] = string.format("id%d (%d,%d)", t.localId, t.x, t.y)
    if t.x == 17 and t.y >= 1 and t.y <= 8 then brandonPlaced = true end
  end
  F.L("  summit templates: " .. table.concat(summit, ", "))
  F.check("the Pyramid King is standing on the summit at streak 21", brandonPlaced)

  if F.check("walked to the summit attendant", F.route({ { 17, 12 } }, "summit_walk"), where()) then
    F.face("Up")
    F.press("A", 2); F.idle(90)
    F.shot("summit_attendant")
    for _ = 1, 60 do
      if floorControl() then break end
      F.press("A", 2); F.idle(20)
    end
    -- The attendant steps aside for BRANDON, so the coord event at (17,9) is now walkable to.
    local toBrandon = false
    for _ = 1, 10 do
      if inBattle() then break end
      if not F.step("Up") then break end
      local _, y = F.pos()
      if y <= 9 then toBrandon = true; break end
    end
    F.L(string.format("  walked north to %s (coord event at (17,9) reached: %s)", where(), tostring(toBrandon)))
    local started = false
    for _ = 1, 600 do
      if inBattle() then started = true; break end
      if floorControl() then F.step("Up") else F.press("A", 2); F.idle(10) end
      if F.grp() == FRONTIER and F.mapn() == LOBBY then break end
    end
    if F.check("the Pyramid King's battle started", started, where()) then
      F.shot("brandon_battle")
      F.check("the Pyramid King's battle ended", fightItOut("brandon"))
    end
  end
  F.check("every forced switch sent the next Pokemon out", forcedSwitches == switchesResumed,
    string.format("%d forced switches, %d sent out", forcedSwitches, switchesResumed))

  -- Back out: the summit's own script gives the Brave Symbol and warps the winner into the lobby.
  -- ★ B, not A. The script's own pauses (waitfanfare on the symbol fanfare) hand the field back
  -- for a moment, and an A press there opens the Start menu; the next one picks POKEMON, and the
  -- party menu swallows every press after that. This suite sat in CB2_UpdatePartyMenu on the
  -- summit until its budget ran out, having beaten the Pyramid King. B pages a message just as A
  -- does and backs out of a menu instead of walking deeper into one.
  for i = 1, 20000 do
    if F.grp() == FRONTIER and F.mapn() == LOBBY and floorControl() then break end
    if i % 25 == 0 then F.press("B", 2) else F.idle(1) end
  end
  if F.grp() ~= FRONTIER or F.mapn() ~= LOBBY then
    F.L(string.format("  never reached the lobby: %s cb2=%08X", where(), F.cb2()))
    F.shot("not_in_lobby")
  end
  C.awaitControl(F, S, "lobby", 6000)
  F.shot("back_in_lobby")
  F.check("the round ends in the Pyramid lobby", F.grp() == FRONTIER and F.mapn() == LOBBY, where())
  F.check("the challenge status is cleared", F.r8(F.sb2() + STATUS) == 0,
    "status=" .. F.r8(F.sb2() + STATUS))
  F.check("the Brave Symbol was awarded", C.flagGet(F, S, FLAG_SYS_PYRAMID_SILVER))
  F.check("the round paid Battle Points", F.r16(F.sb2() + BP) > bp0,
    string.format("%d -> %d", bp0, F.r16(F.sb2() + BP)))
  F.check("the campaign survived the whole round", C.campaign(F, S) == R.id,
    "currentRegion=" .. C.campaign(F, S))
  F.check("the eight " .. R.name .. " badges survived the whole round", C.ownBadges(F, S) == 8,
    "badges=" .. C.ownBadges(F, S))
  F.check("no other region's badge was lit", C.otherBadges(F, S) == 0, "others=" .. C.otherBadges(F, S))
  F.check("still HARD difficulty", C.difficulty(F, S) == C.DIFFICULTY_HARD,
    "VAR_DIFFICULTY=" .. C.difficulty(F, S))

  -- The Ranking Hall's Battle Pyramid board, read on a real 21-floor streak: nobody had ever read
  -- that board with a Pyramid streak on the books, let alone as a non-Hoenn champion. The hall's
  -- collision reads the same way a floor's does, so the walk to the board is the same search.
  if F.check("in the Ranking Hall", F.warpTo(0, 2, 6, 0, 4, 0, 0, 0, 0, FRONTIER, MAP_RANKING_HALL, "hall")) then
    C.awaitControl(F, S, "hall", 6000)
    local H = PF.new(F, S)
    local reached = false
    for _ = 1, 120 do
      local px, py = F.pos()
      if px == 44 and py == 8 then reached = true; break end
      local dir = H.firstStep(function(x, y) return x == 44 and y == 8 end)
      if not dir then break end
      F.step(dir)
    end
    if F.check("walked to the Battle Pyramid records board", reached, where()) then
      F.face("Up")
      F.press("A", 2); F.idle(150)
      F.shot("pyramid_records")
      F.press("A", 2); F.idle(150)
      F.shot("pyramid_records_open")
      F.press("A", 2); F.idle(90)
      F.check("the records board hands the field back", C.awaitControl(F, S, "records", 6000))
      F.check("no crash screen at the records board", not F.crashScreen())
    end
  end

  F.press("Start", 2); F.idle(60)
  if F.check("the TRAINER icon is on the Start menu", F.selectStartIcon(USM_ICO_TRAINER)) then
    F.press("A", 2); F.idle(200)
    F.shot("frontier_pass")
    F.check("the Frontier Pass opened on the Brave Symbol's streak", not F.ow())
    for _ = 1, 30 do if F.ow() then break end; F.press("B", 2); F.idle(40) end
    F.check("the Frontier Pass hands the field back", C.awaitControl(F, S, "pass", 6000))
  end

  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)

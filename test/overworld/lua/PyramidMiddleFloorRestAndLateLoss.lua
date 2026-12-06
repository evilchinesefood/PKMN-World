-- A Battle Pyramid challenge interrupted on a MIDDLE floor and then lost on a LATE one.
--
-- What was left after lane frontier3's `PyramidSevenFloorClimb`, which climbs all seven floors and
-- wins: nobody had paused a challenge anywhere but floor one, and nobody had lost one deep in the
-- Pyramid. `PyramidRestUsm` picks REST on floor one, `PyramidBagRefusalAdvice` rests on floor one,
-- and `PyramidQuitWithoutSavingPenalty` resets without saving after a single floor. A pause on
-- floor one is the easy case: the save has nothing to carry but the challenge itself. A pause on
-- floor three has to bring the floor number, the floor's own random seeds, the Battle Bag's
-- contents and the three entrants back through a core reboot, and a champion's badge bank (Johto's
-- lives in SaveBlock3, outside the Hoenn map section the Frontier is in) has to survive it too.
--
-- The climb is `pyramid_floor.lua`'s breadth-first search over `gBackupMapLayout`, the same walk
-- the seven-floor climb uses, with its three hard-won rules kept: wait for the NEXT floor to hand
-- the field over before reading its grid (`BattlePyramid_WarpToNextFloor` sets the floor number
-- before its warp), top the party's PP up as well as its HP (an A-mash cannot pick a move with no
-- PP left), and press A only, never B, inside a battle.
--
-- Three things it plays that nothing had:
--
--   1. REST on floor three, the soft reset the save forces, and Continue. The resumed challenge
--      must come back ON FLOOR THREE with the same three Pokemon, the same Battle Bag and the same
--      win streak -- the streak counts floors, one per `IncrementWinStreak` in
--      `BattlePyramid_WarpToNextFloor` -- and with STREAK_PYRAMID_50 still set, or the next floor's
--      init would zero the run.
--   2. A FULL Battle Bag. It holds ten slots (`PYRAMID_BAG_ITEMS_COUNT`), and the lobby's own rules
--      board says every item in it is lost on a failed challenge, but nothing had ever filled it.
--      The suite fills the last slots with the game's own `additem`, which `AddBagItem` routes into
--      the Battle Bag on a Pyramid floor exactly as an item ball does, then walks to a real item
--      ball and picks it up with a real A press. The bag must stay at ten, the floor must say so in
--      words, and the ball must still be standing there afterwards -- `BattlePyramid_FindItemBall`
--      only calls `pyramid_hideitem` when the pick-up took.
--   3. A loss on floor four, to whatever the floor starts. The challenge must end in the Pyramid
--      LOBBY with the player's own party back, the money untouched (a facility loss is not a
--      blackout: that is #1125, and this is the deepest version of it), no Battle Point paid, the
--      challenge status cleared, STREAK_PYRAMID_50 cleared and the streak still holding the three
--      floors the run really climbed.
--
-- PW_REGION picks the campaign: kanto (default), johto or hoenn.
--
-- One Pyramid challenge is one run from the lobby onwards, so this cannot be split by
-- `PW_CASE_NAME`; it is registered `manual` and wants `--env PW_MAX_FRAMES=700000`.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/PyramidMiddleFloorRestAndLateLoss.lua \
--          <rom.gba> --env PW_MAX_FRAMES=700000 --timeout 1800

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local SUITE = os.getenv("PW_CASE_NAME") or "PyramidMiddleFloorRestAndLateLoss"
local F = require("lib").new(S, SUITE)
local C = require("frontier_champion")
local R = C.R
local PF = require("pyramid_floor")

local HUB, FRONTIER = 100, 26
local LOBBY, FLOOR, TOP = 25, 26, 27
local CONTEXT_RUNNING = 0
local BP = S.SaveBlock2.bp
local STATUS = S.SaveBlock2.frontierChallengeStatus
-- SaveBlock2.frontier, on the calibration pike_challenge.lua and pyramid_floor.lua already use.
local PYRAMID_STREAK = 0xE1A
local WIN_STREAK_ACTIVE = 0xCDC
local STREAK_PYRAMID_50 = 1 << 12
local PYRAMID_BAG = 0xE2C                -- itemId[2][10] u16, then quantity[2][10] u8
local BAG_SLOTS = 10
local SELECTED_PARTY_MONS = 0xCAA        -- u16[MAX_FRONTIER_PARTY_SIZE], one-based party slots
local MAX_FRONTIER_PARTY_SIZE = 4
local USM_ICO_BAG, USM_ICO_REST = 2, 8
local REST_FLOOR, LOSE_FLOOR = 3, 4      -- one-based: floor 3 is curChallengeBattleNum 2
-- Filler for the Battle Bag: distinct ordinary items, so a full bag is ten different rows. More
-- than ten of them on purpose -- InitPyramidBagItems seeds the bag before the climb and an item
-- ball picked up on the way adds more, and a filler that matches one of those merges into its row
-- instead of taking a new one.
local FILLERS = { 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28 }

local function cb(addr) return F.cb2() == (addr & ~1) end
local function inBattle() return cb(S.BattleMainCB2) end
local function inPartyMenu() return cb(S.CB2_UpdatePartyMenu) or cb(S.CB2_InitPartyMenu) end
-- The battle is asking the player for an ACTION (FIGHT/BAG over POKEMON/RUN), not for a move.
local function actionReady()
  local fn = F.r32(S.gBattlerControllerFuncs) & ~1
  for _, p in ipairs(S.ActionInputFunctions) do if fn == (p & ~1) then return true end end
  return false
end
local function atTitle() return cb(S.MainCB2_WorldTitleScreen) or cb(S.MainCB2_Intro) end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function floorControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function money() return F.r32(F.sb1() + S.SaveBlock1.money) ~ F.r32(F.sb2() + S.SaveBlock2.encryptionKey) end
local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ F.r32(F.sb2() + S.SaveBlock2.encryptionKey)) end

-- ★ The floor's own light script holds control for a while after every warp onto it, and its
-- map-name popup wants a press.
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

-- The game's own additem, run through the global script context: AddBagItem routes it into the
-- Battle Bag on a Pyramid floor, which is the call an item ball makes.
local SCRIPT_BUF = S.gStringVar4 + 960
local function additem(id, qty)
  local b = { 0x44, id & 0xFF, (id >> 8) & 0xFF, qty & 0xFF, (qty >> 8) & 0xFF, 0x02 }
  for i, v in ipairs(b) do F.w8(SCRIPT_BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 200 do F.idle(4); if floorControl() then break end end
  F.idle(20)
end

local function bagSlots()
  local t = {}
  for s = 0, BAG_SLOTS - 1 do
    local id = F.r16(F.sb2() + PYRAMID_BAG + 2 * s)
    if id ~= 0 then t[#t + 1] = id .. "x" .. F.r8(F.sb2() + PYRAMID_BAG + 2 * BAG_SLOTS * 2 + s) end
  end
  return t
end
local function bagCount() return #bagSlots() end

local function personalities()
  local t = {}
  for i = 0, F.r8(S.gPartiesCount) - 1 do
    t[#t + 1] = string.format("%08X", F.r32(S.gParties + i * S.Pokemon.size))
  end
  return table.concat(t, " ")
end
local function heldItem(a)
  local pers = F.r32(a)
  local key = pers ~ F.r32(a + 4)
  local s0 = F.r8(S.sSubstructOffsets + pers % 24) * 3
  return ((F.r32(a + 32 + s0 * 4) ~ key) >> 16) & 0x3FF
end

-- Hold the player's battlers up and the foes at 1 (win), or the mirror of it (lose). The PP top-up
-- is not optional on a climb: an A-mash cannot pick a move whose PP is spent.
local function steer(lose)
  for b = 1, 3, 2 do
    local a = S.gBattleMons + b * S.BattlePokemon.size
    local mx = F.r16(a + S.BattlePokemon.maxHP)
    if lose then
      -- ★ hp AND maxHP, not a restore. Restoring the foe once a frame is too late: a KO registers
      -- inside the frame the damage lands, and a champion's Lv. 50 lead one-shots a Pyramid
      -- Pokemon, so the run read outcome=1 -- a WIN -- where it needed a loss. Pinning both makes
      -- a win arithmetically impossible. gBattleMons is torn down with the battle, so nothing
      -- persists into the party or the save, which is what the post-loss checks read.
      if mx > 0 then F.w16(a + S.BattlePokemon.maxHP, 9999); F.w16(a + S.BattlePokemon.hp, 9999) end
    elseif F.r16(a + S.BattlePokemon.hp) > 1 then F.w16(a + S.BattlePokemon.hp, 1) end
  end
  for b = 0, 2, 2 do
    local a = S.gBattleMons + b * S.BattlePokemon.size
    local mx = F.r16(a + S.BattlePokemon.maxHP)
    if lose then
      if F.r16(a + S.BattlePokemon.hp) > 1 then F.w16(a + S.BattlePokemon.hp, 1) end
    else
      if F.r16(a + S.BattlePokemon.hp) > 0 and mx > 0 then F.w16(a + S.BattlePokemon.hp, mx) end
      for s = 0, 3 do
        if F.r8(a + S.BattlePokemon.pp + s) < 5 then F.w8(a + S.BattlePokemon.pp + s, 5) end
      end
    end
  end
end

local switchKey = F.forcedSwitchKeys()
local function fightItOut(tag, lose)
  local outcome
  for f = 1, 40000 do
    if inBattle() then
      local oc = F.r8(S.gBattleOutcome)
      if oc ~= 0 then outcome = oc end
      steer(lose)
      if f % 30 ~= 0 then
        F.idle(1)
      else
        -- ★ Pinning the foe unkillable stops the battle being WON; it does not make the turn
        -- ADVANCE. If the move cursor sits on a slot with no PP the A press just re-opens the same
        -- menu, and the late-floor battle ended neither way: `fightItOut` returned outcome=nil
        -- with the player still standing on the floor and the challenge still live. Cycle the slot
        -- whenever the battle is actually asking for a move, exactly as the wild-loss driver in
        -- `PyramidWildLossNoBlackoutFee` does.
        -- Home the action cursor on FIGHT: mashing A at whatever it sits on picks RUN, which ends
        -- a wild battle without ending the challenge. See PyramidWildLossNoBlackoutFee.
        if lose and actionReady() then
          F.press("Up", 2); F.idle(4); F.press("Left", 2); F.idle(4)
        elseif lose and (F.r32(S.gBattlerControllerFuncs) & ~1) == (S.HandleInputChooseMove & ~1) then
          local slot = (f // 30) % 4
          F.press("Up", 2); F.idle(4); F.press("Left", 2); F.idle(4)
          if slot % 2 == 1 then F.press("Right", 2); F.idle(4) end
          if slot >= 2 then F.press("Down", 2); F.idle(4) end
        end
        F.press("A", 2)
      end
    elseif lose and inPartyMenu() then
      -- A faint mid-battle opens the forced switch on the fainted Pokemon, where A alone loops.
      if f % 20 == 0 then F.press(switchKey(), 2) else F.idle(1) end
    else
      return outcome
    end
    if f % 20 == 0 and F.reportCrash(tag) then return outcome end
  end
  F.L(string.format("  %s: the battle never ended (cb2=%08X)", tag, F.cb2()))
  F.shot(tag .. "_stuck")
  return outcome
end

-- Walk this floor to its stairs, taking whatever it starts. Returns "climbed", "top", "lobby" or
-- nil when the step budget ran out. `onStep` is called with the step number and the floor reader
-- while the player is in control. It returns "stop" to end the walk ("stopped"), a truthy value to
-- say it has spent this step itself, or nothing to let the walk take its own step towards the
-- stairs. ★ Both must not step in the same iteration: a detour that steps towards an item ball
-- while the walk steps towards the stairs just oscillates between two tiles.
local function walkFloor(tag, onStep)
  if not F.check(tag .. ": the floor loaded and handed the field over", awaitFloor(), where()) then return end
  F.idle(60)
  local P = PF.new(F, S)
  local before = P.floor()
  local ex, ey = P.exitTile()
  if not F.check(tag .. ": the floor laid an exit tile", ex ~= nil, where()) then return end
  F.L(string.format("  %s: floor index %d, stairs at (%d,%d), %d trainers placed", tag, before, ex, ey,
    #P.trainers()))
  local visits, blind, blocked = {}, false, 0
  for step = 1, 1400 do
    if F.reportCrash(tag) then return end
    if inBattle() then
      F.shot(tag .. "_battle")
      fightItOut(tag .. "_fight", false)
      C.awaitControl(F, S, tag .. "_afterbattle", 6000)
    end
    if F.grp() ~= FRONTIER then return end
    if F.mapn() == TOP then return "top" end
    if F.mapn() == LOBBY then return "lobby" end
    if F.mapn() == FLOOR and P.floor() ~= before then
      for _ = 1, 4000 do
        if F.mapn() == TOP or F.mapn() == LOBBY then break end
        if F.mapn() == FLOOR and floorControl() then break end
        F.idle(2)
      end
      if F.mapn() == TOP then return "top" end
      if F.mapn() == LOBBY then return "lobby" end
      return "climbed"
    end
    if not floorControl() then
      for _ = 1, 200 do
        if inBattle() or floorControl() or F.mapn() ~= FLOOR then break end
        F.press("A", 2); F.idle(8)
      end
    else
      local handled = onStep and onStep(step, P)
      if handled == "stop" then return "stopped" end
      if not handled then
        local px, py = F.pos()
        local key = py * 1000 + px
        visits[key] = (visits[key] or 0) + 1
        -- ★ The search plans around the floor's objects and they move, so a wild Pokemon
        -- stepping into the planned corridor can send the walk back and forth for ever. Once a tile
        -- has been stood on too often, plan with the objects ignored: bumping one costs a step,
        -- oscillating costs the floor.
        if not blind and (visits[key] >= 5 or blocked >= 3) then
          blind = true
          F.L(string.format("  %s: the walk kept returning to (%d,%d); planning through objects now",
            tag, px, py))
        end
        local dir = P.firstStep(function(x, y) return x == ex and y == ey end, blind)
        if dir then
          blocked = F.step(dir) and 0 or blocked + 1
          if blocked > 0 then F.face(dir); F.press("A", 2); F.idle(30) end
        else
          blocked = blocked + 1
          F.idle(20)
        end
      end
    end
  end
  F.L(string.format("  %s: the step budget ran out at %s", tag, where()))
  F.shot(tag .. "_budget")
end

F.run(function()
  if not F.boot(HUB) then F.check("boot to the hub", false); F.finish(); return end
  if not C.setup(F, S) then F.finish(); return end

  if not F.warpTo(0, 2, 6, 0, 2, 5, 0, 0, 0, FRONTIER, LOBBY, "pyramid_lobby") then
    F.check("warped to the Pyramid lobby", false); F.finish(); return
  end
  if not F.ensureFree() then F.dismiss(10) end
  setMoney(123456)   -- setup: a wallet a blackout fee could not clamp away
  local money0, bp0 = money(), F.r16(F.sb2() + BP)
  local streak0 = F.r16(F.sb2() + PYRAMID_STREAK)
  local party0, held0 = personalities(), {}
  for i = 0, F.r8(S.gPartiesCount) - 1 do held0[i + 1] = heldItem(S.gParties + i * S.Pokemon.size) end
  F.L(string.format("  entering: money %d, bp %d, streak %d, party %s, held %s", money0, bp0, streak0,
    party0, table.concat(held0, ",")))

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
  if not F.check("reached the first Pyramid floor in control", awaitFloor(), where()) then F.finish(); return end
  F.shot("floor1")

  local entrants = {}
  for i = 0, MAX_FRONTIER_PARTY_SIZE - 1 do
    entrants[i + 1] = F.r16(F.sb2() + SELECTED_PARTY_MONS + 2 * i)
  end
  F.L("  the challenge entered with party slots " .. table.concat(entrants, ","))

  -- ------------------------------------------------------- climb to the middle floor
  local climbed = 0
  for floor = 1, REST_FLOOR - 1 do
    local r = walkFloor("climb" .. floor)
    if r ~= "climbed" then
      F.check("climb " .. floor .. ": the floor's stairs were reached", false, tostring(r))
      F.finish(); return
    end
    climbed = climbed + 1
  end
  if not F.check("the climb reached floor " .. REST_FLOOR, awaitFloor(), where()) then F.finish(); return end
  local P = PF.new(F, S)
  F.check("the floor number counts the floors climbed", P.floor() == REST_FLOOR - 1,
    string.format("floor index %d after %d climbs", P.floor(), climbed))
  F.check("the win streak counts one per floor climbed",
    F.r16(F.sb2() + PYRAMID_STREAK) == streak0 + climbed,
    string.format("%d -> %d after %d climbs", streak0, F.r16(F.sb2() + PYRAMID_STREAK), climbed))
  F.shot("middle_floor")

  -- ------------------------------------------------------------------- REST and resume
  local restFloorIdx = P.floor()
  local restStreak = F.r16(F.sb2() + PYRAMID_STREAK)
  local restBag = table.concat(bagSlots(), ",")
  local restParty = personalities()
  F.press("Start", 2); F.idle(60)
  local offered = F.selectStartIcon(USM_ICO_REST)
  F.shot("rest_icon")
  if not F.check("the Pyramid Start menu offers REST on a middle floor", offered) then F.finish(); return end
  F.press("A", 2); F.idle(90)
  F.shot("rest_prompt")
  local left = false
  for i = 1, 4000 do
    if i % 30 == 1 and i < 900 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
    if not F.ow() then left = true end
    if left and atTitle() then break end
  end
  F.check("REST on a middle floor quits to the title", atTitle(), string.format("cb2=%08X at %s", F.cb2(), where()))
  -- ★ gSaveCounter is NOT the evidence that REST saved, and the first run of this suite failed on
  -- it: the counter lives in RAM, a soft reset reinitialises it, and the read after Continue
  -- returned 0 against 2 before. What proves the save is the resume itself -- the floor index, the
  -- three entrants, the Battle Bag, the win streak and the streak flag all coming back below. The
  -- counter check is gone rather than relaxed, because it was measuring the wrong thing.
  local booted = F.boot(nil, true)
  F.idle(240)
  for _ = 1, 30 do if floorControl() then break end; F.press("A", 2); F.idle(40) end
  F.shot("after_continue")
  F.check("Continue resumes inside the Pyramid, not in the lobby",
    booted and F.grp() == FRONTIER and F.mapn() == FLOOR, where())
  local P2 = PF.new(F, S)
  F.check("Continue resumes on the floor the challenge paused on", P2.floor() == restFloorIdx,
    string.format("floor index %d, paused on %d", P2.floor(), restFloorIdx))
  F.check("the resumed challenge carries the three entrants", F.r8(S.gPartiesCount) == 3
    and personalities() == restParty, string.format("%d: %s, want %s", F.r8(S.gPartiesCount),
    personalities(), restParty))
  F.check("the paused save carried the Battle Bag", table.concat(bagSlots(), ",") == restBag,
    string.format("%s, want %s", table.concat(bagSlots(), ","), restBag))
  F.check("the paused save carried the win streak", F.r16(F.sb2() + PYRAMID_STREAK) == restStreak,
    string.format("%d, want %d", F.r16(F.sb2() + PYRAMID_STREAK), restStreak))
  F.check("STREAK_PYRAMID_50 is still set on the resumed challenge",
    (F.r32(F.sb2() + WIN_STREAK_ACTIVE) & STREAK_PYRAMID_50) ~= 0,
    string.format("winStreakActiveFlags=%08X", F.r32(F.sb2() + WIN_STREAK_ACTIVE)))
  F.check("the resumed challenge is running again", F.r8(F.sb2() + STATUS) == 0,
    "status=" .. F.r8(F.sb2() + STATUS))
  F.check("the resumed floor keeps the " .. R.name .. " campaign", C.campaign(F, S) == R.id,
    "currentRegion=" .. C.campaign(F, S))
  F.check("the resumed floor still sees the eight " .. R.name .. " badges", C.ownBadges(F, S) == 8,
    "badges=" .. C.ownBadges(F, S))
  F.check("no other region's badge was lit by the reboot", C.otherBadges(F, S) == 0,
    "others=" .. C.otherBadges(F, S))
  F.check("the champion flag survived the reboot", C.flagGet(F, S, R.champion))
  F.check("still HARD difficulty after the reboot", C.difficulty(F, S) == C.DIFFICULTY_HARD,
    "VAR_DIFFICULTY=" .. C.difficulty(F, S))

  -- -------------------------------------------------------------- a FULL Battle Bag
  -- Fill the remaining slots with the game's own additem, then pick up a real item ball.
  local filled = 0
  for _, id in ipairs(FILLERS) do
    if bagCount() >= BAG_SLOTS then break end
    additem(id, 1)
    filled = filled + 1
  end
  F.L(string.format("  added %d filler items; the Battle Bag holds %s", filled,
    table.concat(bagSlots(), ",")))
  F.check("the Battle Bag filled to its ten slots", bagCount() == BAG_SLOTS, "slots=" .. bagCount())
  local fullBag = table.concat(bagSlots(), ",")

  local ballTried, ballText, ballStood = false, nil, nil
  local function tryBall(step, Pf)
    if ballTried or not floorControl() then return false end
    local balls = {}
    for _, t in ipairs(Pf.templates()) do
      if not Pf.isTrainer(t.localId) then balls[#balls + 1] = t end
    end
    if #balls == 0 then return false end
    local px, py = F.pos()
    for _, b in ipairs(balls) do
      if math.abs(px - b.x) + math.abs(py - b.y) == 1 then
        local dir = (b.x > px and "Right") or (b.x < px and "Left") or (b.y > py and "Down") or "Up"
        F.face(dir)
        F.w8(S.gStringVar4, 0xFF)
        F.press("A", 2); F.idle(40)
        local pages, last = {}, nil
        for _ = 1, 400 do
          local t = C.decode(F, S.gStringVar4, 200)
          if t ~= "" and t ~= last then pages[#pages + 1] = t; last = t end
          if floorControl() and #pages > 0 then break end
          F.press("A", 2); F.idle(6)
        end
        ballTried, ballText = true, table.concat(pages, " // ")
        -- Still standing there: BattlePyramid_FindItemBall only hides the ball when the pick-up took.
        ballStood = false
        for _, o in ipairs(Pf.objects()) do
          if o.localId == b.localId and not o.hidden then ballStood = true end
        end
        F.shot("full_bag_pickup")
        F.L(string.format("  a full Battle Bag met the item ball at (%d,%d): %s (still there: %s)",
          b.x, b.y, ballText, tostring(ballStood)))
        return "stop"
      end
      -- Not next to one yet: head for a tile beside it, and tell the walk this step is spent.
      local dir = Pf.firstStep(function(x, y) return math.abs(x - b.x) + math.abs(y - b.y) == 1 end)
      if dir then F.step(dir); return true end
    end
    return false
  end

  local r3 = walkFloor("floor" .. REST_FLOOR, tryBall)
  F.check("an item ball was reached with the Battle Bag full", ballTried, tostring(r3))
  if ballTried then
    -- ★ A full bag is full of SLOTS, not of items, and the first run of this suite asserted the
    -- wrong contract. The floor handed over a Hyper Potion the bag already held, so it stacked --
    -- `30x1` became `30x2` -- and the run read that as "the bag took an eleventh item". It did
    -- not: PYRAMID_BAG_ITEMS_COUNT is a slot count, and stacking into a slot the bag already has
    -- is correct. The suite cannot choose what the floor drops, so it asserts the contract that
    -- holds either way -- no new slot, never more than ten -- and then the branch it actually got.
    local nowSlots = bagSlots()
    local function idsOf(t)
      local ids = {}
      for _, s in ipairs(t) do ids[#ids + 1] = s:match("^(%d+)x") end
      table.sort(ids)
      return table.concat(ids, ",")
    end
    local fullList = {}
    for s in fullBag:gmatch("[^,]+") do fullList[#fullList + 1] = s end
    local sameIds = idsOf(nowSlots) == idsOf(fullList)
    F.check("a full Battle Bag never grew past PYRAMID_BAG_ITEMS_COUNT slots",
      bagCount() <= BAG_SLOTS, string.format("%d slots: %s", bagCount(), table.concat(nowSlots, ",")))
    F.check("a full Battle Bag opened no new slot for the floor's item", sameIds,
      string.format("%s, want the same ids as %s", table.concat(nowSlots, ","), fullBag))
    local stacked = table.concat(nowSlots, ",") ~= fullBag
    if stacked then
      F.L("  the floor's item was one the bag already held, so it stacked: " ..
        table.concat(nowSlots, ",") .. " (was " .. fullBag .. ")")
      F.check("a stacked pick-up took the ball off the floor", ballStood == false,
        string.format("ballStood=%s, said: %s", tostring(ballStood), tostring(ballText)))
    else
      F.L("  the floor's item was one the bag did not hold, so the bag had to refuse it")
      F.check("the floor says in words that there is no room",
        ballText ~= nil and (ballText:lower():find("room") ~= nil or ballText:lower():find("full") ~= nil),
        tostring(ballText))
      F.check("the item ball the full bag refused is still standing there", ballStood == true,
        tostring(ballStood))
    end
  end
  if r3 == "stopped" then r3 = walkFloor("floor" .. REST_FLOOR .. "_on") end
  if not F.check("the middle floor's stairs were reached after the bag detour", r3 == "climbed",
      tostring(r3)) then F.shot("stuck_after_bag"); F.finish(); return end
  climbed = climbed + 1

  -- ------------------------------------------------------- a loss on a late floor
  if not F.check("the climb reached floor " .. LOSE_FLOOR, awaitFloor(), where()) then F.finish(); return end
  local P4 = PF.new(F, S)
  F.check("the late floor is the one the climb reached", P4.floor() == LOSE_FLOOR - 1,
    string.format("floor index %d after %d climbs", P4.floor(), climbed))
  local lateStreak = F.r16(F.sb2() + PYRAMID_STREAK)
  F.shot("late_floor")

  -- Walk until the floor starts a battle, then lose it on purpose.
  local started, lostOutcome, lateBattles = false, nil, 0
  for step = 1, 1400 do
    if F.reportCrash("late_" .. step) then break end
    if inBattle() then
      started = true
      lateBattles = lateBattles + 1
      F.L(string.format("  the late floor started battle %d at step %d, typeFlags=%08X",
        lateBattles, step, F.r32(S.gBattleTypeFlags)))
      if lateBattles == 1 then F.shot("late_battle") end
      lostOutcome = fightItOut("late_lose" .. lateBattles, true)
      if lostOutcome == 2 then break end
      -- ★ A non-loss here is the steering losing a race, not a finding. Winning (or a wild foe
      -- fleeing) on a Pyramid floor leaves the player standing on the same floor with the
      -- challenge still live, so the hunt simply carries on and loses the next battle. The first
      -- run of this suite read outcome=nil once and gave up, and the four checks after it all
      -- failed against a challenge that had never ended.
      F.L(string.format("  late battle %d ended outcome=%s, not a loss; hunting another",
        lateBattles, tostring(lostOutcome)))
      C.awaitControl(F, S, "after_late_" .. lateBattles, 4000)
      P4 = PF.new(F, S)
    end
    if F.mapn() ~= FLOOR then break end
    if not floorControl() then
      for _ = 1, 200 do
        if inBattle() or floorControl() or F.mapn() ~= FLOOR then break end
        F.press("A", 2); F.idle(8)
      end
    else
      -- Head for whatever the floor placed: a trainer or a wild Pokemon, either loses the run.
      local objs = P4.objects()
      local dir
      for _, o in ipairs(objs) do
        if not o.hidden then
          local px, py = F.pos()
          if math.abs(px - o.x) + math.abs(py - o.y) == 1 then
            local d = (o.x > px and "Right") or (o.x < px and "Left") or (o.y > py and "Down") or "Up"
            F.face(d); F.press("A", 2); F.idle(40)
            dir = d
            break
          end
          dir = P4.firstStep(function(x, y) return math.abs(x - o.x) + math.abs(y - o.y) == 1 end)
          if dir then F.step(dir); break end
        end
      end
      if not dir then F.step(({ "Up", "Right", "Down", "Left" })[(step % 4) + 1]) end
    end
  end
  F.check("the late floor started a battle to lose", started, where())
  F.check("the late-floor battle was lost for real", lostOutcome == 2, "outcome=" .. tostring(lostOutcome))

  -- The lobby's own ending, read out of gStringVar4 before anything else writes a string.
  local pages, last, inLobby = {}, nil, false
  for i = 1, 14000 do
    local t = C.decode(F, S.gStringVar4, 200)
    if t ~= "" and t ~= last then pages[#pages + 1] = t; last = t end
    if F.grp() == FRONTIER and F.mapn() == LOBBY and floorControl() and i > 600 then inLobby = true; break end
    -- ★ B, never A. The loss warps the player to (7,13), standing in front of the lobby
    -- attendant: an A press on the frame the script hands control back takes a WHOLE NEW
    -- challenge, which is how PyramidQuitWithoutSavingPenalty lost its first run. B pages the
    -- lobby's messages just as well and talks to nobody.
    if i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  C.awaitControl(F, S, "lobby", 6000)
  F.shot("lobby_after_late_loss")
  F.L("  the lobby said: " .. table.concat(pages, " // "):sub(1, 700))

  F.check("a loss on a late floor ends in the Battle Pyramid lobby",
    inLobby and F.grp() == FRONTIER and F.mapn() == LOBBY, where())
  F.check("the deep loss moved no money", money() == money0,
    string.format("%d -> %d", money0, money()))
  F.check("the deep loss paid no Battle Point", F.r16(F.sb2() + BP) == bp0,
    string.format("%d -> %d", bp0, F.r16(F.sb2() + BP)))
  F.check("the challenge status is cleared", F.r8(F.sb2() + STATUS) == 0,
    "status=" .. F.r8(F.sb2() + STATUS))
  F.check("the lost challenge cleared STREAK_PYRAMID_50",
    (F.r32(F.sb2() + WIN_STREAK_ACTIVE) & STREAK_PYRAMID_50) == 0,
    string.format("winStreakActiveFlags=%08X", F.r32(F.sb2() + WIN_STREAK_ACTIVE)))
  F.check("the streak still holds the floors the lost run really climbed",
    F.r16(F.sb2() + PYRAMID_STREAK) == lateStreak,
    string.format("%d, want %d", F.r16(F.sb2() + PYRAMID_STREAK), lateStreak))
  F.check("the player's own party came back from the challenge's save",
    personalities() == party0, string.format("%s, want %s", personalities(), party0))
  local cleared = true
  for i = 0, F.r8(S.gPartiesCount) - 1 do
    local item = heldItem(S.gParties + i * S.Pokemon.size)
    local entered = false
    for _, slot in ipairs(entrants) do if slot == i + 1 then entered = true end end
    if entered and item ~= 0 then cleared = false end
    if not entered and item ~= held0[i + 1] then cleared = false end
  end
  F.check("the three that entered came back with no held item, the rest untouched", cleared)
  F.check("the campaign survived the deep loss", C.campaign(F, S) == R.id,
    "currentRegion=" .. C.campaign(F, S))
  F.check("the eight " .. R.name .. " badges survived the deep loss", C.ownBadges(F, S) == 8,
    "badges=" .. C.ownBadges(F, S))
  F.check("the champion flag survived the deep loss", C.flagGet(F, S, R.champion))
  F.check("the lobby is walkable after the deep loss", F.ensureFree(), where())
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)

-- A Battle Pyramid challenge LOST to a wild Pokemon, as a League champion.
--
-- #1125's other half. Lane frontier4 found that
-- BattleScript_LocalBattleLostPrintTrainersWinText sent any battle reaching it WITHOUT
-- BATTLE_TYPE_TRAINER into BattleScript_LocalBattleLostPrintWhiteOut, whose first command is
-- getmoneyreward -- the blackout payout, sWhiteOutBadgeMoney[badges] times the party's top level.
-- Every jump to that label is a facility battle, so the two reachable paths were the Battle Pike's
-- wild room and a Battle Pyramid wild battle. PikeChampionLoss proved and fixed the Pike one. The
-- Pyramid one had never been played: PyramidQuitWithoutSavingPenalty resets out of a challenge
-- rather than losing it, KantoChampionPyramidRound wins its battle and retires, and
-- PyramidSevenFloorClimb climbs. This suite loses a Pyramid wild battle on purpose.
--
-- It matters most for a champion, which is why the case is fought as one: Cmd_getmoneyreward counts
-- the campaign's badges through HasActiveRegionBadge, and eight badges sit in sWhiteOutBadgeMoney's
-- top bracket (120), so at level 50 the charge would be 6000. The money is set to a round 123,456
-- first, well clear of that, so a charge shows up as a charge instead of being clamped to an empty
-- wallet and looking like a smaller bug.
--
-- The walk finds a wild Pokemon rather than taking whatever the floor offers:
-- pyramid_floor.lua's breadth-first search routes to a tile beside an object whose
-- frontier.trainerIds entry is 0xFFFF -- a wild Pokemon or an item ball, never a trainer -- and the
-- suite bumps it. A trainer battle that starts on the way is won and the walk goes on, because a
-- trainer loss already ended at BattleScript_LocalBattleLostEnd_ before the fix and proves nothing.
-- The wild battle is then lost for real: the foe is held at full HP, the player's battlers at 1,
-- the forced switch each faint opens is driven with real input, and gBattleOutcome is sampled
-- inside the battle loop because the overworld clears it on the way out.
--
-- What it asserts:
--   * the loss MOVED NO MONEY. This is the #1125 check on the Pyramid side.
--   * the loss ends in the Battle Pyramid LOBBY, not at a Pokemon Center: a facility loss is not a
--     blackout and the player never leaves the Frontier.
--   * the lobby hands the bag back in words (EventScript_LostChallenge's own message), the party
--     comes back from the save LoadPlayerParty restores, healed, and the three that entered have no
--     held item -- ClearPyramidPartyHeldItems clears exactly those three, which is what the Pyramid
--     has always done with items picked up on its floors.
--   * no Battle Point was paid, the challenge status is cleared, the Pyramid's recorded streak counts only
--     floors climbed before the loss, and STREAK_PYRAMID_50 is cleared.
--   * the campaign, the eight badges in their own bank, the empty other banks, the champion flag
--     and HARD difficulty all survive the loss.
--
--   * the lost battle printed none of the whiteout lines.
--
-- PW_REGION picks the campaign: johto (default, the registered case), hoenn or kanto.
-- PyramidWildLossKanto.lua is the Kanto row: it sets PW_PYRAMID_WILD_REGION and runs this file.
-- PyramidTrainerLossKanto.lua and PyramidTrainerLossJohto.lua lose to a floor TRAINER instead
-- (PW_PYRAMID_LOSE_TO), the Kanto one with its first entrant fainted on the floor first
-- (PW_PYRAMID_FAINT_LEAD), and assert the same loss path plus the live first send-out.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/PyramidWildLossNoBlackoutFee.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local SUITE = os.getenv("PW_CASE_NAME") or "PyramidWildLossNoBlackoutFee"
local F = require("lib").new(S, SUITE)
PW_DEFAULT_REGION = PW_PYRAMID_WILD_REGION or "johto"
local C = require("frontier_champion")
local R = C.R
-- PW_PYRAMID_LOSE_TO = "trainer" loses to a floor trainer instead and wins any wild battle on the
-- way. PW_PYRAMID_FAINT_LEAD puts the first entrant at 0 HP once on the floor, as after a battle
-- it fainted in and the others won: the Pyramid does not heal between battles.
local LOSE_TO = PW_PYRAMID_LOSE_TO or "wild"
local KIND = LOSE_TO == "trainer" and "trainer" or "wild"
local FAINT_LEAD = PW_PYRAMID_FAINT_LEAD and true or false

local HUB, FRONTIER = 100, 26
local LOBBY, FLOOR = 25, 26
local BP = S.SaveBlock2.bp
local PYRAMID_STREAK = 0xE1A
-- SaveBlock2.frontier offsets, the ones pike_challenge.lua and pyramid_floor.lua already read on
-- an offsetof-probed calibration (pikeWinStreaks 0xE04, winStreakActiveFlags 0xCDC,
-- curChallengeBattleNum 0xCB2). selectedPartyMons is u16[MAX_FRONTIER_PARTY_SIZE], one-based party
-- slots with 0 for an empty entry.
local WIN_STREAK_FLAGS = 0xCDC
local STREAK_PYRAMID_50 = 1 << 12
local SELECTED_PARTY_MONS, MAX_FRONTIER_PARTY_SIZE = 0xCAA, 4
local STATUS = S.SaveBlock2.frontierChallengeStatus
local CONTEXT_RUNNING = 0
local MONEY_SET = 123456
local BATTLE_TYPE_TRAINER = 1 << 3
-- struct PartyMenu (include/party_menu.h): exitCallback, task, the menuType/layout byte, slotId,
-- slotId2, then action at +11. PARTY_ACTION_SEND_OUT is the forced switch after a faint.
local PARTY_MENU_ACTION, PARTY_ACTION_SEND_OUT = 11, 1
-- gParties is [MAX_BATTLE_TRAINERS][PARTY_SIZE]; row 1 is the opponent's, the wild Pokemon's.
local PARTY_SIZE = 6

local function cb(addr) return F.cb2() == (addr & ~1) end
local function inBattle() return cb(S.BattleMainCB2) end
local function inPartyMenu() return cb(S.CB2_UpdatePartyMenu) or cb(S.CB2_InitPartyMenu) end
-- The battle is asking the player for an ACTION (FIGHT/BAG over POKEMON/RUN), not for a move.
local function actionReady()
  local fn = F.r32(S.gBattlerControllerFuncs) & ~1
  for _, p in ipairs(S.ActionInputFunctions) do if fn == (p & ~1) then return true end end
  return false
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function money() return F.r32(F.sb1() + S.SaveBlock1.money) ~ F.r32(F.sb2() + S.SaveBlock2.encryptionKey) end
local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ F.r32(F.sb2() + S.SaveBlock2.encryptionKey)) end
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

-- The party as the player can read it back: personality, OT, species, level, held item and whether
-- it is at full HP. Byte equality is no use here, because the loss path heals the party on purpose
-- (HealPlayerParty) and clears the entrants' held items.
local function heldItem(a)
  local pers = F.r32(a)
  local key = pers ~ F.r32(a + 4)
  local s0 = F.r8(S.sSubstructOffsets + pers % 24) * 3
  return ((F.r32(a + 32 + s0 * 4) ~ key) >> 16) & 0x3FF
end
local function snapshot()
  local out = {}
  for i = 0, F.r8(S.gPartiesCount) - 1 do
    local a = S.gParties + i * S.Pokemon.size
    out[i + 1] = { pid = F.r32(a), ot = F.r32(a + 4), level = F.r8(a + 0x54),
                   hp = F.r16(a + 0x56), maxHP = F.r16(a + 0x58), item = heldItem(a) }
  end
  return out
end
local function describe(p)
  local t = {}
  for i, m in ipairs(p) do
    t[i] = string.format("%08X/L%d/%d-%d/item%d", m.pid, m.level, m.hp, m.maxHP, m.item)
  end
  return table.concat(t, " ")
end

F.run(function()
  if not F.boot(HUB) then F.check("boot to the hub", false); F.finish(); return end
  if not C.setup(F, S) then F.finish(); return end
  local P = require("pyramid_floor").new(F, S)

  if not F.warpTo(0, 2, 6, 0, 2, 5, 0, 0, 0, FRONTIER, LOBBY, "pyramid lobby") then
    F.check("warped to the Pyramid lobby", false); F.finish(); return
  end
  if not F.ensureFree() then F.dismiss(10) end
  -- Money the blackout fee could not clamp away. Setup, never the thing under test.
  setMoney(MONEY_SET)
  F.check("the champion carries the money the fee would take from", money() == MONEY_SET,
    "money=" .. money())
  local money0, bp0 = money(), F.r16(F.sb2() + BP)
  local streak0 = F.r16(F.sb2() + PYRAMID_STREAK)
  local party0 = snapshot()
  F.L(string.format("  entering: money %d, bp %d, pyramid streak %d, party %s", money0, bp0, streak0,
    describe(party0)))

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
  F.shot("on_the_floor")
  -- When nobody is nearby the search heads for the exit. The stairs can
  -- advance the floor counter before we meet the intended opponent.
  local climbed = 0
  F.check("the challenge began on the first floor", P.floor() == 0, "floor=" .. P.floor())
  local entrants = {}
  for i = 0, MAX_FRONTIER_PARTY_SIZE - 1 do
    entrants[i + 1] = F.r16(F.sb2() + SELECTED_PARTY_MONS + 2 * i)
  end
  F.L("  the challenge entered with party slots " .. table.concat(entrants, ","))
  F.check("the Pyramid's active streak flag is set for the Lv. 50 round",
    (F.r32(F.sb2() + WIN_STREAK_FLAGS) & STREAK_PYRAMID_50) ~= 0,
    string.format("winStreakActiveFlags=%08X", F.r32(F.sb2() + WIN_STREAK_FLAGS)))
  if FAINT_LEAD then
    -- Setup, not under test: the challenge party's first entrant at 0 HP.
    F.w16(S.gParties + S.Pokemon.hp, 0)
    F.L("  the first entrant now has 0 HP")
  end
  -- The party slot the first battle sends out, and its HP then.
  local firstOut, firstOutHp
  local function noteLead()
    if firstOut == nil and F.r16(S.gBattleMons + S.BattlePokemon.maxHP) > 0 then
      firstOut = F.r16(S.gBattlerPartyIndexes)
      firstOutHp = F.r16(S.gBattleMons + S.BattlePokemon.hp)
    end
  end
  -- Every line the lost battle printed, for the whiteout-text check.
  local lines, lastLine = {}, nil

  -- Walk to a tile beside a non-trainer object and bump it. A trainer that spots the player is
  -- fought and WON, because only a wild loss reaches the script line under test.
  local wildSeen, trainerBattles, steps, bumps = false, 0, 0, 0
  local lastX, lastY, stillFor = nil, nil, 0
  local wildBattles, outcome, foeLevel = 0, nil, nil
  local switchKey = F.forcedSwitchKeys()
  local function nonTrainerSpots()
    local spots = {}
    for _, o in ipairs(P.objects()) do
      if not o.hidden and P.isTrainer(o.localId) == (KIND == "trainer") then spots[#spots + 1] = o end
    end
    return spots
  end

  -- Lose the wild battle: the foe held at full HP, the player's battlers at 1, the forced switch
  -- each faint opens driven with real input. gBattleOutcome is read inside the loop because the
  -- overworld clears it on the way out.
  --
  -- ★ THE FOE IS PINNED UNKILLABLE, hp AND maxHP, not merely restored. Restoring the foe's HP once
  -- a frame is what pike_challenge.lua's steerBattle does and it is not enough here: a KO registers
  -- inside the frame the damage lands, so the restore comes too late, and a champion's level 50 lead
  -- outruns and one-shots a Battle Pyramid wild Pokemon every single time. The first version of this
  -- suite read outcome=1 -- a WIN -- on ten consecutive wild battles in a row, even with the move
  -- cursor cycling the whole 2x2 grid. Writing hp and maxHP both makes a win arithmetically
  -- impossible, so the battle can only end the way the thing under test needs it to end. It touches
  -- gBattleMons and the wild Pokemon's own slot in the opponent's party, both torn down with the
  -- battle, so nothing persists into the player's party or the save: the post-loss checks read the
  -- party and the save, and they are what the suite is actually about.
  local FOE_HP = 9999
  -- ★ 12000 frames, not 60000. A battle that has not resolved in 12000 frames is not going to,
  -- and the long cap turned one stuck battle into the whole suite's budget: a Kanto champion got
  -- three wild battles out of PW_MAX_FRAMES=300000 before the run was cut off, which is far too
  -- few for a hunt that depends on which Pokemon the floor happens to send. A short cap buys
  -- roughly twenty attempts instead of three.
  local BATTLE_FRAMES = 12000
  local function loseWildBattle(n)
    local oc = nil
    local stuck = true
    local moveTries = 0
    for f = 1, BATTLE_FRAMES do
      if f % 20 == 0 and F.reportCrash(string.format("lose%d_%d", n, f)) then stuck = false; break end
      if inBattle() then
        noteLead()
        local line = C.decode(F, S.gDisplayedStringBattle, 120)
        if line ~= "" and line ~= lastLine then lastLine = line; lines[#lines + 1] = line end
        if not foeLevel then
          local e = F.r8(S.gBattleMons + S.BattlePokemon.size + S.BattlePokemon.level)
          if e > 0 then foeLevel = e end
        end
        local seen = F.r8(S.gBattleOutcome)
        if seen ~= 0 then oc = seen end
        for b = 1, 3, 2 do
          local a = S.gBattleMons + b * S.BattlePokemon.size
          -- ★ Write only when the value actually moved. Rewriting the foe's HP on EVERY frame
          -- restarts the health-bar animation every frame, and the battle wedges in
          -- Controller_WaitForString (gBattleCommunication[0] == 6) with the player alive on 1 HP
          -- and the foe on 9999/9999 -- a stalemate neither side can end. A Kanto champion got
          -- three wild battles out of PW_MAX_FRAMES=400000 that way, all of them stuck.
          local mx = F.r16(a + S.BattlePokemon.maxHP)
          if mx > 0 then
            if mx ~= FOE_HP then F.w16(a + S.BattlePokemon.maxHP, FOE_HP) end
            if F.r16(a + S.BattlePokemon.hp) ~= FOE_HP then F.w16(a + S.BattlePokemon.hp, FOE_HP) end
          end
        end
        -- ★ Pin the foe's PARTY mon as well. The health bar takes its max from the party mon
        -- (BtlController_HandleHealthBarUpdate) and drains max/24 HP a frame (B_FAST_HP_DRAIN),
        -- so a battler on 9999 HP over a party max of 94 crawled 9999 -> 94 three HP a frame:
        -- some 3,300 frames for every hit the foe took, and a three-faint loss outran the cap.
        local foeMon = S.gParties + (PARTY_SIZE + F.r16(S.gBattlerPartyIndexes + 2)) * S.Pokemon.size
        if F.r16(foeMon + S.Pokemon.maxHP) > 0 then
          if F.r16(foeMon + S.Pokemon.maxHP) ~= FOE_HP then F.w16(foeMon + S.Pokemon.maxHP, FOE_HP) end
          if F.r16(foeMon + S.Pokemon.hp) ~= FOE_HP then F.w16(foeMon + S.Pokemon.hp, FOE_HP) end
        end
        for b = 0, 2, 2 do
          local a = S.gBattleMons + b * S.BattlePokemon.size
          if F.r16(a + S.BattlePokemon.hp) > 1 then F.w16(a + S.BattlePokemon.hp, 1) end
        end
        if f % 20 ~= 0 then
          F.idle(1)
        elseif actionReady() then
          -- ★ Home the cursor on FIGHT before the A press. The action menu is FIGHT/BAG over
          -- POKEMON/RUN, and mashing A at whatever the cursor happens to sit on picks RUN often
          -- enough to break the suite: a Kanto champion's hunt spent its whole 600-step budget
          -- without ever losing -- three wild battles, one ending outcome=4, B_OUTCOME_RAN.
          -- Running away ends the BATTLE without ending the CHALLENGE, so the fee this suite
          -- exists to watch is never charged either way and every check after it fails for a
          -- reason that has nothing to do with the fee.
          F.press("Up", 2); F.idle(4); F.press("Left", 2); F.idle(4)
          F.press("A", 2)
        else
          if (F.r32(S.gBattlerControllerFuncs) & ~1) == (S.HandleInputChooseMove & ~1) then
            -- ★ The next slot per ATTEMPT, not per frame. Under Encore (B_ENCORE_TARGET Gen 5+)
            -- the move menu refuses every other move with BattleScript_EncoredMove and reopens
            -- 40 loop ticks later, so a slot taken from the frame count stepped by two and never
            -- reached the encored one: a Kanto champion's Blastoise, encored into Ice Beam by a
            -- Plusle, offered Surf and its other even slot for the rest of the 12000 frames.
            moveTries = moveTries + 1
            local slot = moveTries % 4
            F.press("Up", 2); F.idle(4); F.press("Left", 2); F.idle(4)
            if slot % 2 == 1 then F.press("Right", 2); F.idle(4) end
            if slot >= 2 then F.press("Down", 2); F.idle(4) end
          end
          F.press("A", 2)
        end
      elseif inPartyMenu() then
        -- ★ Drive only a FORCED switch (gPartyMenu.action == PARTY_ACTION_SEND_OUT, the menu each
        -- faint opens). `F.forcedSwitchKeys()` walks the party for the first live non-egg
        -- Pokemon, which is wrong for the POKEMON menu opened off the action menu: there the
        -- first live Pokemon can be the one already on the field, the game answers "<mon> is
        -- already in battle!", and the helper picks it again forever. Any other party menu was
        -- opened by a stray press, and B closes it.
        if f % 20 ~= 0 then F.idle(1)
        elseif F.r8(S.gPartyMenu + PARTY_MENU_ACTION) == PARTY_ACTION_SEND_OUT then F.press(switchKey(), 2)
        else F.press("B", 2) end
      else
        -- gBattleOutcome survives the battle's teardown, and sampling only while inBattle() can
        -- miss an outcome set on the frame the screen changes hands.
        local seen = F.r8(S.gBattleOutcome)
        if oc == nil and seen ~= 0 then oc = seen end
        -- ★ Neither the battle nor the party menu owns the screen, and that is NOT the end of
        -- the battle until the field is back. Every forced switch returns through
        -- CB2_SetUpReshowBattleScreenAfterMenu, and leaving on that callback handed a live
        -- battle to the hunt below, whose field steps and A presses then drove the action menu:
        -- RUN (outcome=4), or POKEMON, where a Kanto champion parked on "Venusaur is already in
        -- battle!" with two of three fainted, every later field step a cursor move in the party
        -- menu. Only CB2_Overworld ends the loop; B in the meantime is harmless.
        if F.ow() then stuck = false; break end
        if f % 20 == 0 then F.press("B", 2) else F.idle(1) end
      end
    end
    if stuck then
      -- Say what the battle was doing when the cap ran out, rather than reporting a bare
      -- "outcome=nil" that reads like an escape and is actually a battle that never moved.
      local hp = {}
      for b = 0, 3 do
        local a = S.gBattleMons + b * S.BattlePokemon.size
        hp[#hp + 1] = string.format("%d:%d/%d", b, F.r16(a + S.BattlePokemon.hp),
          F.r16(a + S.BattlePokemon.maxHP))
      end
      F.L(string.format("  wild battle %d did not resolve in %d frames: cb2=%08X ctrl0=%08X " ..
        "action=%s move=%s comm=%d hp=%s", n, BATTLE_FRAMES, F.cb2(),
        F.r32(S.gBattlerControllerFuncs), tostring(actionReady()),
        tostring((F.r32(S.gBattlerControllerFuncs) & ~1) == (S.HandleInputChooseMove & ~1)),
        F.r8(S.gBattleCommunication), table.concat(hp, " ")))
      F.shot("stuck_wild_" .. n)
    end
    return oc
  end
  for s = 1, 600 do
    if F.reportCrash("floor_" .. s) then break end
    steps = s
    if P.floor() ~= climbed then
      climbed = climbed + 1
      F.check("the stairs advanced one floor", P.floor() == climbed, "floor=" .. P.floor())
      F.shot("climbed_" .. climbed)
    end
    if inBattle() then
      local flags = F.r32(S.gBattleTypeFlags)
      if ((flags & BATTLE_TYPE_TRAINER) ~= 0) == (KIND == "trainer") then
        wildSeen = true
        wildBattles = wildBattles + 1
        F.L(string.format("  a %s Pyramid battle started at step %d, typeFlags=%08X", KIND:upper(), s, flags))
        F.shot(KIND .. "_battle_" .. wildBattles)
        lines, lastLine = {}, nil
        outcome = loseWildBattle(wildBattles)
        if outcome == 2 then break end
        -- A win here is the steering losing the race described above, not a finding. Winning a
        -- battle leaves the player on the same floor with the challenge still live, so the hunt
        -- simply carries on and loses the next one.
        F.L(string.format("  the %s battle at step %d ended outcome=%s, not a loss; hunting another",
          KIND, s, tostring(outcome)))
        C.awaitControl(F, S, "after_" .. KIND .. "_" .. wildBattles, 4000)
      else
      -- The other kind of battle: win it with the ordinary steering and keep looking.
      trainerBattles = trainerBattles + 1
      F.L(string.format("  a %s battle started at step %d (typeFlags=%08X); winning it",
        KIND == "trainer" and "wild" or "trainer", s, flags))
      for f = 1, 30000 do
        if not inBattle() then break end
        noteLead()
        for b = 1, 3, 2 do
          local a = S.gBattleMons + b * S.BattlePokemon.size
          if F.r16(a + S.BattlePokemon.hp) > 1 then F.w16(a + S.BattlePokemon.hp, 1) end
        end
        for b = 0, 2, 2 do
          local a = S.gBattleMons + b * S.BattlePokemon.size
          local mx = F.r16(a + S.BattlePokemon.maxHP)
          if F.r16(a + S.BattlePokemon.hp) > 0 and mx > 0 then F.w16(a + S.BattlePokemon.hp, mx) end
        end
        if f % 20 ~= 0 then F.idle(1) else F.press("A", 2) end
      end
      C.awaitControl(F, S, "after_trainer", 4000)
      end
    end
    -- ★ Break the pin, and break it past BOTH routers. The hunt wedges itself twice over: it
    -- finds a non-trainer object, faces it, presses A and steps into its tile, which is blocked;
    -- and when the spots are taken away it asks `P.firstStep` for a route to the exit, which
    -- keeps handing back the same direction into the same wall. Because that direction is
    -- non-nil, the cycling fallback underneath it never runs. A Kanto champion stood on (27,19)
    -- from step 50 to step 325 -- on the floor, in control, PW_MAX_FRAMES=500000 exhausted --
    -- first while bumping, then again while "walking". So once the player has not moved for four
    -- steps, skip every router and step a raw direction that changes each step.
    -- Say where the hunt is, and stop it wandering off the floor.
    if s % 25 == 0 then F.L(string.format("  hunting at step %d: %s", s, where())) end
    if F.mapn() ~= FLOOR and not inBattle() then
      F.L(string.format("  the hunt left the Pyramid floor at step %d: %s", s, where()))
      break
    end
    local px0, py0 = F.pos()
    if px0 == lastX and py0 == lastY then stillFor = stillFor + 1 else stillFor = 0 end
    lastX, lastY = px0, py0
    if stillFor >= 4 then
      local dir = ({ "Up", "Right", "Down", "Left" })[(stillFor + s) % 4 + 1]
      if stillFor % 8 == 0 then
        F.L(string.format("  unstuck: %d steps without moving at %s; raw %s", stillFor, where(), dir))
      end
      F.step(dir)
      goto nextStep
    end
    local spots = nonTrainerSpots()
    if #spots == 0 then
      -- Nothing in the spawn window yet: step towards the floor's exit to pull new objects in.
      local ex, ey = P.exitTile()
      local dir = ex and P.firstStep(function(x, y) return x == ex and y == ey end)
      if dir then F.step(dir) else F.step(({ "Up", "Right", "Down", "Left" })[(s % 4) + 1]) end
    else
      local best, bx, by
      for _, o in ipairs(spots) do
        local dir = P.firstStep(function(x, y)
          return math.abs(x - o.x) + math.abs(y - o.y) == 1
        end)
        if dir then best, bx, by = dir, o.x, o.y; break end
      end
      local px, py = F.pos()
      if best == nil then
        -- Nothing routable. Either the player is already beside one -- face it and bump -- or the
        -- floor's walls are in the way, in which case keep moving so the spawn window changes.
        local bumped = false
        for _, o in ipairs(spots) do
          if math.abs(o.x - px) + math.abs(o.y - py) == 1 then
            local dir = o.x > px and "Right" or o.x < px and "Left" or o.y > py and "Down" or "Up"
            bumps = bumped and bumps or bumps + 1
            bumped = true
            F.face(dir); F.press("A", 2); F.idle(40)
            if not inBattle() then F.step(dir) end
            break
          end
        end
        if not bumped then F.step(({ "Up", "Right", "Down", "Left" })[(s % 4) + 1]) end
      elseif best then
        if math.abs(bx - px) + math.abs(by - py) == 1 then
          local dir = bx > px and "Right" or bx < px and "Left" or by > py and "Down" or "Up"
          bumps = bumps + 1
          F.face(dir); F.press("A", 2); F.idle(40)
          if not inBattle() then F.step(dir) end
        else
          F.step(best)
        end
      end
    end
    -- Waiting out a cutscene costs up to ~1500 frames a step, so it must never run off the floor:
    -- in the Pyramid LOBBY an A press takes a whole new challenge. The map guard above ends the
    -- hunt before that can happen.
    if not floorControl() and not inBattle() then
      for _ = 1, 150 do
        if inBattle() or floorControl() or F.mapn() ~= FLOOR then break end
        F.press("A", 2); F.idle(8)
      end
    end
    ::nextStep::
  end
  F.L(string.format("  %d steps, %d bumps, %d other battles won, %d %s battles fought",
    steps, bumps, trainerBattles, wildBattles, KIND))
  if not F.check("a " .. KIND .. " Pyramid battle started on the floor", wildSeen, where()) then
    F.shot("no_" .. KIND .. "_battle"); F.finish(); return
  end
  F.check("the " .. KIND .. " Pyramid battle was lost for real", outcome == 2,
    string.format("outcome=%s after %d %s battles", tostring(outcome), wildBattles, KIND))
  F.L("  the floor's " .. (KIND == "wild" and "wild Pokemon" or "trainer's lead") .. " was level " .. tostring(foeLevel))
  -- A facility loss is not a blackout: none of the whiteout lines (src/battle_message.c) may print.
  F.L("  the losing battle's last lines: " .. table.concat(lines, " // ", math.max(1, #lines - 5), #lines))
  local whiteout
  for _, line in ipairs(lines) do
    local low = line:lower()
    if low:find("no more pok") or low:find("panicked") or low:find("to the winner")
       or low:find("overwhelmed") then whiteout = line end
  end
  F.check("the lost battle printed no whiteout line", whiteout == nil, whiteout or "")
  if FAINT_LEAD then
    -- SetBattlePartyIds sends out the first IsValidForBattle member, never a fainted one.
    F.check("the first battle sent out a live entrant, not the fainted lead",
      firstOut ~= nil and firstOut ~= 0 and (firstOutHp or 0) > 0,
      string.format("slot=%s hp=%s", tostring(firstOut), tostring(firstOutHp)))
  end

  -- The lobby's own loss script: read its words out of gStringVar4 before pressing anything, as
  -- PyramidQuitWithoutSavingPenalty has to, because the pages are what the player reads.
  local pages, last = {}, nil
  local inLobby = false
  for i = 1, 12000 do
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
  F.shot("lobby_after_" .. KIND .. "_loss")
  F.L("  the lobby said: " .. table.concat(pages, " // "):sub(1, 700))

  local money1 = money()
  F.check("the loss put the player back in the Battle Pyramid lobby",
    inLobby and F.grp() == FRONTIER and F.mapn() == LOBBY, where())
  F.check("a Pyramid loss to a " .. (KIND == "wild" and "wild Pokemon" or "trainer") .. " moved no money", money1 == money0,
    string.format("%d -> %d", money0, money1))
  F.check("the lobby handed the Pyramid bag back in words",
    table.concat(pages, " "):lower():find("bag") ~= nil, table.concat(pages, " // "):sub(1, 300))
  F.check("no Battle Point was paid for the lost challenge", F.r16(F.sb2() + BP) == bp0,
    string.format("%d -> %d", bp0, F.r16(F.sb2() + BP)))
  F.check("the challenge status is cleared", F.r8(F.sb2() + STATUS) == 0,
    "status=" .. F.r8(F.sb2() + STATUS))
  F.check("the recorded streak counts only floors climbed before the loss",
    F.r16(F.sb2() + PYRAMID_STREAK) == streak0 + climbed,
    string.format("%d -> %d, climbed %d", streak0, F.r16(F.sb2() + PYRAMID_STREAK), climbed))
  F.check("the lost challenge cleared STREAK_PYRAMID_50",
    (F.r32(F.sb2() + WIN_STREAK_FLAGS) & STREAK_PYRAMID_50) == 0,
    string.format("winStreakActiveFlags=%08X", F.r32(F.sb2() + WIN_STREAK_FLAGS)))

  local party1 = snapshot()
  F.L("  party after the loss: " .. describe(party1))
  F.check("the whole party came back from the challenge's save", #party1 == #party0,
    string.format("%d -> %d", #party0, #party1))
  local same, healed, kept = true, true, true
  for i, m in ipairs(party0) do
    local n = party1[i]
    if not n or n.pid ~= m.pid or n.ot ~= m.ot or n.level ~= m.level then same = false end
    if n and n.hp ~= n.maxHP then healed = false end
    -- ClearPyramidPartyHeldItems clears the three that entered and nothing else.
    local entered = false
    for _, slot in ipairs(entrants) do if slot == i then entered = true end end
    if n and entered and n.item ~= 0 then kept = false end
    if n and not entered and n.item ~= m.item then kept = false end
  end
  F.check("every Pokemon came back the same one, at the same level", same, describe(party1))
  F.check("the loss healed the party", healed, describe(party1))
  F.check("only the three that entered had their held item cleared", kept, describe(party1))

  F.check("the campaign survived the loss", C.campaign(F, S) == R.id,
    "currentRegion=" .. C.campaign(F, S))
  F.check("the eight " .. R.name .. " badges survived the loss", C.ownBadges(F, S) == 8,
    "badges=" .. C.ownBadges(F, S))
  F.check("no other region's badge was lit", C.otherBadges(F, S) == 0, "others=" .. C.otherBadges(F, S))
  F.check("the champion flag survived the loss", C.flagGet(F, S, R.champion))
  F.check("still HARD difficulty after the loss", C.difficulty(F, S) == C.DIFFICULTY_HARD,
    "VAR_DIFFICULTY=" .. C.difficulty(F, S))
  F.check("the lobby is walkable after the loss", F.ensureFree(), where())
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)

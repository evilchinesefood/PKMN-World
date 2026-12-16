-- Shared driver for FrontierFacilityStress.lua, FactoryRentalStress.lua, FactoryModesStress.lua,
-- ArenaJudgeStress.lua, FrontierFollowerChoice.lua, FrontierBattleStatus.lua and
-- champion_facility.lua (a case may pass onTurn(F, S, tag, battles), called on every
-- battle frame before the driver steers): full Battle Frontier challenges with real
-- input, a Rest with Continue in the middle, a soft reset with no save, a Retire, and Arena matchups
-- run to the referee. See FrontierFacilityStress.lua for what each case asserts.
--
-- opts.setup(F, S) runs once on the fresh game, after the party is given and before the base
-- savestate every case loads, so a suite can put the player in a campaign or a progress state the
-- cases all share. Returning false stops the suite.
--
-- onTurn's fifth argument is the driver's battle-loop frame counter, so a case that wants to press
-- something of its own can pick a frame steerBattle only idles on.
-- c.partyMenu(F, S, tag, partyKey), when set, replaces the driver's press in the in-battle party
-- menu; partyKey is lib.lua's forcedSwitchKeys for the challenge.

return function(suiteName, CASES, opts)
local S = require("symbols")
local F = require("lib").new(S, suiteName)

local rentals = require("frontier_rentals")
local title = require("fixtures.facility_title")
local FRONTIER = 26
local STATUS = S.SaveBlock2.frontierChallengeStatus
local CHALLENGE_STATUS_PAUSED = 2
local BP = S.SaveBlock2.bp
local FOLLOWER = 0xFE

-- Lobby map, warp digits for the map number, walk to the singles attendant, the Lv. 50 singles
-- win streak in SaveBlock2.frontier, the battles in a challenge, the streak one challenge leaves (the
-- Dome counts tourneys) and the first Battle Point award
-- (sBattlePointAwards tier 1).
local FACILITIES = {
  -- The Battle Tower lobby has four attendants on row 5; the singles one is at (6,5) and the
  -- doubles one at (10,5), both answered from the tile below facing Up. towerWinStreaks is
  -- [mode][level], so doubles' Lv. 50 streak is two u16 past singles'.
  tower   = { map = 5, digits = { 0, 0, 5 }, walk = { { 12, 8 }, { 6, 8 }, { 6, 6 } }, pick = 3, streak = 0xCE0, battles = 7, streakAfter = 7, bp = 1 },
  tower_doubles = { map = 5, digits = { 0, 0, 5 }, walk = { { 12, 8 }, { 10, 8 }, { 10, 6 } }, pick = 4, streak = 0xCE4, battles = 7, streakAfter = 7, bp = 2 },
  arena   = { map = 28, digits = { 0, 2, 8 }, walk = { { 7, 11 }, { 7, 8 } }, pick = 3, streak = 0xDDA, battles = 7, streakAfter = 7, bp = 1 },
  palace  = { map = 22, digits = { 0, 2, 2 }, walk = { { 12, 10 }, { 5, 10 }, { 5, 7 } }, pick = 3, streak = 0xDC8, battles = 7, streakAfter = 7, bp = 4 },
  factory = { map = 31, digits = { 0, 3, 1 }, walk = { { 9, 9 }, { 4, 9 }, { 4, 8 } }, pick = 0, streak = 0xDE2, battles = 7, streakAfter = 7, bp = 3, factory = true },
  factory_doubles = { map = 31, digits = { 0, 3, 1 }, walk = { { 9, 9 }, { 14, 9 }, { 14, 8 } }, pick = 0, streak = 0xDE6, battles = 7, streakAfter = 7, bp = 4, factory = true },
  dome    = { map = 18, digits = { 0, 1, 8 }, walk = { { 11, 12 }, { 5, 12 }, { 5, 11 } }, pick = 3, streak = 0xD0C, battles = 4, streakAfter = 1, bp = 1 },
}


local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function giveMon(species, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, 50)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for i = 1, 4 do le16(b, moves[i] or 0) end
  b[#b + 1] = 0x02
  for i, v in ipairs(b) do F.w8(SCRIPT_BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
  F.idle(20)
end

local function partyBytes()
  local t = {}
  for i = 0, F.r8(S.gPartiesCount) * S.Pokemon.size - 1 do t[#t + 1] = F.r8(S.gParties + i) end
  return F.r8(S.gPartiesCount) .. ":" .. table.concat(t, ",")
end
local function personalities()
  local t = {}
  for i = 0, F.r8(S.gPartiesCount) - 1 do t[#t + 1] = string.format("%08X", F.r32(S.gParties + i * S.Pokemon.size)) end
  return table.concat(t, " ")
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end

local function liveMenu()
  for i = 0, S.Task.count - 1 do
    local task = S.gTasks + i * S.Task.stride
    local fn = F.r32(task + S.Task.func) & 0xFFFFFFFE
    if F.r8(task + S.Task.isActive) ~= 0 then
      if fn == S.Task_HandleYesNoInput or fn == S.Task_CallYesOrNoCallback then return "yesno" end
      if fn == S.Task_HandleMultichoiceInput then return "multi" end
    end
  end
end
local function choose(want)
  for _ = 1, 8 do
    local c = F.mcur()
    if c == want then F.press("A", 2); F.idle(45); return true end
    F.press(c > want and "Up" or "Down", 2); F.idle(12)
  end
  return false
end
local function menu(want, tag)
  for _ = 1, 80 do
    if F.reportCrash("menu_" .. tag) then return false end
    if liveMenu() then F.idle(12); return choose(want) end
    F.press("A", 2); F.idle(30)
  end
  F.L("  " .. tag .. ": no menu went live"); F.shot(tag .. "_nomenu")
  return false
end

local function cb(addr) return F.cb2() == (addr & ~1) end
local function inPartyMenu() return cb(S.CB2_UpdatePartyMenu) or cb(S.CB2_InitPartyMenu) end
local function inBattle() return cb(S.BattleMainCB2) end
local function atTitle() return cb(S.MainCB2_WorldTitleScreen) or cb(S.MainCB2_Intro) end
local function scriptIdle() return F.r8(S.sGlobalScriptContextStatus) == 2 end

local function pickMons(n)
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

local function aimMove(slot)
  F.press("Up", 2); F.idle(4); F.press("Left", 2); F.idle(4)
  if slot % 2 == 1 then F.press("Right", 2); F.idle(4) end
  if slot >= 2 then F.press("Down", 2); F.idle(4) end
end

local function chooseMove(b, slot)
  aimMove(slot)
  -- With fewer than four moves, the cursor can stay put. Check its actual
  -- slot because the no-PP message can send us back on the same 20-frame
  -- cycle and leave us picking the exhausted move forever.
  local cursor = F.r8(S.gMoveSelectionCursor + b)
  local pp = S.gBattleMons + b * S.BattlePokemon.size + S.BattlePokemon.pp
  if cursor >= 4 or F.r8(pp + cursor) > 0 then return end
  for offset = 1, 3 do
    local other = (cursor + offset) % 4
    if F.r8(pp + other) > 0 then aimMove(other); return end
  end
end

-- judge: every battler is held at full HP, so each Arena matchup runs its three turns to the referee.
-- judge == "weak" holds only the foes there and leaves the player's Pokemon to take their damage.
-- lose: the mirror of the normal steering. The foes stay at full HP and the player's battlers are
-- held at 1, so the challenge is lost to real attacks in the first battle.
local function steerBattle(f, judge, lose)
  for b = 1, 3, 2 do
    local a = S.gBattleMons + b * S.BattlePokemon.size
    local mx = F.r16(a + S.BattlePokemon.maxHP)
    if judge or lose then
      if F.r16(a + S.BattlePokemon.hp) > 0 and mx > 0 then F.w16(a + S.BattlePokemon.hp, mx) end
    elseif F.r16(a + S.BattlePokemon.hp) > 1 then F.w16(a + S.BattlePokemon.hp, 1) end
  end
  for b = 0, 2, 2 do
    local a = S.gBattleMons + b * S.BattlePokemon.size
    local mx = F.r16(a + S.BattlePokemon.maxHP)
    if lose then
      if F.r16(a + S.BattlePokemon.hp) > 1 then F.w16(a + S.BattlePokemon.hp, 1) end
    elseif judge ~= "weak" and F.r16(a + S.BattlePokemon.hp) > 0 and mx > 0 then F.w16(a + S.BattlePokemon.hp, mx) end
  end
  if f % 20 ~= 0 then F.idle(1); return end
  if cb(S.BattleMainCB2) then
    for b = 0, math.min(F.r8(S.gBattlersCount), 4) - 1, 2 do
      if (F.r32(S.gBattlerControllerFuncs + 4 * b) & ~1) == (S.HandleInputChooseMove & ~1) then
        chooseMove(b, (f // 20) % 4)
        break
      end
    end
  end
  F.press("A", 2)
end

-- Compare all nine frame tiles and their visible palette with the selected Options frame's art
-- (PW_FRAME=<0..19> picks it; default is the fresh game's frame 0). Sample the center away from
-- the score text, which lives in separate BG0 windows.
local frameType = tonumber(os.getenv("PW_FRAME") or "0")
local function checkArenaFrame(tag)
  local control = F.r16(0x04000008)
  local map = 0x06000000 + ((control >> 8) & 31) * 0x800
  local tiles = 0x06000000 + ((control >> 2) & 3) * 0x4000
  local expectedTiles = F.r32(S.sWindowFrames + frameType * 8)
  local expectedPalette = F.r32(S.sWindowFrames + frameType * 8 + 4)
  local samples = {{5,0}, {10,0}, {24,0}, {5,6}, {7,6}, {24,6}, {5,13}, {10,13}, {24,13}}
  for i, xy in ipairs(samples) do
    local entry = F.r16(map + 2 * (xy[2] * 32 + xy[1]))
    local tile = tiles + (entry & 0x3FF) * 32
    local palette = 0x05000000 + (entry >> 12) * 32
    for offset = 0, 28, 4 do
      if F.r32(tile + offset) ~= F.r32(expectedTiles + (i - 1) * 32 + offset) then
        return F.check(tag .. ": referee frame art", false, "tile " .. i)
      end
    end
    for color = 1, 15 do
      if F.r16(palette + color * 2) ~= F.r16(expectedPalette + color * 2) then
        return F.check(tag .. ": referee frame palette", false, "color " .. color)
      end
    end
  end
  F.check(tag .. ": referee frame art and palette", true)
end

local function softReset(tag)
  F.shot("reset_" .. tag)
  for _ = 1, 10 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  F.idle(30)
end

local function follower()
  for i = 0, 15 do
    local a = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(a) & 1) ~= 0 and F.r8(a + S.ObjectEvent.localId) == FOLLOWER then
      return { gfx = F.r16(a + S.ObjectEvent.graphicsId), visible = (F.r8(a + 1) & 0x20) == 0 }
    end
  end
end

-- The Tower corridor has no warp events. Check the scripted destination,
-- not the door the player comes out of at x=8. field_door.c stores the
-- map-grid coordinates in Task_AnimateDoor's data[6] and data[7].
local function towerDoorOpening()
  local x = F.r16(S.gSpecialVar_0x8006) == 1 and 15 or 12
  local offset = S.BackupMapLayout.mapOffset
  for i = 0, S.Task.count - 1 do
    local task = S.gTasks + i * S.Task.stride
    if F.r8(task + S.Task.isActive) ~= 0 and (F.r32(task + S.Task.func) & ~1) == S.Task_AnimateDoor
       and F.r16(task + S.Task.data + 2 * 6) == x + offset
       and F.r16(task + S.Task.data + 2 * 7) == 1 + offset then return true end
  end
  return false
end

local function runCase(c, base)
  local fac = FACILITIES[c.fac]
  local tag = c.name
  client.loadstate(base); F.idle(10)
  -- Case setup that has to land before the lobby: a win streak the facility's own code reads to
  -- decide who is in the bracket, for instance. Setup, never the thing under test.
  if c.pre then c.pre(F, S, tag) end
  -- As after a Continue: the save names the chosen follower's party slot (setup, not under test).
  if c.follow then F.w8(F.sb2() + S.SaveBlock2.followerSlot, c.follow) end
  if c.instant then
    local opt = F.r16(F.sb2() + S.SaveBlock2.optionsU16)
    F.w16(F.sb2() + S.SaveBlock2.optionsU16, (opt & ~7) | 3)
  end
  assert(F.warpTo(0, 2, 6, fac.digits[1], fac.digits[2], fac.digits[3], 0, 0, 0, FRONTIER, fac.map, tag), "lobby warp failed")
  F.idle(60)
  local original
  if c.checkTitles then original = title.equip(F, S, S.gParties) end
  local party0 = partyBytes()
  local follower0 = follower()
  F.L(string.format("  %s: followerSlot=%d follower gfx=%s", tag, F.r8(F.sb2() + S.SaveBlock2.followerSlot),
    follower0 and string.format("%04X", follower0.gfx) or "none"))
  local bp0 = F.r16(F.sb2() + BP)
  -- faintLead: the lead walks in at 0 HP, as after a lost wild battle (setup, not under test). The
  -- attendant's SavePlayerParty keeps it fainted, and a lost challenge's LoadPlayerParty and
  -- HealPlayerParty hand the full-HP party back, so the snapshot above stays the oracle.
  if c.faintLead then F.w16(S.gParties + S.Pokemon.hp, 0) end
  if not F.check(tag .. ": walked to the attendant", F.route(fac.walk, tag), where()) then return end
  F.face("Up"); F.press("A", 2); F.idle(30)
  -- Open Level is the level menu's second row; its streaks follow the Lv. 50 ones (u16 [mode][level]).
  local lvl = c.open and 1 or 0
  local took = menu(0, tag .. "_challenge") and menu(lvl, tag .. "_level")
  if took and fac.pick > 0 then took = pickMons(fac.pick) end
  took = took and menu(0, tag .. "_save")
  if not F.check(tag .. ": took the challenge", took) then return end

  local battles, inB, rented, swapped, resumed, ended, resetDone = 0, false, nil, nil, false, false, false
  local retired, wins, lostRun = false, 0, nil
  local partyKey = F.forcedSwitchKeys()
  local judging, judged, judgeLost, judgeDrew, judgeShots, judgedIn, afterJudge = false, 0, 0, 0, 0, {}, nil
  local function judgeAt()
    local pc = F.r32(S.gBattlescriptCurrInstr)
    if pc >= S.BattleScript_ArenaJudgmentDraw and pc < S.BattleScript_ArenaJudgmentDraw + 0x40 then return "draw" end
    if pc >= S.BattleScript_ArenaJudgmentPlayerLoses and pc < S.BattleScript_ArenaJudgmentDraw then return "lost" end
    if pc >= S.BattleScript_ArenaDoJudgment and pc < S.BattleScript_ArenaJudgmentPlayerLoses then return "judge" end
  end
  local domeMenus = 0
  local tower = c.fac == "tower" or c.fac == "tower_doubles"
  local doorOpened = false
  for f = 1, 150000 do
    if F.reportCrash(tag .. "_" .. f) then break end
    if tower and not doorOpened and battles == 0 and F.ow() and F.grp() == FRONTIER and F.mapn() == 7 then
      doorOpened = towerDoorOpening()
    end
    if cb(S.CB2_SelectScreen) then
      rentals.rentThree(F)
      rented = personalities()
    elseif cb(S.Swap_CB2) then
      if c.mode == "reset" then softReset("swap"); resetDone = true
      elseif not swapped then
        local function slot0()
          local t = {}
          for i = 0, S.Pokemon.size - 1 do t[#t + 1] = F.r8(S.gParties + i) end
          return table.concat(t, ",")
        end
        swapped = { before = slot0(), battle = battles }
        rentals.swapFirst(F)
      else
        F.idle(120); F.press("B", 2); F.idle(60); F.press("A", 2); F.idle(120)
      end
    elseif cb(S.CB2_TourneyTree) then
      if c.mode == "reset" and battles >= 1 then F.idle(120); softReset("tree"); resetDone = true
      else F.idle(90); F.shot(tag .. "_tree"); F.press("B", 2); F.idle(60) end
    elseif inPartyMenu() and not inB then
      pickMons(2)
    elseif inPartyMenu() then
      -- c.partyMenu(F, S, tag, partyKey) drives the in-battle party menu itself when a case wants
      -- its own input there (a mash, a refused pick); it is handed the shared key function.
      if c.partyMenu then c.partyMenu(F, S, tag, partyKey) else F.press(partyKey(), 2); F.idle(20) end
    elseif inBattle() then
      if not inB then
        inB, battles = true, battles + 1
        if original then
          local ids = {}
          local rentalsOnly = true
          for i = 0, 2 do
            local mon = S.gParties + i * S.Pokemon.size
            ids[i + 1] = title.id(F, mon)
            if (F.r8(mon + 19) & 2) == 0 or (F.r32(mon) == original.pid and F.r32(mon + 4) == original.ot) then
              rentalsOnly = false
            end
          end
          F.check(tag .. ": all active rentals have no title in battle " .. battles,
            rentalsOnly and ids[1] == 0 and ids[2] == 0 and ids[3] == 0,
            table.concat(ids, ","))
        end
        -- factory_swapmons runs after the swap screen closes, so look at the party in the next battle.
        if swapped and not swapped.after then
          local t = {}
          for i = 0, S.Pokemon.size - 1 do t[#t + 1] = F.r8(S.gParties + i) end
          swapped.after = table.concat(t, ",")
        end
      end
      if c.onTurn then c.onTurn(F, S, tag, battles, f) end
      -- c.hold (set and cleared by a case mid-battle) holds every battler at full HP like judge,
      -- without making the run an Arena-judge run or a won one at the end.
      steerBattle(f, c.judge or c.hold, c.lose and not c.hold)
      if c.judge then
        local j = judgeAt()
        if j == "judge" and not judging then
          judging, judged = true, judged + 1
          judgedIn[battles] = (judgedIn[battles] or 0) + 1
        elseif j == "lost" and judging then judging, judgeLost = false, judgeLost + 1
        elseif j == "draw" and judging then judging, judgeDrew = false, judgeDrew + 1
        elseif j == nil and judging then judging, afterJudge = false, f end
        -- The referee's box has been erased by now and the battle's own text box is back.
        if afterJudge and f == afterJudge + 90 and judgeShots < 6 then
          judgeShots = judgeShots + 1; F.shot(tag .. "_after_judgment")
        end
        -- The window holds all six marks once Task state 7 has run (gBattleCommunication[0] == 8).
        if judging and judgeShots < 2 and F.r8(S.gBattleCommunication) == 8 then
          if judgeShots == 0 then checkArenaFrame(tag) end
          judgeShots = judgeShots + 1; F.shot(tag .. "_judgment")
        end
      end
    elseif atTitle() then
      F.shot(tag .. "_title")
      local booted = F.boot(nil, true)
      local status = F.r8(F.sb2() + STATUS)
      F.L(string.format("  %s: continued at %s status=%d party=%d", tag, where(), status, F.r8(S.gPartiesCount)))
      if c.mode == "rest" then
        resumed = true
        F.check(tag .. ": Continue lands in the lobby with the challenge paused", booted and F.grp() == FRONTIER
          and F.mapn() == fac.map and status == CHALLENGE_STATUS_PAUSED, string.format("%s status=%d", where(), status))
      else
        F.check(tag .. ": Continue lands in the lobby", booted and F.grp() == FRONTIER and F.mapn() == fac.map, where())
      end
    else
      if inB and F.ow() then
        inB = false
        if F.r8(S.gBattleOutcome) == 1 then wins = wins + 1 else lostRun = F.r8(S.gBattleOutcome) end
      end
      local k = liveMenu()
      if k then
        F.idle(20)
        local mx = F.r8(S.sMenu + S.Menu.maxCursorPos)
        local want = 0
        if k == "multi" and mx >= 4 and c.fac == "dome" then
          -- Dome: Opponent, Tourney tree, Ready, [Record], Rest, Retire. Look at the tree once.
          domeMenus = domeMenus + 1
          want = (domeMenus == 1 or (c.mode == "reset" and battles >= 1)) and 1 or 2
          if c.mode == "rest" and battles == 1 and not resumed then want = mx - 1 end
        elseif k == "multi" and mx >= 2 and c.mode == "rest" and battles == 1 and not resumed then
          want = mx - 1
        elseif k == "multi" and mx >= 2 and c.mode == "retire" and battles == 1 then
          want, retired = mx, true
        elseif k == "yesno" and c.swapLast and battles >= 1 and battles < fac.battles - 1 then
          want = 1 -- "Would you like to swap?" NO until the last battle
        end
        -- resetAtMenu: the four-button reset held on the between-battle board instead of picking
        -- its Rest row, which is "quit without saving" as a player would do it. The Dome and the
        -- Factory already have their own reset points (the tourney tree, the swap screen); the
        -- Tower, Arena and Palace never had one, and their battle rooms have no
        -- CHALLENGE_STATUS OnResume of their own -- the save the challenge took is the LOBBY's, so
        -- Continue has to land there and the lobby's own OnFrame has to rule the challenge a loss.
        -- ★ ANY live menu, not just a multichoice. The Dome's between-battle board is a
        -- multichoice, but the Arena's and the Palace's ask with a yes/no, so a `k == "multi"`
        -- condition never fired there and both cases simply played the challenge out: 84/88, with
        -- "soft reset hit its screen" false and the player still standing in the battle room.
        -- Only palace_reset_at_board and arena_reset_at_board set resetAtMenu, so widening it
        -- leaves the Dome's and the Factory's own reset points alone.
        if c.resetAtMenu and k and battles >= c.resetAtMenu and not resetDone then
          softReset("menu_" .. tag); resetDone = true
        else
          choose(want)
        end
      elseif f % 30 == 0 then
        -- ★ B only AFTER the reset, A before it. The challenge's save puts the player back in
        -- front of the lobby attendant, so an A press on the frame the lobby's "didn't save"
        -- script hands control back takes a WHOLE NEW challenge -- the trap
        -- PyramidQuitWithoutSavingPenalty lost its first run to. B pages the same messages and
        -- talks to nobody. But B BEFORE the reset is just as wrong in the other direction: the
        -- between-battle board is opened by talking to the attendant, so a case that presses B
        -- throughout never opens the menu it is supposed to reset at, `liveMenu()` never returns
        -- anything, and palace_reset_at_board and arena_reset_at_board quietly played their
        -- challenges out instead (84/88, twice, with "soft reset hit its screen" false). Widening
        -- the menu test alone did not fix it, because the menu was never reached at all.
        F.press((c.resetAtMenu and resetDone) and "B" or "A", 2)
      else
        F.idle(1)
      end
      local over = battles >= fac.battles or resetDone or retired or lostRun ~= nil
        or (c.judge and battles >= 1)
      if over and F.grp() == FRONTIER and F.mapn() == fac.map and F.ow() and scriptIdle() and not liveMenu() then
        F.idle(240)
        if scriptIdle() and not liveMenu() then ended = true; break end
      end
    end
  end
  F.shot(tag .. "_end")
  if tower then F.check(tag .. ": the destination door opened in the Tower corridor", doorOpened) end

  local streak = F.r16(F.sb2() + fac.streak + 2 * lvl)
  local status = F.r8(F.sb2() + STATUS)
  local bp = F.r16(F.sb2() + BP)
  F.check(tag .. ": back in the lobby with control", ended and F.grp() == FRONTIER and F.mapn() == fac.map, where())
  F.check(tag .. ": the party is byte-identical to the one that entered", partyBytes() == party0,
    "now " .. personalities())
  F.check(tag .. ": frontier status cleared", status == 0, "status=" .. status)
  if original then
    F.check(tag .. ": original Champion and its selected title returned",
      title.isOriginalChampion(F, S, S.gParties, original))
  end
  if fac.factory then
    F.check(tag .. ": three rentals replaced the party", rented ~= nil and not rented:find(string.format("%08X", F.r32(S.gParties)), 1, true),
      tostring(rented))
  end
  if c.mode == "rest" or c.mode == "full" then
    if c.mode == "rest" then F.check(tag .. ": Rest went through the title and Continue", resumed) end
    F.check(tag .. ": every battle was won", battles == fac.battles, "battles=" .. battles)
    F.check(tag .. ": the win streak counts the challenge", streak == (c.streakAfter or fac.streakAfter),
      "streak=" .. streak)
    F.check(tag .. ": the challenge paid its Battle Points", bp - bp0 == (c.bp or fac.bp),
      string.format("%d -> %d", bp0, bp))
    if fac.factory then
      -- Rentals' personalities repeat (they follow the nature), so compare the whole slot.
      F.check(tag .. ": the swap traded the first rental", swapped ~= nil and swapped.before ~= swapped.after,
        swapped and "slot 0 unchanged at the next battle" or "no swap screen")
      if c.swapLast then
        F.check(tag .. ": the swap came before the last battle", swapped ~= nil and swapped.battle == fac.battles - 1,
          swapped and ("after battle " .. tostring(swapped.battle)) or "no swap screen")
      end
    end
  elseif c.judge then
    local per = {}
    for b = 1, battles do per[#per + 1] = tostring(judgedIn[b] or 0) end
    F.L(string.format("  %s: %d battles, %d won; %d judgments (%d lost, %d drawn); per battle %s", tag, battles,
      wins, judged, judgeLost, judgeDrew, table.concat(per, ",")))
    -- A strong hit can still knock out a full-HP foe, so not every matchup reaches the referee.
    F.check(tag .. ": the referee judged at least one matchup per battle on average", battles > 0 and judged >= battles,
      string.format("%d judgments in %d battles", judged, battles))
    F.check(tag .. ": the win streak counts the battles won", streak == wins, string.format("streak=%d wins=%d", streak, wins))
    if wins == fac.battles then
      F.check(tag .. ": the won challenge paid its Battle Points", bp - bp0 == fac.bp, string.format("%d -> %d", bp0, bp))
    else
      F.check(tag .. ": a lost challenge pays no Battle Points", bp == bp0, string.format("%d -> %d", bp0, bp))
    end
  elseif c.lose then
    F.check(tag .. ": the challenge was lost for real", lostRun == 2,
      "battles=" .. battles .. " outcome=" .. tostring(lostRun))
    -- The streak holds the battles this run actually won before it was lost, which is not always
    -- zero: the lose steering holds the foes at full HP, but a strong hit can still knock one out,
    -- so the loss can land in battle 2 instead of battle 1. The facility lobbies clear the
    -- ACTIVE flag and leave the value for the next challenge's own init to zero
    -- (EventScript_LostChallenge in the Tower and Pike lobbies both do exactly that), so
    -- "streak == 0" only held while the loss happened to come first. It passed in pass 17 on a
    -- battle-1 loss and failed in pass 18 on a battle-2 one, on the same case.
    -- The Dome counts tournaments, not battles (IncrementDomeStreaks runs once per title won, and
    -- streakAfter = 1 says so), so a tournament lost in any round leaves it where it started.
    local won = fac.streakAfter == fac.battles and wins or 0
    F.check(tag .. ": the win streak holds only what the lost run won", streak == won,
      string.format("streak=%d expected=%d wins=%d battles=%d", streak, won, wins, battles))
    F.check(tag .. ": a lost challenge pays no Battle Points", bp == bp0,
      string.format("%d -> %d", bp0, bp))
  elseif c.mode == "retire" then
    F.check(tag .. ": retired after the first win", retired and battles == 1, "battles=" .. battles)
  else
    F.check(tag .. ": soft reset hit its screen", resetDone)
    F.check(tag .. ": the unsaved run ended the streak", streak == 0, "streak=" .. streak)
    F.check(tag .. ": no Battle Points for the unsaved run", bp == bp0, string.format("%d -> %d", bp0, bp))
  end
  F.step("Down"); F.idle(20); F.step("Down"); F.idle(60)
  local fol = follower()
  F.check(tag .. ": the follower walks behind the player again", fol ~= nil and fol.visible and follower0 ~= nil
    and fol.gfx == follower0.gfx, fol and string.format("gfx=%04X visible=%s", fol.gfx, tostring(fol.visible)) or "none")
  if c.follow then
    local slot = F.r8(F.sb2() + S.SaveBlock2.followerSlot)
    F.check(tag .. ": the chosen follower is still chosen", slot == c.follow, "followerSlot=" .. slot)
  end
  -- Whatever the case wants to play once the challenge has ended and the lobby has the player
  -- back: the Ranking Hall and the Frontier Pass after a real streak, for instance.
  if c.after then c.after(F, S, tag) end
end

F.run(function()
  assert(F.boot(100), "Fresh game did not boot")
  giveMon(6, { 53, 89, 0, 0 }); giveMon(9, { 57, 58, 0, 0 }); giveMon(3, { 202, 89, 0, 0 }); giveMon(25, { 85, 0, 0, 0 })
  F.check("four Pokemon in the party", F.r8(S.gPartiesCount) == 4, "n=" .. F.r8(S.gPartiesCount))
  if frameType ~= 0 then
    local options = F.sb2() + S.SaveBlock2.optionsU16
    F.w16(options, (F.r16(options) & ~(31 << 3)) | (frameType << 3))
  end
  if opts and opts.setup and not opts.setup(F, S) then
    F.check("shared setup finished", false)
    F.finish()
    return
  end
  local base = F.out .. suiteName .. "_base.ss"
  client.savestate(base)
  local only = os.getenv("PW_CASE")
  for _, c in ipairs(CASES) do
    if not only or c.name:find(only, 1, true) then runCase(c, base) end
  end
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)
end

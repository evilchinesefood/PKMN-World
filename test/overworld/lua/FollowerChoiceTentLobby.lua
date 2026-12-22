-- A Battle Tent lobby must not show a follower that is out of the challenge team, and the
-- chosen follower must walk again after every way out of the tent.
--
-- Verdanturf and Fallarbor reduce the party to the three picked Pokemon with frontier_setpartyorder
-- in the lobby, then the player follows the attendant to the battle door. Slateport keeps the party
-- until the rental screen past that door. Every frame from the save prompt to the warp, a shown
-- follower must be a Pokemon of the party at that moment. Then each way out must bring the chosen
-- Pokemon back behind the player: B at the challenge menu, B out of the pick, NO at the save, a soft
-- reset in the first battle (Continue lands on the challenge the save never finished), a REST after
-- the first battle (Continue resumes, and the resumed walk is sampled too) carried to the prize, and
-- a loss.
--
-- One tent per run: this file plays Verdanturf; FollowerChoiceTentLobbyFallarbor.lua and
-- FollowerChoiceTentLobbySlateport.lua set PW_TENT_CASE and run this file. PW_TENT_MODES (any of
-- "softreset rest lose", the default) picks the entries after the three cancels.
--
-- Party: Charizard, Blastoise, Venusaur, Pikachu (level 30); Pikachu is chosen with Follow. Party
-- building and the battle HP holds are setup; Follow, the attendant, the menus, the pick, the
-- rentals, the battles' move choices, REST, the saves, the soft reset and Continue are real input.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/FollowerChoiceTentLobby.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = PW_TENT_CASE or os.getenv("PW_CASE_NAME") or "FollowerChoiceTentLobby"
local F = require("lib").new(S, CASE)
local rentals = require("frontier_rentals")

local TENTS = {
  FollowerChoiceTentLobby = { name = "verdanturf", g = 6, lobby = 0, pick = 3 },
  FollowerChoiceTentLobbyFallarbor = { name = "fallarbor", g = 5, lobby = 1, pick = 3 },
  FollowerChoiceTentLobbySlateport = { name = "slateport", g = 9, lobby = 2, pick = 0, rental = true },
}

local HUB_GROUP = 100
local USM_ICO_PARTY = 1
local CONTEXT_RUNNING = 0
local SYSTEM_FLAGS = 0x948
local FOLLOWER = 0xFE
local OBJ_EVENT_MON = 0x4000
local HOENN = 3
local STATUS = S.SaveBlock2.frontierChallengeStatus
local SPECIES_PIKACHU = 25
local MON = S.Pokemon.size
local PARTY_MENU_SLOT = 9

local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function warp(g, m, w, tag)
  local gh, gt, go = d(g); local mh, mt, mo = d(m); local wh, wt, wo = d(w)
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
  F.idle(20)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function flag(n) local a = F.sb1() + S.SaveBlock1.flags + n // 8; F.w8(a, F.r8(a) | (1 << (n % 8))) end
local function setRegion(r) F.w32(S.gCurrentRegion, r); F.w8(F.sb2() + S.SaveBlock2.currentRegion, r) end

local function count() return F.r8(S.gPartiesCount) end
local function species(i)
  local a = S.gParties + i * MON
  local p = F.r32(a)
  local s0 = F.r8(S.sSubstructOffsets + p % 24) * 3
  return (F.r32(a + 32 + s0 * 4) ~ p ~ F.r32(a + 4)) & 0x7FF
end
local function partyList()
  local t = {}
  for i = 0, count() - 1 do t[#t + 1] = tostring(species(i)) end
  return table.concat(t, ",")
end
local function inParty(sp)
  for i = 0, count() - 1 do if species(i) == sp then return true end end
  return false
end
local function followerSlot() return F.r8(F.sb2() + S.SaveBlock2.followerSlot) end
local function follower()
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) ~= 0 and F.r8(o + S.ObjectEvent.localId) == FOLLOWER then
      local gfx = F.r16(o + S.ObjectEvent.graphicsId)
      return { species = (gfx & OBJ_EVENT_MON) ~= 0 and (gfx & 0x0FFF) or -1,
               visible = ((F.r8(o + 1) >> 5) & 1) == 0 }
    end
  end
end
local function folStr(f)
  if not f then return "none" end
  return string.format("%d %s", f.species, f.visible and "shown" or "hidden")
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end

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
local function drain()
  for _ = 1, 30 do
    F.press("B", 2); F.idle(16)
    if F.ensureFree() then return true end
  end
  return false
end

local function menuMax() return F.rs8(S.sMenu + S.Menu.maxCursorPos) end
local function partyFollow(slot, tag)
  awaitControl(300)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_PARTY) then return false end
  F.press("A", 2); F.idle(90)
  if F.cb2() ~= (S.CB2_UpdatePartyMenu & ~1) then return false end
  for _ = 1, slot do F.press("Down", 2); F.idle(12) end
  F.press("A", 2); F.idle(40)
  for _ = 1, menuMax() - 2 do F.press("Down", 2); F.idle(12) end
  F.shot(tag .. "_follow_row")
  F.press("A", 2); F.idle(60)
  F.press("A", 2); F.idle(40)
  for _ = 1, 4 do
    F.press("B", 2); F.idle(60)
    if F.ow() then break end
  end
  return drain()
end

local function softReset()
  local before = F.cb2()
  for held_ = 1, 600 do
    joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance()
    if held_ >= 10 and F.cb2() ~= before then break end
  end
  joypad.set({})
end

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
local function awaitMenu(tag, budget)
  for i = 1, budget or 2400 do
    if F.reportCrash("menu_" .. tag) then return nil end
    local k = liveMenu()
    if k then F.idle(12); return k end
    if i % 30 == 0 then F.press("A", 2) else F.idle(1) end
  end
  F.shot(tag .. "_nomenu")
  return nil
end
local function cb(addr) return F.cb2() == (addr & ~1) end
local function inPartyMenu() return cb(S.CB2_UpdatePartyMenu) or cb(S.CB2_InitPartyMenu) end
local function inBattle() return cb(S.BattleMainCB2) end
local function atTitle() return cb(S.MainCB2_WorldTitleScreen) or cb(S.MainCB2_Intro) end
local function scriptIdle() return F.r8(S.sGlobalScriptContextStatus) == 2 end

local function openPick()
  for _ = 1, 300 do
    if inPartyMenu() then break end
    F.press("A", 2); F.idle(20)
  end
  F.idle(60)
  return inPartyMenu()
end
local function pickMons(n)
  if not openPick() then return false end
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

local attackSlot = F.attackSlots()
-- win: the foes held at 1 HP and ours at full; lose: the reverse.
local function steerBattle(f, lose)
  for b = 0, math.min(F.r8(S.gBattlersCount), 4) - 1 do
    local a = S.gBattleMons + b * S.BattlePokemon.size
    local hp, mx = F.r16(a + S.BattlePokemon.hp), F.r16(a + S.BattlePokemon.maxHP)
    local foe = b % 2 == 1
    if hp > 0 and mx > 0 then
      if foe ~= lose then
        if hp > 1 then F.w16(a + S.BattlePokemon.hp, 1) end
      else
        F.w16(a + S.BattlePokemon.hp, mx)
      end
    end
  end
  if f % 20 ~= 0 then F.idle(1); return end
  local choosing = false
  for b = 0, math.min(F.r8(S.gBattlersCount), 4) - 1, 2 do
    if (F.r32(S.gBattlerControllerFuncs + 4 * b) & ~1) == (S.HandleInputChooseMove & ~1) then choosing = true end
  end
  if inBattle() and choosing then
    local slot = attackSlot(0) or (f // 20) % 4
    F.press("Up", 2); F.idle(4); F.press("Left", 2); F.idle(4)
    if slot % 2 == 1 then F.press("Right", 2); F.idle(4) end
    if slot >= 2 then F.press("Down", 2); F.idle(4) end
  end
  F.press("A", 2)
end

local function chosenWalks(what)
  local f = follower()
  return F.check(what, F.ow() and f ~= nil and f.visible and f.species == SPECIES_PIKACHU and followerSlot() == 4
    and species(3) == SPECIES_PIKACHU,
    string.format("follower=%s slot=%d party=%s %s", folStr(f), followerSlot(), partyList(), where()))
end

-- Walk two tiles away from the attendant so a follower steps out, check it, and walk back.
local function walkCheck(t, what)
  awaitControl(900)
  drain()
  local moved = F.step("Down"); F.idle(10); moved = F.step("Down") and moved; F.idle(60)
  F.shot(t.name .. "_" .. what:gsub("[^%w]+", "_"):sub(1, 40))
  chosenWalks(t.name .. ": " .. what .. ": Pikachu walks behind the player")
  F.check(t.name .. ": " .. what .. ": the lobby is walkable", moved, where())
end

local function toAttendant(t)
  awaitControl(600)
  if F.grp() ~= t.g or F.mapn() ~= t.lobby then return F.check(t.name .. ": in the lobby", false, where()) end
  if not F.route({ { 6, 8 }, { 6, 6 } }, t.name) then return F.check(t.name .. ": walked to the attendant", false, where()) end
  F.face("Up")
  F.press("A", 2)
  return F.check(t.name .. ": the attendant offered the challenge", awaitMenu(t.name .. "_challenge") == "multi")
end

-- Sample every lobby frame from the save prompt to the warp: a shown follower must be in the party.
local walk
local function newWalk() walk = { frames = 0, team = 0, shown = 0, bad = 0, first = nil } end
local function sampleWalk(t)
  if not walk or F.grp() ~= t.g or F.mapn() ~= t.lobby or not F.ow() then return end
  walk.frames = walk.frames + 1
  if t.pick > 0 and count() == t.pick then
    walk.team = walk.team + 1
    if walk.team == 120 then F.shot(t.name .. "_walk_team_set") end
  end
  local f = follower()
  if not (f and f.visible) then return end
  walk.shown = walk.shown + 1
  if not inParty(f.species) then
    walk.bad = walk.bad + 1
    if not walk.first then
      walk.first = string.format("follower=%s party=%s %s", folStr(f), partyList(), where())
      F.shot(t.name .. "_walk_follower_out_of_team")
    end
  end
end
local function walkVerdict(t, what)
  local w = walk
  walk = nil
  F.L(string.format("  %s %s walk: frames=%d team_set=%d follower_shown=%d out_of_team=%d", t.name, what,
    w.frames, w.team, w.shown, w.bad))
  F.check(t.name .. ": " .. what .. ": the walk to the door was sampled",
    w.frames > 0 and (t.pick == 0 or w.team > 0), string.format("frames=%d team_set=%d", w.frames, w.team))
  F.check(t.name .. ": " .. what .. ": no follower outside the team on the walk", w.bad == 0,
    w.first or "")
end

-- Enter the challenge from the attendant's first menu. mode: "softreset", "rest" or "lose".
local function challenge(t, mode)
  local tag = t.name .. " " .. mode
  if not toAttendant(t) then return end
  choose(0)
  if t.pick > 0 and not F.check(tag .. ": picked the first three, not Pikachu", pickMons(t.pick)) then return end
  if not F.check(tag .. ": the save-before-challenge Yes/No is up", awaitMenu(tag .. "_save_offer") == "yesno") then return end
  newWalk()
  choose(0)

  local battles, wins, inB, askedRest, askedGoOn, resumed, lost, reset = 0, 0, false, false, false, false, false, false
  local ended, f, walks = false, 0, 1
  while not ended and f < 60000 do
    f = f + 1
    if F.reportCrash(tag .. "_" .. f) then break end
    if f % 15000 == 0 then
      F.shot(t.name .. "_" .. mode .. "_f" .. f)
      F.L(string.format("  %s at f=%d: battles=%d cb2=%08X %s party=%s", tag, f, battles, F.cb2(), where(), partyList()))
    end
    sampleWalk(t)
    if walk and (F.grp() ~= t.g or F.mapn() ~= t.lobby) then walkVerdict(t, mode .. (walks > 1 and " resumed" or "")) end
    if cb(S.CB2_SelectScreen) then
      rentals.rentThree(F)
    elseif cb(S.Swap_CB2) then
      F.idle(120); F.press("B", 2); F.idle(60); F.press("A", 2); F.idle(120)
    elseif inPartyMenu() then
      -- Only a battle opens it here: a Pokemon fainted, so send out one that can fight.
      F.idle(40)
      for _ = 1, 6 do
        local slot = F.rs8(S.gPartyMenu + PARTY_MENU_SLOT)
        if slot >= 0 and slot < count() and F.r16(S.gParties + slot * MON + S.Pokemon.hp) > 0 then break end
        F.press("Down", 2); F.idle(20)
      end
      F.press("A", 2); F.idle(40); F.press("A", 2); F.idle(60)
    elseif inBattle() then
      if not inB then inB, battles = true, battles + 1 end
      if mode == "softreset" and not reset then
        F.idle(30)
        F.shot(t.name .. "_softreset_in_battle")
        softReset()
        reset = true
      else
        steerBattle(f, mode == "lose")
      end
    elseif atTitle() then
      F.idle(60)
      local booted = F.boot(nil, true)
      F.check(tag .. ": Continue reaches the field", booted, where())
      F.L("  " .. tag .. " continued: follower=" .. folStr(follower()) .. " slot=" .. followerSlot()
        .. " party=" .. partyList() .. " status=" .. F.r8(F.sb2() + STATUS))
      F.shot(t.name .. "_" .. mode .. "_continued")
      inB = false
      if mode == "softreset" then
        ended = awaitControl(1200)
      else
        resumed = true
        walks = walks + 1
        newWalk()
      end
    else
      if inB and F.ow() then
        inB = false
        if F.r8(S.gBattleOutcome) == 1 then wins = wins + 1 else lost = true end
      end
      local m = liveMenu()
      if m then
        F.idle(20)
        local mx = F.r8(S.sMenu + S.Menu.maxCursorPos)
        if m == "multi" and mx == 2 and battles >= 1 then
          if battles == 1 and mode == "rest" and not resumed then askedRest = true; choose(1) else askedGoOn = true; choose(0) end
        elseif m == "yesno" and askedRest then
          askedRest = false; choose(0)
        elseif m == "yesno" and askedGoOn and t.rental then
          askedGoOn = false; choose(1) -- no swap
        else
          choose(0)
        end
      elseif f % 30 == 0 then
        F.press((battles >= 3 or lost) and "B" or "A", 2)
      else
        F.idle(1)
      end
      if (battles >= 3 or lost) and F.grp() == t.g and F.mapn() == t.lobby and F.ow() and scriptIdle() and not liveMenu() then
        F.idle(240)
        if scriptIdle() and not liveMenu() then ended = true end
      end
    end
  end
  if walk then walkVerdict(t, mode .. (walks > 1 and " resumed" or "")) end
  F.shot(t.name .. "_" .. mode .. "_end")
  if mode == "softreset" then
    F.check(tag .. ": the soft reset came back to the lobby", reset and ended and F.grp() == t.g and F.mapn() == t.lobby,
      where())
  elseif mode == "rest" then
    F.check(tag .. ": REST went through the title and Continue", resumed)
    F.check(tag .. ": all three battles won, back in the lobby", ended and battles == 3 and wins == 3,
      string.format("battles=%d wins=%d %s", battles, wins, where()))
  else
    F.check(tag .. ": lost a battle, back in the lobby", ended and lost,
      string.format("battles=%d wins=%d %s", battles, wins, where()))
  end
  F.check(tag .. ": the challenge is over", F.r8(F.sb2() + STATUS) == 0, "status=" .. F.r8(F.sb2() + STATUS))
  walkCheck(t, "after " .. mode)
end

local function runTent(t)
  if not warp(t.g, t.lobby, 0, t.name) then return F.check(t.name .. ": warped to the lobby", false, where()) end
  F.idle(60)
  awaitControl(600)
  F.step("Up"); F.idle(40)
  chosenWalks(t.name .. ": setup: Pikachu walks behind the player in the lobby")

  -- B at the challenge menu.
  if toAttendant(t) then
    F.press("B", 2); F.idle(30)
    walkCheck(t, "B at the challenge menu")
  end
  -- B out of the pick.
  if t.pick > 0 and toAttendant(t) then
    choose(0)
    if F.check(t.name .. ": the pick opened", openPick()) then
      -- B asks whether to cancel the challenge; YES is the default.
      for i = 1, 4 do
        F.press("B", 2); F.idle(180)
        if i == 1 then F.shot(t.name .. "_pick_cancel_yesno") end
        F.press("A", 2); F.idle(90)
        if not inPartyMenu() then break end
      end
      F.check(t.name .. ": B and YES left the pick", not inPartyMenu())
      walkCheck(t, "B out of the pick")
    end
  end
  -- NO at the save.
  if toAttendant(t) then
    choose(0)
    if t.pick == 0 or pickMons(t.pick) then
      if F.check(t.name .. ": the save Yes/No is up for NO", awaitMenu(t.name .. "_save_no") == "yesno") then
        newWalk()
        choose(1)
        awaitControl(900)
        walk = nil
        walkCheck(t, "NO at the save")
      end
    end
  end
  for mode in (os.getenv("PW_TENT_MODES") or "softreset rest lose"):gmatch("%S+") do
    local ok, err = pcall(challenge, t, mode)
    if not ok then F.check(t.name .. " " .. mode .. ": ran without a Lua error", false, tostring(err)) end
    -- Back to the attendant's row for the next entry.
    awaitControl(600)
  end
end

F.run(function()
  local t = TENTS[CASE]
  if not t then F.check("known case " .. CASE, false); F.finish(); return end
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.idle(40)
  -- PW_TENT_LEAD=<species> swaps the lead for one small enough to follow indoors (a probe knob).
  createMon(tonumber(os.getenv("PW_TENT_LEAD") or "") or 6, 30, { 53, 89, 0, 0 })   -- Charizard
  createMon(9, 30, { 57, 58, 0, 0 })   -- Blastoise
  createMon(3, 30, { 202, 89, 0, 0 })  -- Venusaur
  createMon(25, 30, { 85, 0, 0, 0 })   -- Pikachu
  flag(SYSTEM_FLAGS)
  setRegion(HOENN)
  F.check("setup: four Pokemon, Pikachu fourth", count() == 4 and species(3) == SPECIES_PIKACHU, "party=" .. partyList())
  F.check("Follow chosen on Pikachu with the party menu", partyFollow(3, "choose") and followerSlot() == 4,
    "slot=" .. followerSlot())
  local ok, err = pcall(runTent, t)
  if not ok then F.check(t.name .. ": ran without a Lua error", false, tostring(err)) end
  F.L("frames used: " .. emu.framecount())
  F.check("no crash screen", not F.reportCrash("end"))
  F.finish()
end)

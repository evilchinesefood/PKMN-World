-- A Pokemon chosen with the party menu's Follow and left out of a Battle Tent team keeps the follow,
-- and walks into the Hoenn Safari Zone with the player.
--
-- A tent stands a temporary team in for the party: the three Pokemon picked at Verdanturf, three
-- rentals at Slateport. The chosen Pokemon is in neither, so while the challenge runs the choice
-- must wait, not fall back to the lead for good. Each tent is played to the prize with a REST after
-- the first battle (the challenge's own save, then the title and Continue, which forgets the
-- in-memory choice), and the chosen Pokemon must walk behind the player in the lobby afterwards,
-- and after a save and Continue. The Safari Zone, paid for at the Route 121 gate, takes no team;
-- the chosen Pokemon must walk in with the player. (The Start menu has no SAVE in a Safari Zone,
-- as in pokeemerald's BuildSafariZoneStartMenu, so there is no save to cut there.)
--
-- PW_TENT_ONLY=verdanturf|slateport|safari runs one case.
--
-- Party: Charizard, Blastoise, Venusaur, Pikachu (all level 30); Pikachu is chosen. Party building
-- and the foes held at 1 HP are setup; Follow, the attendant, the pick, the rentals, the battles'
-- move choices, REST, the saves and Continue are real input. (Driver from TentContestMidSaves.)
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/FollowerChoiceTentPick.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "FollowerChoiceTentPick")
local rentals = require("frontier_rentals")

local HUB_GROUP = 100
local USM_ICO_PARTY, USM_ICO_SAVE = 1, 7
local SENTINEL = 0xFFFF
local CONTEXT_RUNNING = 0
local SYSTEM_FLAGS = 0x948
local FOLLOWER = 0xFE
local OBJ_EVENT_MON = 0x4000
local HOENN = 3
local STATUS = S.SaveBlock2.frontierChallengeStatus
local SPECIES_PIKACHU = 25
local MON = S.Pokemon.size

local TENTS = {
  { name = "verdanturf", g = 6, lobby = 0, pick = 3 },
  { name = "slateport", g = 9, lobby = 2, pick = 0, rental = true },
}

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

local function driveSave()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  awaitControl(600)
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
local attackSlot = F.attackSlots()
local function steerBattle(f)
  for b = 1, 3, 2 do
    local a = S.gBattleMons + b * S.BattlePokemon.size
    if F.r16(a + S.BattlePokemon.hp) > 1 then F.w16(a + S.BattlePokemon.hp, 1) end
  end
  for b = 0, 2, 2 do
    local a = S.gBattleMons + b * S.BattlePokemon.size
    local mx = F.r16(a + S.BattlePokemon.maxHP)
    if F.r16(a + S.BattlePokemon.hp) > 0 and mx > 0 then F.w16(a + S.BattlePokemon.hp, mx) end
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
  return F.check(what, f ~= nil and f.species == SPECIES_PIKACHU and followerSlot() == 4 and species(3) == SPECIES_PIKACHU,
    string.format("follower=%s slot=%d party=%s %s", folStr(f), followerSlot(), partyList(), where()))
end

local function runTent(t, base)
  local tag = t.name
  client.loadstate(base); F.idle(10)
  if not warp(t.g, t.lobby, 0, tag) then F.check(tag .. ": warped to the lobby", false, where()); return end
  F.idle(60)
  if not F.check(tag .. ": walked to the attendant", F.route({ { 6, 8 }, { 6, 6 } }, tag), where()) then return end
  F.face("Up")
  chosenWalks(tag .. ": setup: Pikachu walks behind the player in the lobby")
  F.press("A", 2)
  if not F.check(tag .. ": the attendant offered the challenge", awaitMenu(tag .. "_challenge") == "multi") then return end
  choose(0)
  if t.pick > 0 and not F.check(tag .. ": picked the first three, not Pikachu", pickMons(t.pick)) then return end
  if not F.check(tag .. ": the save-before-challenge Yes/No is up", awaitMenu(tag .. "_save_offer") == "yesno") then return end
  choose(0)

  local battles, wins, inB, askedRest, askedGoOn, resumed, lost = 0, 0, false, false, false, false, false
  local ended, f = false, 0
  local switchKey = F.forcedSwitchKeys()
  while not ended and f < 60000 do
    f = f + 1
    if F.reportCrash(tag .. "_" .. f) then break end
    if cb(S.CB2_SelectScreen) then
      rentals.rentThree(F)
    elseif cb(S.Swap_CB2) then
      F.idle(120); F.press("B", 2); F.idle(60); F.press("A", 2); F.idle(120)
    elseif inPartyMenu() then
      -- A faint during a rental battle requires a replacement. B cannot dismiss this menu.
      F.press(inB and switchKey() or "B", 2); F.idle(20)
    elseif inBattle() then
      if not inB then inB, battles = true, battles + 1 end
      steerBattle(f)
    elseif atTitle() then
      F.idle(60)
      local booted = F.boot(nil, true)
      F.check(tag .. ": REST: Continue reaches the field", booted, where())
      resumed = true
      F.L("  " .. tag .. " continued: follower=" .. folStr(follower()) .. " slot=" .. followerSlot()
        .. " party=" .. partyList() .. " status=" .. F.r8(F.sb2() + STATUS))
      F.shot(tag .. "_continued")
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
          if battles == 1 and not resumed then askedRest = true; choose(1) else askedGoOn = true; choose(0) end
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
  F.shot(tag .. "_end")
  F.check(tag .. ": REST went through the title and Continue", resumed)
  F.check(tag .. ": all three battles won, back in the lobby", ended and battles == 3 and wins == 3
    and awaitControl(600), string.format("battles=%d wins=%d %s", battles, wins, where()))
  F.check(tag .. ": the challenge is over", F.r8(F.sb2() + STATUS) == 0, "status=" .. F.r8(F.sb2() + STATUS))
  F.step("Down"); F.idle(20); F.step("Down"); F.idle(60)
  F.shot(tag .. "_walk")
  chosenWalks(tag .. ": after the challenge Pikachu walks behind the player")
  F.check(tag .. ": saved in the lobby", driveSave() == "done")
  softReset()
  F.idle(60)
  F.check(tag .. ": Continue after the save", F.boot(nil, true), where())
  awaitControl(600)
  F.step("Up"); F.idle(60)
  chosenWalks(tag .. ": after a save and Continue Pikachu walks behind the player")
end

-- The Hoenn Safari Zone takes no team: the chosen Pokemon walks in with the player.
local SAFARI_GATE, SAFARI_SOUTH = { 23, 0 }, { 26, 3 }
local ITEM_POKEBLOCK_CASE = 722
local function runSafari(base)
  local tag = "safari"
  client.loadstate(base); F.idle(10)
  runScript({ 0x44, ITEM_POKEBLOCK_CASE & 0xFF, ITEM_POKEBLOCK_CASE >> 8, 1, 0, 0x02 })
  if not warp(SAFARI_GATE[1], SAFARI_GATE[2], 2, tag) then F.check(tag .. ": warped to the gate", false, where()); return end
  awaitControl(300)
  F.shot("safari_gate")
  local walked = F.route({ { 14, 11 }, { 14, 4 }, { 9, 4 } }, tag) and (F.step("Left") or true)
  local entered = false
  for i = 1, 4000 do
    if F.grp() == SAFARI_SOUTH[1] and F.mapn() == SAFARI_SOUTH[2] then entered = true; break end
    if F.reportCrash(tag) then break end
    if liveMenu() == "yesno" then F.idle(12); choose(0) elseif i % 20 == 0 then F.press("A", 2) else F.idle(1) end
  end
  awaitControl(1200)
  F.check(tag .. ": paid and walked into the Safari Zone", walked and entered and F.ow(), where())
  local moved = F.step("Down"); F.idle(20); moved = F.step("Down") and moved; F.idle(60)
  F.shot("safari_in")
  F.check(tag .. ": the Safari Zone is walkable", moved, where())
  chosenWalks(tag .. ": in the Safari Zone Pikachu walks behind the player")
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.idle(40)
  createMon(6, 30, { 53, 89, 0, 0 })   -- Charizard
  createMon(9, 30, { 57, 58, 0, 0 })   -- Blastoise
  createMon(3, 30, { 202, 89, 0, 0 })  -- Venusaur
  createMon(25, 30, { 85, 0, 0, 0 })   -- Pikachu
  flag(SYSTEM_FLAGS)
  setRegion(HOENN)
  F.check("setup: four Pokemon, Pikachu fourth", count() == 4 and species(3) == SPECIES_PIKACHU, "party=" .. partyList())
  F.check("Follow chosen on Pikachu with the party menu", partyFollow(3, "choose") and followerSlot() == 4,
    "slot=" .. followerSlot())
  local base = F.out .. "FollowerChoiceTentPick_base.ss"
  client.savestate(base)
  local only = os.getenv("PW_TENT_ONLY")
  for _, t in ipairs(TENTS) do
    if not only or t.name == only then
      local ok, err = pcall(runTent, t, base)
      if not ok then F.check(t.name .. ": ran without a Lua error", false, tostring(err)) end
    end
  end
  if not only or only == "safari" then
    local ok, err = pcall(runSafari, base)
    if not ok then F.check("safari: ran without a Lua error", false, tostring(err)) end
  end
  F.L("frames used: " .. emu.framecount())
  F.check("no crash screen", not F.reportCrash("end"))
  F.finish()
end)

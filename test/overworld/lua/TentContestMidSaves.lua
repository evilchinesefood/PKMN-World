-- The three Hoenn Battle Tents, the Lilycove contest and the Bug-Catching Contest, saved and reset
-- at their odd moments, with a follower out and a party whose four Pokemon hold four different
-- items. The autosave is made due throughout (see autosaveDue).
--
-- Tents:
--   rest      win battle 1, pick REST and YES at "save and quit", then Continue: the lobby resumes the
--             challenge at battle 2 and the challenge is won through to the prize.
--   prompt    win battle 1, pick REST, soft reset with the "save and quit" Yes/No up, Continue: the
--             lobby rules the challenge lost.
--   corridor  soft reset in the corridor after the challenge's own save and before battle 1.
--   desk      save in the lobby, soft reset with the "save before the challenge" Yes/No up, Continue.
--   rental    (Slateport) soft reset on the rental screen.
-- Contests: save in front of the desk, then soft reset at one moment between the desk and the first
-- round (Lilycove: rank menu, party menu, after registering, in the hall, in the first round;
-- Bug-Catching Contest: either Yes/No, the team parked, standing in the park past the autosave's
-- settle time) and Continue: exactly the desk save comes back.
-- Every case checks the party bytes and held items, the region, control, a walkable field and the
-- follower after Continue, and that no autosave was written inside a challenge, hall or park.
--
-- TentContestMidSavesMore.lua sets PW_TCM_MORE and runs this file for the cases the first row leaves
-- out: Slateport's prompt, corridor and desk resets and Fallarbor's corridor and desk resets.
--
-- PW_TCM_ONLY=<text> runs matching cases.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/TentContestMidSaves.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "TentContestMidSaves"
local F = require("lib").new(S, CASE)
local MORE = rawget(_G, "PW_TCM_MORE") == true
local rentals = require("frontier_rentals")

local HUB_GROUP = 100
local USM_ICO_SAVE = 7
local SENTINEL = 0xFFFF
local CONTEXT_RUNNING = 0
local SYSTEM_FLAGS = 0x948
local FOLLOWER = 0xFE
local HOENN = 3
local STATUS = S.SaveBlock2.frontierChallengeStatus
local BATTLE_NUM = STATUS + 10 -- frontier.curChallengeBattleNum (0xCB2 next to challengeStatus 0xCA8)
local CHALLENGE_STATUS_SAVING, CHALLENGE_STATUS_PAUSED = 1, 2

local ONLY = os.getenv("PW_TCM_ONLY")

-- The autosave is made due (as after ten minutes of play) at the start of every case and after
-- every Continue, so each moment below is also a moment the autosave could pick. A stamp that
-- moves means an autosave was written.
local AUTOSAVE_INTERVAL = 60 * 600
local AUTOSAVE_BIT = 13
local VBLANK1 = S.gMain + 0x20
local stamp = 0
local function autosaveDue()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, F.r16(a) | (1 << AUTOSAVE_BIT))
  stamp = (F.r32(VBLANK1) - AUTOSAVE_INTERVAL - 10) & 0xFFFFFFFF
  F.w32(S.sLastAutosaveFrame, stamp)
end
-- Called every frame of a case: records each autosave the game writes, and re-arms the interval
-- after a manual save (which stamps it like an autosave does).
local autosaves = {}
local function watchAutosave()
  local now = F.r32(S.sLastAutosaveFrame)
  if now == stamp then return end
  if F.taskLive(S.Task_Autosave) then
    autosaves[#autosaves + 1] = { g = F.grp(), m = F.mapn() }
    F.L(string.format("  AUTOSAVE at %d/%d (%d,%d)", F.grp(), F.mapn(), F.pos()))
    stamp = now
  else
    autosaveDue()
  end
end
local function autosavedOn(pred)
  for _, a in ipairs(autosaves) do if pred(a.g, a.m) then return string.format("%d/%d", a.g, a.m) end end
end

local TENTS = {
  verdanturf = { g = 6, lobby = 0, corridor = 1, room = 2, pick = 3, prize = 8, prizeOff = 0xE6A },
  fallarbor  = { g = 5, lobby = 1, corridor = 2, room = 3, pick = 3, prize = 30, prizeOff = 0xE6C },
  slateport  = { g = 9, lobby = 2, corridor = 3, room = 4, pick = 0, prize = 48, prizeOff = 0xE6E, rental = true },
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
-- createmon with a held item (flag bit 0) and four moves (bits 17-20).
local function createMon(species, level, item, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, 1 | (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  le16(b, item)
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function flag(n) local a = F.sb1() + S.SaveBlock1.flags + n // 8; F.w8(a, F.r8(a) | (1 << (n % 8))) end
local function setRegion(r) F.w32(S.gCurrentRegion, r); F.w8(F.sb2() + S.SaveBlock2.currentRegion, r) end

-- Party data: decrypt the growth substruct for the species and held item.
local MON = S.Pokemon.size
local function slotAddr(i) return S.gParties + i * MON end
local function growth(i)
  local a = slotAddr(i)
  local p = F.r32(a)
  local key = p ~ F.r32(a + 4)
  local off = F.r8(S.sSubstructOffsets + p % 24) * 3 -- growth is substruct 0
  local w = F.r32(a + 32 + off * 4) ~ key
  return w & 0x7FF, (w >> 16) & 0x3FF -- species:11, heldItem:10 (regionalId0 rides above it)
end
local function held()
  local t = {}
  for i = 0, F.r8(S.gPartiesCount) - 1 do
    local sp, it = growth(i)
    t[#t + 1] = sp .. ":" .. it
  end
  return table.concat(t, " ")
end
local function partyBytes()
  local t = {}
  for i = 0, F.r8(S.gPartiesCount) * MON - 1 do t[#t + 1] = F.r8(S.gParties + i) end
  return F.r8(S.gPartiesCount) .. ":" .. table.concat(t, ",")
end

local function bagQty(id)
  local key = F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF
  local n = 0
  for p = 0, 4 do
    local ptr = F.r32(S.gBagPockets + p * S.BagPocket.stride)
    local cap = F.pocketCap(p)
    if ptr >= 0x02000000 and ptr < 0x02040000 and cap > 0 and cap < 200 then
      for s = 0, cap - 1 do
        if F.r16(ptr + s * 4) == id then n = n + (F.r16(ptr + s * 4 + 2) ~ key) end
      end
    end
  end
  return n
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

local function objByLocal(id)
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) ~= 0 and F.r8(o + 8) == id then return o end
  end
end
local function follower()
  local o = objByLocal(FOLLOWER)
  if not o then return nil end
  return { gfx = F.r16(o + S.ObjectEvent.graphicsId), visible = ((F.r8(o + 1) >> 5) & 1) == 0,
           x = F.rs16(o + 0x10) - 7, y = F.rs16(o + 0x12) - 7 }
end
local function folStr(f)
  if not f then return "none" end
  return string.format("%04X %s@(%d,%d)", f.gfx, f.visible and "shown" or "hidden", f.x, f.y)
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end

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
local function saveNow()
  local why = "nostart"
  for try = 1, 3 do
    awaitControl(1800)
    why = driveSave()
    if why == "done" then awaitControl(1800); return "done" end
    F.L(string.format("  save attempt %d: %s", try, why))
    for _ = 1, 6 do F.press("B", 2); F.idle(20) end
  end
  return why
end
local function softReset(tag)
  F.shot("reset_" .. tag)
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
  F.L("  " .. tag .. ": no menu went live"); F.shot(tag .. "_nomenu")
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
-- The foes are held at 1 HP so every battle is won by the player's own attacks.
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
  if cb(S.BattleMainCB2) and choosing then
    local slot = attackSlot(0) or (f // 20) % 4
    F.press("Up", 2); F.idle(4); F.press("Left", 2); F.idle(4)
    if slot % 2 == 1 then F.press("Right", 2); F.idle(4) end
    if slot >= 2 then F.press("Down", 2); F.idle(4) end
  end
  F.press("A", 2)
end

local function snapshot(t)
  return { where = where(), grp = F.grp(), map = F.mapn(), status = F.r8(F.sb2() + STATUS),
           num = F.r16(F.sb2() + BATTLE_NUM), party = partyBytes(), held = held(),
           region = F.r8(F.sb2() + S.SaveBlock2.currentRegion), fol = follower(),
           prizeVar = F.r16(F.sb2() + t.prizeOff), prize = bagQty(t.prize) }
end
local function fmt(s)
  return string.format("%s status=%d num=%d region=%d held=[%s] prizeVar=%d prize=%d follower=%s",
    s.where, s.status, s.num, s.region, s.held, s.prizeVar, s.prize, folStr(s.fol))
end

local function continueFromTitle(tag)
  F.idle(60)
  local booted = F.boot(nil, true)
  F.check(tag .. ": Continue reaches the field", booted)
  if booted then autosaveDue() end
  return booted
end

local function runTent(c, base)
  local t = TENTS[c.tent]
  local tag = c.name
  F.L("== " .. tag .. " ==")
  client.loadstate(base); F.idle(10)
  autosaveDue(); autosaves = {}
  if not warp(t.g, t.lobby, 0, tag) then F.check(tag .. ": warped to the lobby", false, where()); return end
  F.idle(60)
  if not F.check(tag .. ": walked to the attendant", F.route({ { 6, 8 }, { 6, 6 } }, tag), where()) then return end
  F.face("Up")
  local party0, held0, fol0 = partyBytes(), held(), follower()
  local s0 = snapshot(t)
  F.L("  entered " .. fmt(s0))

  if c.mode == "desk" then
    F.check(tag .. ": saved in the lobby", saveNow() == "done")
    autosaveDue()
    F.face("Up")
    s0 = snapshot(t)
  end

  F.press("A", 2)
  local k = awaitMenu(tag .. "_challenge")
  if not F.check(tag .. ": the attendant offered the challenge", k == "multi") then return end
  choose(0)
  if t.pick > 0 and not F.check(tag .. ": picked three Pokemon", pickMons(t.pick)) then return end
  k = awaitMenu(tag .. "_save_offer")
  if not F.check(tag .. ": the save-before-challenge Yes/No is up", k == "yesno") then return end
  if c.mode == "desk" then
    F.L(string.format("  at the desk Yes/No: party n=%d held=[%s]", F.r8(S.gPartiesCount), held()))
    softReset("desk_" .. tag)
    if not continueFromTitle(tag) then return end
    local s = snapshot(t)
    F.L("  continued " .. fmt(s))
    F.check(tag .. ": resumed on the tile the lobby save left", s.where == s0.where, s.where .. " vs " .. s0.where)
    F.check(tag .. ": the six-Pokemon party came back whole", s.party == s0.party, "held=[" .. s.held .. "]")
    F.check(tag .. ": no challenge is pending", s.status == 0, "status=" .. s.status)
  else
    choose(0)
  end

  local battles, inB, resumed, resetDone, askedRest, askedGoOn, lostRun, wins = 0, false, false, false, false, false, nil, 0
  local corridorSeen = 0
  local ended = c.mode == "desk"
  local f = 0
  while not ended and f < 60000 do
    f = f + 1
    if F.reportCrash(tag .. "_" .. f) then break end
    watchAutosave()
    if cb(S.CB2_SelectScreen) then
      if c.mode == "rental" and not resetDone then
        F.idle(120); softReset("rental_" .. tag); resetDone = true
        if not continueFromTitle(tag) then return end
        local s = snapshot(t)
        F.L("  continued " .. fmt(s))
        F.check(tag .. ": Continue lands in the lobby", s.grp == t.g and s.map == t.lobby, s.where)
        F.check(tag .. ": the real party is back, not rentals", s.party == party0, "held=[" .. s.held .. "]")
      else
        rentals.rentThree(F)
      end
    elseif cb(S.Swap_CB2) then
      F.idle(120); F.press("B", 2); F.idle(60); F.press("A", 2); F.idle(120)
    elseif inPartyMenu() then
      F.press("B", 2); F.idle(20)
    elseif inBattle() then
      if not inB then inB, battles = true, battles + 1 end
      steerBattle(f)
    elseif atTitle() then
      F.shot(tag .. "_title")
      if not continueFromTitle(tag) then return end
      local s = snapshot(t)
      F.L("  continued " .. fmt(s))
      if c.mode == "rest" and not resumed then
        resumed = true
        F.check(tag .. ": Continue lands in the lobby", s.grp == t.g and s.map == t.lobby, s.where)
        F.check(tag .. ": the challenge is paused", s.status == CHALLENGE_STATUS_PAUSED, "status=" .. s.status)
        F.check(tag .. ": one battle is recorded as won", s.num == 1, "num=" .. s.num)
        F.check(tag .. ": the full party with its held items was saved", s.party == party0,
          "held=[" .. s.held .. "] vs [" .. held0 .. "]")
        F.check(tag .. ": still in Hoenn", s.region == HOENN, "region=" .. s.region)
        F.L("  follower at the resume: " .. folStr(s.fol))
      end
    else
      if inB and F.ow() then
        inB = false
        if F.r8(S.gBattleOutcome) == 1 then wins = wins + 1 else lostRun = F.r8(S.gBattleOutcome) end
        F.L(string.format("  battle %d outcome=%d num=%d party n=%d", battles, F.r8(S.gBattleOutcome),
          F.r16(F.sb2() + BATTLE_NUM), F.r8(S.gPartiesCount)))
      end
      if c.mode == "corridor" and not resetDone and F.grp() == t.g and F.mapn() == t.corridor then
        corridorSeen = corridorSeen + 1
        if corridorSeen == 40 then
          F.L(string.format("  in the corridor: status=%d num=%d party n=%d", F.r8(F.sb2() + STATUS),
            F.r16(F.sb2() + BATTLE_NUM), F.r8(S.gPartiesCount)))
          softReset("corridor_" .. tag); resetDone = true
          if not continueFromTitle(tag) then return end
          local s = snapshot(t)
          F.L("  continued " .. fmt(s))
          F.check(tag .. ": Continue lands in the lobby", s.grp == t.g and s.map == t.lobby, s.where)
          F.check(tag .. ": the save the challenge took holds the full party", s.party == party0,
            "held=[" .. s.held .. "]")
          F.check(tag .. ": the challenge is marked as saving", s.status == CHALLENGE_STATUS_SAVING, "status=" .. s.status)
        end
      end
      local m = liveMenu()
      if m then
        F.idle(20)
        local mx = F.r8(S.sMenu + S.Menu.maxCursorPos)
        if m == "multi" and mx == 2 and battles >= 1 then
          if (c.mode == "rest" or c.mode == "prompt") and battles == 1 and not resumed and not resetDone then
            askedRest = true; choose(1)
          else
            askedGoOn = true; choose(0)
          end
        elseif m == "yesno" and askedRest then
          askedRest = false
          if c.mode == "prompt" then
            F.L(string.format("  at the save-and-quit Yes/No: status=%d num=%d party n=%d", F.r8(F.sb2() + STATUS),
              F.r16(F.sb2() + BATTLE_NUM), F.r8(S.gPartiesCount)))
            softReset("prompt_" .. tag); resetDone = true
            if not continueFromTitle(tag) then return end
            local s = snapshot(t)
            F.L("  continued " .. fmt(s))
            F.check(tag .. ": Continue lands in the lobby", s.grp == t.g and s.map == t.lobby, s.where)
            F.check(tag .. ": the full party is back", s.party == party0, "held=[" .. s.held .. "]")
            F.check(tag .. ": the challenge is marked as saving", s.status == CHALLENGE_STATUS_SAVING, "status=" .. s.status)
          else
            choose(0)
          end
        elseif m == "yesno" and askedGoOn and t.rental then
          askedGoOn = false; choose(1) -- no swap
        else
          choose(0)
        end
      elseif f % 30 == 0 then
        local over = battles >= 3 or resetDone or lostRun ~= nil
        F.press(over and "B" or "A", 2)
      else
        F.idle(1)
      end
      local over = battles >= 3 or resetDone or lostRun ~= nil
      if over and F.grp() == t.g and F.mapn() == t.lobby and F.ow() and scriptIdle() and not liveMenu() then
        F.idle(240)
        if scriptIdle() and not liveMenu() then ended = true end
      end
    end
  end
  F.shot(tag .. "_end")
  local s = snapshot(t)
  F.L("  ended " .. fmt(s))
  local inside = autosavedOn(function(g, m) return g == t.g and (m == t.corridor or m == t.room) end)
  F.check(tag .. ": no autosave inside the challenge", inside == nil, tostring(inside))
  F.check(tag .. ": back in the lobby with control", ended and s.grp == t.g and s.map == t.lobby and awaitControl(600), s.where)
  F.check(tag .. ": the party is byte-identical to the one that entered", s.party == party0,
    "held=[" .. s.held .. "] vs [" .. held0 .. "]")
  F.check(tag .. ": frontier status cleared", s.status == 0, "status=" .. s.status)
  if c.mode == "rest" then
    F.check(tag .. ": Rest went through the title and Continue", resumed)
    F.check(tag .. ": all three battles were won", battles == 3 and wins == 3, string.format("battles=%d wins=%d", battles, wins))
    F.check(tag .. ": the prize went into the bag once", s.prize == s0.prize + 1 and s.prizeVar == 0,
      string.format("%d -> %d, var=%d", s0.prize, s.prize, s.prizeVar))
  elseif c.mode ~= "desk" then
    F.check(tag .. ": the reset hit its moment", resetDone)
    F.check(tag .. ": no prize for the unsaved run", s.prize == s0.prize and s.prizeVar == 0,
      string.format("%d -> %d, var=%d", s0.prize, s.prize, s.prizeVar))
  end
  local moved = F.step("Down"); F.idle(20); F.step("Down"); F.idle(60)
  local fol = follower()
  F.check(tag .. ": the lobby is walkable", moved, where())
  F.check(tag .. ": the follower walks behind the player again", fol ~= nil and fol.visible and fol0 ~= nil
    and fol.gfx == fol0.gfx, folStr(fol) .. " vs " .. folStr(fol0))
end

-- ---------------------------------------------------------------- Lilycove contest
-- Save in the contest lobby in front of the receptionist, then soft reset at one moment between
-- the desk and the first appeal and Continue. Nothing in an NPC contest saves, so Continue must give
-- back exactly the lobby save.
local CONTEST_LOBBY = { g = 13, m = 4 }
local FLAG_ENTERED_CONTEST = 0x155
local FLAG_RECEIVED_POKEBLOCK_CASE = 0x5F
local VAR_CONTEST_HALL_STATE = 0x4086
local function flagGet(n) return (F.r8(F.sb1() + S.SaveBlock1.flags + n // 8) >> (n % 8)) & 1 end
local function var(id) return F.r16(F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2) end
local function csnap()
  return { where = where(), party = partyBytes(), held = held(), entered = flagGet(FLAG_ENTERED_CONTEST),
           hall = var(VAR_CONTEST_HALL_STATE), region = F.r8(F.sb2() + S.SaveBlock2.currentRegion), fol = follower() }
end
local function cfmt(s)
  return string.format("%s entered=%d hallState=%d region=%d held=[%s] follower=%s", s.where, s.entered, s.hall,
    s.region, s.held, folStr(s.fol))
end

local function runContest(c, base)
  local tag = c.name
  F.L("== " .. tag .. " ==")
  client.loadstate(base); F.idle(10)
  autosaveDue(); autosaves = {}
  flag(FLAG_RECEIVED_POKEBLOCK_CASE)
  if not warp(CONTEST_LOBBY.g, CONTEST_LOBBY.m, 0, tag) then F.check(tag .. ": warped to the lobby", false, where()); return end
  F.idle(60)
  if not F.check(tag .. ": walked to the receptionist", F.route({ { 14, 5 }, { 14, 4 } }, tag), where()) then return end
  F.face("Up")
  local fol0 = follower()
  F.check(tag .. ": saved in front of the receptionist", saveNow() == "done")
  autosaveDue()
  F.face("Up")
  local s0 = csnap()
  F.L("  saved " .. cfmt(s0))
  F.press("A", 2)
  local mc, reset, sawHall, sawContest = 0, false, 0, 0
  local function doReset(what)
    F.L(string.format("  reset %s at %s cb2=%08X entered=%d hallState=%d party n=%d", what, where(), F.cb2(),
      flagGet(FLAG_ENTERED_CONTEST), var(VAR_CONTEST_HALL_STATE), F.r8(S.gPartiesCount)))
    softReset(tag); reset = true
  end
  for f = 1, 30000 do
    if F.reportCrash(tag .. f) then break end
    watchAutosave()
    if c.at == "round" and cb(S.CB2_ContestMain) then
      sawContest = sawContest + 1
      if sawContest == 900 then doReset("in the first round"); break end
      F.idle(1)
      if f % 25 == 0 then F.press("A", 2) end
    elseif c.at == "hall" and F.grp() == 25 and F.mapn() >= 35 and F.mapn() <= 39 and F.ow() then
      sawHall = sawHall + 1
      if sawHall == 90 then doReset("in the hall before the round"); break end
      F.idle(1)
    elseif liveMenu() == "multi" then
      F.idle(15); mc = mc + 1
      if c.at == "rank" and mc == 2 then doReset("with the rank menu up"); break end
      choose(mc == 1 and 0 or 0)
    elseif inPartyMenu() then
      if c.at == "party" then F.idle(60); doReset("in the contest party menu"); break end
      F.idle(40); F.press("A", 2); F.idle(40); F.press("A", 2); F.idle(60)
    elseif c.at == "registered" and var(VAR_CONTEST_HALL_STATE) == 1 and F.grp() == CONTEST_LOBBY.g then
      F.idle(30); doReset("after registering, walking to the hall"); break
    elseif liveMenu() == "yesno" then
      F.idle(15); F.press("A", 2); F.idle(30)
    else
      if f % 25 == 0 then F.press("A", 2) else F.idle(1) end
    end
  end
  local hall = autosavedOn(function(g, m) return g == 25 and m >= 35 and m <= 39 end)
  F.check(tag .. ": no autosave in the contest hall", hall == nil, tostring(hall))
  if not F.check(tag .. ": the reset hit its moment", reset) then return end
  if not continueFromTitle(tag) then return end
  local s = csnap()
  F.L("  continued " .. cfmt(s))
  F.check(tag .. ": resumed on the lobby save's tile", s.where == s0.where, s.where .. " vs " .. s0.where)
  F.check(tag .. ": the party and held items are the saved ones", s.party == s0.party, "held=[" .. s.held .. "]")
  F.check(tag .. ": the contest entry did not survive", s.entered == s0.entered and s.hall == 0,
    string.format("entered=%d hall=%d", s.entered, s.hall))
  F.check(tag .. ": still in Hoenn", s.region == HOENN, "region=" .. s.region)
  F.check(tag .. ": control returns", awaitControl(1200))
  local moved = F.step("Down"); F.idle(20); F.step("Down"); F.idle(60)
  local fol = follower()
  F.check(tag .. ": the lobby is walkable", moved, where())
  F.check(tag .. ": the follower walks behind the player", fol ~= nil and fol.visible and fol0 ~= nil and fol.gfx == fol0.gfx,
    folStr(fol) .. " vs " .. folStr(fol0))
end

-- ---------------------------------------------------------------- Bug-Catching Contest
-- Save in the National Park gate in front of the attendant, then soft reset at one moment between
-- the desk and the park and Continue. The contest's Start menu has no SAVE and the autosave is held
-- off in the contest, so Continue must give back exactly the gate save.
local GATE = { g = 83, m = 7 }
local PARK = { g = 83, m = 5 }
local JOHTO = 2
local FLAG_SYS_BUG_CONTEST_MODE = SYSTEM_FLAGS + 0x21
local VAR_BUG_CONTEST_STATE = 0xA080 + 0x0E
local ITEM_SAFARI_BALL = 23
local function contestState() return F.r16(F.sb3() + S.SaveBlock3.regionVars + (VAR_BUG_CONTEST_STATE - 0xA000) * 2) end
local function bsnap()
  return { where = where(), party = partyBytes(), n = F.r8(S.gPartiesCount), held = held(),
           mode = flagGet(FLAG_SYS_BUG_CONTEST_MODE), state = contestState(), balls = bagQty(ITEM_SAFARI_BALL),
           region = F.r8(F.sb2() + S.SaveBlock2.currentRegion), fol = follower() }
end
local function bfmt(s)
  return string.format("%s n=%d mode=%d state=%d balls=%d region=%d held=[%s] follower=%s", s.where, s.n, s.mode,
    s.state, s.balls, s.region, s.held, folStr(s.fol))
end

local function runBug(c, base)
  local tag = c.name
  F.L("== " .. tag .. " ==")
  client.loadstate(base); F.idle(10)
  autosaveDue(); autosaves = {}
  setRegion(JOHTO)
  if not warp(GATE.g, GATE.m, 0, tag) then F.check(tag .. ": warped to the gate", false, where()); return end
  setRegion(JOHTO)
  F.idle(60)
  if not F.check(tag .. ": walked to the attendant", F.leg(4, 2), where()) then return end
  F.face("Left")
  local fol0 = follower()
  F.check(tag .. ": saved in front of the attendant", saveNow() == "done")
  autosaveDue()
  F.face("Left")
  local s0 = bsnap()
  F.L("  saved " .. bfmt(s0))
  F.press("A", 2)
  local yesnos, reset, parkFrames = 0, false, 0
  local function doReset(what)
    local s = bsnap()
    F.L("  reset " .. what .. ": " .. bfmt(s))
    softReset(tag); reset = true
  end
  for f = 1, 6000 do
    if F.reportCrash(tag .. f) then break end
    watchAutosave()
    local m = liveMenu()
    if c.at == "park" and F.grp() == PARK.g and F.mapn() == PARK.m and F.ow() then
      -- Stand still past the autosave's settle time with control: the contest must hold it off.
      parkFrames = parkFrames + 1
      if parkFrames == 480 then
        doReset("in the park"); break
      end
      F.idle(1)
    elseif c.at == "parked" and F.grp() == GATE.g and F.r8(S.gPartiesCount) == 1 then
      doReset("with the team parked in the gate"); break
    elseif m == "yesno" then
      yesnos = yesnos + 1
      F.idle(15)
      if c.at == "yesno" .. yesnos then doReset("with Yes/No " .. yesnos .. " up"); break end
      F.press("A", 2); F.idle(30)
    else
      if f % 30 == 0 then F.press("A", 2) else F.idle(1) end
    end
  end
  local park = autosavedOn(function(g, m) return g == PARK.g and m == PARK.m end)
  F.check(tag .. ": no autosave in the park", park == nil, tostring(park))
  if not F.check(tag .. ": the reset hit its moment", reset) then return end
  if not continueFromTitle(tag) then return end
  local s = bsnap()
  F.L("  continued " .. bfmt(s))
  F.check(tag .. ": resumed on the gate save's tile", s.where == s0.where, s.where .. " vs " .. s0.where)
  F.check(tag .. ": the whole team came back", s.party == s0.party, string.format("n=%d held=[%s]", s.n, s.held))
  F.check(tag .. ": no contest is running", s.mode == 0 and s.state == 0, string.format("mode=%d state=%d", s.mode, s.state))
  F.check(tag .. ": no Park Balls in the bag", s.balls == s0.balls, s.balls .. " vs " .. s0.balls)
  F.check(tag .. ": still in Johto", s.region == JOHTO, "region=" .. s.region)
  F.check(tag .. ": control returns", awaitControl(1200))
  local moved = F.step("Down"); F.idle(20); F.step("Down"); F.idle(60)
  local fol = follower()
  F.check(tag .. ": the gate is walkable", moved, where())
  F.check(tag .. ": the follower walks behind the player", fol ~= nil and fol.visible and fol0 ~= nil and fol.gfx == fol0.gfx,
    folStr(fol) .. " vs " .. folStr(fol0))
end

local CASES = {
  { name = "bug_yesno1", bug = true, at = "yesno1" },
  { name = "bug_yesno2", bug = true, at = "yesno2" },
  { name = "bug_parked", bug = true, at = "parked" },
  { name = "bug_park", bug = true, at = "park" },
  { name = "contest_rank", contest = true, at = "rank" },
  { name = "contest_party", contest = true, at = "party" },
  { name = "contest_registered", contest = true, at = "registered" },
  { name = "contest_hall", contest = true, at = "hall" },
  { name = "contest_round", contest = true, at = "round" },
  { name = "verdanturf_rest", tent = "verdanturf", mode = "rest" },
  { name = "verdanturf_prompt", tent = "verdanturf", mode = "prompt" },
  { name = "verdanturf_corridor", tent = "verdanturf", mode = "corridor" },
  { name = "verdanturf_desk", tent = "verdanturf", mode = "desk" },
  { name = "fallarbor_rest", tent = "fallarbor", mode = "rest" },
  { name = "fallarbor_prompt", tent = "fallarbor", mode = "prompt" },
  { name = "slateport_rest", tent = "slateport", mode = "rest" },
  { name = "slateport_rental", tent = "slateport", mode = "rental" },
  { name = "slateport_prompt", tent = "slateport", mode = "prompt", more = true },
  { name = "slateport_corridor", tent = "slateport", mode = "corridor", more = true },
  { name = "slateport_desk", tent = "slateport", mode = "desk", more = true },
  { name = "fallarbor_corridor", tent = "fallarbor", mode = "corridor", more = true },
  { name = "fallarbor_desk", tent = "fallarbor", mode = "desk", more = true },
}

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.idle(40)
  createMon(6, 30, 472, { 53, 89, 0, 0 })   -- Charizard, Leftovers
  createMon(9, 30, 523, { 57, 58, 0, 0 })   -- Blastoise, Sitrus Berry
  createMon(3, 30, 462, { 202, 89, 0, 0 })  -- Venusaur, Quick Claw
  createMon(25, 30, 426, { 85, 0, 0, 0 })   -- Pikachu, Charcoal
  flag(SYSTEM_FLAGS)
  setRegion(HOENN)
  F.check("four Pokemon in the party", F.r8(S.gPartiesCount) == 4, "n=" .. F.r8(S.gPartiesCount))
  F.L("  held: " .. held())
  local base = F.out .. "TentContestMidSaves_base.ss"
  client.savestate(base)
  local baseFrame = emu.framecount()
  local total = baseFrame
  for _, c in ipairs(CASES) do
    if (c.more == true) == MORE and (not ONLY or c.name:find(ONLY, 1, true)) then
      local ok, err = pcall(c.bug and runBug or c.contest and runContest or runTent, c, base)
      if not ok then F.check(c.name .. ": ran without a Lua error", false, tostring(err)) end
      total = total + emu.framecount() - baseFrame
      F.L(string.format("  frames: case %d, total %d", emu.framecount() - baseFrame, total))
    end
  end
  F.check("no crash screen", not F.reportCrash("end"))
  F.finish()
end)

-- A Master Rank Lilycove contest in each category played through to the results, the ribbon and the
-- artist's painting offer, with a soft reset at every stage and a Continue each time.
--
-- One case per category: this file plays Cool, and ContestStageResets<Category>.lua sets PW_CSR_CASE
-- and runs it (each case fits the frame budget alone). Setup gives a Milotic with
-- maxed conditions and sheen and the Hyper ribbon of every category, as MasterRankMuseum does, and
-- leaves the museum curator upstairs so the artist can appear. The player saves in front of the
-- receptionist, then plays the contest with real input. At each stage (registered, in the hall,
-- each of the five appeal turns, the results screen, the ribbon given, the painting offer) the suite
-- takes a savestate, soft resets, Continues, compares the field with the lobby save (map, tile, party
-- bytes with the ribbons, money, the contest and painting flags and vars), needs control and a step,
-- then loads the savestate and carries on. After the painting is taken it saves, resets and
-- Continues: the Master ribbon, the painting flag and the artist ribbon must survive.
--
-- Two more cases play the Cool contest the same way. Held (ContestStageResetsHeld.lua) enters a Milotic
-- that already holds the Master Cool ribbon with every Poke Balls slot taken: the contest must give no
-- second ribbon, and the Luxury Ball that replaces it is held at the counter (a stage of its own). After
-- the save and reset the counter must still hold it while the pocket is full, then hand it over once a
-- slot is free, and that must survive a save and reset. Eggs (ContestStageResetsEggs.lua) carries five Eggs ahead of
-- the Milotic in slot 6: the suite first picks an Egg, which the receptionist refuses (a stage), then
-- the Milotic. The ribbon must land on slot 6 and the Eggs must not change.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/ContestStageResets.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "ContestStageResets"
local PICK = rawget(_G, "PW_CSR_CASE") or CASE
local F = require("lib").new(S, CASE)

local MON = S.Pokemon.size
local USM_ICO_SAVE = 7
local SENTINEL = 0xFFFF
local CONTEXT_RUNNING = 0
local LOBBY = { 13, 4 }
local FLAG_CURATOR = 0x307
local VAR_MUSEUM_2F = 0x4094
local FLAG_ENTERED_CONTEST = 0x155
local FLAG_SYS_RIBBON_GET = 0x948 + 0x3B
local FLAG_RECEIVED_POKEBLOCK_CASE = 0x5F
local PAINTING_FLAG = { [0] = 0xA0, 0xA1, 0xA2, 0xA3, 0xA4 }
local VARS = { 0x4086, 0x4088, 0x408A, 0x4099 } -- contest hall state, type, prize pickup, lobby state
local CATS = { [0] = "Cool", "Beauty", "Cute", "Smart", "Tough" }
local CAT = 0
for i = 0, 4 do if PICK:sub(-#CATS[i]) == CATS[i] then CAT = i end end
local MODE = PICK:match("Held$") and "held" or PICK:match("Eggs$") and "eggs" or "category"
local TAG = MODE == "held" and "Held" or MODE == "eggs" and "Eggs" or CATS[CAT]
local SLOT = MODE == "eggs" and 5 or 0 -- the contest Pokemon's party slot
local VAR_PRIZE_PICKUP = 0x408A
local POCKET_POKE_BALLS = 1
local ITEM_LUXURY_BALL = 14

local function sdigits(n) n = n - 1; return n // 100, (n // 10) % 10, n % 10 end
local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function warp(g, m, w, tag)
  local gh, gt, go = d(g); local mh, mt, mo = d(m); local wh, wt, wo = d(w)
  return F.warpTo(gh, gt, go, mh, mt, mo, wh, wt, wo, g, m, tag)
end
local function flag(n) local a = F.sb1() + S.SaveBlock1.flags + n // 8; F.w8(a, F.r8(a) | (1 << (n % 8))) end
local function flagGet(n) return (F.r8(F.sb1() + S.SaveBlock1.flags + n // 8) >> (n % 8)) & 1 end
local function varGet(id) return F.r16(F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2) end
local function varSet(id, v) F.w16(F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2, v) end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end

local function order(p) local o = {}; for i = 0, 3 do o[i] = F.r8(S.sSubstructOffsets + i * 24 + p % 24) * 3 end; return o end
local function decode(a)
  local key = F.r32(a) ~ F.r32(a + 4); local w = {}
  for i = 0, 11 do w[i] = F.r32(a + 32 + i * 4) ~ key end
  return w, order(F.r32(a))
end
local function encode(a, w)
  local key = F.r32(a) ~ F.r32(a + 4); local sum = 0
  for i = 0, 11 do local v = w[i] & 0xFFFFFFFF; sum = sum + (v & 0xFFFF) + (v >> 16); F.w32(a + 32 + i * 4, v ~ key) end
  F.w16(a + 28, sum & 0xFFFF)
end
-- Contest ribbons are 3 bits per category; the artist ribbon is bit 18 of the same word.
local function ribbons(a) local w, o = decode(a); return w[o[3] + 2] & 0x7FFF, (w[o[3] + 2] >> 18) & 1 end
local function rank(a, cat) return (ribbons(a) >> (cat * 3)) & 7 end
local function monAddr() return S.gParties + SLOT * MON end
local function makeEgg(a)
  local w, o = decode(a)
  w[o[3] + 1] = w[o[3] + 1] | (1 << 30)
  encode(a, w)
  F.w8(a + 19, F.r8(a + 19) | 4)
end

local function key() return F.r16(F.sb2() + S.SaveBlock2.encryptionKey) end
local function ballSlot(i) return F.r32(S.gBagPockets + POCKET_POKE_BALLS * S.BagPocket.stride) + i * 4 end
local function setBall(i, id, qty) F.w16(ballSlot(i), id); F.w16(ballSlot(i) + 2, id == 0 and 0 or (qty ~ key())) end
local function luxuryBalls()
  local n = 0
  for i = 0, F.pocketCap(POCKET_POKE_BALLS) - 1 do
    if F.r16(ballSlot(i)) == ITEM_LUXURY_BALL then n = n + (F.r16(ballSlot(i) + 2) ~ key()) end
  end
  return n
end

local function hashRange(base, len)
  local h = len
  for i = 0, len - 4, 4 do h = (h * 31 + F.r32(base + i)) & 0xFFFFFFFF end
  return h
end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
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
local function liveTask(fn)
  for i = 0, S.Task.count - 1 do
    local t = S.gTasks + i * S.Task.stride
    if F.r8(t + S.Task.isActive) ~= 0 and (F.r32(t + S.Task.func) & ~1) == (fn & ~1) then return true end
  end
  return false
end

local function snapshot()
  local fl, vs = {}, {}
  for _, f in ipairs({ FLAG_ENTERED_CONTEST, FLAG_SYS_RIBBON_GET, PAINTING_FLAG[CAT] }) do fl[#fl + 1] = tostring(flagGet(f)) end
  for _, v in ipairs(VARS) do vs[#vs + 1] = tostring(varGet(v)) end
  local rib, artist = ribbons(monAddr())
  return { where = where(), party = hashRange(S.gParties, F.r8(S.gPartiesCount) * MON), n = F.r8(S.gPartiesCount),
           rib = string.format("%04X/%d", rib, artist), money = F.money(), flags = table.concat(fl), vars = table.concat(vs, ","),
           lux = luxuryBalls() }
end
local function fmt(s)
  return string.format("%s party=%08X n=%d ribbons=%s money=%d flags=%s vars=%s luxury=%d", s.where, s.party, s.n, s.rib,
    s.money, s.flags, s.vars, s.lux)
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
  for i = 1, 600 do
    joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance()
    if i >= 10 and F.cb2() ~= before then break end
  end
  joypad.set({})
end

local function compare(tag, a, b)
  F.check(tag .. ": same map and tile", a.where == b.where, a.where .. " vs " .. b.where)
  F.check(tag .. ": same party and ribbons", a.party == b.party and a.n == b.n, a.rib .. " vs " .. b.rib)
  F.check(tag .. ": same money", a.money == b.money, a.money .. " vs " .. b.money)
  F.check(tag .. ": same contest flags and vars", a.flags == b.flags and a.vars == b.vars,
    a.flags .. " " .. a.vars .. " vs " .. b.flags .. " " .. b.vars)
  F.check(tag .. ": same Luxury Balls", a.lux == b.lux, a.lux .. " vs " .. b.lux)
end
local function continueAndCheck(tag, saved)
  F.idle(60)
  local booted = F.boot(nil, true)
  F.check(tag .. ": Continue reaches the field", booted)
  if not booted then return false end
  F.idle(40)
  local after = snapshot()
  F.L("  saved " .. fmt(saved))
  F.L("  after " .. fmt(after))
  compare(tag, after, saved)
  local ctl = awaitControl(2400)
  F.check(tag .. ": control returns", ctl, string.format("lock=%d status=%d cb2=%08X",
    F.r8(S.sLockFieldControls), F.r8(S.sGlobalScriptContextStatus), F.cb2()))
  F.shot(tag .. "_continued")
  local moved = false
  for _, dir in ipairs({ "Down", "Left", "Right", "Up" }) do
    if F.step(dir) then moved = true; break end
  end
  F.check(tag .. ": the field is walkable", moved, where())
  return true
end

-- Reset at a stage from a savestate, check the Continue, then rewind to the stage.
local STAGE_SS = F.out .. CASE .. "_stage.ss"
local stagesSeen, stageCount = {}, 0
local function stage(name, saved)
  if stagesSeen[name] then return end
  stagesSeen[name] = true
  stageCount = stageCount + 1
  F.L(string.format("  stage %s at %s cb2=%08X frame=%d", name, where(), F.cb2(), emu.framecount()))
  client.savestate(STAGE_SS)
  softReset(name)
  continueAndCheck(TAG .. " reset at " .. name, saved)
  client.loadstate(STAGE_SS)
  F.idle(2)
end

local function choose(want)
  for _ = 1, 8 do
    local c = F.mcur()
    if c == want then F.press("A", 2); F.idle(30); return true end
    F.press(c > want and "Up" or "Down", 2); F.idle(12)
  end
  return false
end

-- One contest from the receptionist to the field. Returns the stages it met.
local function contest(saved, hooks)
  F.press("A", 2); F.idle(30)
  local wants = { 0, 3, CAT }
  local mc, turns, sawContest, sawResults, inParty, inHall = 0, 0, false, false, false, false
  local visits, chosen = 0, {}
  local rib0 = rank(monAddr(), CAT)
  local done = false
  for f = 1, 60000 do
    if f % 30 == 0 and F.reportCrash(TAG .. "_contest") then break end
    local cb = F.cb2()
    if cb == (S.CB2_ContestMain & ~1) then sawContest = true end
    if sawContest and turns >= 5 and not sawResults and cb ~= (S.CB2_ContestMain & ~1) and not F.ow() then
      sawResults = true
      F.idle(120)
      if hooks then stage("the results", saved) end
    end
    if inParty and cb == (S.CB2_Overworld & ~1) then
      inParty = false
      chosen[#chosen + 1] = F.r16(S.gSpecialVar_0x8004)
      F.idle(30)
      if hooks and F.grp() == LOBBY[1] then
        stage((MODE == "eggs" and visits == 1) and "the Egg refusal" or "registration", saved)
      end
    end
    if not inHall and F.ow() and F.grp() == 25 and F.mapn() >= 35 and F.mapn() <= 39 then
      inHall = true
      F.idle(60)
      if hooks then stage("the hall", saved) end
    end
    if hooks and sawResults and rank(monAddr(), CAT) ~= rib0 then stage("the ribbon", saved) end
    if hooks and sawResults and varGet(VAR_PRIZE_PICKUP) == 4 then stage("the prize held at the counter", saved) end
    if liveTask(S.Task_HandleMoveSelectInput) then
      turns = turns + 1
      F.idle(10)
      if hooks then stage("appeal turn " .. turns, saved) end
      for _ = 1, (turns - 1) % 4 do F.press("Down", 2); F.idle(8) end
      F.press("A", 2); F.idle(60)
    elseif liveTask(S.Task_HandleMultichoiceInput) then
      F.idle(15); mc = mc + 1
      choose(wants[mc] or 0)
    elseif liveTask(S.Task_HandleYesNoInput) then
      F.idle(15)
      if hooks and F.grp() == LOBBY[1] and sawContest then stage("the painting offer", saved) end
      F.shot(TAG .. "_yesno"); F.press("A", 2); F.idle(30)
    elseif cb == (S.CB2_UpdatePartyMenu & ~1) then
      inParty = true
      visits = visits + 1
      local want = (MODE == "eggs" and visits == 1) and 0 or SLOT
      F.idle(40)
      for _ = 1, 12 do
        if F.rs8(S.gPartyMenu + 9) == want then break end
        F.press("Down", 2); F.idle(10)
      end
      F.shot(TAG .. "_party" .. visits); F.press("A", 2); F.idle(40); F.press("A", 2); F.idle(60)
    else
      if sawContest and F.grp() == LOBBY[1] and F.mapn() == LOBBY[2] and hasControl() then
        F.idle(120)
        if hasControl() and not liveTask(S.Task_HandleYesNoInput) then done = true; break end
      end
      if f % 25 == 0 and not liveTask(S.Task_HandleMoveSelectInput) then F.press("A", 2) else F.idle(1) end
    end
  end
  F.shot(TAG .. "_end")
  return done, turns, chosen
end

-- Talk to the receptionist with a prize waiting and read the messages through to control.
local function talkForPrize(tag)
  F.face("Up"); F.press("A", 2)
  local calm = 0
  for i = 1, 2400 do
    if hasControl() then calm = calm + 1 else calm = 0 end
    if calm >= 40 and i > 90 then break end
    if calm == 0 and i % 20 == 0 then F.press("A", 2) else F.idle(1) end
  end
  F.shot(tag)
end

F.run(function()
  F.L("case " .. CASE .. " category " .. TAG)
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  F.w16(F.sb2() + S.SaveBlock2.optionsU16, (F.r16(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | 3)
  for off = 0, 6 * MON - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
  F.dbg(); F.idle(30); F.bOut(4)
  F.dbg(); F.sel(3); F.sel(1); F.idle(20); F.spin(sdigits(350)); F.idle(20); F.spin(0, 5, 0); F.idle(60); F.bOut(4)
  F.check("one Pokemon", F.r8(S.gPartiesCount) == 1)
  local w, o = decode(S.gParties)
  w[o[2] + 1] = (w[o[2] + 1] & 0xFFFF) | 0xFFFF0000
  w[o[2] + 2] = 0xFFFFFFFF
  w[o[3] + 2] = (w[o[3] + 2] & ~0x7FFF) | 0x36DB -- Hyper (3) in all five categories
  if MODE == "held" then w[o[3] + 2] = (w[o[3] + 2] & ~7) | 4 end -- and already Master in Cool
  if CAT == 4 then
    -- Milotic's own moves win Tough but never reach the painting's 800 points in six tries, so it
    -- appeals with four highly appealing Tough moves: Iron Head, High Horsepower, Tackle, Pound.
    w[o[1]] = 442 | (630 << 16)
    w[o[1] + 1] = 33 | (1 << 16)
    w[o[1] + 2] = 0x0A0A0A0A
  end
  encode(S.gParties, w)
  if MODE == "eggs" then
    for i = 1, 5 do for off = 0, MON - 4, 4 do F.w32(S.gParties + i * MON + off, F.r32(S.gParties + off)) end end
    for i = 0, 4 do makeEgg(S.gParties + i * MON) end
    F.w8(S.gPartiesCount, 6)
  end
  if MODE == "held" then
    local id = 1
    for i = 0, F.pocketCap(POCKET_POKE_BALLS) - 1 do
      if id == ITEM_LUXURY_BALL then id = id + 1 end
      setBall(i, id, 5); id = id + 1
    end
  end
  local eggs = hashRange(S.gParties, 5 * MON)
  local rib0 = ribbons(monAddr())
  flag(FLAG_CURATOR); flag(FLAG_RECEIVED_POKEBLOCK_CASE)
  varSet(VAR_MUSEUM_2F, 1)

  if not warp(LOBBY[1], LOBBY[2], 0, "lobby") then F.check("warped to the lobby", false); F.finish(); return end
  awaitControl(600)
  if not F.check("walked to the receptionist", F.route({ { 14, 5 }, { 14, 4 } }, "desk"), where()) then F.finish(); return end
  F.face("Up")
  F.check("saved in front of the receptionist", saveNow() == "done")
  F.face("Up")
  local saved = snapshot()
  F.L("  lobby save " .. fmt(saved))

  local won = false
  for try = 1, 6 do
    local done, turns, picks = contest(saved, true)
    -- Every attempt starts over at the desk, including the Egg refusal.
    if MODE == "eggs" then
      F.check("Eggs: an Egg was picked first, then slot 6 on try " .. try,
        #picks == 2 and picks[1] == 0 and picks[2] == 5, table.concat(picks, ","))
    end
    F.L(string.format("  try %d: done=%s turns=%d ribbon=%d painting=%d at %s frame=%d", try, tostring(done), turns,
      rank(monAddr(), CAT), flagGet(PAINTING_FLAG[CAT]), where(), emu.framecount()))
    if not done then break end
    if flagGet(PAINTING_FLAG[CAT]) == 1 then won = true; break end
    F.route({ { 14, 5 }, { 14, 4 } }, "desk_again"); F.face("Up")
  end
  F.check(TAG .. ": every stage was reset once", stageCount == (MODE == "eggs" and 11 or 10), "stages=" .. stageCount)
  F.check(TAG .. ": won with the Master ribbon and the painting", won and rank(monAddr(), CAT) == 4,
    string.format("ribbon=%d painting=%d", rank(monAddr(), CAT), flagGet(PAINTING_FLAG[CAT])))
  local rib1, artist = ribbons(monAddr())
  F.check(TAG .. ": the artist ribbon was given", artist == 1)
  if MODE == "held" then
    F.check("Held: no second Cool ribbon and no other ribbon", rib1 == rib0, string.format("%04X vs %04X", rib1, rib0))
    F.check("Held: the Luxury Ball waits at the counter", varGet(VAR_PRIZE_PICKUP) == 4 and luxuryBalls() == 0,
      string.format("pickup=%d luxury=%d", varGet(VAR_PRIZE_PICKUP), luxuryBalls()))
  elseif MODE == "eggs" then
    F.check("Eggs: the five Eggs did not change", hashRange(S.gParties, 5 * MON) == eggs)
    F.check("Eggs: the ribbon went to slot 6", rib1 == ((rib0 & ~7) | 4), string.format("%04X vs %04X", rib1, rib0))
  end
  F.check(TAG .. ": saved after the painting", saveNow() == "done")
  local after = snapshot()
  softReset("after_painting")
  continueAndCheck(TAG .. " after the painting", after)
  if MODE == "held" then
    F.route({ { 14, 5 }, { 14, 4 } }, "desk_prize")
    talkForPrize("prize_full_pocket")
    F.check("Held: a full pocket keeps the prize at the counter", varGet(VAR_PRIZE_PICKUP) == 4 and luxuryBalls() == 0,
      string.format("pickup=%d luxury=%d", varGet(VAR_PRIZE_PICKUP), luxuryBalls()))
    setBall(F.pocketCap(POCKET_POKE_BALLS) - 1, 0, 0)
    talkForPrize("prize_taken")
    F.check("Held: with a free slot the counter hands over one Luxury Ball", varGet(VAR_PRIZE_PICKUP) == 0 and luxuryBalls() == 1,
      string.format("pickup=%d luxury=%d", varGet(VAR_PRIZE_PICKUP), luxuryBalls()))
    F.check("Held: saved after the prize", saveNow() == "done")
    local got = snapshot()
    softReset("after_prize")
    continueAndCheck("Held after the prize", got)
  end
  F.check("no crash screen at the end", not F.reportCrash("end"))
  F.L("  frames: " .. emu.framecount())
  F.finish()
end)

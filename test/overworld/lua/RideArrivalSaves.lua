-- Rides with a follower out and a full party whose last slot is an Egg: a soft reset inside the
-- ride, then a save on the tile the ride leaves the player on, before the first step, then Continue.
--
-- The Seagallop (Vermilion to One Island and back), the Magnet Train to the hub, the S.S. Aqua to
-- Olivine and the S.S. Tidal to Lilycove each save in front of the clerk and soft reset at seeded
-- moments while buttons are mashed through the ride; Continue must load the clerk save (map, tile,
-- party, money, region, whiteout point), give control back and leave the field walkable. The ride
-- then runs for real and saves on the arrival tile. Mr. Briney's boat, the cable car and the S.S.
-- Anne's departure scene add their arrival saves; aboard the S.S. Tidal a Repel wears off, the
-- game is saved mid-cruise and an Egg hatches. A last pass mashes every button through the train,
-- Seagallop, S.S. Aqua and Briney rides and needs each to arrive with the same party and money.
--
-- RideArrivalSavesPowerCut.lua sets PW_RAS_POWER and runs this file: it cuts the power (a core reset, no
-- soft-reset chord) at each of those moments instead, with the autosave made due before every
-- boarding, and adds power cuts inside the cable car and the S.S. Anne's departure scene. It skips
-- the mashed pass.
--
-- PW_RAS_ONLY=<text> runs matching cases, PW_RAS_SEED=<n> reseeds the mashing.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/RideArrivalSaves.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "RideArrivalSaves"
local F = require("lib").new(S, CASE)
local POWER = rawget(_G, "PW_RAS_POWER") == true

local HUB_GROUP = 100
local USM_ICO_SAVE = 7
local SENTINEL = 0xFFFF
local CONTEXT_RUNNING = 0
local SYSTEM_FLAGS = 0x948
local REGION_VARS_START = 0xA000
local ITEM_PASS = 883
local OBJ_EVENT_ID_FOLLOWER = 0xFE

local VAR_MAP_SCENE_VERMILION_CITY = 0xA057
local VAR_MAP_SCENE_ONE_ISLAND_PC = 0xA04F
local VAR_MAP_SCENE_CINNABAR_ISLAND = 0xA04A

local ONLY = os.getenv("PW_RAS_ONLY")
local SEED = tonumber(os.getenv("PW_RAS_SEED") or "") or 1919
local TEXT = tonumber(os.getenv("PW_RAS_TEXT") or "") or 2

local rngState = SEED
local function rnd(n)
  rngState = (rngState * 1103515245 + 12345) & 0x7FFFFFFF
  return (rngState >> 8) % n
end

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
  for k = 1, 4 do le16(b, moves and moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function addItem(id, qty) runScript({ 0x44, id & 0xFF, id >> 8, qty & 0xFF, qty >> 8, 0x02 }) end
local function flag(n) local a = F.sb1() + S.SaveBlock1.flags + n // 8; F.w8(a, F.r8(a) | (1 << (n % 8))) end
local function regionVarSet(id, v) F.w16(F.sb3() + S.SaveBlock3.regionVars + (id - REGION_VARS_START) * 2, v) end
local function regionVar(id) return F.r16(F.sb3() + S.SaveBlock3.regionVars + (id - REGION_VARS_START) * 2) end
local function setRegion(r) F.w32(S.gCurrentRegion, r); F.w8(F.sb2() + S.SaveBlock2.currentRegion, r) end
local function persona()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | TEXT)
end


local function varAddr(id) return F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2 end
local function var(id) return F.r16(varAddr(id)) end
local function setVarRam(id, v) F.w16(varAddr(id), v) end
local function flagGet(n) return (F.r8(F.sb1() + S.SaveBlock1.flags + n // 8) >> (n % 8)) & 1 end
local function flagClear(n) local a = F.sb1() + S.SaveBlock1.flags + n // 8; F.w8(a, F.r8(a) & ~(1 << (n % 8))) end
local function giveEgg(species) local b = { 0x7A }; le16(b, species); b[#b + 1] = 0x02; runScript(b) end

-- Party data, decrypted enough to read the Egg bit and set the hatch counter.
local MON = S.Pokemon.size
local function slotAddr(i) return S.gParties + i * MON end
local function order(p)
  local o = {}
  for i = 0, 3 do o[i] = F.r8(S.sSubstructOffsets + i * 24 + p % 24) * 3 end
  return o
end
local function words(a)
  local key = F.r32(a) ~ F.r32(a + 4)
  local w = {}
  for i = 0, 11 do w[i] = F.r32(a + 32 + i * 4) ~ key end
  return w, order(F.r32(a))
end
local function writeWord(a, idx, v)
  local key = F.r32(a) ~ F.r32(a + 4)
  local old = F.r32(a + 32 + idx * 4) ~ key
  F.w32(a + 32 + idx * 4, v ~ key)
  local dd = (v & 0xFFFF) + (v >> 16) - (old & 0xFFFF) - (old >> 16)
  F.w16(a + 28, (F.r16(a + 28) + dd) & 0xFFFF)
end
local function isEgg(i) return (F.r8(slotAddr(i) + 19) & 0x04) ~= 0 end
local function setCycles(i, v)
  local a = slotAddr(i)
  local w, o = words(a)
  writeWord(a, o[0] + 2, (w[o[0] + 2] & ~0xFF00) | ((v & 0xFF) << 8))
end
local STEP_COUNTER = 2 * 140 + 4
local function armCycle() F.w32(F.sb1() + S.SaveBlock1.daycare + STEP_COUNTER, 255) end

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
  local o = objByLocal(OBJ_EVENT_ID_FOLLOWER)
  if not o then return "none" end
  local inv = (F.r8(o + 1) >> 5) & 1
  return string.format("%s@(%d,%d)", inv == 1 and "hidden" or "shown", F.rs16(o + 0x10) - 7, F.rs16(o + 0x12) - 7)
end

local function partyHash()
  local n = F.r8(S.gPartiesCount)
  local h = n
  for i = 0, n * S.Pokemon.size - 1, 4 do h = (h * 31 + F.r32(S.gParties + i)) & 0xFFFFFFFF end
  return h
end
local function partyWho()
  local n = F.r8(S.gPartiesCount)
  local h = n
  for i = 0, n - 1 do
    local m = S.gParties + i * S.Pokemon.size
    h = (h * 31 + F.r32(m)) & 0xFFFFFFFF
    h = (h * 31 + F.r32(m + 4)) & 0xFFFFFFFF
  end
  return h
end
local function heal()
  local a = F.sb1() + S.SaveBlock1.lastHealLocation
  return string.format("%d/%d(%d,%d)", F.r8(a), F.r8(a + 1), F.rs16(a + 4), F.rs16(a + 6))
end
local function facing()
  local o = S.gObjectEvents + F.r8(S.gPlayerAvatar + 5) * S.ObjectEvent.stride
  return F.r8(o + 0x18) & 0xF
end
local function snapshot()
  local x, y = F.pos()
  return { grp = F.grp(), map = F.mapn(), x = x, y = y, party = partyHash(), who = partyWho(), n = F.r8(S.gPartiesCount),
           money = F.money(), heal = heal(), region = F.r8(F.sb2() + S.SaveBlock2.currentRegion),
           follower = follower(), face = facing() }
end
local function fmt(s)
  return string.format("%d/%d (%d,%d) face=%d party=%08X n=%d money=%d region=%d heal=%s follower=%s",
    s.grp, s.map, s.x, s.y, s.face, s.party, s.n, s.money, s.region, s.heal, s.follower)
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
local function softReset()
  local before = F.cb2()
  for held = 1, 600 do
    joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance()
    if held >= 10 and F.cb2() ~= before then break end
  end
  joypad.set({})
end

-- The autosave made due (as after ten minutes of play), so a ride that let it write would show.
local AUTOSAVE_INTERVAL, AUTOSAVE_BIT = 60 * 600, 13
local stamp = 0
local function autosaveDue()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, F.r16(a) | (1 << AUTOSAVE_BIT))
  stamp = (F.r32(S.gMain + 0x20) - AUTOSAVE_INTERVAL - 10) & 0xFFFFFFFF
  F.w32(S.sLastAutosaveFrame, stamp)
end
-- A reset inside a ride: the soft-reset chord, or in the PowerCut row a core reset.
local function cut(tag)
  if POWER then
    local wrote = F.r32(S.sLastAutosaveFrame) ~= stamp
    F.L(string.format("  %s: power cut, autosave written since boarding: %s", tag, tostring(wrote)))
    F.check(tag .. ": no autosave inside the ride", not wrote, string.format("at %d/%d", F.grp(), F.mapn()))
    client.reboot_core()
  else
    softReset()
  end
end
local function boardDue() if POWER then autosaveDue() end end

local MASH = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }
-- In the PowerCut row `dest` ends the mashing early when the ride's destination map loads, so the cut
-- still comes inside the ride, before the arrival hands back control and the autosave may run.
local function mashFrames(n, tag, dest)
  local f = 0
  while f < n do
    if POWER and dest and F.grp() == dest.g and F.mapn() == dest.m then
      joypad.set({})
      F.L(string.format("  %s: the destination map loaded %d frames in", tag, f))
      return true
    end
    local hold = 2 + rnd(4)
    local btn = MASH[rnd(#MASH) + 1]
    for _ = 1, hold do joypad.set({ [btn] = true }); emu.frameadvance() end
    local gap = rnd(4)
    for _ = 1, gap do joypad.set({}); emu.frameadvance() end
    f = f + hold + gap
    if f % 64 < 6 and F.reportCrash(tag) then joypad.set({}); return false end
  end
  joypad.set({})
  return true
end
local function waitFrames(n, tag)
  for i = 1, n do
    if i % 60 == 0 and F.reportCrash(tag) then return false end
    emu.frameadvance()
  end
  return true
end

-- Continue the file and compare with `before`. Returns the snapshot after.
local function continueAndCheck(tag, before, first)
  F.idle(60)
  local booted = F.boot(nil, true)
  F.check(tag .. ": Continue reaches the field", booted)
  if not booted then return nil end
  F.idle(40)
  if F.reportCrash(tag) then F.check(tag .. ": no crash screen", false); return nil end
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
  F.L("  follower after Continue: " .. follower() .. string.format(" face=%d", facing()))
  F.shot(tag .. "_continued")
  local moved = false
  for _, dir in ipairs({ first or "Down", "Up", "Left", "Right", "Down" }) do
    if F.step(dir) then moved = true; break end
  end
  F.check(tag .. ": the field is walkable", moved, fmt(snapshot()))
  F.L("  follower after a step: " .. follower())
  return after
end

local function recover()
  for _ = 1, 20 do
    if hasControl() and (F.step("Down") or F.step("Up") or F.step("Left") or F.step("Right")) then return true end
    for _ = 1, 4 do F.press("B", 2); F.idle(20) end
  end
  return hasControl()
end

local function case(tag, body)
  if ONLY and not tag:find(ONLY, 1, true) then return end
  F.L("== " .. tag .. " ==")
  local start = emu.framecount()
  local ok, err = pcall(body)
  if not ok then F.check(tag .. ": ran without a Lua error", false, tostring(err)) end
  if not recover() then F.L("  " .. tag .. ": the field was not free after the case") end
  F.L(string.format("  frames: case %d, total %d", emu.framecount() - start, emu.framecount()))
end

-- Wait for a Yes/No or multichoice to be live, paging text slowly. Returns true when it is.
local function awaitTask(fn, budget)
  for i = 1, budget or 900 do
    if F.taskLive(fn) then F.idle(10); return true end
    if i % 30 == 0 then F.press("A", 2) else F.idle(1) end
  end
  return false
end
-- Ride until the player is on `g/m` with control. Returns frames spent or nil.
local function rideTo(g, m, budget, tag)
  for i = 1, budget do
    if i % 30 == 0 and F.reportCrash(tag) then return nil end
    if F.grp() == g and F.mapn() == m and i > 30 and hasControl() then
      local calm = 0
      for _ = 1, 30 do calm = hasControl() and calm + 1 or 0; F.idle(1) end
      if calm >= 20 then return i end
    end
    if i % 40 == 0 then F.press("A", 2) else F.idle(1) end
  end
  return nil
end

-- Save on the arrival tile before the first step, soft reset, Continue.
local function arrivalSave(tag, first)
  local before = snapshot()
  F.L("  arrived " .. fmt(before))
  F.shot(tag .. "_arrived")
  F.check(tag .. ": saved on the arrival tile", saveNow() == "done")
  local saved = snapshot()
  F.check(tag .. ": the save did not move the player", saved.x == before.x and saved.y == before.y, fmt(saved))
  softReset()
  return continueAndCheck(tag .. " arrival", saved, first)
end

-- ---------------------------------------------------------------- Seagallop
local VERMILION = { g = 37, m = 5 }
local ONE_HARBOR = { g = 64, m = 1 }
local function boardSeagallopAtVermilion(tag)
  if not F.leg(24, 32) then F.L(string.format("  %s: walk to the sailor stopped at (%d,%d)", tag, F.pos())); return false end
  F.face("Down")
  F.press("A", 2)
  if not awaitTask(S.Task_HandleYesNoInput, 600) then F.shot(tag .. "_no_yesno"); return false end
  F.press("B", 2) -- NO to the hub ferry
  if not awaitTask(S.Task_HandleMultichoiceInput, 600) then F.shot(tag .. "_no_menu"); return false end
  F.press("A", 2) -- ONE ISLAND is the first row
  return true
end

local function seagallopCase()
  regionVarSet(VAR_MAP_SCENE_VERMILION_CITY, 3)
  regionVarSet(VAR_MAP_SCENE_ONE_ISLAND_PC, 1)
  regionVarSet(VAR_MAP_SCENE_CINNABAR_ISLAND, 4)
  regionVarSet(0xA000 + 0x4E, 2) -- VAR_MAP_SCENE_ONE_ISLAND_HARBOR: past the first landing
  if not warp(VERMILION.g, VERMILION.m, 10, "vermilion") then F.check("warp to Vermilion", false); return end
  setRegion(1); persona()
  F.idle(60); awaitControl(900)
  F.leg(23, 32)
  if not F.leg(24, 32) then F.check("walk to the ferry sailor", false); return end
  F.face("Down")
  for k, at in ipairs({ 40, 160, 320, 520 }) do
    local tag = "seagallop reset " .. k
    F.check(tag .. ": saved by the sailor", saveNow() == "done")
    local before = snapshot()
    boardDue()
    if not boardSeagallopAtVermilion(tag) then F.check(tag .. ": the ferry started", false); return end
    if not mashFrames(at, tag, ONE_HARBOR) then F.check(tag .. ": no crash while mashing", false); return end
    F.L(string.format("  %s: reset %d frames in, cb2=%08X at %d/%d", tag, at, F.cb2(), F.grp(), F.mapn()))
    F.shot(tag .. "_before_reset")
    cut(tag)
    if not continueAndCheck(tag, before, "Up") then return end
    if not F.leg(24, 32) then F.check(tag .. ": back to the sailor", false); return end
    F.face("Down")
  end
  -- The real crossing, then a save on the One Island landing.
  if not boardSeagallopAtVermilion("seagallop out") then F.check("seagallop out: boards", false); return end
  local took = rideTo(ONE_HARBOR.g, ONE_HARBOR.m, 4000, "seagallop out")
  F.check("seagallop out: lands at One Island harbor", took ~= nil, fmt(snapshot()))
  if not took then return end
  local a = arrivalSave("seagallop one island", "Up")
  if not a then return end
  -- Back to the landing tile and sail home.
  if not F.leg(8, 5) then F.check("seagallop back: walk to the sailor", false); return end
  F.face("Down")
  F.press("A", 2)
  if not F.check("seagallop back: destination menu", awaitTask(S.Task_HandleMultichoiceInput, 600)) then return end
  F.press("A", 2) -- VERMILION is the first row once Cinnabar's scene is 4
  took = rideTo(VERMILION.g, VERMILION.m, 4000, "seagallop back")
  F.check("seagallop back: lands at Vermilion", took ~= nil, fmt(snapshot()))
  if not took then return end
  arrivalSave("seagallop vermilion", "Up")
end

-- ---------------------------------------------------------------- Magnet Train
local TRAIN = { g = 84, m = 23 }
local function boardTrain(tag)
  if not F.leg(16, 21) then F.L(string.format("  %s: walk to the attendant stopped at (%d,%d)", tag, F.pos())); return false end
  F.face("Up")
  F.press("A", 2)
  if not awaitTask(S.Task_HandleYesNoInput, 900) then F.shot(tag .. "_no_yesno"); return false end
  F.press("A", 2)
  return true
end
local function trainCase()
  addItem(ITEM_PASS, 1)
  if not warp(TRAIN.g, TRAIN.m, 0, "train") then F.check("warp to the train station", false); return end
  setRegion(2); persona()
  F.idle(60); awaitControl(900)
  if not F.leg(16, 21) then F.check("walk to the attendant", false); return end
  F.face("Up")
  for k, at in ipairs({ 60, 260, 480, 700, 900, 1100, 1300 }) do
    local tag = "train reset " .. k
    F.check(tag .. ": saved by the attendant", saveNow() == "done")
    local before = snapshot()
    boardDue()
    if not boardTrain(tag) then F.check(tag .. ": the train started", false); return end
    if not mashFrames(at, tag, { g = HUB_GROUP, m = 0 }) then F.check(tag .. ": no crash while mashing", false); return end
    F.L(string.format("  %s: reset %d frames in, cb2=%08X at %d/%d", tag, at, F.cb2(), F.grp(), F.mapn()))
    F.shot(tag .. "_before_reset")
    cut(tag)
    if not continueAndCheck(tag, before, "Down") then return end
    if not F.leg(16, 21) then F.check(tag .. ": back to the attendant", false); return end
    F.face("Up")
  end
  if not boardTrain("train ride") then F.check("train ride: boards", false); return end
  local took = rideTo(HUB_GROUP, 0, 4000, "train ride")
  F.check("train ride: reaches the hub", took ~= nil, fmt(snapshot()))
  if not took then return end
  arrivalSave("train hub", "Down")
end


-- ---------------------------------------------------------------- S.S. Tidal
local FLAG_HOENN_CHAMPION, FLAG_MET_TEAM_AQUA_HARBOR = 0xA4A, 0x61
local FLAG_HIDE_SLATEPORT_CITY_HARBOR_PATRONS, FLAG_HIDE_SLATEPORT_CITY_HARBOR_SS_TIDAL = 0x389, 0x35C
local FLAG_SYS_CRUISE_MODE = SYSTEM_FLAGS + 0x2D
local VAR_SS_TIDAL_SCOTT_STATE, VAR_SS_TIDAL_STATE, VAR_CRUISE_STEP_COUNT = 0x40D4, 0x40B4, 0x404A
local VAR_REPEL_STEP_COUNT = 0x4021
local ITEM_SS_TICKET = 727
local SLATEPORT_HARBOR = { g = 9, m = 9 }
local CORRIDOR = { g = 25, m = 41 }
local LILYCOVE_HARBOR = { g = 13, m = 10 }

local function cruise()
  return string.format("state=%d cruise=%d steps=%d repel=%d", var(VAR_SS_TIDAL_STATE), flagGet(FLAG_SYS_CRUISE_MODE),
    var(VAR_CRUISE_STEP_COUNT), var(VAR_REPEL_STEP_COUNT))
end

local function boardTidalAtSlateport(tag)
  if not F.leg(8, 11) then F.L(string.format("  %s: walk to the attendant stopped at (%d,%d)", tag, F.pos())); return false end
  F.face("Up")
  F.press("A", 2)
  if not awaitTask(S.Task_HandleYesNoInput, 600) then F.shot(tag .. "_no_hub_yesno"); return false end
  F.press("B", 2) -- not the hub shuttle
  if not awaitTask(S.Task_HandleMultichoiceInput, 900) then F.shot(tag .. "_no_menu"); return false end
  for _ = 1, 4 do F.press("Up", 2); F.idle(8) end
  F.L(string.format("  %s: destination cursor %d", tag, F.mcur()))
  F.press("A", 2) -- LILYCOVE
  if not awaitTask(S.Task_HandleYesNoInput, 600) then F.shot(tag .. "_no_confirm"); return false end
  F.press("A", 2)
  return true
end

-- Walk back and forth along the corridor's bottom row until `n` steps land or a script takes over.
local function walkCorridor(n, tag)
  local done = 0
  local dir = "Right"
  while done < n do
    if not hasControl() then return done, "script" end
    local x = F.pos()
    if x >= 16 then dir = "Left" elseif x <= 2 then dir = "Right" end
    if F.step(dir) then done = done + 1 else
      dir = dir == "Right" and "Left" or "Right"
      if not F.step(dir) then return done, "blocked" end
      done = done + 1
    end
    if F.reportCrash(tag) then return done, "crash" end
  end
  return done, "ok"
end

local function tidalCase()
  flag(FLAG_HOENN_CHAMPION); flag(FLAG_MET_TEAM_AQUA_HARBOR)
  flagClear(FLAG_HIDE_SLATEPORT_CITY_HARBOR_PATRONS); flagClear(FLAG_HIDE_SLATEPORT_CITY_HARBOR_SS_TIDAL)
  setVarRam(VAR_SS_TIDAL_SCOTT_STATE, 1)
  addItem(ITEM_SS_TICKET, 1)
  if not warp(SLATEPORT_HARBOR.g, SLATEPORT_HARBOR.m, 0, "slateport harbor") then F.check("warp to Slateport harbor", false); return end
  setRegion(3); persona()
  F.idle(60); awaitControl(900)
  if not F.leg(8, 11) then F.check("walk to the ferry attendant", false); return end
  F.face("Up")
  for k, at in ipairs({ 60, 240, 420 }) do
    local tag = "tidal reset " .. k
    F.check(tag .. ": saved by the attendant", saveNow() == "done")
    local before = snapshot()
    boardDue()
    if not boardTidalAtSlateport(tag) then F.check(tag .. ": the ferry started", false); return end
    if not mashFrames(at, tag, CORRIDOR) then F.check(tag .. ": no crash while mashing", false); return end
    F.L(string.format("  %s: reset %d frames in, cb2=%08X at %d/%d", tag, at, F.cb2(), F.grp(), F.mapn()))
    F.shot(tag .. "_before_reset")
    cut(tag)
    if not continueAndCheck(tag, before, "Down") then return end
    if not F.leg(8, 11) then F.check(tag .. ": back to the attendant", false); return end
    F.face("Up")
  end
  if not boardTidalAtSlateport("tidal board") then F.check("tidal board: boards", false); return end
  local took = rideTo(CORRIDOR.g, CORRIDOR.m, 4000, "tidal board")
  F.check("tidal board: aboard the S.S. Tidal", took ~= nil, fmt(snapshot()))
  if not took then return end
  F.L("  aboard " .. cruise() .. " " .. fmt(snapshot()))
  F.shot("tidal aboard")
  F.check("tidal: cruise mode is on", flagGet(FLAG_SYS_CRUISE_MODE) == 1, cruise())
  -- A Repel with 25 steps left wears off mid-cruise.
  setVarRam(VAR_REPEL_STEP_COUNT, 25)
  local n, why = walkCorridor(40, "tidal repel")
  F.L(string.format("  tidal repel: %d steps (%s) %s", n, why, cruise()))
  F.shot("tidal repel_ended")
  awaitControl(1200)
  F.check("tidal repel: the Repel wore off and control returned", var(VAR_REPEL_STEP_COUNT) == 0 and hasControl(), cruise())
  n, why = walkCorridor(30, "tidal repel after")
  F.L(string.format("  tidal after repel: %d steps (%s) %s", n, why, cruise()))
  local mid = var(VAR_CRUISE_STEP_COUNT)
  F.check("tidal: steps still count after the Repel", mid >= 50 and flagGet(FLAG_SYS_CRUISE_MODE) == 1, cruise())
  -- Save mid-cruise, soft reset, Continue.
  F.check("tidal: saved mid-cruise", saveNow() == "done")
  local before = snapshot()
  local beforeCruise = cruise()
  if POWER then stamp = F.r32(S.sLastAutosaveFrame) end
  cut("tidal mid-cruise")
  local after = continueAndCheck("tidal mid-cruise", before, "Left")
  if not after then return end
  F.L("  cruise before " .. beforeCruise .. " after " .. cruise())
  F.check("tidal mid-cruise: the cruise state survives Continue", flagGet(FLAG_SYS_CRUISE_MODE) == 1
    and var(VAR_CRUISE_STEP_COUNT) >= mid and var(VAR_CRUISE_STEP_COUNT) <= mid + 1, cruise())
  -- An Egg hatches mid-cruise.
  setCycles(5, 0); armCycle()
  F.check("tidal egg: slot 6 is an Egg", isEgg(5))
  local stepped = F.step("Right") or F.step("Left")
  local saw = false
  for i = 1, 4000 do
    if not F.ow() then saw = true end
    if saw and i > 60 and hasControl() and not isEgg(5) then break end
    if i % 60 == 0 and F.reportCrash("tidal egg") then break end
    if i % 14 == 0 then F.press("B", 2) else F.idle(1) end
  end
  awaitControl(1200)
  F.L("  tidal egg: " .. cruise() .. " " .. fmt(snapshot()))
  F.shot("tidal egg_hatched")
  F.check("tidal egg: the Egg hatched aboard and control returned", stepped and saw and not isEgg(5) and hasControl()
    and F.grp() == CORRIDOR.g and F.mapn() == CORRIDOR.m, fmt(snapshot()))
  -- Finish the leg: walk until the step count ends the first half.
  n, why = walkCorridor(220, "tidal halfway")
  awaitControl(1200)
  F.L(string.format("  tidal halfway: %d steps (%s) %s", n, why, cruise()))
  F.check("tidal: the first half ends on its step count", var(VAR_SS_TIDAL_STATE) ~= 0 and flagGet(FLAG_SYS_CRUISE_MODE) == 0, cruise())
end


-- ---------------------------------------------------------------- S.S. Aqua, Vermilion to Olivine
local VAR_SSAQUA_STATE = 0xA0A8
local VERMILION_PORT = { g = 43, m = 2 }
local OLIVINE_PORT = { g = 88, m = 8 }
local function boardAquaAtVermilion(tag)
  if not F.leg(8, 16) then F.L(string.format("  %s: walk to the sailor stopped at (%d,%d)", tag, F.pos())); return false end
  F.face("Down")
  F.press("A", 2)
  if not awaitTask(S.Task_HandleYesNoInput, 900) then F.shot(tag .. "_no_yesno"); return false end
  F.press("A", 2)
  return true
end
local function aquaCase()
  regionVarSet(VAR_SSAQUA_STATE, 7)
  if not warp(VERMILION_PORT.g, VERMILION_PORT.m, 0, "vermilion port") then F.check("warp to Vermilion port", false); return end
  setRegion(1); persona()
  F.idle(60); awaitControl(900)
  F.leg(8, 10)
  if not F.leg(8, 16) then F.check("walk to the S.S. Aqua sailor", false); return end
  F.face("Down")
  for k, at in ipairs({ 40, 200, 380, 560 }) do
    local tag = "aqua reset " .. k
    F.check(tag .. ": saved by the sailor", saveNow() == "done")
    local before = snapshot()
    boardDue()
    if not boardAquaAtVermilion(tag) then F.check(tag .. ": the ferry started", false); return end
    if not mashFrames(at, tag, OLIVINE_PORT) then F.check(tag .. ": no crash while mashing", false); return end
    F.L(string.format("  %s: reset %d frames in, cb2=%08X at %d/%d", tag, at, F.cb2(), F.grp(), F.mapn()))
    F.shot(tag .. "_before_reset")
    cut(tag)
    if not continueAndCheck(tag, before, "Up") then return end
    if not F.leg(8, 16) then F.check(tag .. ": back to the sailor", false); return end
    F.face("Down")
  end
  if not boardAquaAtVermilion("aqua ride") then F.check("aqua ride: boards", false); return end
  local took = rideTo(OLIVINE_PORT.g, OLIVINE_PORT.m, 4000, "aqua ride")
  F.check("aqua ride: lands at Olivine's port", took ~= nil, fmt(snapshot()))
  if not took then return end
  local a = arrivalSave("aqua olivine", "Up")
  if a then F.check("aqua olivine: the region is Johto", a.region == 2, "region " .. a.region) end
end

-- ---------------------------------------------------------------- Mr. Briney, Route 104 to Dewford
local FLAG_MR_BRINEY_SAILING_INTRO, FLAG_DELIVERED_DEVON_GOODS, FLAG_DELIVERED_STEVEN_LETTER = 0x93, 0x95, 0xBD
local FLAG_ENABLE_NORMAN_MATCH_CALL = 0x132
local FLAG_HIDE_BRINEYS_HOUSE_MR_BRINEY, FLAG_HIDE_BRINEYS_HOUSE_PEEKO = 0x2E3, 0x371
local BRINEY_HOUSE = { g = 17, m = 0 }
local DEWFORD = { g = 0, m = 11 }
local function boardBriney(tag)
  if not F.leg(5, 4) then F.L(string.format("  %s: walk to Briney stopped at (%d,%d)", tag, F.pos())); return false end
  F.face("Up")
  F.press("A", 2)
  if not awaitTask(S.Task_HandleMultichoiceInput, 900) then F.shot(tag .. "_no_menu"); return false end
  for _ = 1, 4 do F.press("Up", 2); F.idle(8) end
  F.L(string.format("  %s: destination cursor %d", tag, F.mcur()))
  F.press("A", 2) -- DEWFORD
  return true
end
local function brineyCase()
  for _, f in ipairs({ FLAG_MR_BRINEY_SAILING_INTRO, FLAG_DELIVERED_DEVON_GOODS, FLAG_DELIVERED_STEVEN_LETTER,
                       FLAG_ENABLE_NORMAN_MATCH_CALL }) do flag(f) end
  flagClear(FLAG_HIDE_BRINEYS_HOUSE_MR_BRINEY); flagClear(FLAG_HIDE_BRINEYS_HOUSE_PEEKO)
  if not warp(BRINEY_HOUSE.g, BRINEY_HOUSE.m, 0, "briney house") then F.check("warp to Briney's house", false); return end
  setRegion(3); persona()
  F.idle(60); awaitControl(900)
  if not F.leg(5, 4) then F.check("walk to Briney", false); return end
  F.face("Up")
  for k, at in ipairs({ 80, 300, 520, 800 }) do
    local tag = "briney reset " .. k
    F.check(tag .. ": saved by Briney", saveNow() == "done")
    local before = snapshot()
    boardDue()
    if not boardBriney(tag) then F.check(tag .. ": the voyage started", false); return end
    if not mashFrames(at, tag, DEWFORD) then F.check(tag .. ": no crash while mashing", false); return end
    F.L(string.format("  %s: reset %d frames in, cb2=%08X at %d/%d", tag, at, F.cb2(), F.grp(), F.mapn()))
    F.shot(tag .. "_before_reset")
    cut(tag)
    if not continueAndCheck(tag, before, "Down") then return end
    if not F.leg(5, 4) then F.check(tag .. ": back to Briney", false); return end
    F.face("Up")
  end
  if not boardBriney("briney voyage") then F.check("briney voyage: boards", false); return end
  local took = rideTo(DEWFORD.g, DEWFORD.m, 6000, "briney voyage")
  F.check("briney voyage: lands in Dewford", took ~= nil, fmt(snapshot()))
  if not took then return end
  arrivalSave("briney dewford", "Up")
end

-- ---------------------------------------------------------------- Cable car, arrival save
local function cableCase()
  if not warp(19, 0, 0, "cable car lower") then F.check("warp to the Route 112 station", false); return end
  setRegion(3); persona()
  F.idle(60); awaitControl(900)
  if not F.leg(6, 7) then F.check("walk to the cable car attendant", false); return end
  F.face("Up")
  for k, at in ipairs(POWER and { 60, 300, 700, 1200 } or {}) do
    local tag = "cable reset " .. k
    F.check(tag .. ": saved by the attendant", saveNow() == "done")
    local before = snapshot()
    boardDue()
    F.press("A", 2)
    if not F.check(tag .. ": YES/NO", awaitTask(S.Task_HandleYesNoInput, 900)) then return end
    F.press("A", 2)
    if not mashFrames(at, tag, { g = 19, m = 1 }) then F.check(tag .. ": no crash while mashing", false); return end
    F.L(string.format("  %s: reset %d frames in, cb2=%08X at %d/%d", tag, at, F.cb2(), F.grp(), F.mapn()))
    F.shot(tag .. "_before_reset")
    cut(tag)
    if not continueAndCheck(tag, before, "Down") then return end
    if not F.leg(6, 7) then F.check(tag .. ": back to the attendant", false); return end
    F.face("Up")
  end
  F.press("A", 2)
  if not F.check("cable car: YES/NO", awaitTask(S.Task_HandleYesNoInput, 900)) then return end
  F.press("A", 2)
  local took = rideTo(19, 1, 6000, "cable car")
  F.check("cable car: arrives at the Mt. Chimney station", took ~= nil, fmt(snapshot()))
  if not took then return end
  arrivalSave("cable car top", "Down")
end


-- ---------------------------------------------------------------- mashed straight through
-- Arm the ride with real input, then mash every button until the destination map has control.
local function mashTo(g, m, budget, tag)
  local f = 0
  while f < budget do
    if F.grp() == g and F.mapn() == m and hasControl() then
      joypad.set({})
      local calm = 0
      for _ = 1, 40 do calm = hasControl() and calm + 1 or 0; F.idle(1) end
      if calm >= 30 then return f end
    end
    local hold = 2 + rnd(4)
    local btn = MASH[rnd(#MASH) + 1]
    for _ = 1, hold do joypad.set({ [btn] = true }); emu.frameadvance() end
    local gap = rnd(4)
    for _ = 1, gap do joypad.set({}); emu.frameadvance() end
    f = f + hold + gap
    if f % 64 < 6 and F.reportCrash(tag) then joypad.set({}); return nil end
  end
  joypad.set({})
  return nil
end
local function mashedRide(tag, arm, g, m)
  local before = snapshot()
  if not arm(tag) then F.check(tag .. ": the ride started", false); return end
  local took = mashTo(g, m, 6000, tag)
  for _ = 1, 8 do F.press("B", 2); F.idle(20) end
  awaitControl(1200)
  local now = snapshot()
  F.L("  " .. tag .. " arrived " .. fmt(now))
  F.shot(tag .. "_arrived")
  F.check(tag .. ": the mashed ride arrives with control", took ~= nil and now.grp == g and now.map == m and hasControl(), fmt(now))
  F.check(tag .. ": the same party members and money", now.who == before.who and now.n == before.n and now.money == before.money, fmt(now))
  F.check(tag .. ": no crash screen", not F.reportCrash(tag))
end
local function mashCase()
  addItem(ITEM_PASS, 1)
  if not warp(TRAIN.g, TRAIN.m, 0, "mash train") then F.check("warp to the train station", false); return end
  setRegion(2); persona(); F.idle(60); awaitControl(900)
  mashedRide("mash train", boardTrain, HUB_GROUP, 0)
  regionVarSet(VAR_MAP_SCENE_VERMILION_CITY, 3); regionVarSet(VAR_MAP_SCENE_ONE_ISLAND_PC, 1)
  regionVarSet(VAR_MAP_SCENE_CINNABAR_ISLAND, 4); regionVarSet(0xA000 + 0x4E, 2)
  if not warp(VERMILION.g, VERMILION.m, 10, "mash vermilion") then F.check("warp to Vermilion", false); return end
  setRegion(1); persona(); F.idle(60); awaitControl(900)
  F.leg(23, 32)
  mashedRide("mash seagallop", boardSeagallopAtVermilion, ONE_HARBOR.g, ONE_HARBOR.m)
  regionVarSet(VAR_SSAQUA_STATE, 7)
  if not warp(VERMILION_PORT.g, VERMILION_PORT.m, 0, "mash port") then F.check("warp to Vermilion port", false); return end
  setRegion(1); persona(); F.idle(60); awaitControl(900)
  F.leg(8, 10)
  mashedRide("mash aqua", boardAquaAtVermilion, OLIVINE_PORT.g, OLIVINE_PORT.m)
  for _, f in ipairs({ FLAG_MR_BRINEY_SAILING_INTRO, FLAG_DELIVERED_DEVON_GOODS, FLAG_DELIVERED_STEVEN_LETTER,
                       FLAG_ENABLE_NORMAN_MATCH_CALL }) do flag(f) end
  flagClear(FLAG_HIDE_BRINEYS_HOUSE_MR_BRINEY); flagClear(FLAG_HIDE_BRINEYS_HOUSE_PEEKO)
  if not warp(BRINEY_HOUSE.g, BRINEY_HOUSE.m, 0, "mash briney") then F.check("warp to Briney's house", false); return end
  setRegion(3); persona(); F.idle(60); awaitControl(900)
  mashedRide("mash briney", boardBriney, DEWFORD.g, DEWFORD.m)
end

-- ---------------------------------------------------------------- S.S. Anne departure
local function anneCase()
  regionVarSet(VAR_MAP_SCENE_VERMILION_CITY, 1)
  for k, at in ipairs(POWER and { 120, 400, 800 } or {}) do
    local tag = "anne reset " .. k
    F.check(tag .. ": saved before the berth", saveNow() == "done")
    local before = snapshot()
    boardDue()
    warp(35, 4, 2, tag)
    if not mashFrames(at, tag, VERMILION) then F.check(tag .. ": no crash while mashing", false); return end
    F.L(string.format("  %s: reset %d frames in, cb2=%08X at %d/%d scene=%d", tag, at, F.cb2(), F.grp(), F.mapn(),
      regionVar(VAR_MAP_SCENE_VERMILION_CITY)))
    F.shot(tag .. "_before_reset")
    cut(tag)
    if not continueAndCheck(tag, before, "Up") then return end
    F.check(tag .. ": the departure has not happened", regionVar(VAR_MAP_SCENE_VERMILION_CITY) == 1,
      "scene=" .. regionVar(VAR_MAP_SCENE_VERMILION_CITY))
  end
  if not warp(35, 4, 2, "anne exterior") then
    -- The departure scene starts on arrival, so the debug warp's own check may land mid-scene.
    F.L("  anne: warp reported no arrival at " .. fmt(snapshot()))
  end
  setRegion(1); persona()
  local f = 0
  while f < 6000 do
    if F.grp() == VERMILION.g and F.mapn() == VERMILION.m and hasControl() and regionVar(VAR_MAP_SCENE_VERMILION_CITY) == 3 then break end
    local hold = 2 + rnd(4)
    local btn = MASH[rnd(#MASH) + 1]
    for _ = 1, hold do joypad.set({ [btn] = true }); emu.frameadvance() end
    f = f + hold
    if f % 64 < 6 and F.reportCrash("anne") then break end
  end
  joypad.set({})
  awaitControl(1200)
  F.check("anne: the departure ends in Vermilion with control", F.grp() == VERMILION.g and F.mapn() == VERMILION.m and hasControl()
    and regionVar(VAR_MAP_SCENE_VERMILION_CITY) == 3, fmt(snapshot()))
  arrivalSave("anne vermilion", "Up")
  -- Back down the gangway to the empty berth, then save there and Continue.
  F.leg(23, 33)
  for _ = 1, 60 do
    if F.grp() == 35 then break end
    joypad.set({ Down = true }); emu.frameadvance()
  end
  joypad.set({})
  awaitControl(1200)
  F.L("  anne berth " .. fmt(snapshot()))
  F.shot("anne empty berth")
  if F.grp() == 35 then
    arrivalSave("anne berth", "Up")
  end
end

-- ---------------------------------------------------------------- run
F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.idle(40)
  F.L(string.format("  seed=%d text=%d", SEED, TEXT))
  createMon(25, 30)
  for _, sp in ipairs({ 133, 6, 9, 3 }) do createMon(sp, 30) end
  giveEgg(175)
  flag(SYSTEM_FLAGS)
  F.check("six Pokemon in the party", F.r8(S.gPartiesCount) == 6, "count " .. F.r8(S.gPartiesCount))
  persona()

  case("seagallop", seagallopCase)
  case("train", trainCase)
  case("aqua", aquaCase)
  case("anne", anneCase)
  case("tidal", tidalCase)
  case("briney", brineyCase)
  case("cable", cableCase)
  if not POWER then case("mash", mashCase) end
  F.check("no crash screen at the end", not F.reportCrash("end"))
  F.finish()
end)

-- Soft resets and power cuts inside the crossings that carry a player between maps and regions,
-- with the inventory at its edges.
--
-- ResetTransitStress soft resets inside the hub attendants' crossings, Escape Rope, Dig, Teleport,
-- doors and stairs. This suite takes the other ways across: FLY from the party menu in all three
-- regions, the Magnet Train out of Goldenrod, the S.S. Aqua from Olivine to Vermilion, and the hub
-- attendants again with the power cut instead of the soft reset chord. Every case saves from the
-- Start wheel first, starts the crossing with real input, mashes a seeded stream of A, B, Start,
-- Select, L, R and the D-pad through it (never the reset chord), then resets (the chord, held until
-- the game leaves what it was doing) or cuts the power, continues the file and compares the map,
-- tile, party bytes, count, Items pocket, money, saved region and whiteout point against the
-- snapshot taken before the save. Control must return and the field must be walkable. The crossing
-- is then run again with no reset and must arrive, with the party members, the Bag and the money
-- intact (boarding a train or ferry stamps each member's regional id, so only who is there counts).
--
-- The player carries six Pokemon (a Mew that knows FLY leads), a full Items pocket and 999,999
-- money. Knobs (runner --env): PW_RTC_ONLY=<text> runs matching cases, PW_RTC_SEED=<n> reseeds,
-- PW_RTC_GENDER=1 plays as the girl, PW_RTC_TEXT=<0..3> sets the text speed (default Instant),
-- PW_RTC_FRAME=<0..19> the window frame, PW_RTC_MONEY=<n> the wallet. Night is the runner's --rtc.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/RegionTransitChaos.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "RegionTransitChaos")

local HUB_GROUP = 100
local USM_ICO_PARTY, USM_ICO_SAVE = 1, 7
local SENTINEL = 0xFFFF
local CONTEXT_RUNNING = 0
local POCKET_ITEMS = 0
local SPECIES_MEW = 151
local MOVE_FLY = 19
local ITEM_PASS = 883
local REGION_VARS_START = 0xA000
local VAR_SSAQUA_STATE = 0xA0A8
local SYSTEM_FLAGS = 0x948
local FLAG_JOHTO_BASE = 0x6000
local FLAG_WORLD_MAP_BANK = 0xD40
local function FLAG_HOENN_BADGE(i) return SYSTEM_FLAGS + 0x7 + i end
local function FLAG_KANTO_BADGE(i) return 0xA40 + 0x0B + i end
local function FLAG_JOHTO_BADGE(i) return FLAG_JOHTO_BASE + 0x3F8 + i end

local ONLY = os.getenv("PW_RTC_ONLY")
local CASE_NAME = os.getenv("PW_CASE_NAME") or ""
local SEED = tonumber(os.getenv("PW_RTC_SEED") or "") or 151515
local GENDER = tonumber(os.getenv("PW_RTC_GENDER") or "")
local TEXT = tonumber(os.getenv("PW_RTC_TEXT") or "") or 3
local FRAME = tonumber(os.getenv("PW_RTC_FRAME") or "")
local MONEY = tonumber(os.getenv("PW_RTC_MONEY") or "") or 999999
for _, k in ipairs({ "PW_RTC_SEED", "PW_RTC_GENDER", "PW_RTC_TEXT", "PW_RTC_FRAME", "PW_RTC_MONEY" }) do
  local v = os.getenv(k)
  assert(v == nil or tonumber(v), k .. " is not a number: " .. tostring(v))
end
-- A cases.tsv row named RegionTransitChaos<Part> runs only that part's cases.
local PART = CASE_NAME:match("^RegionTransitChaos(%a+)$")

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

local function flagAddr(n)
  if n >= FLAG_JOHTO_BASE then return F.sb3() + S.SaveBlock3.johtoFlags + (n - FLAG_JOHTO_BASE) // 8 end
  return F.sb1() + S.SaveBlock1.flags + n // 8
end
local function flag(n) local a = flagAddr(n); F.w8(a, F.r8(a) | (1 << (n % 8))) end
local function regionVarSet(id, v) F.w16(F.sb3() + S.SaveBlock3.regionVars + (id - REGION_VARS_START) * 2, v) end
local function setRegion(r) F.w32(S.gCurrentRegion, r); F.w8(F.sb2() + S.SaveBlock2.currentRegion, r) end
local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ F.r32(F.sb2() + S.SaveBlock2.encryptionKey)) end

local function persona()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  local v = (F.r16(a) & ~7) | TEXT
  if FRAME then v = (v & ~(0x1F << 3)) | ((FRAME & 0x1F) << 3) end
  F.w16(a, v)
  if GENDER then F.w8(F.sb2() + S.SaveBlock2.playerGender, GENDER) end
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

-- ---------------------------------------------------------------- state snapshot
local function partyHash()
  local n = F.r8(S.gPartiesCount)
  local h = n
  for i = 0, n * S.Pokemon.size - 1, 4 do h = (h * 31 + F.r32(S.gParties + i)) & 0xFFFFFFFF end
  return h
end
-- Who is in the party (personality and OT id per slot), for crossings: boarding a train or ferry
-- stamps each member's MON_DATA_REGIONAL_ID (RegionalTravel_RecordDeparture), so the raw bytes change.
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
local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride) end
local function qtyKey() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function bagHash()
  local ptr, h, used = pocketPtr(POCKET_ITEMS), 0, 0
  for s = 0, F.pocketCap(POCKET_ITEMS) - 1 do
    local id, q = F.r16(ptr + s * 4), F.r16(ptr + s * 4 + 2) ~ qtyKey()
    if id ~= 0 then used = used + 1 end
    h = (h * 33 + id * 1000 + q) & 0xFFFFFFFF
  end
  return h, used
end
local function heal()
  local a = F.sb1() + S.SaveBlock1.lastHealLocation
  return string.format("%d/%d(%d,%d)", F.r8(a), F.r8(a + 1), F.rs16(a + 4), F.rs16(a + 6))
end
local function snapshot()
  local x, y = F.pos()
  local bh, used = bagHash()
  return { grp = F.grp(), map = F.mapn(), x = x, y = y, party = partyHash(), who = partyWho(), n = F.r8(S.gPartiesCount),
           money = F.money(), heal = heal(), bag = bh, used = used,
           region = F.r8(F.sb2() + S.SaveBlock2.currentRegion) }
end
local function fmt(s)
  return string.format("%d/%d (%d,%d) party=%08X n=%d bag=%08X/%d money=%d region=%d heal=%s",
    s.grp, s.map, s.x, s.y, s.party, s.n, s.bag, s.used, s.money, s.region, s.heal)
end

-- ---------------------------------------------------------------- save, reset, continue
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

local MASH = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }
local function mashFrames(n, tag)
  local f = 0
  while f < n do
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

local function continueAndCheck(tag, before, first)
  F.idle(60)
  local booted = F.boot(nil, true)
  F.check(tag .. ": Continue reaches the field", booted)
  if not booted then return false end
  F.idle(40)
  if F.reportCrash(tag) then F.check(tag .. ": no crash screen", false); return false end
  local after = snapshot()
  F.L("  before " .. fmt(before))
  F.L("  after  " .. fmt(after))
  F.check(tag .. ": same map and tile", after.grp == before.grp and after.map == before.map
    and after.x == before.x and after.y == before.y, fmt(after))
  F.check(tag .. ": same party", after.party == before.party and after.n == before.n,
    string.format("%08X/%d vs %08X/%d", after.party, after.n, before.party, before.n))
  F.check(tag .. ": same Items pocket", after.bag == before.bag and after.used == before.used,
    string.format("%08X/%d vs %08X/%d", after.bag, after.used, before.bag, before.used))
  F.check(tag .. ": same money", after.money == before.money, after.money .. " vs " .. before.money)
  F.check(tag .. ": same region", after.region == before.region, after.region .. " vs " .. before.region)
  F.check(tag .. ": same whiteout point", after.heal == before.heal, after.heal .. " vs " .. before.heal)
  local ctl = awaitControl(2400)
  F.check(tag .. ": control returns", ctl, string.format("lock=%d status=%d cb2=%08X",
    F.r8(S.sLockFieldControls), F.r8(S.sGlobalScriptContextStatus), F.cb2()))
  F.shot(tag .. "_continued")
  local moved = false
  for _, dir in ipairs({ first or "Down", "Up", "Left", "Right", "Down" }) do
    if F.step(dir) then moved = true; break end
  end
  F.check(tag .. ": the field is walkable", moved, fmt(snapshot()))
  return true
end

-- Save, arm, mash `at` frames, then reset `how` ("soft" or "power"). Returns the saved snapshot.
local function resetAfter(tag, at, how, arm)
  F.check(tag .. ": saved before the crossing", saveNow() == "done")
  local before = snapshot()
  if arm() == false then F.check(tag .. ": the crossing started", false); return nil end
  if not mashFrames(at, tag) then F.check(tag .. ": no crash while mashing", false); return nil end
  local free = hasControl() and F.grp() == before.grp and F.mapn() == before.map
  local x, y = F.pos()
  F.L(string.format("  %s: %s %d frames in, cb2=%08X at %d/%d (%d,%d) lock=%d script=%d",
    tag, how, at, F.cb2(), F.grp(), F.mapn(), x, y, F.r8(S.sLockFieldControls), F.r8(S.sGlobalScriptContextStatus)))
  F.check(tag .. ": the reset lands inside the crossing", not free,
    string.format("cb2=%08X at %d/%d", F.cb2(), F.grp(), F.mapn()))
  F.shot(tag .. "_before_" .. how)
  if how == "power" then client.reboot_core() else softReset() end
  return before
end

local function recover()
  for _ = 1, 20 do
    if hasControl() and (F.step("Down") or F.step("Up") or F.step("Left") or F.step("Right")) then return true end
    for _ = 1, 4 do F.press("B", 2); F.idle(20) end
  end
  return hasControl()
end

local function case(tag, part, body)
  if ONLY and not tag:find(ONLY, 1, true) then return end
  if PART and PART ~= part then return end
  F.L("== " .. tag .. " ==")
  local ok, err = pcall(body)
  if not ok then F.check(tag .. ": ran without a Lua error", false, tostring(err)) end
  if not recover() then F.L("  " .. tag .. ": the field was not free after the case") end
end

-- ---------------------------------------------------------------- setup
local function fillItemsPocket()
  local ptr, key = pocketPtr(POCKET_ITEMS), qtyKey()
  local cap = F.pocketCap(POCKET_ITEMS)
  -- Medicine ids 28.. (Potion onward) stay in the Items pocket; each slot gets its own quantity.
  for s = 0, cap - 1 do F.w16(ptr + s * 4, 28 + s); F.w16(ptr + s * 4 + 2, ((s % 98) + 1) ~ key) end
  return cap
end

local function setupParty()
  createMon(SPECIES_MEW, 60, { MOVE_FLY })
  for _, sp in ipairs({ 25, 133, 6, 9, 3 }) do createMon(sp, 40) end
  flag(SYSTEM_FLAGS) -- FLAG_SYS_POKEMON_GET: the wheel's POKeMON icon
  return F.r8(S.gPartiesCount)
end

-- ---------------------------------------------------------------- FLY
local function inPartyMenu()
  local c = F.cb2()
  return c == S.CB2_UpdatePartyMenu or c == S.CB2_InitPartyMenu or c == S.CB2_PartyMenuFromStartMenu
end
local function inFlyMap()
  local c = F.cb2()
  return c == S.CB2_FlyMap or c == S.CB2_OpenFlyMap
end
local function openFlyMap(tag)
  for _ = 1, 3 do
    awaitControl(600)
    F.press("Start", 2); F.idle(70)
    if F.selectStartIcon(USM_ICO_PARTY) then
      F.press("A", 3)
      for _ = 1, 240 do F.idle(4); if inPartyMenu() then break end end
      if inPartyMenu() then
        F.idle(40)
        F.press("A", 3); F.idle(50)
        F.press("Down", 2); F.idle(12)
        F.press("A", 3)
        for _ = 1, 300 do F.idle(4); if inFlyMap() then F.idle(60); return true end end
      end
    end
    for _ = 1, 8 do F.press("B", 3); F.idle(20) end
  end
  F.shot(tag .. "_noflymap")
  return false
end
local function rm() local p = F.r32(S.sRegionMap); if p < 0x02000000 or p >= 0x02040000 then return nil end return p end
local function cursor()
  local p = rm(); if not p then return -1, -1, -1, -1 end
  return F.r16(p + 0x54), F.r16(p + 0x56), F.r16(p + 0x00), F.r8(p + 0x02)
end
local MAPSECTYPE_CITY_CANFLY = 2
-- Walk the cursor off the town it opened on until it rests on another town FLY can reach.
-- A seeded random walk: runs of one to four cells in a random direction, up to 120 presses.
local function pickOtherTown()
  local _, _, start = cursor()
  local dirs = { "Right", "Down", "Left", "Up" }
  local presses = 0
  while presses < 120 do
    local dir = dirs[rnd(4) + 1]
    for _ = 1, 1 + rnd(4) do
      presses = presses + 1
      F.press(dir, 2); F.idle(14)
      local _, _, sec, typ = cursor()
      if typ == MAPSECTYPE_CITY_CANFLY and sec ~= start then return sec end
    end
  end
  -- The walk missed: sweep the grid row by row from the top left corner.
  for _ = 1, 20 do F.press("Up", 2); F.idle(6) end
  for _ = 1, 32 do F.press("Left", 2); F.idle(6) end
  for row = 1, 20 do
    local dir = row % 2 == 1 and "Right" or "Left"
    for _ = 1, 32 do
      F.press(dir, 2); F.idle(10)
      local _, _, sec, typ = cursor()
      if typ == MAPSECTYPE_CITY_CANFLY and sec ~= start then return sec end
    end
    F.press("Down", 2); F.idle(10)
    local _, _, sec, typ = cursor()
    if typ == MAPSECTYPE_CITY_CANFLY and sec ~= start then return sec end
  end
  return nil
end

local FLY_REGIONS = {
  hoenn = { g = 0, m = 0, w = 3, region = 3, badge = FLAG_HOENN_BADGE(5),
            towns = { 0x957, 0x958, 0x959, 0x95A, 0x95B, 0x95C, 0x95D, 0x95E, 0x95F, 0x960, 0x961, 0x962, 0x963, 0x964 } },
  johto = { g = 75, m = 1, w = 0, region = 2, badge = FLAG_JOHTO_BADGE(4),
            towns = { 0x6025, 0x6026, 0x602E, 0x6088, 0x60EA, 0x6104, 0x6143, 0x615A, 0x6189, 0x61B5 } },
  kanto = { g = 37, m = 1, w = 0, region = 1, badge = FLAG_KANTO_BADGE(2),
            towns = { 0xD40, 0xD41, 0xD42, 0xD43, 0xD44, 0xD45, 0xD46, 0xD47, 0xD48, 0xD4A } },
}

local function flyCase(name, how)
  local r = FLY_REGIONS[name]
  local tag = "fly_" .. name .. "_" .. how
  flag(r.badge)
  for _, f in ipairs(r.towns) do flag(f) end
  if not warp(r.g, r.m, r.w, tag) then F.check(tag .. ": warp in", false); return end
  setRegion(r.region); persona()
  F.idle(60); awaitControl(900)
  F.step("Down")
  local picked
  local before = resetAfter(tag, 20 + rnd(380), how, function()
    if not openFlyMap(tag) then return false end
    picked = pickOtherTown()
    F.L(string.format("  %s: picked map section %s", tag, tostring(picked)))
    if not picked then return false end
    F.press("A", 2)
    return true
  end)
  if not before then return end
  if not continueAndCheck(tag, before) then return end
  -- The same flight again, with no reset: it must land in another town of the same region.
  local again = snapshot()
  if not F.check(tag .. ": the fly map opens again", openFlyMap(tag .. "_again")) then return end
  picked = pickOtherTown()
  if not F.check(tag .. ": another town can be picked", picked ~= nil) then return end
  F.press("A", 2)
  local left = false
  for i = 1, 1500 do
    if i % 30 == 0 and F.reportCrash(tag) then break end
    if not left and (F.grp() ~= again.grp or F.mapn() ~= again.map) then left = true end
    if left and i > 120 and hasControl() then break end
    emu.frameadvance()
  end
  awaitControl(1200)
  local now = snapshot()
  F.L("  landed " .. fmt(now))
  F.shot(tag .. "_landed")
  F.check(tag .. ": the flight lands on another map", now.grp ~= again.grp or now.map ~= again.map, fmt(now))
  F.check(tag .. ": still in the same region", now.region == again.region, now.region .. " vs " .. again.region)
  F.check(tag .. ": the party, Bag and money are untouched", now.party == again.party and now.n == again.n
    and now.bag == again.bag and now.money == again.money, fmt(now))
  F.check(tag .. ": control returns after landing", hasControl())
end

-- ---------------------------------------------------------------- Magnet Train
local TRAIN = { g = 84, m = 23, w = 0, stand = { 16, 21 } }
local function boardTrain(tag)
  if not F.leg(TRAIN.stand[1], TRAIN.stand[2] + 1) or not F.leg(TRAIN.stand[1], TRAIN.stand[2]) then
    F.L(string.format("  %s: walk to the attendant stopped at (%d,%d)", tag, F.pos())); return false
  end
  F.face("Up")
  F.press("A", 2)
  -- Page the attendant's lines slowly and watch every frame, so no A lands on the Yes/No itself.
  for i = 1, 900 do
    if F.taskLive(S.Task_HandleYesNoInput) then break end
    if i % 30 == 0 then F.press("A", 2) else F.idle(1) end
  end
  if not F.taskLive(S.Task_HandleYesNoInput) then
    F.shot(tag .. "_no_yesno")
    F.L(string.format("  %s: no Yes/No at (%d,%d) cb2=%08X", tag, select(1, F.pos()), select(2, F.pos()), F.cb2()))
    return false
  end
  F.idle(10) -- the Yes/No ignores its first five frames
  F.press("A", 2) -- YES rests first
  return true
end
local function trainCase(how)
  local tag = "train_" .. how
  if not warp(TRAIN.g, TRAIN.m, TRAIN.w, tag) then F.check(tag .. ": warp in", false); return end
  setRegion(2); persona()
  F.idle(60); awaitControl(900)
  F.leg(16, 24)
  local before = resetAfter(tag, 30 + rnd(500), how, function() return boardTrain(tag) end)
  if not before then return end
  if not continueAndCheck(tag, before, "Up") then return end
  local again = snapshot()
  F.check(tag .. ": boards again", boardTrain(tag .. "_again"))
  for i = 1, 3000 do
    if i % 30 == 0 and F.reportCrash(tag) then break end
    if F.grp() == HUB_GROUP and i > 60 and hasControl() then break end
    if i % 40 == 0 then F.press("A", 2) else F.idle(1) end
  end
  awaitControl(1200)
  local now = snapshot()
  F.L("  arrived " .. fmt(now))
  F.shot(tag .. "_hub")
  F.check(tag .. ": the train reaches the hub", now.grp == HUB_GROUP, fmt(now))
  F.check(tag .. ": the party members, Bag and money are untouched", now.who == again.who and now.n == again.n
    and now.bag == again.bag and now.money == again.money, fmt(now))
  F.check(tag .. ": control returns in the hub", hasControl())
end

-- ---------------------------------------------------------------- S.S. Aqua
local PORT = { g = 88, m = 8, w = 0, stand = { 8, 16 } }
local function boardFerry(tag)
  if not F.leg(8, 11) or not F.leg(PORT.stand[1], PORT.stand[2]) then
    F.L(string.format("  %s: walk to the sailor stopped at (%d,%d)", tag, F.pos())); return false
  end
  F.face("Down")
  F.press("A", 2)
  for _ = 1, 200 do
    if F.taskLive(S.Task_HandleMultichoiceInput) then break end
    F.idle(4)
  end
  if not F.taskLive(S.Task_HandleMultichoiceInput) then return false end
  F.idle(10)
  F.press("A", 2) -- VERMILION is the first row
  return true
end
local function ferryCase(how)
  local tag = "ferry_" .. how
  regionVarSet(VAR_SSAQUA_STATE, 7)
  if not warp(PORT.g, PORT.m, PORT.w, tag) then F.check(tag .. ": warp in", false); return end
  setRegion(2); persona()
  F.idle(60); awaitControl(900)
  F.leg(8, 11)
  local before = resetAfter(tag, 30 + rnd(400), how, function() return boardFerry(tag) end)
  if not before then return end
  if not continueAndCheck(tag, before, "Down") then return end
  local again = snapshot()
  F.check(tag .. ": boards again", boardFerry(tag .. "_again"))
  for i = 1, 3000 do
    if i % 30 == 0 and F.reportCrash(tag) then break end
    if F.grp() == 43 and i > 60 and hasControl() then break end
    if i % 40 == 0 then F.press("A", 2) else F.idle(1) end
  end
  awaitControl(1200)
  local now = snapshot()
  F.L("  arrived " .. fmt(now))
  F.shot(tag .. "_vermilion")
  F.check(tag .. ": the ferry reaches Vermilion's port", now.grp == 43 and now.map == 2, fmt(now))
  F.check(tag .. ": the region is Kanto", now.region == 1, "region " .. now.region)
  F.check(tag .. ": the party members, Bag and money are untouched", now.who == again.who and now.n == again.n
    and now.bag == again.bag and now.money == again.money, fmt(now))
  F.check(tag .. ": control returns in Vermilion", hasControl())
end

-- ---------------------------------------------------------------- hub attendants, power cut
local ATTENDANTS = {
  kanto = { x = 11, y = 2 }, johto = { x = 16, y = 2 }, hoenn = { x = 21, y = 2 },
}
local function hubCase(region)
  local a = ATTENDANTS[region]
  local tag = "hub_" .. region .. "_power"
  if not warp(100, 0, 0, tag) then F.check(tag .. ": warp to the hub", false); return end
  persona()
  F.idle(60); awaitControl(900)
  if not F.leg(a.x, a.y + 1) then F.check(tag .. ": walked to the attendant", false); return end
  F.face("Up")
  local before = resetAfter(tag, 4 + rnd(200), "power", function()
    F.press("A", 2)
    for _ = 1, 60 do
      if F.grp() ~= HUB_GROUP then return true end
      if F.taskLive(S.Task_CallYesOrNoCallback) then break end
      F.press("A", 2); F.idle(8)
    end
    F.press("A", 2)
    return true
  end)
  if before then continueAndCheck(tag, before) end
end

-- ---------------------------------------------------------------- run
F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.idle(40)
  F.L(string.format("  seed=%d gender=%s text=%d frame=%s money=%d part=%s", SEED, tostring(GENDER), TEXT,
    tostring(FRAME), MONEY, tostring(PART)))
  F.check("six Pokemon in the party", setupParty() == 6, "count " .. F.r8(S.gPartiesCount))
  addItem(ITEM_PASS, 1)
  local cap = fillItemsPocket()
  F.check("the Items pocket is full", select(2, bagHash()) == cap, "used " .. select(2, bagHash()) .. "/" .. cap)
  setMoney(MONEY)
  F.check("the wallet is set", F.money() == MONEY, "money " .. F.money())
  persona()

  case("fly hoenn soft", "Fly", function() flyCase("hoenn", "soft") end)
  case("fly johto power", "Fly", function() flyCase("johto", "power") end)
  case("fly kanto soft", "Fly", function() flyCase("kanto", "soft") end)
  case("train soft", "Rail", function() trainCase("soft") end)
  case("train power", "Rail", function() trainCase("power") end)
  case("ferry power", "Rail", function() ferryCase("power") end)
  case("ferry soft", "Rail", function() ferryCase("soft") end)
  for _, region in ipairs({ "kanto", "johto", "hoenn" }) do
    case("hub " .. region .. " power", "Hub", function() hubCase(region) end)
  end
  F.check("no crash screen at the end", not F.reportCrash("end"))
  F.finish()
end)

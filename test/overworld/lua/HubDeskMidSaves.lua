-- The World Transit desks and the clerks that ferry back to them, saved and reset mid-conversation,
-- with a follower out and a party whose four Pokemon hold four different items.
--
-- Each desk case saves from the Start menu in front of the desk, then soft resets with each of the
-- desk's menus up in turn (the Yes/No, the regional team and arrival menus, the final confirm) and
-- Continues: the hub tile, party, PC, region, whiteout point and follower must be the saved ones.
-- Then it crosses for real, saves on the arrival tile before the first step, resets and Continues.
-- The return clerks (Vermilion, Slateport, the Battle Frontier) add a reset right after YES, while
-- the departure is being recorded and the screen fades.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/HubDeskMidSaves.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "HubDeskMidSaves")

local HUB_GROUP = 100
local USM_ICO_SAVE = 7
local SENTINEL = 0xFFFF
local CONTEXT_RUNNING = 0
local SYSTEM_FLAGS = 0x948
local FOLLOWER = 0xFE
local KANTO, JOHTO, HOENN = 1, 2, 3
local ITEM_HUB_RETURN = 893
local REGION_VARS_START = 0xA000
local VAR_MAP_SCENE_VERMILION_CITY = 0xA057
local FLAG_MET_TEAM_AQUA_HARBOR = 0x61
local FLAG_HOENN_CHAMPION = 0xA4A
local BADGE1 = { [KANTO] = 0xA40 + 0x0B, [JOHTO] = 0x6000 + 0x3F8, [HOENN] = SYSTEM_FLAGS + 0x7 }

local ONLY = os.getenv("PW_HDM_ONLY")
local caseStart, total = 0, 0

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
local function addItem(id, qty) runScript({ 0x44, id & 0xFF, id >> 8, qty & 0xFF, qty >> 8, 0x02 }) end
local function setFlag(id) runScript({ 0x29, id & 0xFF, id >> 8, 0x02 }) end
local function flag(n) local a = F.sb1() + S.SaveBlock1.flags + n // 8; F.w8(a, F.r8(a) | (1 << (n % 8))) end
local function regionVarSet(id, v) F.w16(F.sb3() + S.SaveBlock3.regionVars + (id - REGION_VARS_START) * 2, v) end
local function setRegion(r) F.w32(S.gCurrentRegion, r); F.w8(F.sb2() + S.SaveBlock2.currentRegion, r) end

local MON = S.Pokemon.size
local function held()
  local t = {}
  for i = 0, F.r8(S.gPartiesCount) - 1 do
    local a = S.gParties + i * MON
    local p = F.r32(a)
    local key = p ~ F.r32(a + 4)
    local off = F.r8(S.sSubstructOffsets + p % 24) * 3
    t[#t + 1] = tostring(((F.r32(a + 32 + off * 4) ~ key) >> 16) & 0x3FF) -- heldItem:10, regionalId0:6
  end
  return table.concat(t, ",")
end
local function hashRange(base, len)
  local h = len
  for i = 0, len - 4, 4 do h = (h * 31 + F.r32(base + i)) & 0xFFFFFFFF end
  return h
end
local function partyHash() return hashRange(S.gParties, F.r8(S.gPartiesCount) * MON) end
local function pcHash()
  local p = F.r32(S.gPokemonStoragePtr)
  if p < 0x02000000 or p >= 0x02040000 then return 0 end
  return hashRange(p, 4 + 2 * 30 * 80) -- currentBox and the first two boxes
end
local function heal()
  local a = F.sb1() + S.SaveBlock1.lastHealLocation
  return string.format("%d/%d(%d,%d)", F.r8(a), F.r8(a + 1), F.rs16(a + 4), F.rs16(a + 6))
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
  if not o then return "none" end
  return string.format("%04X %s@(%d,%d)", F.r16(o + S.ObjectEvent.graphicsId),
    ((F.r8(o + 1) >> 5) & 1) == 1 and "hidden" or "shown", F.rs16(o + 0x10) - 7, F.rs16(o + 0x12) - 7)
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function snapshot()
  return { where = where(), party = partyHash(), n = F.r8(S.gPartiesCount), held = held(), pc = pcHash(),
           region = F.r8(F.sb2() + S.SaveBlock2.currentRegion), heal = heal(), money = F.money(),
           pass = F.keyItemSlot(ITEM_HUB_RETURN) >= 0, follower = follower() }
end
local function fmt(s)
  return string.format("%s party=%08X n=%d held=[%s] pc=%08X region=%d heal=%s money=%d pass=%s follower=%s",
    s.where, s.party, s.n, s.held, s.pc, s.region, s.heal, s.money, tostring(s.pass), s.follower)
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

-- Talk to whoever the player faces and answer its menus in order. answers[i] is the row for the
-- i-th menu. resetAt = i soft resets with the i-th menu up; resetAfter = i soft resets `delay`
-- frames after answering the i-th. Returns "reset", "left" (the map changed) or "done".
local function converse(tag, answers, resetAt, resetAfter, delay)
  local g0, m0 = F.grp(), F.mapn()
  local menus, answered = 0, nil
  F.press("A", 2)
  for f = 1, 4000 do
    if F.reportCrash(tag .. "_talk") then return "crash" end
    if answered and f - answered >= (delay or 20) then
      F.L(string.format("  %s: reset %d frames after menu %d at %s cb2=%08X", tag, f - answered, resetAfter, where(), F.cb2()))
      softReset(tag); return "reset"
    end
    local m = not answered and liveMenu()
    if m then
      menus = menus + 1
      F.idle(15)
      local kind = m .. "(" .. (F.r8(S.sMenu + S.Menu.maxCursorPos) + 1) .. ")"
      if menus == resetAt then
        F.L(string.format("  %s: reset with menu %d %s up at %s", tag, menus, kind, where()))
        softReset(tag); return "reset"
      end
      F.L(string.format("  %s: menu %d %s -> row %d", tag, menus, kind, answers[menus] or 0))
      if menus == resetAfter then
        -- Pick the row with no settle time, so the reset lands while the answer is being acted on.
        for _ = 1, 8 do
          local c = F.mcur()
          if c == (answers[menus] or 0) then break end
          F.press(c > (answers[menus] or 0) and "Up" or "Down", 2); F.idle(12)
        end
        F.press("A", 2)
        answered = f
      else
        choose(answers[menus] or 0)
      end
    elseif F.grp() ~= g0 or F.mapn() ~= m0 then
      return "left"
    elseif not answered and f > 60 and hasControl() then
      return "done"
    elseif not answered and f % 30 == 0 then
      F.press("A", 2)
    else
      F.idle(1)
    end
  end
  return "timeout"
end

local function continueAndCheck(tag, before, first)
  F.idle(60)
  local booted = F.boot(nil, true)
  F.check(tag .. ": Continue reaches the field", booted)
  if not booted then return nil end
  F.idle(40)
  local after = snapshot()
  F.L("  before " .. fmt(before))
  F.L("  after  " .. fmt(after))
  F.check(tag .. ": same map and tile", after.where == before.where, after.where .. " vs " .. before.where)
  F.check(tag .. ": same party and held items", after.party == before.party and after.n == before.n,
    string.format("%08X/%d [%s] vs %08X/%d [%s]", after.party, after.n, after.held, before.party, before.n, before.held))
  F.check(tag .. ": same PC", after.pc == before.pc, string.format("%08X vs %08X", after.pc, before.pc))
  F.check(tag .. ": same region", after.region == before.region, after.region .. " vs " .. before.region)
  F.check(tag .. ": same whiteout point", after.heal == before.heal, after.heal .. " vs " .. before.heal)
  F.check(tag .. ": same money and Hub Pass", after.money == before.money and after.pass == before.pass)
  local ctl = awaitControl(2400)
  F.check(tag .. ": control returns", ctl, string.format("lock=%d status=%d cb2=%08X",
    F.r8(S.sLockFieldControls), F.r8(S.sGlobalScriptContextStatus), F.cb2()))
  F.shot(tag .. "_continued")
  local moved = false
  for _, dir in ipairs({ first or "Down", "Up", "Left", "Right", "Down" }) do
    if F.step(dir) then moved = true; break end
  end
  F.check(tag .. ": the field is walkable", moved, where())
  F.idle(30)
  F.L("  follower after a step: " .. follower())
  return after
end

-- Wait until the player stands on g/m with control (paging any arrival text with B).
local function arrive(g, m, budget, tag)
  for i = 1, budget do
    if i % 30 == 0 and F.reportCrash(tag) then return false end
    local here_ = g and (F.grp() == g and F.mapn() == m) or (not g and F.grp() ~= HUB_GROUP)
    if here_ and i > 30 and hasControl() then
      local calm = 0
      for _ = 1, 30 do calm = hasControl() and calm + 1 or 0; F.idle(1) end
      if calm >= 20 then return true end
    end
    if i % 20 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return false
end

local function arrivalSave(tag, first)
  local before = snapshot()
  F.L("  arrived " .. fmt(before))
  F.shot(tag .. "_arrived")
  F.check(tag .. ": saved on the arrival tile", saveNow() == "done")
  local saved = snapshot()
  F.check(tag .. ": the save did not move the player", saved.where == before.where, saved.where)
  softReset(tag)
  return continueAndCheck(tag .. " arrival", saved, first)
end

local function case(tag, body)
  if ONLY and not tag:find(ONLY, 1, true) then return end
  F.L("== " .. tag .. " ==")
  local ok, err = pcall(body)
  if not ok then F.check(tag .. ": ran without a Lua error", false, tostring(err)) end
  total = total + emu.framecount() - caseStart
  F.L(string.format("  frames: case %d, total %d", emu.framecount() - caseStart, total))
end

-- ---------------------------------------------------------------- hub desks
local DESKS = {
  kanto = { x = 11, region = KANTO, from = HOENN }, johto = { x = 16, region = JOHTO, from = KANTO },
  hoenn = { x = 21, region = HOENN, from = JOHTO }, frontier = { x = 4, region = nil, from = HOENN },
}
local function toDesk(desk, tag)
  if not warp(HUB_GROUP, 0, 0, tag) then F.check(tag .. ": warped to the hub", false); return false end
  setRegion(desk.from)
  F.idle(60); awaitControl(900)
  if not F.check(tag .. ": walked to the desk", F.leg(desk.x, 3), where()) then return false end
  F.face("Up")
  return true
end

-- One save in front of the desk, then a reset with each menu up in turn, then the real crossing.
-- answers: the rows a player picks; the last menu is the one that commits.
local function deskCase(name, base, answers, dest)
  local desk = DESKS[name]
  local tag = (dest.regional and "regional_" or "legacy_") .. name
  client.loadstate(base); caseStart = emu.framecount(); F.idle(10)
  if not toDesk(desk, tag) then return end
  F.check(tag .. ": saved at the desk", saveNow() == "done")
  F.face("Up")
  local saved = snapshot()
  for i = 1, #answers do
    local r = converse(tag, answers, i)
    if not F.check(tag .. ": menu " .. i .. " came up", r == "reset", r) then return end
    if not continueAndCheck(tag .. " menu " .. i, saved, "Down") then return end
    -- Back in front of the desk for the next one (the walk moved the player off the tile).
    if not F.leg(desk.x, 3) then F.check(tag .. ": back at the desk", false, where()); return end
    F.face("Up")
  end
  local r = converse(tag, answers)
  F.check(tag .. ": the desk sent the player off", r == "left", r)
  if not F.check(tag .. ": arrived with control", arrive(dest.g, dest.m, 9000, tag), where()) then return end
  F.L("  " .. tag .. ": landed at " .. where())
  local s = snapshot()
  if desk.region then F.check(tag .. ": the region is the desk's", s.region == desk.region, "region=" .. s.region) end
  arrivalSave(tag, dest.first)
end

-- ---------------------------------------------------------------- return clerks
local function clerkCase(tag, base, setup, dest)
  client.loadstate(base); caseStart = emu.framecount(); F.idle(10)
  if not setup(tag) then return end
  F.check(tag .. ": saved at the clerk", saveNow() == "done")
  F.face(dest.face)
  local saved = snapshot()
  local r = converse(tag, {}, 1)
  if F.check(tag .. ": the Yes/No came up", r == "reset", r) then
    if continueAndCheck(tag .. " yesno", saved, dest.walk) then
      if not dest.back() then F.check(tag .. ": back at the clerk", false, where()); return end
    else return end
  end
  r = converse(tag, { 0 }, nil, 1, 10)
  if F.check(tag .. ": reset right after YES", r == "reset", r) then
    if continueAndCheck(tag .. " after yes", saved, dest.walk) then
      if not dest.back() then F.check(tag .. ": back at the clerk", false, where()); return end
    else return end
  end
  r = converse(tag, { 0 })
  F.check(tag .. ": the clerk sent the player off", r == "left", r)
  if not F.check(tag .. ": arrived in the hub with control", arrive(HUB_GROUP, 0, 3000, tag), where()) then return end
  arrivalSave(tag, "Down")
end

local function vermilionSetup(tag)
  setRegion(KANTO)
  regionVarSet(VAR_MAP_SCENE_VERMILION_CITY, 3)
  if not warp(37, 5, 10, tag) then F.check(tag .. ": warped to Vermilion", false); return false end
  setRegion(KANTO)
  F.idle(60); awaitControl(900)
  if not F.check(tag .. ": walked to the sailor", F.leg(23, 32) and F.leg(24, 32), where()) then return false end
  F.face("Down")
  return true
end
local function slateportSetup(tag)
  setRegion(HOENN)
  if not warp(9, 9, 0, tag) then F.check(tag .. ": warped to the harbor", false); return false end
  setRegion(HOENN)
  F.idle(60); awaitControl(900)
  if not F.check(tag .. ": walked to the attendant", F.leg(8, 11), where()) then return false end
  F.face("Up")
  return true
end
local function frontierSetup(tag)
  setRegion(HOENN)
  if not warp(26, 4, 9, tag) then F.check(tag .. ": warped outside the Frontier", false); return false end
  F.idle(60); awaitControl(900)
  if not F.check(tag .. ": walked to the shuttle", F.leg(26, 60) and F.leg(25, 60), where()) then return false end
  F.face("Down")
  return true
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.idle(40)
  createMon(6, 30, 472, { 53, 89, 0, 0 })   -- Charizard, Leftovers
  createMon(9, 30, 523, { 57, 58, 0, 0 })   -- Blastoise, Sitrus Berry
  createMon(3, 30, 462, { 202, 89, 0, 0 })  -- Venusaur, Quick Claw
  createMon(25, 30, 426, { 85, 0, 0, 0 })   -- Pikachu, Charcoal
  flag(SYSTEM_FLAGS)
  addItem(ITEM_HUB_RETURN, 1)
  flag(FLAG_MET_TEAM_AQUA_HARBOR)
  F.check("four Pokemon and the Hub Pass", F.r8(S.gPartiesCount) == 4 and F.keyItemSlot(ITEM_HUB_RETURN) >= 0,
    "n=" .. F.r8(S.gPartiesCount))
  F.L("  held: " .. held())
  local legacy = F.out .. "HubDeskMidSaves_legacy.ss"
  client.savestate(legacy)
  for _, r in ipairs({ KANTO, JOHTO, HOENN }) do setFlag(BADGE1[r]) end
  setFlag(FLAG_HOENN_CHAMPION)
  local regional = F.out .. "HubDeskMidSaves_regional.ss"
  client.savestate(regional)
  total = emu.framecount()

  -- Before a region's opening is done the desk asks one Yes/No and lands in the opening.
  case("legacy kanto", function() deskCase("kanto", legacy, { 0 }, { g = 38, m = 1, first = "Down" }) end)
  case("legacy johto", function() deskCase("johto", legacy, { 0 }, { g = 76, m = 4, first = "Down" }) end)
  case("legacy hoenn", function() deskCase("hoenn", legacy, { 0 }, { g = 1, m = 1, first = "Down" }) end)
  -- With a badge in every region: keep the party, the standard arrival, YES.
  case("regional kanto", function() deskCase("kanto", regional, { 1, 1, 0 }, { regional = true, g = 37, m = 5, first = "Up" }) end)
  case("regional johto", function() deskCase("johto", regional, { 1, 1, 0 }, { regional = true, g = 76, m = 4, first = "Down" }) end)
  case("regional hoenn", function() deskCase("hoenn", regional, { 1, 1, 0 }, { regional = true, first = "Down" }) end)
  case("regional frontier", function() deskCase("frontier", regional, { 0 }, { regional = true, g = 26, m = 50, first = "Down" }) end)
  case("return vermilion", function() clerkCase("return_vermilion", regional, vermilionSetup,
    { face = "Down", walk = "Up", back = function() return F.leg(24, 32) and (F.face("Down") or true) end }) end)
  case("return slateport", function() clerkCase("return_slateport", regional, slateportSetup,
    { face = "Up", walk = "Down", back = function() return F.leg(8, 11) and (F.face("Up") or true) end }) end)
  case("return frontier", function() clerkCase("return_frontier", regional, frontierSetup,
    { face = "Down", walk = "Up", back = function() return F.leg(25, 60) and (F.face("Down") or true) end }) end)
  F.check("no crash screen at the end", not F.reportCrash("end"))
  F.finish()
end)

-- The World Transit desk's "Use regional team" and "Resume at CENTER" choices, played through to the
-- region with a soft reset on each menu and on the arrival tile, and the Hub Pass trip that records
-- the team, with a reset on its Yes/No and on the hub arrival tile.
--
-- One case per region: this file plays Kanto, and HubRecallResumeSavesJohto.lua and
-- HubRecallResumeSavesHoenn.lua set PW_HRR_REGION and run it (each fits the frame budget). Team A, four Pokemon holding
-- four items, crosses with "Keep current party" and the standard arrival, which lands at Vermilion,
-- Goldenrod station or Slateport Harbor once the region's story says the player is past the wall
-- in front of it. A walks into the region's Center, then the Hub Pass carries A back to the hub.
-- In the hub A goes into the PC and team B (two Pokemon, two items) is carried. The desk then
-- recalls A and resumes at that Center. After every Continue the suite compares the map and tile,
-- the party and its held items, the PC, the regional travel bank (remembered teams and Centers),
-- the campaign region, the whiteout point and money with the save; it then needs control and a
-- walkable field.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/HubRecallResumeSaves.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "HubRecallResumeSaves"
local F = require("lib").new(S, CASE)

local HUB_GROUP = 100
local USM_ICO_SAVE = 7
local SENTINEL = 0xFFFF
local CONTEXT_RUNNING = 0
local SYSTEM_FLAGS = 0x948
local FOLLOWER = 0xFE
local KANTO, JOHTO, HOENN = 1, 2, 3
local ITEM_HUB_RETURN = 893
local FLAG_MET_TEAM_AQUA_HARBOR = 0x61
local FLAG_VISITED_SLATEPORT_CITY = 0x95F
local FLAG_VISITED_DEWFORD_TOWN = 0x95E
local FLAG_RECEIVED_POKENAV = 0xBC
local VAR_BRINEY_LOCATION = 0x4096
local BRINEY_FLAGS = { 0x2E2, 0x2E3, 0x2E4, 0x2E5, 0x2E6, 0x2E7, 0x2E8, 0x371 }
local MON = S.Pokemon.size

-- desk: the attendant's column in the hub. std: where "Standard arrival" lands. center: the
-- Center the player walks into (group, num) and its regional center id; resume: its arrival tile.
local REGIONS = {
  Kanto = { r = KANTO, desk = 11, std = { 37, 5 }, center = { 43, 1 }, id = 21, resume = { 6, 7 },
            badges = { 0xA4B } },
  -- Falkner, Bugsy and Whitney: Whitney's badge proves the player is past Ilex Forest.
  Johto = { r = JOHTO, desk = 16, std = { 84, 23 }, center = { 84, 17 }, id = 40, resume = { 7, 7 },
            badges = { 0x63F8, 0x63F9, 0x63FA } },
  -- Roxanne's badge, the PokeNav, and Mr. Briney's two voyages: Dewford (whose Center recorded
  -- him there) and Slateport, which leaves his boat on Route 109.
  Hoenn = { r = HOENN, desk = 21, std = { 9, 9 }, center = { 9, 11 }, id = 2, resume = { 7, 7 },
            badges = { SYSTEM_FLAGS + 7 },
            flags = { FLAG_RECEIVED_POKENAV, FLAG_VISITED_DEWFORD_TOWN, FLAG_VISITED_SLATEPORT_CITY,
                      0x2E2, 0x2E6, 0x2E3, 0x371, 0x2E4, 0x2E7 }, -- Briney gone from Route 104, his house, Dewford
            vars = { [VAR_BRINEY_LOCATION] = 2 } },
}
local NAME = rawget(_G, "PW_HRR_REGION") or CASE:match("(%u%l+)$")
if not REGIONS[NAME] then NAME = "Kanto" end
local REG = REGIONS[NAME]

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
local function flagGet(n) return (F.r8(F.sb1() + S.SaveBlock1.flags + n // 8) >> (n % 8)) & 1 end
local function varGet(id) return F.r16(F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2) end
local function setVar(id, v) runScript({ 0x16, id & 0xFF, id >> 8, v & 0xFF, v >> 8, 0x02 }) end
local function briney()
  local t = { tostring(varGet(VAR_BRINEY_LOCATION)), ":" }
  for _, f in ipairs(BRINEY_FLAGS) do t[#t + 1] = tostring(flagGet(f)) end
  return table.concat(t)
end

local function bank() return F.sb3() + S.SaveBlock3.regionalTravel end
local function teamCount(r) return F.r8(bank() + 4 + (r - 1) * 52 + 48) end
local function teamIds(r)
  local t = {}
  for i = 0, teamCount(r) - 1 do t[#t + 1] = string.format("%X", F.r32(bank() + 4 + (r - 1) * 52 + i * 8)) end
  return table.concat(t, ",")
end
local function centerOf(r) return F.r16(bank() + 160 + (r - 1) * 2) end
local function boxBase() return F.r32(S.gPokemonStoragePtr) + 4 end
local function box(slot) return boxBase() + slot * 80 end
local function party(slot) return S.gParties + slot * MON end

local function held()
  local t = {}
  for i = 0, F.r8(S.gPartiesCount) - 1 do
    local a = party(i)
    local p = F.r32(a)
    local key = p ~ F.r32(a + 4)
    local off = F.r8(S.sSubstructOffsets + p % 24) * 3
    t[#t + 1] = tostring(((F.r32(a + 32 + off * 4) ~ key) >> 16) & 0x3FF) -- heldItem:10, regionalId0:6
  end
  return table.concat(t, ",")
end
local function pids(base, stride, n)
  local t = {}
  for i = 0, n - 1 do
    local p = F.r32(base + i * stride)
    if (F.r8(base + i * stride + 19) & 2) ~= 0 then t[#t + 1] = string.format("%08X", p) end
  end
  return table.concat(t, ",")
end
local function partyPids() return pids(S.gParties, MON, F.r8(S.gPartiesCount)) end
local function boxPids() return pids(boxBase(), 80, 30) end
local function hashRange(base, len)
  local h = len
  for i = 0, len - 4, 4 do h = (h * 31 + F.r32(base + i)) & 0xFFFFFFFF end
  return h
end
local function partyHash() return hashRange(S.gParties, F.r8(S.gPartiesCount) * MON) end
local function pcHash()
  local p = F.r32(S.gPokemonStoragePtr)
  if p < 0x02000000 or p >= 0x02040000 then return 0 end
  return hashRange(p, 4 + 2 * 30 * 80)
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
  return { where = where(), party = partyHash(), n = F.r8(S.gPartiesCount), held = held(), pids = partyPids(),
           pc = pcHash(), box = boxPids(), bank = hashRange(bank(), 168), teams = teamIds(REG.r),
           center = centerOf(REG.r), region = F.r8(F.sb2() + S.SaveBlock2.currentRegion), live = F.r8(S.gCurrentRegion),
           heal = heal(), briney = briney(), money = F.money(), pass = F.keyItemSlot(ITEM_HUB_RETURN) >= 0, fslot = F.r8(F.sb2() + S.SaveBlock2.followerSlot), follower = follower() }
end
local function fmt(s)
  return string.format("%s party=%08X n=%d pids=[%s] held=[%s] box=[%s] bank=%08X team=[%s] center=%d region=%d/%d heal=%s briney=%s money=%d fslot=%d follower=%s",
    s.where, s.party, s.n, s.pids, s.held, s.box, s.bank, s.teams, s.center, s.region, s.live, s.heal, s.briney, s.money, s.fslot, s.follower)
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

-- Start a conversation with `opener` and answer its menus in order. resetAt = i soft resets with
-- the i-th menu up. Returns "reset", "left" (the map changed), "done" or "timeout".
local function converse(tag, opener, answers, resetAt)
  local g0, m0 = F.grp(), F.mapn()
  local menus = 0
  F.press(opener, 2)
  for f = 1, 5000 do
    if f % 30 == 0 and F.reportCrash(tag .. "_talk") then return "crash" end
    local m = liveMenu()
    if m then
      menus = menus + 1
      F.idle(15)
      local kind = m .. "(" .. (F.r8(S.sMenu + S.Menu.maxCursorPos) + 1) .. ")"
      if menus == resetAt then
        F.L(string.format("  %s: reset with menu %d %s up at %s", tag, menus, kind, where()))
        softReset(tag); return "reset"
      end
      F.L(string.format("  %s: menu %d %s cursor %d -> row %d", tag, menus, kind, F.mcur(), answers[menus] or 0))
      if menus == #answers then F.shot(tag .. "_last_menu") end
      choose(answers[menus] or 0)
    elseif F.grp() ~= g0 or F.mapn() ~= m0 then
      return "left"
    elseif f > 60 and hasControl() then
      return "done"
    elseif f % 30 == 0 then
      F.press(opener == "Select" and "B" or "A", 2)
    else
      F.idle(1)
    end
  end
  return "timeout"
end

local function arrive(g, m, budget, tag)
  for i = 1, budget do
    if i % 30 == 0 and F.reportCrash(tag) then return false end
    if F.grp() == g and F.mapn() == m and i > 30 and hasControl() then
      local calm = 0
      for _ = 1, 30 do calm = hasControl() and calm + 1 or 0; F.idle(1) end
      if calm >= 20 then return true end
    end
    if i % 20 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return false
end

local function compare(tag, a, b)
  F.check(tag .. ": same map and tile", a.where == b.where, a.where .. " vs " .. b.where)
  F.check(tag .. ": same party and held items", a.party == b.party and a.n == b.n,
    string.format("[%s] [%s] vs [%s] [%s]", a.pids, a.held, b.pids, b.held))
  F.check(tag .. ": same PC", a.pc == b.pc, string.format("[%s] vs [%s]", a.box, b.box))
  F.check(tag .. ": same remembered teams and Centers", a.bank == b.bank,
    string.format("%08X [%s] %d vs %08X [%s] %d", a.bank, a.teams, a.center, b.bank, b.teams, b.center))
  F.check(tag .. ": same campaign region", a.region == b.region and a.live == b.live,
    string.format("%d/%d vs %d/%d", a.region, a.live, b.region, b.live))
  F.check(tag .. ": same whiteout point", a.heal == b.heal, a.heal .. " vs " .. b.heal)
  F.check(tag .. ": same Mr. Briney state", a.briney == b.briney, a.briney .. " vs " .. b.briney)
  F.check(tag .. ": same money, Hub Pass and follower slot", a.money == b.money and a.pass == b.pass and a.fslot == b.fslot,
    string.format("%d/%s/%d vs %d/%s/%d", a.money, tostring(a.pass), a.fslot, b.money, tostring(b.pass), b.fslot))
end

local function continueAndCheck(tag, saved, first)
  F.idle(60)
  local booted = F.boot(nil, true)
  F.check(tag .. ": Continue reaches the field", booted)
  if not booted then return nil end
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
  for _, dir in ipairs({ first or "Down", "Up", "Left", "Right", "Down" }) do
    if F.step(dir) then moved = true; break end
  end
  F.check(tag .. ": the field is walkable", moved, where())
  F.idle(30)
  F.L("  follower after a step: " .. follower())
  return after
end

-- PW_HRR_AUTOSAVE=1: the autosave is due at each arrival, so the game saves on the arrival tile by
-- itself; the reset follows it instead of a Start-menu save.
local AUTOSAVE = os.getenv("PW_HRR_AUTOSAVE") == "1"
local VBLANK1 = S.gMain + 0x20
local stamp = 0
local function autosaveDue()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, F.r16(a) | (1 << 13))
  stamp = (F.r32(VBLANK1) - 60 * 600 - 10) & 0xFFFFFFFF
  F.w32(S.sLastAutosaveFrame, stamp)
end
local function arrivalSave(tag, first)
  if AUTOSAVE then
    local seen = false
    for _ = 1, 900 do
      seen = F.r32(S.sLastAutosaveFrame) ~= stamp
      if seen and not F.taskLive(S.Task_Autosave) then break end
      F.idle(1)
    end
    F.check(tag .. ": the autosave ran on the arrival tile", seen, where())
    awaitControl(600)
    local saved = snapshot()
    F.L("  autosaved " .. fmt(saved))
    softReset(tag)
    return continueAndCheck(tag .. " autosave", saved, first), saved
  end
  local before = snapshot()
  F.L("  arrived " .. fmt(before))
  F.shot(tag .. "_arrived")
  F.check(tag .. ": saved on the arrival tile", saveNow() == "done")
  local saved = snapshot()
  F.check(tag .. ": the save did not move the player", saved.where == before.where, saved.where)
  softReset(tag)
  return continueAndCheck(tag .. " arrival", saved, first), saved
end

local function toDesk(tag)
  awaitControl(900)
  local x, y = F.pos()
  local path = y >= 5 and { { x, 6 }, { 16, 6 }, { 16, 4 } } or { { x, 4 } }
  path[#path + 1] = { REG.desk, 4 }; path[#path + 1] = { REG.desk, 3 }
  local ok = F.route(path, tag .. "_walk")
  F.face("Up")
  return F.check(tag .. ": walked to the desk", ok, where())
end

F.run(function()
  F.L("case " .. CASE .. " region " .. NAME)
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.idle(40)
  createMon(6, 30, 472, { 53, 89, 0, 0 })   -- Charizard, Leftovers
  createMon(9, 30, 523, { 57, 58, 0, 0 })   -- Blastoise, Sitrus Berry
  createMon(3, 30, 462, { 202, 89, 0, 0 })  -- Venusaur, Quick Claw
  createMon(25, 30, 426, { 85, 0, 0, 0 })   -- Pikachu, Charcoal
  flag(SYSTEM_FLAGS)
  flag(FLAG_MET_TEAM_AQUA_HARBOR)
  for _, b in ipairs(REG.badges) do setFlag(b) end
  for _, f in ipairs(REG.flags or {}) do setFlag(f) end
  for id, v in pairs(REG.vars or {}) do setVar(id, v) end
  if os.getenv("PW_HRR_FEMALE") == "1" then F.w8(F.sb2() + S.SaveBlock2.playerGender, 1) end
  local A = partyPids()
  local heldA = held()
  F.check("four Pokemon and no Hub Pass yet", F.r8(S.gPartiesCount) == 4 and F.keyItemSlot(ITEM_HUB_RETURN) < 0, "A=[" .. A .. "] held " .. heldA)

  -- 1. Keep current party, standard arrival.
  if not toDesk("keep") then F.finish(); return end
  local r = converse("keep", "A", { 1, 1, 0 })
  F.check("keep: the desk sent the player off", r == "left", r)
  local landed = arrive(REG.std[1], REG.std[2], 9000, "keep")
  F.check("keep: the standard arrival is " .. REG.std[1] .. "/" .. REG.std[2], landed, where())
  if not landed then F.shot("keep_wrong_arrival"); F.finish(); return end
  F.check("keep: the campaign region is " .. NAME, F.r8(F.sb2() + S.SaveBlock2.currentRegion) == REG.r)
  F.check("keep: the desk gave the Hub Pass", F.keyItemSlot(ITEM_HUB_RETURN) >= 0)
  if not arrivalSave("keep", "Down") then F.finish(); return end

  -- 2. Into the region's Center (records it as the resume point).
  if not warp(REG.center[1], REG.center[2], 0, "center") then F.check("warped into the Center", false); F.finish(); return end
  awaitControl(900)
  F.check("the Center is remembered", centerOf(REG.r) == REG.id, "center=" .. centerOf(REG.r))
  F.check("saved in the Center", saveNow() == "done")
  local inCenter = snapshot()

  -- 3. Hub Pass: reset on its Yes/No, then the real trip and a save on the hub tile.
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_HUB_RETURN)
  r = converse("pass", "Select", { 0 }, 1)
  if F.check("pass: the Yes/No came up", r == "reset", r) then continueAndCheck("pass yesno", inCenter, "Up") end
  awaitControl(900)
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_HUB_RETURN)
  if AUTOSAVE then autosaveDue() end
  r = converse("pass", "Select", { 0 })
  F.check("pass: the Hub Pass sent the player off", r == "left", r)
  if not F.check("pass: arrived in the hub", arrive(HUB_GROUP, 0, 3000, "pass"), where()) then F.finish(); return end
  F.check("pass: the hub tile is (16,4)", where() == "100/0 (16,4)", where())
  F.check("pass: " .. NAME .. " remembers A", teamCount(REG.r) == 4, "team=[" .. teamIds(REG.r) .. "]")
  F.check("pass: the campaign region is still " .. NAME, F.r8(F.sb2() + S.SaveBlock2.currentRegion) == REG.r)
  local hubArrival = arrivalSave("pass", "Down")

  -- 4. Hub PC: A into box 1, B carried.
  for i = 0, 3 do
    for k = 0, 79, 4 do F.w32(box(i) + k, F.r32(party(i) + k)) end
  end
  for i = 0, 5 do for k = 0, MON - 4, 4 do F.w32(party(i) + k, 0) end end
  F.w8(S.gPartiesCount, 0)
  createMon(131, 30, 427, { 57, 0, 0, 0 })  -- Lapras, Mystic Water
  createMon(28, 30, 433, { 91, 0, 0, 0 })   -- Sandslash, Soft Sand
  local B = partyPids()
  local heldB = held()
  F.check("B carried and A boxed", F.r8(S.gPartiesCount) == 2 and boxPids() == A, "B=[" .. B .. "] box=[" .. boxPids() .. "]")
  if not toDesk("recall") then F.finish(); return end
  F.check("saved at the desk", saveNow() == "done")
  F.face("Up")
  local atDesk = snapshot()

  -- 5. Use regional team, Resume at CENTER, YES: a reset on each menu, then the real crossing.
  local answers = { 0, 0, 0 }
  for i = 1, #answers do
    r = converse("recall", "A", answers, i)
    if not F.check("recall: menu " .. i .. " came up", r == "reset", r) then F.finish(); return end
    if not continueAndCheck("recall menu " .. i, atDesk, "Down") then F.finish(); return end
    if not toDesk("recall_back" .. i) then F.finish(); return end
  end
  if AUTOSAVE then autosaveDue() end
  r = converse("recall", "A", answers)
  F.check("recall: the desk sent the player off", r == "left", r)
  local resumed = arrive(REG.center[1], REG.center[2], 9000, "recall")
  F.check("recall: resumed in the " .. NAME .. " Center", resumed, where())
  if not resumed then F.shot("recall_wrong_arrival"); F.finish(); return end
  local x, y = F.pos()
  F.check("recall: on the Center's resume tile", x == REG.resume[1] and y == REG.resume[2], where())
  F.check("recall: the party is A in order", partyPids() == A, "[" .. partyPids() .. "] vs [" .. A .. "]")
  F.check("recall: A holds its items", held() == heldA, held() .. " vs " .. heldA)
  F.check("recall: B is in the PC", boxPids():find(B, 1, true) ~= nil, "box=[" .. boxPids() .. "]")
  F.check("recall: the campaign region is " .. NAME, F.r8(F.sb2() + S.SaveBlock2.currentRegion) == REG.r)
  F.check("recall: the whiteout point is the Center's", heal() == inCenter.heal, heal() .. " vs " .. inCenter.heal)
  arrivalSave("recall", "Up")
  F.check("no crash screen at the end", not F.reportCrash("end"))
  F.L("  frames: " .. emu.framecount())
  F.finish()
end)

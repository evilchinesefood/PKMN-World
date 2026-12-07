-- A Battle Frontier lobby must not show a follower that is out of the challenge team, and the
-- chosen follower must walk again when the pick is cancelled back to the field and when a soft reset
-- cuts the challenge short.
--
-- Each facility's lobby is played with Pikachu chosen with Follow and left out of the team: B and YES
-- out of the pick (the Factory has no pick), then the challenge is taken (Lv. 50, the first three
-- picked, the save), and every lobby frame from the save prompt to the warp a shown follower must be
-- in the party at that moment. In the next map the game is soft reset; Continue lands on the
-- unfinished challenge in the lobby, where Pikachu must walk behind the player again.
--
-- PW_FRONTIER_ONLY=<facility> runs one facility.
--
-- Party: Charizard, Blastoise, Venusaur, Pikachu (level 50); Pikachu is chosen with Follow. Party
-- building is setup; Follow, the attendants, the menus, the pick, the save, the soft reset and Continue
-- are real input.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/FollowerChoiceFrontierLobby.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "FollowerChoiceFrontierLobby")

local FRONTIER = 26
-- Lobby map, the walk from the arrival warp to the tile below the attendant, and the team size.
local FACILITIES = {
  { name = "tower", m = 5, walk = { { 12, 8 }, { 6, 8 }, { 6, 6 } }, pick = 3 },
  { name = "dome", m = 18, walk = { { 11, 12 }, { 5, 12 }, { 5, 11 } }, pick = 3 },
  { name = "palace", m = 22, walk = { { 12, 10 }, { 5, 10 }, { 5, 7 } }, pick = 3 },
  { name = "pyramid", m = 25, walk = { { 7, 14 }, { 7, 13 } }, pick = 3 },
  { name = "arena", m = 28, walk = { { 7, 11 }, { 7, 8 } }, pick = 3 },
  { name = "factory", m = 31, walk = { { 9, 9 }, { 4, 9 }, { 4, 8 } }, pick = 0 },
  { name = "pike", m = 34, walk = { { 5, 7 }, { 5, 6 } }, pick = 3 },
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


local function chosenWalks(what)
  local f = follower()
  return F.check(what, F.ow() and f ~= nil and f.visible and f.species == SPECIES_PIKACHU and followerSlot() == 4
    and species(3) == SPECIES_PIKACHU,
    string.format("follower=%s slot=%d party=%s %s", folStr(f), followerSlot(), partyList(), where()))
end

-- Step away from the attendant so a follower steps out, then check it.
local function walkCheck(c, what)
  awaitControl(900)
  drain()
  local moved = 0
  for _, dir in ipairs({ "Down", "Down", "Left", "Right" }) do
    if moved >= 2 then break end
    if F.step(dir) then moved = moved + 1 end
    F.idle(10)
  end
  F.idle(60)
  F.shot(c.name .. "_" .. what:gsub("[^%w]+", "_"):sub(1, 40))
  chosenWalks(c.name .. ": " .. what .. ": Pikachu walks behind the player")
  F.check(c.name .. ": " .. what .. ": the lobby is walkable", moved > 0, where())
end

local function inLobby(c) return F.grp() == FRONTIER and F.mapn() == c.m end
local function toAttendant(c, route)
  awaitControl(600)
  if not inLobby(c) then return F.check(c.name .. ": in the lobby", false, where()) end
  if not F.route(route, c.name) then return F.check(c.name .. ": walked to the attendant", false, where()) end
  F.face("Up")
  F.press("A", 2)
  if not F.check(c.name .. ": the attendant offered the challenge", awaitMenu(c.name .. "_challenge") == "multi") then return false end
  choose(0)
  return F.check(c.name .. ": the level menu is up", awaitMenu(c.name .. "_level") == "multi") and choose(0)
end

local function runFacility(c, base)
  client.loadstate(base); F.idle(10)
  if not F.warpTo(0, 2, 6, (c.m // 100) % 10, (c.m // 10) % 10, c.m % 10, 0, 0, 0, FRONTIER, c.m, c.name) then
    return F.check(c.name .. ": warped to the lobby", false, where())
  end
  F.idle(60)
  local stand = { c.walk[#c.walk] }
  if not toAttendant(c, c.walk) then return end
  -- The walk to the attendant brought Pikachu out.
  -- B and YES out of the pick.
  if c.pick > 0 then
    if F.check(c.name .. ": the pick opened", openPick()) then
      for i = 1, 4 do
        F.press("B", 2); F.idle(180)
        if i == 1 then F.shot(c.name .. "_pick_cancel_yesno") end
        F.press("A", 2); F.idle(90)
        if not inPartyMenu() then break end
      end
      F.check(c.name .. ": B and YES left the pick", not inPartyMenu())
      walkCheck(c, "B out of the pick")
    end
    if not toAttendant(c, stand) then return end
  end
  if c.pick > 0 and not F.check(c.name .. ": picked the first three, not Pikachu", pickMons(c.pick)) then return end
  if not F.check(c.name .. ": the save-before-challenge Yes/No is up", awaitMenu(c.name .. "_save_offer") == "yesno") then return end
  local w = { frames = 0, team = 0, shown = 0, bad = 0 }
  choose(0)
  for f = 1, 6000 do
    if F.reportCrash(c.name .. "_walk_" .. f) then break end
    if not inLobby(c) then break end
    if F.ow() then
      w.frames = w.frames + 1
      if c.pick > 0 and count() == c.pick then
        w.team = w.team + 1
        if w.team == 120 then F.shot(c.name .. "_walk_team_set") end
      end
      local fo = follower()
      if fo and fo.visible then
        w.shown = w.shown + 1
        if not inParty(fo.species) then
          w.bad = w.bad + 1
          if not w.first then
            w.first = string.format("follower=%s party=%s %s", folStr(fo), partyList(), where())
            F.shot(c.name .. "_walk_follower_out_of_team")
          end
        end
      end
    end
    if liveMenu() == "yesno" then F.idle(12); choose(0)
    elseif f % 30 == 0 then F.press("A", 2) else F.idle(1) end
  end
  F.L(string.format("  %s walk: frames=%d team_set=%d follower_shown=%d out_of_team=%d next=%s", c.name,
    w.frames, w.team, w.shown, w.bad, where()))
  F.check(c.name .. ": the walk to the door was sampled and left the lobby",
    w.frames > 0 and (c.pick == 0 or w.team > 0) and not inLobby(c), string.format("frames=%d team_set=%d %s", w.frames, w.team, where()))
  F.check(c.name .. ": no follower outside the team on the walk", w.bad == 0, w.first or "")
  -- Soft reset in the next map; Continue lands on the challenge the save never finished.
  F.idle(60)
  softReset()
  for _ = 1, 600 do if atTitle() then break end; F.idle(1) end
  F.idle(60)
  F.check(c.name .. ": Continue reaches the field", F.boot(nil, true), where())
  F.L("  " .. c.name .. " continued: follower=" .. folStr(follower()) .. " slot=" .. followerSlot()
    .. " party=" .. partyList() .. " status=" .. F.r8(F.sb2() + STATUS))
  awaitControl(1500)
  F.check(c.name .. ": back in the lobby with the challenge over", inLobby(c) and F.r8(F.sb2() + STATUS) == 0,
    string.format("status=%d %s", F.r8(F.sb2() + STATUS), where()))
  walkCheck(c, "after a soft reset")
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.idle(40)
  createMon(6, 50, { 53, 89, 0, 0 })   -- Charizard
  createMon(9, 50, { 57, 58, 0, 0 })   -- Blastoise
  createMon(3, 50, { 202, 89, 0, 0 })  -- Venusaur
  createMon(25, 50, { 85, 0, 0, 0 })   -- Pikachu
  flag(SYSTEM_FLAGS)
  setRegion(HOENN)
  F.check("setup: four Pokemon, Pikachu fourth", count() == 4 and species(3) == SPECIES_PIKACHU, "party=" .. partyList())
  F.check("Follow chosen on Pikachu with the party menu", partyFollow(3, "choose") and followerSlot() == 4,
    "slot=" .. followerSlot())
  local base = F.out .. "FollowerChoiceFrontierLobby_base.ss"
  client.savestate(base)
  local only = os.getenv("PW_FRONTIER_ONLY")
  for _, c in ipairs(FACILITIES) do
    if not only or c.name == only then
      local ok, err = pcall(runFacility, c, base)
      if not ok then F.check(c.name .. ": ran without a Lua error", false, tostring(err)) end
    end
  end
  F.L("frames used: " .. emu.framecount())
  F.check("no crash screen", not F.reportCrash("end"))
  F.finish()
end)
